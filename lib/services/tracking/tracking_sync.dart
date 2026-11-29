import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/ops/tracking_snapshot.dart';
import '../../networking/ops/ops_customer_api.dart';
import '../customer/beacons.dart';
import '../realtime/ae_realtime.dart';

/// Live Tracking v1.1 §4.2 (step plan Step 6): how the newest snapshot reaches the tracking screen, with the three
/// safety nets behind the socket.
///
///  1. the socket — `tracking.snapshot`, `tracking.tick`, `tracking.position` on `private-order.{id}` (AeRealtime);
///  2. the tick watchdog — nothing heard for `tracking.socket_dead_s` (25 s) means the socket is down, even when it
///     says it is up;
///  3. the refetch — `GET tracking` when the screen opens, when the socket (re)connects and when the app returns to
///     the front, always, without waiting for an event;
///  4. polling — with the socket down, every `tracking.poll_s` (10 s) with `If-None-Match`; it stops once the socket
///     has been healthy for `tracking.poll_stop_healthy_s` (60 s).
///
/// A snapshot is applied only when its `seq` is higher than the last one applied (T8). `serverOffset` (`server_ms −
/// now`) makes every «om N min» right on a phone whose clock is wrong (T16). Each stage change applied is reported as
/// `tracking_snapshot_applied {seq, cause_event_id, latency_ms}` (v1.1 §4.3); a dead socket as
/// `tracking_socket_down`. And while the screen is visible, `tracking/watch` every `tracking.watch_every_s` (v1.1
/// §6.1, Step 10) so Bud reports faster. [stop] stops everything (the screen is hidden).
class TrackingSync {
  TrackingSync({
    required this.orderId,
    OpsCustomerApi? api,
    AeRealtime? realtime,
    DateTime Function()? clock,
    this.onApplied,
    this.onPosition,
    this.onOffline,
    void Function(String cls, Map<String, Object?> data)? report,
  }) : _api = api ?? OpsCustomerApi(),
       _rt = realtime ?? AeRealtime(api: api),
       _clock = clock ?? DateTime.now,
       _report = report ?? ((cls, data) => CusBeacons.melde(cls, screen: 'sporing', data: data));

  final int orderId;
  final OpsCustomerApi _api;
  final AeRealtime _rt;
  final DateTime Function() _clock;
  final void Function(String cls, Map<String, Object?> data) _report;

  /// A newer snapshot was applied. [full]: it came from the GET (the old fields beside it are fresh too); false: from
  /// the socket, merged over the last full payload.
  void Function(Map<String, dynamic> json, TrackingSnapshot snapshot, {required bool full})? onApplied;

  /// A position message (from the socket; the snapshot's own `position` comes through [onApplied]).
  void Function(TrackingPositionMsg position)? onPosition;

  /// The phone could not reach the server (true) or could again (false).
  void Function(bool offline)? onOffline;

  TrackingSnapshot? _snap;
  Map<String, dynamic>? _raw;
  String? _etag;
  int _serverOffsetMs = 0;
  bool _visible = false;
  bool _offline = false;
  bool _socketDownReported = false;
  String? _reportedCause;
  DateTime? _lastHeard;
  DateTime? _healthySince;
  Timer? _watchdog;
  Timer? _poll;
  Timer? _watch;
  bool _fetching = false;
  bool _fetchAgain = false;

  TrackingSnapshot? get snapshot => _snap;
  Map<String, dynamic>? get raw => _raw;
  bool get visible => _visible;
  bool get polling => _poll != null;
  bool get socketConnected => _rt.active;

  /// The server's clock now (the phone's, corrected by the last snapshot's `server_ms`).
  DateTime get serverNow => _clock().add(Duration(milliseconds: _serverOffsetMs));
  Duration get serverOffset => Duration(milliseconds: _serverOffsetMs);

  TrackingConfig get _cfg => _snap?.config ?? const TrackingConfig();

  /// The screen is visible: refetch at once, connect the socket, run the watchdog and the watch calls.
  void start({Map<String, dynamic>? first}) {
    if (first != null) apply(first, full: true);
    if (_visible) return;
    _visible = true;
    unawaited(refetch());
    _connect();
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) => _checkSocket());
    _startWatch();
  }

  /// The screen is hidden (another app, the lock screen, left): nothing runs.
  void stop() {
    _visible = false;
    _rt.disconnect();
    _watchdog?.cancel();
    _watchdog = null;
    _stopPolling();
    _watch?.cancel();
    _watch = null;
  }

  void dispose() => stop();

  void _connect() {
    final cfg = _snap?.realtime;
    if (!_visible) return;
    if (cfg == null) {
      // No socket on the server: polling is the path (v1.1 §4.2 path 4).
      _rt.disconnect();
      _startPolling();
      return;
    }
    _rt.onEvent = _onEvent;
    _rt.onConnected = () {
      _heard();
      unawaited(refetch());
    };
    _rt.onError = () => _healthySince = null;
    _rt.connect(cfg);
  }

  // ── fetching ────────────────────────────────────────────────────────────

  /// `GET tracking` with the ETag (a 304 changes nothing). Never two at once: a call during one runs once more after.
  Future<void> refetch() async {
    if (_fetching) {
      _fetchAgain = true;
      return;
    }
    _fetching = true;
    try {
      do {
        _fetchAgain = false;
        final r = await _api.trackingWithEtag(orderId, etag: _snap == null ? null : _etag);
        _setOffline(false);
        if (r.status == 304 || r.json == null) continue;
        _etag = r.etag;
        apply(r.json!, full: true);
      } while (_fetchAgain && _visible);
    } catch (_) {
      _setOffline(true);
    } finally {
      _fetching = false;
    }
  }

  void _setOffline(bool v) {
    if (v == _offline) return;
    _offline = v;
    onOffline?.call(v);
  }

  /// Apply a payload when its `seq` is newer (T8); a same-seq payload may still bring a newer position.
  bool apply(Map<String, dynamic> json, {required bool full}) {
    if (!TrackingSnapshot.isSnapshot(json)) return false;
    final next = TrackingSnapshot.fromJson(json);
    final cur = _snap;
    _serverOffsetMs = next.serverMs - _clock().millisecondsSinceEpoch;
    if (cur != null && next.seq <= cur.seq) {
      final p = next.position;
      if (p != null && (cur.position == null || p.posSeq > cur.position!.posSeq)) onPosition?.call(p);
      if (full && next.seq == cur.seq) _raw = json;
      return false;
    }
    final hadRealtime = cur?.realtime != null;
    _snap = next;
    _raw = json;
    _reportApplied(next);
    onApplied?.call(json, next, full: full);
    if (_visible && hadRealtime != (next.realtime != null)) _connect();
    if (_visible && _watch == null) _startWatch();
    return true;
  }

  void _reportApplied(TrackingSnapshot s) {
    final cause = s.causeEventId;
    if (cause == null || cause == _reportedCause) return;
    _reportedCause = cause;
    final at = s.causeAt;
    final latency = at == null ? null : serverNow.difference(at).inMilliseconds;
    _report('tracking_snapshot_applied', {
      'order_id': orderId,
      'seq': s.seq,
      'cause_event_id': cause,
      if (latency != null && latency >= 0) 'latency_ms': latency,
    });
  }

  // ── the socket ──────────────────────────────────────────────────────────

  void _onEvent(String event, Map<String, dynamic> data) {
    _heard();
    switch (event) {
      case 'tracking.snapshot':
        // The socket carries the snapshot; the old fields beside it are the last GET's.
        final merged = {...?_raw, ...data};
        if (apply(merged, full: false)) {
          // A stage change may change what only the full payload has (the code card, points): read it once.
          unawaited(refetch());
        }
      case 'tracking.tick':
        final seq = (data['seq'] as num?)?.toInt() ?? 0;
        if (seq > (_snap?.seq ?? 0)) unawaited(refetch());
      case 'tracking.position':
        final p = TrackingPositionMsg.fromJson(data);
        if (_snap?.position == null || p.posSeq > _snap!.position!.posSeq) onPosition?.call(p);
    }
  }

  void _heard() {
    _lastHeard = _clock();
    _healthySince ??= _lastHeard;
    if (_socketDownReported) _socketDownReported = false;
  }

  /// The watchdog (path 2), once a second.
  void _checkSocket() {
    if (!_visible) return;
    if (_snap?.realtime == null) {
      _startPolling();
      return;
    }
    final now = _clock();
    final last = _lastHeard;
    final dead = last == null ? false : now.difference(last).inSeconds >= _cfg.socketDeadS;
    if (dead || !_rt.active) {
      _healthySince = null;
      if (!_socketDownReported && dead) {
        _socketDownReported = true;
        _report('tracking_socket_down', {'order_id': orderId});
      }
      _startPolling();
      return;
    }
    if (last == null) {
      // Connected but nothing heard yet: poll until the first message proves the socket.
      _startPolling();
      return;
    }
    final since = _healthySince;
    if (since != null && now.difference(since).inSeconds >= _cfg.pollStopHealthyS) _stopPolling();
  }

  void _startPolling() {
    if (_poll != null || !_visible) return;
    _poll = Timer.periodic(Duration(seconds: _cfg.pollS), (_) => unawaited(refetch()));
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  // ── watch (v1.1 §6.1) ───────────────────────────────────────────────────

  void _startWatch() {
    final s = _snap;
    if (!_visible || s == null || s.isDelivered || s.isCancelled) return;
    _watch?.cancel();
    unawaited(_api.trackingWatch(orderId));
    _watch = Timer.periodic(Duration(seconds: _cfg.watchEveryS), (_) {
      final now = _snap;
      if (now == null || now.isDelivered || now.isCancelled) {
        _watch?.cancel();
        _watch = null;
        return;
      }
      unawaited(_api.trackingWatch(orderId));
    });
  }

  @visibleForTesting
  void debugEvent(String event, Map<String, dynamic> data) => _onEvent(event, data);
}
