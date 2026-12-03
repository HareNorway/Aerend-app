import 'package:aerend_customer/data/feed/feed_offer.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/poeng/premiehylla_screen.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_tilbud.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_rails.dart';
import 'package:aerend_customer/services/customer/beacons.dart';
import 'package:aerend_customer/services/insights/kunde_insights.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:aerend_insights/aerend_insights.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

/// Insights v1.0 Step 7 (spec §3.4 Kunde, §3.5): the new events carry only the plan's fields — points.viewed from
/// Premiehylla, the home tap map's element and position, push.opened from a payload (campaign and kind, nothing else),
/// onboarding.step, assistant.used, offer.opened — and the beacon batch's build channel.
class _Transport implements InsightsTransport {
  @override
  Future<bool> consent(bool yes, Map<String, Object?> header) async => true;

  @override
  Future<InsightsReply?> send(Map<String, Object?> batch) async => null;
}

class _Beacons implements CusBeaconTransport {
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];

  @override
  Future<int> send(Map<String, Object?> batch, {required String version}) async {
    sent.add(batch);
    return 202;
  }

  @override
  Future<CusClientFlags?> flags({required String version}) async => null;
}

void main() {
  setUpAll(() => a3Bootstrap(prefs: <String, Object>{prefUserId: 656, prefAccessToken: 'tok'}));

  setUp(() async {
    await Insights.start(const InsightsConfig(source: 'kunde', appVersion: '3.5.0', platform: 'android', deviceId: 'd'),
        transport: _Transport(), store: InsightsMemoryStore(), timer: false);
    await Insights.i.setConsent(true);
  });

  tearDown(() {
    A3Services.reset();
    FeedTilbud.aapnetTest = null;
  });

  List<InsightsEvent> named(String name) => Insights.i.queue.events.where((InsightsEvent e) => e.name == name).toList();

  testWidgets('Premiehylla records points.viewed once, with no fields', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: FakePointsApi())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final List<InsightsEvent> v = named('points.viewed');
    expect(v.length, 1);
    expect(v.single.props, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('home tap map: a store card tap sends tap with its element and x/y from 0 to 1', (WidgetTester tester) async {
    int? opened;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BergenStoreRail(
          stores: const <BergenStoreCard>[
            BergenStoreCard(id: 11, name: 'A', subtitle: '', open: true),
            BergenStoreCard(id: 12, name: 'B', subtitle: '', open: true),
          ],
          onOpen: (BergenStoreCard s) => opened = s.id,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    final Finder tap = find.byWidgetPredicate((Widget w) => w is InsightsTap && w.element == 'home.store_card');
    expect(tap, findsWidgets);
    await tester.tap(tap.first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    final List<InsightsEvent> taps = named('tap');
    expect(taps, isNotEmpty);
    final Map<String, Object?> p = taps.first.props;
    expect(p['element'], 'home.store_card');
    expect(p['x'], isA<double>());
    expect(p['y'], isA<double>());
    expect((p['x']! as double) >= 0 && (p['x']! as double) <= 1, isTrue);
    expect((p['y']! as double) >= 0 && (p['y']! as double) <= 1, isTrue);
    expect(p.keys.toSet(), <String>{'element', 'x', 'y'}, reason: 'no ids, no text');
    expect(opened, isNotNull, reason: 'InsightsTap only listens: the card still opens');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  test('push.opened: the campaign id and the kind, nothing else of the payload; null fields left out', () {
    expect(
      KundeInsights.pushProps(<String, dynamic>{'type': 'aerend_push', 'campaign_id': '42', 'title': 'Hei Kari', 'body': 'Tlf 41234567', 'deep_link': 'aerend://store/12'}),
      <String, Object?>{'campaign': '42', 'kind': 'aerend_push'},
    );
    expect(KundeInsights.pushProps(<String, dynamic>{'notification_type': 'order_status', 'order_id': '9'}), <String, Object?>{'kind': 'order_status'});
    expect(KundeInsights.pushProps(<String, dynamic>{'kind': 'x' * 80})['kind'], 'x' * 48, reason: 'cut to 48 characters');
    expect(KundeInsights.pushProps(<String, dynamic>{'deep_link': 'aerend://feed'}), isEmpty);
    KundeInsights.pushOpened(<String, dynamic>{'type': 'aerend_push', 'campaign_id': '7', 'title': 'Hemmelig'});
    final List<InsightsEvent> e = named('push.opened');
    expect(e.single.props, <String, Object?>{'campaign': '7', 'kind': 'aerend_push'});
  });

  test('onboarding.step: step, key and skipped', () {
    expect(KundeInsights.onboardingProps(2, 'kurv'), <String, Object?>{'step': 2, 'key': 'kurv', 'skipped': false});
    expect(KundeInsights.onboardingProps(4, null, skipped: true), <String, Object?>{'step': 4, 'skipped': true});
    KundeInsights.onboardingStep(0, 'intro');
    KundeInsights.onboardingStep(3, 'butikk', skipped: true);
    expect(named('onboarding.step').map((InsightsEvent e) => e.props).toList(), <Map<String, Object?>>[
      <String, Object?>{'step': 0, 'key': 'intro', 'skipped': false},
      <String, Object?>{'step': 3, 'key': 'butikk', 'skipped': true},
    ]);
  });

  test('assistant.used: kind and acted, never the text', () {
    KundeInsights.assistantUsed('chip');
    KundeInsights.assistantUsed('add_basket', acted: true);
    expect(named('assistant.used').map((InsightsEvent e) => e.props).toList(), <Map<String, Object?>>[
      <String, Object?>{'kind': 'chip', 'acted': false},
      <String, Object?>{'kind': 'add_basket', 'acted': true},
    ]);
  });

  test('from: the route argument, else other', () {
    expect(KundeInsights.from('search'), 'search');
    expect(KundeInsights.from(null), 'other');
    expect(KundeInsights.from('  '), 'other');
    expect(KundeInsights.from(null, 'store'), 'store');
  });

  testWidgets('offer.opened from a feed offer, with its id', (WidgetTester tester) async {
    final List<String> pushed = <String>[];
    FeedTilbud.aapnetTest = (String r, Map<String, String> a) => pushed.add(r);
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (BuildContext c) {
      ctx = c;
      return const SizedBox();
    })));
    await FeedTilbud.aapne(ctx, postId: '501', offer: const FeedOffer(id: '77', offerPriceOre: 14900), butikkId: 12, butikkNavn: 'Bakeriet');
    expect(pushed, isNotEmpty);
    expect(named('offer.opened').single.props, <String, Object?>{'offer_id': '77'});
  });

  test('the beacon batch carries the build channel; the Sentry key is the EU project', () async {
    final _Beacons t = _Beacons();
    final CusBeacons b = CusBeacons(transport: t, version: '1.2.3+4', signer: () => (userId: 656, token: 'tok'));
    b.report('api_failed', endpoint: '/api/x', status: 500);
    await b.flush();
    expect(t.sent.single['channel'], KundeInsights.buildChannel);
    expect(<String>['store', 'testflight', 'internal', 'dev'], contains(t.sent.single['channel']));
    expect(kKundeSentryDsn, startsWith('https://'));
    expect(kKundeSentryDsn, contains('.ingest.de.sentry.io/'), reason: 'EU region');
  });
}
