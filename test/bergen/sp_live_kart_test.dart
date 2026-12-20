import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show CameraPosition, GoogleMap, LatLng;

import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_doer.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_bilder.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_kart.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_tokens.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_rute.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/services/oppstart.dart';

import '../layout/reduced_motion_harness.dart';

/// Live Tracking Steps 13–18 (app): the moving map's layers from the snapshot and the model — Ægil, the wedge, the
/// shadow, the box, the route split at his point, the pins and the chip, no tap on any marker (M-T20); the follow /
/// stop / resume rule with «Sentrer» (Step 15); the door card's three forms, the far-away text and the once-per-arrival
/// signal (Step 17); «Jeg kommer ned»'s spinner and its error (Step 18).
void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
  });
  // A cached future belongs to the test that made it (its fake clock): each test draws its own.
  setUp(SpLiveBilder.glem);

  // Bryggen → Nygårdsgaten, ~1.6 km (the design's ride).
  final punkter = <(double, double)>[(60.3975, 5.3245), (60.3950, 5.3260), (60.3925, 5.3275), (60.3900, 5.3290), (60.3870, 5.3300), (60.3845, 5.3310)];
  final polyline = kodPolyline(punkter);
  final lengde = SpRute.fraPunkter(punkter).lengde;

  Map<String, dynamic> snap({
    String status = 'on_the_way',
    String state = 'picked_up',
    bool near = false,
    Map<String, dynamic>? arrival,
    Map<String, dynamic>? reply,
    Map<String, dynamic>? flags,
    double sM = 300,
    int fixAgeS = 2,
  }) {
    final now = DateTime.now().toUtc();
    return {
      'v': 2,
      'seq': 12,
      'order_id': 4471,
      'server_ms': now.millisecondsSinceEpoch,
      'state': state,
      'stage': 2,
      'customer_status': status,
      'near': near,
      'times': {
        'picked_up_at': now.subtract(const Duration(minutes: 3)).toIso8601String(),
        if (status == 'at_door') 'arrived_customer_at': now.subtract(const Duration(seconds: 1)).toIso8601String(),
      },
      'eta': {'kind': 'point', 'at': now.add(const Duration(minutes: 6, seconds: 10)).toIso8601String(), 'confidence': 'high'},
      'courier': {'id': 19, 'first_name': 'Kari', 'verified': true, 'vehicle_kind': 'ebike'},
      'route': {'v': 1, 'polyline': polyline, 'distance_m': lengde.round(), 'duration_s': (lengde / 5).round()},
      'position': {'pos_seq': 3, 'lat': punkter[1].$1, 'lng': punkter[1].$2, 's_m': sM, 'speed_mps': 5, 'moving': true, 'route_v': 1, 'fix_ts': now.subtract(Duration(seconds: fixAgeS)).toIso8601String()},
      'stops_before': 0,
      'arrival': arrival,
      'customer_reply': reply,
      'tracking_mode': 'live',
      'address': {'label': 'Nygårdsgaten 5', 'place': 'Hjem'},
      'store': {'id': 7, 'name': 'Burger King', 'lat': punkter.first.$1, 'lng': punkter.first.$2},
      'home': {'lat': punkter.last.$1, 'lng': punkter.last.$2},
      'config': {'stale_after_s': 20, 'lost_after_s': 120, 'arrival_far_m': 150, 'follow_resume_s': 20, 'cam_max_zoom': 17, 'cam_ladder_step': .4, 'cam_ladder_min': 11},
      'flags': {'snapshot_v2': true, 'live_marker': true, 'door_card': true, 'coming_down': true, ...?flags},
    };
  }

  SpLive live(Map<String, dynamic> j) => SpLive(t: OpsTracking.fromJson(j), s: TrackingSnapshot.fromJson(j), naa: DateTime.now().toUtc(), rolig: SpRoligKlokke());

  Future<GlobalKey<SpLiveKartState>> pump(WidgetTester tester, Map<String, dynamic> j, {Future<bool> Function()? kommerNed, VoidCallback? signal, bool apnetIStanden = false, List<String>? hendelser}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey<SpLiveKartState>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SpLiveKart(
            key: key,
            snap: TrackingSnapshot.fromJson(j),
            live: live(j),
            naa: () => DateTime.now().toUtc(),
            dekk: 60,
            budBrikke: (12, 40, 190, 84),
            apnetIStanden: apnetIStanden,
            onKommerNed: kommerNed,
            onDoerSignal: signal,
            onHendelse: (cls, _) => hendelser?.add(cls),
          ),
        ),
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    return key;
  }

  Set<String> ids(GlobalKey<SpLiveKartState> k) => {for (final m in k.currentState!.markers) m.markerId.value};

  testWidgets('På vei: Ægil with shadow, wedge and lines, the pins, the chip and the box; the route split at him; no marker takes a tap', (tester) async {
    final k = await pump(tester, snap());
    final m = ids(k);
    expect(m, containsAll(['aegil', 'skygge', 'hjem', 'butikk', 'brikke']));
    expect(m, contains('kile'), reason: 'the wedge shows on the way (95 %)');
    expect(m, contains('boks'), reason: 'the box shows on the way, not old');
    for (final mk in k.currentState!.markers) {
      expect(mk.consumeTapEvents, isTrue, reason: 'M-T20: ${mk.markerId.value}');
      expect(mk.onTap, isNull);
      expect(mk.infoWindow.title, isNull);
    }
    final l = {for (final p in k.currentState!.linjer) p.polylineId.value: p};
    expect(l.keys, containsAll(['bak', 'halo', 'foran']));
    expect(l['foran']!.width, 5);
    expect(l['halo']!.width, 12);
    expect(l['bak']!.width, 2, reason: '2.4 dp → the plugin\'s whole dp');
    expect(l['bak']!.points.last, l['foran']!.points.first, reason: 'split at his point');
    expect(find.byKey(const Key('sp-live-sentrer')), findsNothing, reason: 'following: no «Sentrer»');
    expect(find.byKey(const Key('sp-live-skala')), findsOneWidget);
  });

  testWidgets('an old position dims Ægil to 50 %, no lines; the box stays (MSA §4, design frame 06)', (tester) async {
    final k = await pump(tester, snap(fixAgeS: 40));
    final aegil = k.currentState!.markers.firstWhere((m) => m.markerId.value == 'aegil');
    expect(aegil.alpha, lessThanOrEqualTo(.5 + 1e-6));
    expect(ids(k), contains('boks'), reason: 'frame 06 keeps «1,9 km igjen» over the dimmed Ægil');
    expect(ids(k), isNot(contains('linjer')), reason: 'old: no lines');
  });

  test('a fresh live position keeps him lit although the snapshot\'s own is old (phone test 2026-12-08)', () {
    final j = snap(fixAgeS: 60); // the snapshot's position, from the pickup: its seq did not rise on the way
    final t = OpsTracking.fromJson(j), s = TrackingSnapshot.fromJson(j), naa = DateTime.now().toUtc();
    expect(SpLive(t: t, s: s, naa: naa, rolig: SpRoligKlokke()).gammel, isTrue, reason: 'only the snapshot: old');
    final fersk = naa.subtract(const Duration(seconds: 3));
    expect(SpLive(t: t, s: s, naa: naa, rolig: SpRoligKlokke(), sisteFix: fersk).gammel, isFalse, reason: 'the socket\'s newest position counts');
    // An older message never makes the snapshot's newer fix look older.
    final sNy = TrackingSnapshot.fromJson(snap(fixAgeS: 2));
    expect(SpLive(t: t, s: sNy, naa: naa, rolig: SpRoligKlokke(), sisteFix: naa.subtract(const Duration(seconds: 50))).gammel, isFalse);
  });

  testWidgets('Step 15: a drag stops following and «Sentrer» pops in; «Sentrer» resumes and reports tracking_recenter', (tester) async {
    final hendelser = <String>[];
    final k = await pump(tester, snap(), hendelser: hendelser);
    expect(k.currentState!.folger.folger, isTrue);
    final g = await tester.startGesture(tester.getCenter(find.byType(SpLiveKart)));
    await g.moveBy(const Offset(0, 30));
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(k.currentState!.folger.folger, isFalse);
    expect(find.byKey(const Key('sp-live-sentrer')), findsOneWidget);
    expect(find.bySemanticsLabel('Sentrer kartet'), findsNothing, reason: 'labels only with semantics on');
    await tester.tap(find.descendant(of: find.byKey(const Key('sp-live-sentrer')), matching: find.byType(GestureDetector)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(k.currentState!.folger.folger, isTrue);
    expect(hendelser, contains('tracking_recenter'));
  });

  testWidgets('the open globe takes a pinch: past 18 % it closes (tracking_globe_closed), a touch keeps it open', (tester) async {
    // Live map fix 2026-12-07: the globe won the hit test, the map's Listener never saw the fingers, the pinch did
    // nothing and only a tap or the idle close ended it («the globe feels stuck»).
    final hendelser = <String>[];
    final k = await pump(tester, snap(flags: {'world_zoom': true, 'globe': true}), hendelser: hendelser);
    k.currentState!.debugApneKlode();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(k.currentState!.klodeApen, isTrue);
    expect(hendelser, contains('tracking_globe_opened'));
    final c = tester.getCenter(find.byKey(const Key('sp-klode-gl')));
    // A small pinch (10 %) keeps it open.
    var a = await tester.startGesture(c - const Offset(40, 0), pointer: 11);
    var b = await tester.startGesture(c + const Offset(40, 0), pointer: 12);
    await tester.pump(const Duration(milliseconds: 50));
    await a.moveBy(const Offset(-4, 0));
    await b.moveBy(const Offset(4, 0));
    await tester.pump(const Duration(milliseconds: 50));
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 60));
    expect(k.currentState!.klodeApen, isTrue, reason: 'under 18 %');
    // Out past 18 %: closed.
    a = await tester.startGesture(c - const Offset(40, 0), pointer: 13);
    b = await tester.startGesture(c + const Offset(40, 0), pointer: 14);
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 4; i++) {
      await a.moveBy(const Offset(-5, 0));
      await b.moveBy(const Offset(5, 0));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 60));
    expect(k.currentState!.klodeApen, isFalse);
    expect(hendelser, contains('tracking_globe_closed'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  });

  testWidgets('at the floor the first new pinch out opens the globe; a pinch that still zooms the map does not', (tester) async {
    // Live map fix 2026-12-07: it took three pinches at the floor (the floor learnt mid-pinch, then a new gesture).
    final hendelser = <String>[];
    final k = await pump(tester, snap(flags: {'world_zoom': true, 'globe': true}), hendelser: hendelser);
    final c = tester.getCenter(find.byType(SpLiveKart));
    CameraPosition cam(double z) => CameraPosition(target: const LatLng(60.39, 5.32), zoom: z);
    Future<void> knip({double? fra, double? til}) async {
      final a = await tester.startGesture(c - const Offset(60, 0), pointer: 21);
      final b = await tester.startGesture(c + const Offset(60, 0), pointer: 22);
      await tester.pump(const Duration(milliseconds: 30));
      for (var i = 1; i <= 5; i++) {
        await a.moveBy(const Offset(6, 0));
        await b.moveBy(const Offset(-6, 0));
        // The map answers the squeeze (it zooms out) or stands at its floor.
        if (fra != null && til != null) k.currentState!.debugKamera(cam(fra + (til - fra) * i / 5));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await a.up();
      await b.up();
      await tester.pump(const Duration(milliseconds: 400));
    }

    // A pinch that zooms the map (4.0 → 3.4, reaching Google's floor): no globe yet.
    k.currentState!.debugKamera(cam(4));
    await knip(fra: 4, til: 3.4);
    expect(k.currentState!.klodeApen, isFalse, reason: 'the map moved in this pinch');
    // The next pinch out: the camera stands at 3.4 — the globe opens.
    await knip();
    expect(k.currentState!.klodeApen, isTrue);
    expect(hendelser.where((h) => h == 'tracking_globe_opened'), hasLength(1));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  });

  testWidgets('Step 17: at the door — no box, no wedge; the card «Budet er her!» with the button; the rings', (tester) async {
    var signal = 0;
    final k = await pump(tester, snap(status: 'at_door', state: 'arrived_customer', arrival: {'by': 'geofence', 'distance_m': 12}, sM: lengde - 5), signal: () => signal++, kommerNed: () async => true);
    expect(ids(k), isNot(contains('boks')));
    expect(ids(k), isNot(contains('kile')));
    expect(find.text('Budet er her!'), findsOneWidget);
    expect(find.text('Kari står utenfor Nygårdsgaten 5 med maten din.'), findsOneWidget);
    expect(find.byKey(const Key('sp-doer-knapp')), findsOneWidget);
    expect(find.byType(SpDoerRinger), findsOneWidget);
    expect(signal, 1, reason: 'the arrival came while the screen was in front (the screen passes apnetIStanden when it opened at the door)');
  });

  testWidgets('Step 17: far away by override — «Budet melder at det er framme», no rings (MSA §9.2)', (tester) async {
    await pump(tester, snap(status: 'at_door', state: 'arrived_customer', arrival: {'by': 'override', 'distance_m': 6400}));
    expect(find.text('Budet melder at det er framme'), findsOneWidget);
    expect(find.text('Vi ser ikke budet ved døra ennå. Se etter Kari utenfor.'), findsOneWidget);
    expect(find.byType(SpDoerRinger), findsNothing);
  });

  testWidgets('Step 18: after «Jeg kommer ned» — «Kari vet at du kommer», the tick, no button, no rings', (tester) async {
    await pump(tester, snap(status: 'at_door', state: 'arrived_customer', arrival: {'by': 'geofence', 'distance_m': 12}, reply: {'kind': 'coming_down', 'at': DateTime.now().toIso8601String()}));
    expect(find.text('Kari vet at du kommer'), findsOneWidget);
    expect(find.text('Kari venter utenfor Nygårdsgaten 5.'), findsOneWidget);
    expect(find.byKey(const Key('sp-doer-hake')), findsOneWidget);
    expect(find.byKey(const Key('sp-doer-knapp')), findsNothing);
    expect(find.byType(SpDoerRinger), findsNothing);
  });

  testWidgets('Step 18: the button spins, takes no second tap, and on an error says so and comes back', (tester) async {
    var kall = 0;
    final svar = <Completer<bool>>[];
    await pump(tester, snap(status: 'at_door', state: 'arrived_customer', arrival: {'by': 'geofence', 'distance_m': 12}), kommerNed: () {
      kall++;
      final c = Completer<bool>();
      svar.add(c);
      return c.future;
    });
    await tester.tap(find.byKey(const Key('sp-doer-knapp')));
    await tester.pump();
    expect(find.byKey(const Key('sp-doer-sender')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sp-doer-knapp')));
    await tester.pump();
    expect(kall, 1, reason: 'no second tap while sending');
    svar.single.complete(false);
    await tester.pump();
    expect(find.text('Fikk ikke sendt. Prøv igjen.'), findsOneWidget);
    expect(find.byKey(const Key('sp-doer-sender')), findsNothing);
    expect(find.text('Jeg kommer ned'), findsOneWidget);
  });

  test('Step 17: the door signal — once per arrival, only visible, not opened in the state; a remade arrival again', () {
    final s = SpDoerSignal();
    expect(s.vurder(ankomst: null, synlig: true, apnetIStanden: false), isFalse);
    expect(s.vurder(ankomst: 'a1', synlig: true, apnetIStanden: false), isTrue);
    expect(s.vurder(ankomst: 'a1', synlig: true, apnetIStanden: false), isFalse, reason: 'once per arrival');
    expect(s.vurder(ankomst: null, synlig: true, apnetIStanden: false), isFalse, reason: 'withdrawn');
    expect(s.vurder(ankomst: 'a2', synlig: true, apnetIStanden: false), isTrue, reason: 'remade: may signal again');

    final skjult = SpDoerSignal();
    expect(skjult.vurder(ankomst: 'b', synlig: false, apnetIStanden: false), isFalse, reason: 'not visible at that moment');
    expect(skjult.vurder(ankomst: 'b', synlig: true, apnetIStanden: false), isFalse, reason: 'and not later for the same arrival');

    final apnet = SpDoerSignal();
    expect(apnet.vurder(ankomst: 'c', synlig: true, apnetIStanden: true), isFalse, reason: 'opened in the state / from the push');
  });

  testWidgets('Perf plan Step 7: no map before the Maps renderer has answered (Oppstart.kart) — the card\u2019s colour until then, the map after', (tester) async {
    final svar = Completer<void>();
    Oppstart.kart.nullstill(() => svar.future);
    addTearDown(() => Oppstart.kart.nullstill(() async {}));
    final k = await pump(tester, snap());
    expect(Oppstart.kart.antall, 1, reason: 'the map asked for the renderer (a cold start straight into Sporing)');
    final venter = find.byKey(const Key('sp-live-kart-venter'));
    expect(venter, findsOneWidget);
    expect(find.byKey(const Key('sp-live-kart-test')), findsNothing, reason: 'the map (in tests: its stand-in) is not built yet');
    expect(find.byType(GoogleMap), findsNothing);
    expect(tester.widget<ColoredBox>(venter).color, SpLiveTokens.kortBg);
    expect(tester.getRect(venter), tester.getRect(find.byType(SpLiveKart)), reason: 'exactly the box the map takes');
    expect(ids(k), contains('hjem'), reason: 'the layers are worked out meanwhile: the map gets them when it comes');
    svar.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(venter, findsNothing);
    expect(find.byKey(const Key('sp-live-kart-test')), findsOneWidget, reason: 'the gate is open: the map is built');
    expect(Oppstart.kart.antall, 1);
  });

  testWidgets('status mode (self-delivery): store, home and the planned route — no Ægil, no box (T21)', (tester) async {
    final j = snap()..['tracking_mode'] = 'status';
    final k = await pump(tester, j);
    final m = ids(k);
    expect(m, containsAll(['hjem', 'butikk']));
    expect(m, isNot(contains('aegil')));
    expect(m, isNot(contains('boks')));
    expect({for (final p in k.currentState!.linjer) p.polylineId.value}, containsAll(['halo', 'foran']));
  });

  testWidgets('V1-SPO-04: the fullscreen pill reads «Fremme HH:MM · 1,3 km igjen», as the design', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final j = snap();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpLiveKart(
          snap: TrackingSnapshot.fromJson(j),
          live: live(j),
          naa: () => DateTime.now().toUtc(),
          dekk: 60,
          budBrikke: (12, 40, 190, 84),
          fullskjerm: const AlwaysStoppedAnimation<double>(1),
        ),
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final linje = find.textContaining(RegExp(r'^Fremme \d\d:\d\d · \d+,\d km igjen$'));
    expect(linje, findsOneWidget);
    expect(find.textContaining('Framme'), findsNothing);
  });

  testWidgets('at the door in fullscreen the fullscreen button stays above «Budet er her!» (design), not under it', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final j = snap(status: 'at_door', state: 'arrived_customer', arrival: {'by': 'geofence', 'distance_m': 12}, sM: lengde - 5);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpLiveKart(
          snap: TrackingSnapshot.fromJson(j),
          live: live(j),
          naa: () => DateTime.now().toUtc(),
          // The card-mode cover is far larger than the fullscreen floor: the card used to keep the card-mode figure.
          dekk: 260,
          bunnLuft: 20,
          budBrikke: (12, 40, 190, 84),
          ramme: const Size(390, 844),
          kort: const Rect.fromLTWH(14, 120, 362, 420),
          fullskjerm: const AlwaysStoppedAnimation<double>(1),
          fullskjermMaal: true,
          onFullskjerm: () {},
          onKommerNed: () async => true,
        ),
      ),
    ));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final knapp = tester.getRect(find.byKey(const Key('sp-live-fullskjerm')));
    final kort = tester.getRect(find.byType(SpDoerKort));
    expect(knapp.bottom, lessThanOrEqualTo(kort.top), reason: 'button $knapp, card $kort');
    expect(kort.bottom, closeTo(844 - 12 - 20, .5), reason: 'the card sits on the fullscreen floor (bunnLuft), as the buttons reckon it');
  });
}
