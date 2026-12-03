import 'dart:async';
import 'dart:convert';

import 'config.dart';
import 'event.dart';
import 'ids.dart';
import 'impressions.dart';
import 'queue.dart';
import 'transport.dart';

/// The one client (spec §3.2). Start it once after the first frame; every call before [start], or after the server
/// switched collection off, does nothing. Three calls carry the plan: [track], [screen] and the impression widgets
/// ([InsightsImpression]); [tap] is used by [InsightsTap].
///
/// Battery (spec §3.2, Bud battery spec): one periodic timer, only while the app is in the foreground; nothing runs in
/// the background, nothing wakes the phone, nothing asks for a position.
class Insights {
  Insights._(this.config, this.transport, this.store, this._now) : queue = InsightsQueue(max: config.queueMax, store: store);

  /// The instance the app talks to. Before [start] it is a disabled client: every call is a no-op.
  static Insights i = Insights._disabled();

  Insights._disabled()
      : config = const InsightsConfig(source: 'none', appVersion: '0', platform: 'none', deviceId: 'none'),
        transport = null,
        store = InsightsMemoryStore(),
        _now = DateTime.now,
        queue = InsightsQueue(max: 1, store: InsightsMemoryStore()),
        enabled = false;

  static const String _consentKey = 'aerend_insights.consent';
  static const String _consentSentKey = 'aerend_insights.consent_sent';
  static const String _sessionKey = 'aerend_insights.session';

  final InsightsConfig config;
  final InsightsTransport? transport;
  final InsightsStore store;
  final DateTime Function() _now;
  final InsightsQueue queue;

  /// False before [start] or when the server's flag `insights.collect` is off for this version.
  bool enabled = true;

  /// The user's answer to «Vil du hjelpe oss å gjøre appen bedre?»: null until asked (no behaviour data is collected
  /// before a yes).
  bool? consent;

  /// Called on every flush tick: the app's health beacons flush with the same timer (plan D5).
  final List<FutureOr<void> Function()> onTick = <FutureOr<void> Function()>[];

  late final InsightsImpressionTracker impressions = InsightsImpressionTracker(this);

  String _session = '';
  DateTime _sessionStart = DateTime.fromMillisecondsSinceEpoch(0);
  int _seq = 0;
  DateTime? _background;
  String? _screen;
  DateTime? _screenSince;
  int _screenMs = 0;
  Timer? _timer;
  bool _sending = false;

  /// Starts the client. [how] is how the app was opened: `icon` · `push` · `link`.
  static Future<Insights> start(
    InsightsConfig config, {
    required InsightsTransport transport,
    required InsightsStore store,
    String how = 'icon',
    Map<String, Object?> openedProps = const <String, Object?>{},
    DateTime Function()? clock,
    bool timer = true,
    bool active = true,
  }) async {
    final Insights c = Insights._(config, transport, store, clock ?? DateTime.now);
    i = c;
    c.queue.load();
    final String? saved = store.read(_consentKey);
    c.consent = saved == null ? null : saved == '1';
    c._useTimer = timer;
    c._endStoredSession();
    if (!active) {
      // Ærend Bud (spec T9): nothing is recorded off shift — no session, no timer until [setActive].
      c.enabled = false;
      c._paused = true;
      return c;
    }
    c._newSession(how, openedProps);
    if (timer) c._startTimer();
    return c;
  }

  bool _useTimer = true;
  bool _paused = false;

  /// The events Ærend Bud records off shift (plan D28): opening «Gå på vakt» is the start of a shift, and the only way
  /// to see couriers who wanted to work and met a closed gate (spec §3.4, §7.6). Queued, sent with the next shift's
  /// first flush; nothing else runs off shift.
  static const Set<String> offShift = <String>{'shift.picker_opened'};

  /// Ærend Bud (spec T9: «recorded only on shift»): on with the shift, off when it ends. Off sends what waits once and
  /// stops the timer; nothing is queued while off. On starts a session (`how: shift`).
  Future<void> setActive(bool on) async {
    if (on == !_paused) return;
    if (!on) {
      await onBackground();
      enabled = false;
      _paused = true;
      return;
    }
    _paused = false;
    enabled = true;
    _newSession('shift', const <String, Object?>{});
    if (_useTimer) _startTimer();
  }

  /// True when the consent screen has not been answered yet (shown once after login, plan Q3).
  bool get needsConsent => enabled && consent == null;

  String get sessionId => _session;
  String? get currentScreen => _screen;

  // ------------------------------------------------------------------ the three calls

  /// An event of the tracking plan. Behaviour events (everything but the consent change and a crash) are not queued
  /// at all without a yes (spec §3.2, TI7).
  void track(String name, [Map<String, Object?> props = const <String, Object?>{}, int? orderId, int? storeId, int? productId, String? screen]) {
    if (!enabled && !(_paused && offShift.contains(name))) return;
    final InsightsEvent e = InsightsEvent(
      eventId: InsightsIds.uuid(),
      name: name,
      occurredAt: _now(),
      sessionId: _session,
      seq: ++_seq,
      consent: consent == true,
      screen: screen ?? _screen,
      props: props,
      orderId: orderId,
      storeId: storeId,
      productId: productId,
    );
    if (e.isBehaviour && consent != true) return;
    queue.add(e);
    if (queue.length >= config.flushAt) unawaited(flush());
  }

  /// The user is now on screen [key] (the plan's screen key, never an id). Sends `screen.viewed` with the time spent on
  /// the screen before it, and the impressions collected there (spec §3.5).
  void screen(String key) {
    if (!enabled || key == _screen) return;
    final DateTime now = _now();
    final String? previous = _screen;
    final int ms = _screenMs + (_screenSince == null ? 0 : now.difference(_screenSince!).inMilliseconds);
    impressions.drain(now);
    _screen = key;
    _screenSince = now;
    _screenMs = 0;
    track('screen.viewed', <String, Object?>{if (previous != null) 'previous': previous, if (previous != null) 'ms_on_previous': ms});
  }

  /// A pressed element (spec §3.5): its stable key, and on the five tap-map screens its position from 0 to 1.
  void tap(String element, {double? x, double? y}) {
    track('tap', <String, Object?>{'element': element, if (x != null) 'x': _round(x), if (y != null) 'y': _round(y)});
  }

  static double _round(double v) => (v.clamp(0, 1) * 1000).round() / 1000;

  // ------------------------------------------------------------------ consent

  /// The user's answer. A no drops every behaviour event still in the queue. The answer goes to the server with the
  /// app's own call (`PUT /api/v1/consent`), which writes `consent.changed`; it is retried at the next flush until it
  /// arrives.
  Future<void> setConsent(bool yes) async {
    consent = yes;
    await store.write(_consentKey, yes ? '1' : '0');
    await store.write(_consentSentKey, null);
    if (!yes) {
      queue.dropBehaviour();
      impressions.reset();
      await queue.save();
    }
    await _sendConsent();
  }

  Future<void> _sendConsent() async {
    final InsightsTransport? t = transport;
    if (t == null || consent == null || store.read(_consentSentKey) == (consent! ? '1' : '0')) return;
    if (await t.consent(consent!, _batchHeader())) await store.write(_consentSentKey, consent! ? '1' : '0');
  }

  // ------------------------------------------------------------------ life cycle

  /// The app went to the background: the time on the screen pauses, the impressions are sent, the queue is flushed
  /// once and kept on the phone, and the timer stops (nothing runs in the background).
  Future<void> onBackground() async {
    if (!enabled) return;
    final DateTime now = _now();
    _background = now;
    if (_screenSince != null) {
      _screenMs += now.difference(_screenSince!).inMilliseconds;
      _screenSince = null;
    }
    impressions.drain(now);
    impressions.pause();
    _timer?.cancel();
    _timer = null;
    await store.write(_sessionKey, jsonEncode(<String, Object?>{'id': _session, 'start': _sessionStart.toIso8601String(), 'bg': now.toIso8601String(), 'seq': _seq}));
    await flush();
    await queue.save();
  }

  /// Back in the foreground: a gap longer than the session gap ends the session and starts a new one.
  void onForeground({String how = 'icon'}) {
    if (!enabled) return;
    final DateTime now = _now();
    final DateTime? bg = _background;
    _background = null;
    if (bg != null && now.difference(bg).inMinutes >= config.sessionGapMinutes) {
      _endSession(bg);
      _newSession(how, const <String, Object?>{});
    }
    if (_screen != null) _screenSince = now;
    impressions.resume();
    _startTimer();
  }

  void _newSession(String how, Map<String, Object?> props) {
    _session = InsightsIds.uuid();
    _sessionStart = _now();
    _seq = 0;
    track('app.opened', <String, Object?>{'how': how, ...props});
    track('session.started', <String, Object?>{'how': how});
  }

  void _endSession(DateTime at) {
    final int length = at.difference(_sessionStart).inSeconds;
    final InsightsEvent e = InsightsEvent(
      eventId: InsightsIds.uuid(), name: 'session.ended', occurredAt: at, sessionId: _session, seq: ++_seq, consent: consent == true, props: <String, Object?>{'length_s': length < 0 ? 0 : length});
    if (consent == true) queue.add(e);
  }

  /// A session the app left in the background last time (killed there) ends where it was left.
  void _endStoredSession() {
    final String? raw = store.read(_sessionKey);
    if (raw == null) return;
    try {
      final Map<String, Object?> j = (jsonDecode(raw) as Map).cast<String, Object?>();
      _session = '${j['id']}';
      _sessionStart = DateTime.parse('${j['start']}');
      _seq = (j['seq'] as num?)?.toInt() ?? 0;
      _endSession(DateTime.parse('${j['bg']}'));
    } catch (_) {}
    unawaited(store.write(_sessionKey, null));
  }

  void _startTimer() {
    if (!_useTimer) return;
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: config.flushSeconds), (_) => unawaited(tick()));
  }

  /// One flush tick: the queue, then the app's own beacons (plan D5: one timer for both).
  Future<void> tick() async {
    await flush();
    for (final FutureOr<void> Function() f in List<FutureOr<void> Function()>.of(onTick)) {
      try {
        await f();
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------------ sending

  Map<String, Object?> _batchHeader() => <String, Object?>{
        'sent_at': _now().toUtc().toIso8601String(),
        'device_id': config.deviceId,
        'source': config.source,
        'app_version': config.appVersion,
        'build_channel': config.buildChannel,
        'platform': config.platform,
        if (config.osVersion != null) 'os_version': config.osVersion,
        'plan_version': config.planVersion,
      };

  /// Sends what waits, in batches of at most `batch_max`, unless a failed send asked to wait (growing pauses).
  Future<void> flush() async {
    final InsightsTransport? t = transport;
    if (!enabled || t == null || _sending) return;
    _sending = true;
    try {
      await _sendConsent();
      for (int round = 0; round < 10 && queue.length > 0 && queue.mayTry(_now()); round++) {
        final List<InsightsEvent> batch = queue.batch(config.batchMax);
        final InsightsReply? reply = await t.send(<String, Object?>{
          ..._batchHeader(),
          if (queue.dropped > 0) 'dropped': queue.dropped,
          'events': batch.map((InsightsEvent e) => e.toJson()).toList(),
        });
        if (reply == null || reply.status.isEmpty) {
          queue.failed(_now());
          break;
        }
        queue.answered(reply.status.keys);
        queue.dropped = 0;
      }
    } finally {
      _sending = false;
    }
    await queue.save();
  }

  /// The server switched collection off for this version (`insights.collect`): nothing more is queued or sent.
  Future<void> disable() async {
    enabled = false;
    _timer?.cancel();
    _timer = null;
    impressions.pause();
  }
}
