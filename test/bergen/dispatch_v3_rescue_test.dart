import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/dispatch_v1.dart';
import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_bits.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_screen.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v3 Step 7 (CONTRACT-V3 §3.2; customer guide §5 «No courier yet», §10 «Jeg henter selv», §11 time never goes
/// backwards): Sporing's card «Vi har ikke funnet et bud ennå» with «Jeg henter selv» and «Greit» (no cancel, D28), the
/// chip «Ny tid», Ægil's line, the kitchen bubble, the Android lock-screen line, `POST collect_instead` (200 / 409
/// PICKED_UP), the pickup after it (in «Klar» when the food is ready) — and everything as today when the fields are absent.

class _Customer extends OpsCustomerApi {
  _Customer(this.answers);

  /// The tracking answers in turn; the last one repeats.
  final List<Map<String, dynamic>> answers;
  int reads = 0;
  int collects = 0;
  int collectStatus = 200;
  String? collectError;

  @override
  Future<Map<String, dynamic>> tracking(int orderId) async {
    reads++;
    return answers.length > 1 ? answers.removeAt(0) : answers.first;
  }

  @override
  Future<({int status, String? error})> collectInstead(int orderId) async {
    collects++;
    return (status: collectStatus, error: collectError);
  }

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => const [];
}

Map<String, dynamic> _snap(String fase, {bool kanHente = true, String? bud, String store = 'Bryggeloftet'}) => {
  'v': 2,
  'seq': 1,
  'order_id': 42,
  'server_ms': DateTime.now().millisecondsSinceEpoch,
  ...HjemHarness.dspSpor(fase, store: store, kanHente: kanHente, bud: bud),
};

/// The same snapshot without the v3 fields (a server without Step 7).
Map<String, dynamic> _uten(Map<String, dynamic> j) {
  final d = Map<String, dynamic>.from(j['dispatch'] as Map)
    ..remove('search_step')
    ..remove('no_courier')
    ..remove('collected');
  return {...j, 'dispatch': d};
}

Widget _app(Widget child) => MaterialApp(home: child);

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);
  setUp(() {
    SpIngenBudMinne.glem();
    SpTidMinne.glem();
  });

  group('the fields (contract §3.2)', () {
    test('search_step, no_courier {window, can_collect}, collected; absent = null / false', () {
      final d = TrackingDispatch.fromJson({
        'search_step': 12,
        'no_courier': {'window_from': '2026-12-02T17:24:00Z', 'window_to': '2026-12-02T17:34:00Z', 'can_collect': true},
        'collected': false,
      })!;
      expect(d.searchStep, 12);
      expect(d.noCourier!.vindu, '18:24–18:34');
      expect(d.noCourier!.canCollect, isTrue);
      expect(d.collected, isFalse);
      final gml = TrackingDispatch.fromJson({'held': false})!;
      expect(gml.searchStep, isNull);
      expect(gml.noCourier, isNull);
      expect(gml.collected, isFalse);
      expect(DispatchNoCourier.fromJson({'window_from': null, 'window_to': '2026-12-02T17:34:00Z'}), isNull);
    });

    test('collected: a pickup order; ready food starts in «Klar» (stage 2), also from a payload that says delivery', () {
      final klar = OpsTracking.fromJson({'order_id': 42, 'mode': 'delivery', 'state': 'ready', 'stage': 1, 'dispatch': {'collected': true}});
      expect(klar.isPickup, isTrue);
      expect(klar.stage, 2);
      final lages = OpsTracking.fromJson({'order_id': 42, 'mode': 'delivery', 'state': 'seen', 'stage': 1, 'dispatch': {'collected': true}});
      expect(lages.isPickup, isTrue);
      expect(lages.stage, 1);
      final iDag = OpsTracking.fromJson({'order_id': 42, 'mode': 'delivery', 'state': 'ready', 'stage': 1, 'dispatch': {'held': false}});
      expect(iDag.isPickup, isFalse);
      expect(iDag.stage, 1);
    });
  });

  group('SpLive with no courier at step 12 (guide §5, §11)', () {
    SpLive live(Map<String, dynamic> j, SpRoligKlokke rolig, {bool pickup = false}) {
      final t = OpsTracking.fromJson(j);
      return SpLive(t: t, s: TrackingSnapshot.fromJson(j), naa: DateTime.now(), rolig: rolig..ordre = 42, ingen: SpIngenBud.fra(42, j, hent: t.isPickup));
    }

    Map<String, dynamic> medTider(Map<String, dynamic> j) {
      final now = DateTime.now().toUtc();
      final e = Map<String, dynamic>.from(j['eta'] as Map);
      e['from'] = now.add(Duration(seconds: e['from_in_s'] as int)).toIso8601String();
      e['to'] = now.add(Duration(seconds: e['to_in_s'] as int)).toIso8601String();
      return {...j, 'eta': e};
    }

    test('Ægil, the new window (never the earlier ETA), «Ny tid»; the chip «Maten er klar» when ready', () {
      final j = medTider(_snap('ingenBud'));
      final nc = DispatchNoCourier.fromJson((j['dispatch'] as Map)['no_courier'])!;
      final l = live(j, SpRoligKlokke());
      expect(l.linje('FALLBACK'), 'Vi har ikke funnet et bud ennå. Jeg sier fra med en gang et bud har tatt turen.');
      expect(l.etaTid(), SpTid.vindu(nc.windowFrom, nc.windowTo), reason: 'the new window, not the earlier eta window');
      expect(l.nyTidChip(), 'Ny tid');
      expect(l.matenKlarChip(), isNull);
      final klar = live(medTider(_snap('ingenBudKlar')), SpRoligKlokke());
      expect(klar.matenKlarChip(), 'Maten er klar');
    });

    test('a courier takes the trip after the new time: the window and «Ny tid» stay, Ægil follows the courier', () {
      final rolig = SpRoligKlokke();
      final foer = medTider(_snap('ingenBud'));
      final nc = DispatchNoCourier.fromJson((foer['dispatch'] as Map)['no_courier'])!;
      live(foer, rolig);
      final etter = live(medTider(_snap('ingenBud', bud: 'en_route_pickup')), rolig);
      expect(etter.etaTid(), SpTid.vindu(nc.windowFrom, nc.windowTo));
      expect(etter.nyTidChip(), 'Ny tid');
      expect(etter.linje('FALLBACK'), SporingCopy.live_line_to_store('Bryggeloftet'));
      final klar = live(medTider(_snap('ingenBudKlar', bud: 'en_route_pickup')), rolig);
      expect(klar.matenKlarChip(), 'Maten er klar', reason: '«Maten er klar» never goes back');
    });

    test('review K2: after a restart the server\'s kept new_window holds the time block and «Ny tid»', () {
      final foer = medTider(_snap('ingenBud'));
      final nc = DispatchNoCourier.fromJson((foer['dispatch'] as Map)['no_courier'])!;
      // A fresh process: nothing remembered; the courier has said yes, so no_courier is gone — new_window stays.
      SpIngenBudMinne.glem();
      final etter = medTider(_snap('ingenBud', bud: 'en_route_pickup'));
      final d = Map<String, dynamic>.from(etter['dispatch'] as Map)
        ..['no_courier'] = null
        ..['new_window'] = {'from': nc.windowFrom.toIso8601String(), 'to': nc.windowTo.toIso8601String()};
      final l = live({...etter, 'dispatch': d}, SpRoligKlokke());
      expect(l.etaTid(), SpTid.vindu(nc.windowFrom, nc.windowTo));
      expect(l.nyTidChip(), 'Ny tid');
    });

    test('without the v3 fields: today\'s line, the eta window, no chip', () {
      final j = medTider(_uten(_snap('ingenBud')));
      final l = live(j, SpRoligKlokke());
      expect(l.linje('FALLBACK'), 'FALLBACK');
      expect(l.nyTidChip(), isNull);
      expect(l.matenKlarChip(), isNull);
      final e = TrackingSnapshot.fromJson(j).eta;
      expect(l.etaTid(), SpTid.vindu(e.from!, e.to!));
    });

    test('the kitchen bubble', () {
      expect(SpIngenBud.fra(42, _snap('ingenBud'), hent: false).boble, 'Maten lages. Vi leter fortsatt etter et bud.');
      expect(SpIngenBud.fra(42, _snap('ingenBudKlar'), hent: false).boble, 'Maten er klar. Nå venter vi bare på et bud.');
      expect(SpIngenBud.fra(42, _uten(_snap('ingenBud')), hent: false).boble, isNull);
    });
  });

  group('Sporing: the card «Vi har ikke funnet et bud ennå»', () {
    Future<void> sporing(WidgetTester tester, Map<String, dynamic> p, {_Customer? api}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: api ?? _Customer([p]), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('word for word: the title, «Ny tid: {vindu}. Beklager at det tar tid.», «Jeg henter selv», «Greit», no cancel', (tester) async {
      final p = _snap('ingenBud');
      final nc = DispatchNoCourier.fromJson((p['dispatch'] as Map)['no_courier'])!;
      await sporing(tester, p);
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsOneWidget);
      expect(find.text('Vi har ikke funnet et bud ennå'), findsOneWidget);
      // The card's window is the time block's (device clock), so the two never differ on one screen.
      final vindu = '${spKlokke(nc.windowFrom.toLocal())}–${spKlokke(nc.windowTo.toLocal())}';
      expect(find.text('Ny tid: $vindu. Beklager at det tar tid.'), findsOneWidget);
      expect(find.text(vindu), findsOneWidget);
      expect(find.text('Jeg henter selv'), findsOneWidget);
      expect(find.text('Greit'), findsOneWidget);
      expect(find.text('Kontakt kundeservice'), findsOneWidget);
      expect(find.byKey(const Key('dsp_sporing_avbryt')), findsNothing, reason: 'no cancel (D28)');
      expect(find.text('Avbryt bestillingen'), findsNothing);
      expect(find.text('Vi har ikke funnet et bud ennå. Jeg sier fra med en gang et bud har tatt turen.'), findsOneWidget);
      expect(find.byKey(const Key('dsp-sp-ny-tid')), findsOneWidget);
      expect(find.text('Ny tid'), findsOneWidget);
      expect(find.text('Maten lages. Vi leter fortsatt etter et bud.'), findsOneWidget);
      expect(find.text(SpTid.vindu(nc.windowFrom, nc.windowTo)), findsOneWidget, reason: 'the time block shows the new window');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('«Greit» closes the card on this device; the time block and «Ny tid» stay', (tester) async {
      await sporing(tester, _snap('ingenBud'));
      await tester.tap(find.byKey(const Key('dsp_sporing_greit')));
      await tester.pump();
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsNothing);
      expect(find.byKey(const Key('dsp-sp-ny-tid')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await sporing(tester, _snap('ingenBud'));
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsNothing, reason: 'remembered for the order');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('can_collect false: only «Greit»', (tester) async {
      await sporing(tester, _snap('ingenBud', kanHente: false));
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsOneWidget);
      expect(find.byKey(const Key('dsp_sporing_jeg_henter_selv')), findsNothing);
      expect(find.byKey(const Key('dsp_sporing_greit')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the food is ready: the counter\'s bubble «Maten er klar. Nå venter vi bare på et bud.» and the chip', (tester) async {
      await sporing(tester, _snap('ingenBudKlar'));
      expect(find.text('Maten er klar. Nå venter vi bare på et bud.'), findsOneWidget);
      expect(find.byKey(const Key('dsp-sp-maten-klar')), findsOneWidget);
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('without the v3 fields: no card, no chip, today\'s bubble', (tester) async {
      await sporing(tester, _uten(_snap('ingenBud')));
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsNothing);
      expect(find.byKey(const Key('dsp-sp-ny-tid')), findsNothing);
      expect(find.text(SporingCopy.a1_sporing_koker), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('«Jeg henter selv» posts collect_instead once; 200 → the card goes and the order is read again', (tester) async {
      final api = _Customer([_snap('hentSelv')]);
      await sporing(tester, _snap('ingenBud'), api: api);
      await tester.tap(find.byKey(const Key('dsp_sporing_jeg_henter_selv')));
      await tester.pump();
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(api.collects, 1);
      expect(api.reads, greaterThanOrEqualTo(1));
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('review K6: 409 BUSY / offline — the card comes back with «Prøv igjen»', (tester) async {
      for (final (int status, String? error) in <(int, String?)>[(409, 'BUSY'), (0, null)]) {
        final api = _Customer([_snap('ingenBud')])
          ..collectStatus = status
          ..collectError = error;
        await sporing(tester, _snap('ingenBud'), api: api);
        await tester.tap(find.byKey(const Key('dsp_sporing_jeg_henter_selv')));
        await tester.pump();
        await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        expect(api.collects, 1);
        expect(find.byKey(const Key('dsp_sporing_jeg_henter_selv')), findsOneWidget, reason: '$status $error: try again');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('409 PICKED_UP: no toast, stays on Sporing, reads the order again', (tester) async {
      final api = _Customer([_snap('ingenBud')])
        ..collectStatus = 409
        ..collectError = 'PICKED_UP';
      await sporing(tester, _snap('ingenBud'), api: api);
      await tester.tap(find.byKey(const Key('dsp_sporing_jeg_henter_selv')));
      await tester.pump();
      await tester.runAsync(() async => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(api.collects, 1);
      expect(api.reads, greaterThanOrEqualTo(1));
      expect(find.byType(SporingScreen), findsOneWidget);
      expect(find.text('Prøv igjen'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('after «Jeg henter selv» (guide §10)', () {
    Future<void> sporing(WidgetTester tester, Map<String, dynamic> p) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: _Customer([p]), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('the food is not ready: «Tilberedes» with «Du henter selv hos {butikk}. Du betaler ikke for levering.»', (tester) async {
      await sporing(tester, _snap('hentSelv'));
      expect(find.text('Du henter selv hos Bryggeloftet. Du betaler ikke for levering.'), findsOneWidget);
      expect(find.text(SporingCopy.stages(true)[1]), findsWidgets);
      expect(find.byKey(const Key('dsp_sporing_ingen_bud_kort')), findsNothing);
      expect(find.byKey(const Key('dsp-sp-ny-tid')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the food is ready: it starts in «Klar»', (tester) async {
      await sporing(tester, _snap('hentSelvKlar'));
      expect(find.text(SporingCopy.stages(true)[2]), findsWidgets);
      expect(find.byKey(const Key('a1_sporing_kort_hentklar')), findsOneWidget);
      expect(find.text('Du henter selv hos Bryggeloftet. Du betaler ikke for levering.'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('the Android lock-screen line (guide §5)', () {
    test('«Vi har ikke funnet et bud ennå. Ny tid: {vindu}.» while no courier holds it; today\'s line without the field', () {
      final card = {
        'state': 'seen',
        'stage': 1,
        'store': 'Bryggeloftet',
        'live': true,
        'dispatch': {
          'no_courier': {'window_from': '2026-12-02T17:24:00Z', 'window_to': '2026-12-02T17:34:00Z', 'can_collect': true},
        },
      };
      expect(NtfLiveCard.view(42, card)['sub'], 'Vi har ikke funnet et bud ennå. Ny tid: 18:24–18:34.');
      expect(NtfLiveCard.view(42, {...card, 'courier_progress': 'en_route_pickup'})['sub'], isNot(contains('Vi har ikke funnet')));
      final uten = {'state': 'seen', 'stage': 1, 'store': 'Bryggeloftet', 'live': true};
      expect(NtfLiveCard.view(42, uten)['sub'], 'Bryggeloftet');
    });
  });
}
