import 'package:aerend_insights/aerend_insights.dart';
import 'package:flutter_test/flutter_test.dart';

/// Insights v1.0 Step 4: the package's rules — TI7 (no consent, no behaviour event), TI8 (offline, then each event once),
/// TI9 (the impression rule), the queue cap and the server's per-event answers.
class FakeTransport implements InsightsTransport {
  bool online = true;
  final List<Map<String, Object?>> batches = <Map<String, Object?>>[];
  final List<bool> consents = <bool>[];

  /// Every event id the server has ever stored (a second copy is a duplicate).
  final Set<String> stored = <String>{};
  Set<String> reject = <String>{};

  @override
  Future<InsightsReply?> send(Map<String, Object?> batch) async {
    if (!online) return null;
    batches.add(batch);
    final Map<String, String> s = <String, String>{};
    for (final Object? e in batch['events']! as List<Object?>) {
      final Map<String, Object?> m = (e! as Map).cast<String, Object?>();
      final String id = '${m['event_id']}';
      s[id] = reject.contains('${m['name']}') ? 'rejected' : (stored.add(id) ? 'stored' : 'duplicate');
    }
    return InsightsReply(s);
  }

  @override
  Future<bool> consent(bool yes, Map<String, Object?> header) async {
    if (!online) return false;
    consents.add(yes);
    return true;
  }

  List<String> names() => <String>[
        for (final Map<String, Object?> b in batches)
          for (final Object? e in b['events']! as List<Object?>) '${(e! as Map)['name']}',
      ];
}

void main() {
  late FakeTransport t;
  late InsightsMemoryStore store;
  late DateTime now;

  setUp(() {
    t = FakeTransport();
    store = InsightsMemoryStore();
    now = DateTime.utc(2026, 12, 3, 12);
  });

  Future<Insights> start({bool? consent}) async {
    if (consent != null) await store.write('aerend_insights.consent', consent ? '1' : '0');
    return Insights.start(const InsightsConfig(source: 'kunde', appVersion: '3.5.0', platform: 'android', deviceId: 'dev-1', buildChannel: 'store'),
        transport: t, store: store, clock: () => now, timer: false);
  }

  test('TI7: without a yes nothing of the behaviour is queued; after a no the queue holds none', () async {
    final Insights c = await start();
    expect(c.needsConsent, isTrue);
    c.screen('home');
    c.track('search.submitted', <String, Object?>{'text': 'sushi', 'results': 0});
    expect(c.queue.length, 0, reason: 'not asked yet: no behaviour event');

    await c.setConsent(true);
    c.screen('store');
    c.track('cart.item_added', <String, Object?>{'quantity': 1}, null, null, 42);
    expect(c.queue.length, 2);
    await c.setConsent(false);
    expect(c.queue.length, 0, reason: 'a no drops what waits');
    c.tap('home.search');
    expect(c.queue.length, 0);
    expect(t.consents, <bool>[true, false], reason: 'the answer itself goes to the server either way');
  });

  test('TI8: an hour offline, then online — every event arrives once, with its own time', () async {
    final Insights c = await start(consent: true);
    t.online = false;
    for (int m = 0; m < 60; m += 10) {
      now = now.add(const Duration(minutes: 10));
      c.track('tap', <String, Object?>{'element': 'k$m'});
      await c.flush();
    }
    expect(t.batches, isEmpty);
    expect(c.queue.length, 8, reason: 'app.opened + session.started + six taps');
    await c.queue.save();

    // The app was killed; a new start reads the queue from the phone.
    t.online = true;
    now = now.add(const Duration(minutes: 10));
    final Insights again = await start();
    await again.flush();
    final List<String> sent = t.names();
    expect(sent.where((String n) => n == 'tap').length, 6);
    expect(t.stored.length, sent.length, reason: 'no event twice');
    final List<Object?> first = t.batches.first['events']! as List<Object?>;
    expect((first[2]! as Map)['occurred_at'], '2026-12-03T12:10:00.000Z', reason: 'the time of the tap, not of the send');
    await again.flush();
    expect(t.names().length, sent.length, reason: 'nothing more to send');
  });

  test('a failed send waits 5 s, then 10 s; the server\'s rejections leave the queue', () async {
    final Insights c = await start(consent: true);
    t.online = false;
    await c.flush();
    expect(c.queue.mayTry(now), isFalse);
    expect(c.queue.mayTry(now.add(const Duration(seconds: 5))), isTrue);
    now = now.add(const Duration(seconds: 5));
    await c.flush();
    expect(c.queue.mayTry(now.add(const Duration(seconds: 9))), isFalse);
    expect(c.queue.mayTry(now.add(const Duration(seconds: 10))), isTrue);

    t.online = true;
    t.reject = <String>{'tap'};
    now = now.add(const Duration(seconds: 10));
    c.tap('x');
    await c.flush();
    expect(c.queue.length, 0, reason: 'stored and rejected both leave');
  });

  test('the queue keeps at most queue_max events, the oldest dropped first, and says how many', () async {
    final InsightsQueue q = InsightsQueue(max: 3, store: InsightsMemoryStore());
    for (int n = 0; n < 5; n++) {
      q.add(InsightsEvent(eventId: 'e$n', name: 'tap', occurredAt: now, sessionId: 's', seq: n, consent: true));
    }
    expect(q.events.map((InsightsEvent e) => e.eventId), <String>['e2', 'e3', 'e4']);
    expect(q.dropped, 2);
  });

  test('20 waiting events flush at once, in batches of at most 50', () async {
    final Insights c = await start(consent: true);
    for (int n = 0; n < 17; n++) {
      c.tap('t$n');
    }
    expect(t.batches, isEmpty, reason: '19 waiting');
    c.tap('t17');
    await Future<void>.delayed(Duration.zero);
    expect(t.batches.length, 1);
    expect((t.batches.single['events']! as List<Object?>).length, 20);
    expect(t.batches.single['build_channel'], 'store');
    expect(t.batches.single['device_id'], 'dev-1');
  });

  test('screen.viewed carries the time on the screen before it; the background pauses it', () async {
    final Insights c = await start(consent: true);
    c.screen('home');
    now = now.add(const Duration(seconds: 12));
    await c.onBackground();
    now = now.add(const Duration(minutes: 5));
    c.onForeground();
    now = now.add(const Duration(seconds: 3));
    c.screen('store');
    final InsightsEvent v = c.queue.events.lastWhere((InsightsEvent e) => e.name == 'screen.viewed');
    expect(v.screen, 'store');
    expect(v.props, <String, Object?>{'previous': 'home', 'ms_on_previous': 15000});
  });

  test('a session ends after 30 minutes in the background; a new one starts', () async {
    final Insights c = await start(consent: true);
    final String first = c.sessionId;
    now = now.add(const Duration(minutes: 2));
    await c.onBackground();
    now = now.add(const Duration(minutes: 31));
    c.onForeground(how: 'push');
    expect(c.sessionId, isNot(first));
    final List<String> names = <String>[...t.names(), ...c.queue.events.map((InsightsEvent e) => e.name)];
    expect(names.where((String n) => n == 'session.ended').length, 1);
    final InsightsEvent opened = c.queue.events.firstWhere((InsightsEvent e) => e.name == 'app.opened' && e.sessionId == c.sessionId);
    expect(opened.props['how'], 'push');
  });

  group('TI9: the impression rule', () {
    test('half a card for 1 s counts once per item, list and session', () {
      final ImpressionCounter k = ImpressionCounter(minMs: 1000);
      final DateTime t0 = DateTime(2026);
      k.observe(list: 'home_rail', itemType: 'store', itemId: '7', position: 0, fraction: 0.6, now: t0);
      k.observe(list: 'home_rail', itemType: 'store', itemId: '8', position: 1, fraction: 0.4, now: t0);
      k.observe(list: 'search', itemType: 'store', itemId: '7', position: 3, fraction: 1, now: t0);
      final List<Map<String, Object?>> out = k.drain(t0.add(const Duration(milliseconds: 1200)));
      expect(out.map((Map<String, Object?> m) => '${m['list']}:${m['item_id']}'), unorderedEquals(<String>['home_rail:7', 'search:7']));
      expect(out.first['visible_ms'], 1200);

      // The same item on the same list again in this session: not counted twice.
      k.observe(list: 'home_rail', itemType: 'store', itemId: '7', position: 0, fraction: 1, now: t0.add(const Duration(seconds: 5)));
      expect(k.drain(t0.add(const Duration(seconds: 9))), isEmpty);
      k.newSession();
      k.observe(list: 'home_rail', itemType: 'store', itemId: '7', position: 0, fraction: 1, now: t0.add(const Duration(seconds: 10)));
      expect(k.drain(t0.add(const Duration(seconds: 12))).length, 1, reason: 'a new session counts it again');
    });

    test('0.9 s is not an impression; time visible adds up over interruptions', () {
      final ImpressionCounter k = ImpressionCounter(minMs: 1000);
      final DateTime t0 = DateTime(2026);
      k.observe(list: 'feed', itemType: 'post', itemId: '1', position: 0, fraction: 1, now: t0);
      expect(k.drain(t0.add(const Duration(milliseconds: 900))), isEmpty);
      k.observe(list: 'feed', itemType: 'post', itemId: '2', position: 1, fraction: 0.5, now: t0);
      k.observe(list: 'feed', itemType: 'post', itemId: '2', position: 1, fraction: 0.2, now: t0.add(const Duration(milliseconds: 600)));
      k.observe(list: 'feed', itemType: 'post', itemId: '2', position: 1, fraction: 0.9, now: t0.add(const Duration(milliseconds: 2000)));
      final List<Map<String, Object?>> out = k.drain(t0.add(const Duration(milliseconds: 2500)));
      expect(out.single['visible_ms'], 1100);
    });
  });

  test('Bud (T9): inactive off shift — nothing queued, no session; on with the shift, off again flushes once', () async {
    await store.write('aerend_insights.consent', '1');
    final Insights c = await Insights.start(const InsightsConfig(source: 'bud', appVersion: '2.0.0', platform: 'android', deviceId: 'bud-1'),
        transport: t, store: store, clock: () => now, timer: false, active: false);
    c.screen('vakt');
    c.track('earnings.viewed');
    expect(c.queue.length, 0, reason: 'off shift');
    await c.setActive(true);
    c.screen('vakt');
    expect(c.queue.events.map((InsightsEvent e) => e.name), <String>['app.opened', 'session.started', 'screen.viewed']);
    expect(c.queue.events.first.props['how'], 'shift');
    await c.setActive(false);
    expect(t.batches.length, 1, reason: 'sent once when the shift ends');
    c.track('earnings.viewed');
    expect(c.queue.length, 0);
    // Plan D28: opening «Gå på vakt» is the one event recorded off shift; it waits for the next shift's flush.
    c.track('shift.picker_opened');
    expect(c.queue.events.map((InsightsEvent e) => e.name), <String>['shift.picker_opened']);
    final int sent = t.batches.length;
    await c.flush();
    expect(t.batches.length, sent, reason: 'nothing is sent off shift');
  });
}
