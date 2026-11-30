import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/services/realtime/ae_realtime.dart';
import 'package:aerend_customer/services/tracking/tracking_sync.dart';

/// Live Tracking Step 6 (v1.1 §4.2): a lower seq is dropped (T8), the socket's snapshot is applied at once, the tick
/// watchdog turns polling on after 25 s of silence and off after 60 s of a healthy socket, every (re)connect and
/// resume refetches, and an applied stage change is reported once with its latency.
class _Api extends OpsCustomerApi {
  _Api(this.answers);

  /// What GET tracking answers next (the last one repeats).
  final List<Map<String, dynamic>> answers;
  int gets = 0;
  int watches = 0;
  final List<String?> etags = [];

  @override
  Future<({int status, Map<String, dynamic>? json, String? etag})> trackingWithEtag(int orderId, {String? etag}) async {
    gets++;
    etags.add(etag);
    final j = answers[(gets - 1).clamp(0, answers.length - 1)];
    final e = '"${j['seq']}.0"';
    if (etag == e) return (status: 304, json: null, etag: e);
    return (status: 200, json: j, etag: e);
  }

  @override
  Future<bool> trackingWatch(int orderId) async {
    watches++;
    return true;
  }
}

class _Rt extends AeRealtime {
  _Rt() : super(api: OpsCustomerApi());

  bool connected = false;
  int connects = 0;

  @override
  bool get active => connected;

  @override
  void connect(TrackingRealtimeConfig config) {
    connects++;
    connected = true;
  }

  @override
  void disconnect() => connected = false;

  void fire(String event, Map<String, dynamic> data) => onEvent?.call(event, data);
}

Map<String, dynamic> snap(int seq, {String status = 'on_the_way', String state = 'picked_up', String? cause, int serverMs = 0, bool realtime = true}) => {
  'v': 2,
  'seq': seq,
  'server_ms': serverMs,
  'order_id': '7',
  'state': state,
  'customer_status': status,
  'eta': {'kind': 'point', 'at': '2026-11-29T18:15:00Z'},
  'cause_event_id': cause,
  'cause_at': cause == null ? null : '2026-11-29T17:00:00.000Z',
  'config': {'socket_dead_s': 25, 'poll_s': 10, 'poll_stop_healthy_s': 60, 'watch_every_s': 30},
  'realtime': realtime ? {'key': 'k', 'host': 'h', 'port': 443, 'tls': true, 'channel': 'private-order.7'} : null,
};

void main() {
  test('a lower or equal seq is dropped; a higher one replaces everything (T8)', () {
    final applied = <int>[];
    final sync = TrackingSync(orderId: 7, api: _Api([snap(5)]), realtime: _Rt(), report: (_, _) {}, onApplied: (j, s, {required full}) => applied.add(s.seq));
    expect(sync.apply(snap(5), full: true), isTrue);
    expect(sync.apply(snap(4), full: false), isFalse);
    expect(sync.apply(snap(5), full: false), isFalse);
    expect(sync.apply(snap(6, status: 'at_door', state: 'arrived_customer'), full: false), isTrue);
    expect(applied, [5, 6]);
    expect(sync.snapshot!.isAtDoor, isTrue);
  });

  test('the server clock offset comes from server_ms (T16)', () {
    final phone = DateTime.utc(2026, 11, 29, 17, 5); // five minutes fast
    final server = DateTime.utc(2026, 11, 29, 17, 0);
    final sync = TrackingSync(orderId: 7, api: _Api([snap(1)]), realtime: _Rt(), clock: () => phone, report: (_, _) {});
    sync.apply(snap(1, serverMs: server.millisecondsSinceEpoch), full: true);
    expect(sync.serverNow, server);
  });

  test('the socket\'s snapshot applies at once and reads the full payload once; a tick with a higher seq refetches', () {
    fakeAsync((fa) {
      final api = _Api([snap(1), snap(2, status: 'at_door', state: 'arrived_customer'), snap(3)]);
      final rt = _Rt();
      final applied = <int>[];
      final sync = TrackingSync(orderId: 7, api: api, realtime: rt, report: (_, _) {}, onApplied: (j, s, {required full}) => applied.add(s.seq));
      sync.start(first: snap(1));
      fa.flushMicrotasks();
      final gets = api.gets;
      rt.fire('tracking.snapshot', snap(2, status: 'at_door', state: 'arrived_customer'));
      fa.flushMicrotasks();
      expect(applied.contains(2), isTrue);
      expect(api.gets, gets + 1, reason: 'a stage change reads the full payload once');
      rt.fire('tracking.tick', {'seq': 3});
      fa.flushMicrotasks();
      expect(applied.last, 3);
      sync.stop();
    });
  });

  test('the watchdog: 25 s of silence turns polling on; 60 s of a healthy socket turns it off', () {
    fakeAsync((fa) {
      var now = DateTime.utc(2026, 11, 29, 17);
      final api = _Api([snap(1)]);
      final rt = _Rt();
      final reports = <String>[];
      final sync = TrackingSync(orderId: 7, api: api, realtime: rt, clock: () => now, report: (c, _) => reports.add(c));
      sync.start(first: snap(1));
      rt.onConnected?.call();
      fa.flushMicrotasks();

      void wait(int s) {
        for (var i = 0; i < s; i++) {
          now = now.add(const Duration(seconds: 1));
          fa.elapse(const Duration(seconds: 1));
        }
      }

      wait(5);
      expect(sync.polling, isFalse, reason: 'a socket that was never down is not polled behind');

      final gets = api.gets;
      wait(26);
      expect(reports, contains('tracking_socket_down'));
      expect(sync.polling, isTrue, reason: '25 s of silence: the socket is down, whatever it says');
      wait(10);
      expect(api.gets, greaterThan(gets), reason: 'polling with the socket down');
      expect(api.etags.last, '"1.0"', reason: 'with If-None-Match');

      // The socket speaks again: polling goes on until it has been healthy for 60 s.
      for (var i = 0; i < 5; i++) {
        rt.fire('tracking.tick', {'seq': 1});
        wait(10);
      }
      expect(sync.polling, isTrue);
      for (var i = 0; i < 2; i++) {
        rt.fire('tracking.tick', {'seq': 1});
        wait(10);
      }
      expect(sync.polling, isFalse, reason: 'healthy for 60 s: no more polling');
      sync.stop();
      expect(sync.polling, isFalse);
    });
  });

  test('without a socket on the server it polls; resume refetches at once; watch every 30 s while visible', () {
    fakeAsync((fa) {
      final api = _Api([snap(1, realtime: false)]);
      final rt = _Rt();
      final sync = TrackingSync(orderId: 7, api: api, realtime: rt, report: (_, _) {});
      sync.start(first: snap(1, realtime: false));
      fa.flushMicrotasks();
      expect(rt.connects, 0);
      expect(sync.polling, isTrue);
      expect(api.watches, 1);
      fa.elapse(const Duration(seconds: 31));
      expect(api.watches, 2);

      sync.stop();
      final gets = api.gets;
      fa.elapse(const Duration(seconds: 60));
      expect(api.gets, gets, reason: 'nothing runs while hidden');
      expect(api.watches, 2);

      sync.start();
      fa.flushMicrotasks();
      expect(api.gets, gets + 1, reason: 'back in front: refetch at once');
      sync.stop();
    });
  });

  test('a stage change is reported once, with its cause and latency', () {
    final reports = <Map<String, Object?>>[];
    final server = DateTime.utc(2026, 11, 29, 17, 0, 1);
    final sync = TrackingSync(orderId: 7, api: _Api([snap(1)]), realtime: _Rt(), clock: () => server, report: (c, d) => reports.add({'c': c, ...d}));
    sync.apply(snap(1, cause: 'arrived_customer:7:r', serverMs: server.millisecondsSinceEpoch), full: true);
    sync.apply(snap(2, cause: 'arrived_customer:7:r', serverMs: server.millisecondsSinceEpoch), full: true);
    sync.apply(snap(3, serverMs: server.millisecondsSinceEpoch), full: true);
    expect(reports, hasLength(1));
    expect(reports.single['c'], 'tracking_snapshot_applied');
    expect(reports.single['cause_event_id'], 'arrived_customer:7:r');
    expect(reports.single['latency_ms'], 1000);
  });
}
