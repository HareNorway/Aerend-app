import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_bilder.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_kart.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_rute.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/tracking_motion.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';

import '../layout/reduced_motion_harness.dart';

/// Live map heat review 2026-12-01 (fixes B, C, F, G, I): what the map costs per second, measured from outside the
/// widget with a fake clock — Flutter frames, marker sets replaced, platform marker messages and the markers in them
/// (each one is two PNG decodes on Android), route and ring updates — for a 10 s ride and for 10 s standing still.
///
/// BEFORE (the untouched code at 3d3f518, this same harness, 10 s):
///   ride   60 Hz: frames 601 · marker sets 300 · marker messages 300 · changed markers 1500 · route 5 · ring 100
///   ride  120 Hz: frames 1201 · marker sets 301 · marker messages 301 · changed markers 1505 · route 5 · ring 76
///   still  60 Hz: frames 601 · marker sets 100 · marker messages 100 · changed markers 100 · route 0 · ring 100
///   still 120 Hz: frames 1201 · marker sets 100 · marker messages 100 · changed markers 100 · route 0 · ring 50
/// (the ticker called back on every frame: 60 / 120 a second; a setState per marker set: 30 a second riding, 10
/// standing.)
int _rammer = 0;
bool _teller = false;

class Maalt {
  int rammer = 0, sett = 0, meldinger = 0, markorer = 0, linjer = 0, ring = 0;

  @override
  String toString() => 'frames $rammer · marker sets replaced $sett · marker messages $meldinger · changed markers $markorer · route updates $linjer · ring updates $ring';
}

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
  });
  setUp(SpLiveBilder.glem);
  tearDown(() {
    SpLiveKartState.debugKlokkeUs = null;
    BergenPerf.varme.value = 0;
    BergenPerf.tier.value = BergenTier.full;
    SpLiveBilder.utenTegning = true;
  });

  final punkter = <(double, double)>[(60.3975, 5.3245), (60.3950, 5.3260), (60.3925, 5.3275), (60.3900, 5.3290), (60.3870, 5.3300), (60.3845, 5.3310)];
  final polyline = kodPolyline(punkter);
  final rute = SpRute.fraPunkter(punkter);

  /// One run of the map on the fake clock.
  Kjoring start(WidgetTester tester, {double fart = 5, double hz = 60, double startS = 300, bool vedDora = false, bool rolig = false, bool perfScope = false}) {
    // A 3× phone: 390 × 844 dp.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    tester.view.display.refreshRate = hz;
    if (!_teller) {
      _teller = true;
      // Every frame the app really draws (a pump with nothing asked for draws none).
      tester.binding.addPersistentFrameCallback((_) => _rammer++);
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.view.display.reset);
    SpLiveKartState.debugKlokkeUs = () => tester.binding.clock.now().microsecondsSinceEpoch;
    return Kjoring(tester, rute: rute, polyline: polyline, punkter: punkter, fart: fart, hz: hz, startS: startS, vedDora: vedDora, rolig: rolig, perfScope: perfScope);
  }

  // ── the numbers ────────────────────────────────────────────────────────────────────────────────────────────────

  for (final (navn, naer, flest) in const [('close in (zoom 17, as near the house)', true, 640), ('the whole route in view (zoom 13.6)', false, 330)]) {
    testWidgets('a 10 s ride at 60 Hz, $navn: 30 frames and at most 15 marker messages a second (was 60 and 30)', (tester) async {
      final k = start(tester);
      await k.sett();
      if (naer) k.naer();
      await k.kjor(4, posHvert: 1);
      final t0 = k.teller.kopi();
      final m = await k.kjor(10, posHvert: 1);
      final t = k.teller;
      debugPrint('PERF_KART_TEST ride 60 Hz, $navn: $m · ticks ${t.tikk - t0.tikk} · model frames ${t.rammer - t0.rammer} · setState ${t.setStates - t0.setStates} · marker pushes ${t.markorPush - t0.markorPush}');
      // Before: 601 frames, 300 marker messages, 1500 changed markers, 100 ring updates.
      expect(m.rammer, inInclusiveRange(295, 325), reason: 'frames: the 30 fps pace and the ten position messages (was every vsync)');
      expect(t.tikk - t0.tikk, inInclusiveRange(290, 315), reason: 'ticker callbacks: one per frame, none between');
      expect(t.rammer - t0.rammer, inInclusiveRange(290, 305), reason: 'the model at 30 a second');
      expect(m.meldinger, inInclusiveRange(140, 152), reason: 'marker messages: 15 a second (was 30)');
      expect(t.markorPush - t0.markorPush, m.meldinger, reason: 'the counter counts what the map was given');
      expect(t.markorer - t0.markorer, m.markorer);
      // Close in every message carries the shadow, the wedge, Ægil (with his lines) and the box — 4, was 5; with the
      // whole route in view he moves a dp and a half a second, so mostly Ægil alone (his bob).
      expect(m.markorer, inInclusiveRange(150, flest), reason: 'changed markers (was 1500)');
      expect(t.setStates - t0.setStates, lessThanOrEqualTo(215), reason: 'setState: 15 marker sets and 5 rings a second (was 30)');
      expect(m.ring, inInclusiveRange(140, 152), reason: 'the ring 15 × a second, as the markers (5 stuttered, 2026-12-08)');
      expect(m.linjer, lessThanOrEqualTo(6), reason: 'the route every 10 m, as before');
    });
  }

  testWidgets('a 10 s ride at 120 Hz: still 30 frames a second (was 120)', (tester) async {
    final k = start(tester, hz: 120);
    await k.sett();
    k.naer();
    await k.kjor(4, posHvert: 1);
    final t0 = k.teller.kopi();
    final m = await k.kjor(10, posHvert: 1);
    final t = k.teller;
    debugPrint('PERF_KART_TEST ride 120 Hz: $m · ticks ${t.tikk - t0.tikk} · model frames ${t.rammer - t0.rammer} · setState ${t.setStates - t0.setStates} · marker pushes ${t.markorPush - t0.markorPush}');
    expect(m.rammer, inInclusiveRange(295, 325), reason: 'frames (was 1201)');
    expect(t.tikk - t0.tikk, inInclusiveRange(290, 315), reason: 'no callback on the vsyncs between two frames');
    expect(m.meldinger, inInclusiveRange(140, 152));
  });

  for (final hz in const [60.0, 120.0]) {
    testWidgets('10 s standing still at ${hz.round()} Hz: no marker messages, a tick only when a position comes, the ring from a timer', (tester) async {
      final k = start(tester, fart: 0, hz: hz);
      await k.sett();
      await k.kjor(4, posHvert: 2);
      final t0 = k.teller.kopi();
      final m = await k.kjor(10, posHvert: 2);
      final t = k.teller;
      debugPrint('PERF_KART_TEST still ${hz.round()} Hz: $m · ticks ${t.tikk - t0.tikk} · model frames ${t.rammer - t0.rammer} · setState ${t.setStates - t0.setStates} · marker pushes ${t.markorPush - t0.markorPush}');
      // Before: 601 / 1201 frames, 100 marker messages, 100 ring updates, the polylines untouched.
      expect(m.meldinger, 0, reason: 'nothing moves: nothing is sent');
      expect(m.markorer, 0);
      expect(t.markorPush - t0.markorPush, 0);
      expect(t.tikk - t0.tikk, lessThanOrEqualTo(12), reason: 'five position messages woke it for a frame each (was ${(10 * hz).round()} callbacks)');
      expect(m.ring, inInclusiveRange(140, 152), reason: 'the ring pulses 15 × a second, from a timer (5 stuttered, 2026-12-08)');
      expect(m.rammer, lessThanOrEqualTo(170), reason: 'frames: the ring\'s 15 a second and the position messages (was ${(10 * hz).round()})');
      expect(m.linjer, 0);
      expect(k.st.hviler, isTrue, reason: 'the ticker rests');
    });
  }

  testWidgets('at the door, nothing coming: the map does nothing at all (no ring there, the route is not sent again)', (tester) async {
    final k = start(tester, fart: 0, startS: rute.lengde - 4, vedDora: true);
    await k.sett();
    await k.kjor(5); // the arrival: the glide, his hop, the house's hop, the glow
    final t0 = k.teller.kopi();
    final m = await k.kjor(10);
    final t = k.teller;
    debugPrint('PERF_KART_TEST door 60 Hz: $m · ticks ${t.tikk - t0.tikk} · setState ${t.setStates - t0.setStates}');
    expect(t.tikk - t0.tikk, 0, reason: 'was 600: the ticker, the 10 fps markers and the three polylines every frame (vedHuset > 0)');
    // What is still drawn: the door card's glow and bell and the door's rings, 20 times a second together.
    expect(m.rammer, inInclusiveRange(190, 210), reason: 'was 600');
    expect(t.setStates - t0.setStates, 0);
    expect((m.meldinger, m.linjer, m.ring), (0, 0, 0));
    expect(k.st.sirkler, isEmpty, reason: 'no ring at the door');
    expect(k.ids, containsAll(['aegil', 'skygge', 'hjem', 'brikke']));
  });

  // ── what must still happen while the ticker rests ──────────────────────────────────────────────────────────────

  testWidgets('resting, the position turns old after 20 s: one timer brings the frame that dims Ægil', (tester) async {
    final k = start(tester, fart: 0);
    await k.sett();
    await k.kjor(5);
    expect(k.st.hviler, isTrue);
    expect(k.merke('aegil').alpha, 1);
    final t0 = k.teller.kopi();
    await k.kjor(17); // the fix was half a second old at the start: old at 19.5 s
    expect(k.merke('aegil').alpha, .5, reason: 'dimmed with no rebuild from the screen');
    expect(k.teller.tikk - t0.tikk, lessThanOrEqualTo(20), reason: 'a few frames around the change, not 17 s of them');
    expect(k.st.hviler, isTrue);
  });

  testWidgets('a pinch while he rides: at most 6 marker messages a second and no ring update; all sent again after', (tester) async {
    // Live map fix 2026-12-07: a pinch changes every marker placed in dp (box, chip, wedge) on every frame, and each
    // changed marker is decoded on the platform's main thread — the one that moves Google's camera under the fingers.
    final k = start(tester);
    await k.sett();
    k.naer();
    await k.kjor(2, posHvert: 1);
    final c = tester.getCenter(find.byType(SpLiveKart));
    final a = await tester.startGesture(c - const Offset(80, 0), pointer: 31);
    final b = await tester.startGesture(c + const Offset(80, 0), pointer: 32);
    // The camera zooms out under the fingers: 17 → 14.5 over the 3 s (onCameraMove every frame).
    var z = 17.0;
    final p = k.st.ramme?.punkt ?? k.punkter[1];
    final m = await k.kjor(3, posHvert: 1, hverRamme: () {
      z -= 2.5 / (3 * k.hz);
      k.st.debugKamera(CameraPosition(target: LatLng(p.$1, p.$2), zoom: z));
    });
    debugPrint('PERF_KART_TEST pinch 3 s: $m');
    expect(m.meldinger, inInclusiveRange(12, 20), reason: 'about 6 a second (15 without the gesture rule: 45)');
    expect(m.ring, 0, reason: 'the ring scales with the map meanwhile');
    await a.up();
    await b.up();
    final etter = await k.kjor(1, posHvert: 1);
    expect(etter.meldinger, greaterThanOrEqualTo(8), reason: 'the full pace again after the glide');
    expect(etter.ring, greaterThanOrEqualTo(2));
  });

  testWidgets('resting after a drag: following comes back after follow_resume_s from a timer, «Sentrer» goes', (tester) async {
    final k = start(tester, fart: 0);
    await k.sett();
    await k.kjor(4);
    final g = await tester.startGesture(tester.getCenter(find.byType(SpLiveKart)));
    await g.moveBy(const Offset(0, 30));
    await g.up();
    await k.kjor(1);
    expect(k.st.folger.folger, isFalse);
    expect(find.byKey(const Key('sp-live-sentrer')), findsOneWidget);
    await k.kjor(18);
    expect(k.st.folger.folger, isFalse, reason: '19 s since the touch');
    expect(k.st.hviler, isTrue);
    await k.kjor(2);
    expect(k.st.folger.folger, isTrue, reason: 'follow_resume_s (20) has passed');
    expect(find.byKey(const Key('sp-live-sentrer')), findsNothing);
  });

  testWidgets('a new position after a rest: he rides again at once, and rests when he stands', (tester) async {
    final k = start(tester, fart: 0);
    await k.sett();
    await k.kjor(6);
    expect(k.st.hviler, isTrue);
    final fra = k.merke('aegil').position;
    k.fart = 5;
    await k.sett();
    await k.kjor(1.5, posHvert: .5);
    expect(k.st.hviler, isFalse);
    expect(k.merke('aegil').position, isNot(fra));
    expect(k.st.ramme!.inMotion, isTrue);
    k.fart = 0;
    await k.sett();
    await k.kjor(8, posHvert: 2);
    expect(k.st.hviler, isTrue, reason: 'stopped: the ticker rests again');
    expect(k.merke('aegil').rotation.abs(), 3.5, reason: 'at rest: a foot down, leaning back 3.5° (exact; mirrored when he faces right)');
    expect(k.merke('aegil').anchor.dy, closeTo(81 / 104, 1e-9), reason: 'at rest: no bob, no breathing — the point between the wheels');
  });

  // ── fix B: what is sent ────────────────────────────────────────────────────────────────────────────────────────

  testWidgets('markers change in steps: half degrees, hundredths of alpha, whole device pixels of bob; full lines ride in Ægil\'s own marker', (tester) async {
    final k = start(tester);
    await k.sett();
    final sett = <String>{};
    await k.kjor(6, posHvert: 1, hverRamme: () {
      for (final m in k.st.markers) {
        sett.add(m.markerId.value);
        expect((m.rotation * 2 - (m.rotation * 2).roundToDouble()).abs(), lessThan(1e-9), reason: '${m.markerId.value}: rotation ${m.rotation}');
        expect((m.alpha * 100 - (m.alpha * 100).roundToDouble()).abs(), lessThan(1e-9), reason: '${m.markerId.value}: alpha ${m.alpha}');
      }
      // A 3× phone: the bob moves the anchor in thirds of a dp of Ægil's 104 dp bitmap.
      final dy = k.merke('aegil').anchor.dy * 104 * 3;
      expect((dy - dy.roundToDouble()).abs(), lessThan(1e-6), reason: 'anchor $dy');
    });
    expect(sett, containsAll(['aegil', 'skygge', 'kile', 'boks', 'hjem', 'butikk', 'brikke']));
    expect(k.ids, isNot(contains('linjer')), reason: 'at cruise the lines are at full strength: in his bitmap, not a marker of their own');
    expect(k.merke('aegil').rotation, 0, reason: 'riding: upright');
    expect(k.merke('skygge').anchor.dy, closeTo(11 / 26, 1e-9), reason: 'the shadow stays on the ground');

    // Half of cruise: the lines at 45 % are a marker of their own, over him.
    k.fart = 2.5;
    await k.sett();
    await k.kjor(4, posHvert: 1);
    expect(k.ids, contains('linjer'));
    expect(k.merke('linjer').alpha, lessThan(.9));
    expect(k.merke('linjer').position, k.merke('aegil').position);
    expect(k.merke('linjer').anchor, k.merke('aegil').anchor);
  });

  testWidgets('near the house the route is sent again only when the split has moved a dp (was every frame)', (tester) async {
    // The last metres at a slow pace: inside the swing-in (the last 60 dp, about 35 m at zoom 17) all the way.
    final k = start(tester, fart: 1.5, startS: rute.lengde - 38);
    await k.sett();
    k.naer(foran: 20);
    await k.kjor(3, posHvert: 1);
    final m = await k.kjor(10, posHvert: 1);
    debugPrint('PERF_KART_TEST swing-in 60 Hz: $m');
    expect(m.linjer, inInclusiveRange(8, 80), reason: 'the split follows him a dp at a time (was 300: every frame)');
    final l = {for (final p in k.st.linjer) p.polylineId.value: p};
    expect(l['bak']!.points.last, l['foran']!.points.first, reason: 'split at his point');
  });

  // ── fix F: the tiers and the heat ──────────────────────────────────────────────────────────────────────────────

  for (final (navn, sett) in <(String, void Function())>[
    ('the lite tier', () => BergenPerf.tier.value = BergenTier.lite),
    ('a hot phone (heat level 1)', () => BergenPerf.varme.value = 1),
  ]) {
    testWidgets('$navn: at most 8 marker messages a second, no lines, no bob, the ring 8 × a second', (tester) async {
      final k = start(tester, perfScope: true);
      sett();
      await k.sett();
      k.naer();
      await k.kjor(4, posHvert: 1);
      final t0 = k.teller.kopi();
      final ankre = <double>{};
      final m = await k.kjor(10, posHvert: 1, hverRamme: () => ankre.add(k.merke('aegil').anchor.dy));
      final t = k.teller;
      debugPrint('PERF_KART_TEST $navn: $m · ticks ${t.tikk - t0.tikk} · model frames ${t.rammer - t0.rammer} · setState ${t.setStates - t0.setStates}');
      expect(m.meldinger, inInclusiveRange(60, 82), reason: 'at most 8 a second');
      expect(t.rammer - t0.rammer, inInclusiveRange(140, 155), reason: 'the model at 15 a second');
      expect(m.ring, inInclusiveRange(72, 82), reason: 'the ring 8 × a second on a hot phone / lite (2 stuttered, 2026-12-08)');
      expect(ankre, hasLength(1), reason: 'no bob: the anchor stands');
      expect(k.ids, isNot(contains('linjer')));
      expect(k.ids, containsAll(['aegil', 'skygge', 'kile', 'boks']));
    });
  }

  testWidgets('the still tier / reduced motion: a frame per position, he jumps, the ring is drawn once', (tester) async {
    final k = start(tester, rolig: true);
    await k.sett();
    await k.kjor(4, posHvert: 1);
    final t0 = k.teller.kopi();
    final ring = k.st.sirkler.single;
    final steder = <LatLng>{};
    final m = await k.kjor(10, posHvert: 1, hverRamme: () => steder.add(k.merke('aegil').position));
    final t = k.teller;
    debugPrint('PERF_KART_TEST still tier: $m · ticks ${t.tikk - t0.tikk} · model frames ${t.rammer - t0.rammer} · setState ${t.setStates - t0.setStates}');
    expect(t.rammer - t0.rammer, inInclusiveRange(10, 24), reason: 'a frame per position message (and its bitmaps), no animation between');
    expect(steder.length, inInclusiveRange(9, 24), reason: 'he jumps, once per frame');
    expect(m.ring, 0, reason: 'the ring is drawn once');
    expect(k.st.sirkler.single, ring);
    expect(k.ids, isNot(contains('linjer')));
    expect(k.merke('aegil').rotation, 0);
    expect(k.st.hviler, isTrue);
  });

  // ── the counter's log line ─────────────────────────────────────────────────────────────────────────────────────

  testWidgets('PERF_KART is printed every 5 s with the numbers per second', (tester) async {
    final linjer = <String>[];
    final gml = debugPrint;
    debugPrint = (String? s, {int? wrapWidth}) {
      if (s != null && s.startsWith('PERF_KART ')) linjer.add(s);
    };
    addTearDown(() => debugPrint = gml);
    final k = start(tester);
    await k.sett();
    await k.kjor(11, posHvert: 1);
    debugPrint = gml;
    expect(linjer, hasLength(2));
    final tall = RegExp(r'^PERF_KART ticks=([\d.]+)/s frames=([\d.]+)/s setState=([\d.]+)/s markerPush=([\d.]+)/s markers=([\d.]+)/s lines=([\d.]+)/s ring=([\d.]+)/s mode=full resting=false$').firstMatch(linjer.last);
    expect(tall, isNotNull, reason: linjer.last);
    expect(double.parse(tall!.group(1)!), closeTo(30, 1.5));
    expect(double.parse(tall.group(4)!), closeTo(15, 1));
    expect(double.parse(tall.group(7)!), closeTo(15, 1), reason: 'the ring as the markers since 2026-12-08 (5 a second stuttered)');
  });

  // ── the model is a function of time, not of its calls ──────────────────────────────────────────────────────────

  test('the model stepped 30 × a second lands where it does stepped on every vsync', () {
    final t0 = DateTime.utc(2026, 12, 1, 12);
    TrackingMotion ny() => TrackingMotion()..onRoute(rute, distanceM: rute.lengde, durationS: rute.lengde / 5, v: 1);
    final a = ny(), b = ny();
    MotionPos pos(double s, int ms) => MotionPos(fixTs: t0.add(Duration(milliseconds: ms - 400)), sM: s, speedMps: 5, moving: true, routeV: 1);
    for (var i = 0; i <= 120 * 12; i++) {
      final naa = t0.add(Duration(microseconds: (i * 1e6 / 120).round()));
      if (i % 240 == 0) {
        final p = pos(100 + 5 * i / 120, (i * 1000 / 120).round());
        a.onPosition(p, at: naa);
        b.onPosition(p, at: naa);
      }
      final fa = a.step(naa); // every vsync of a 120 Hz screen (as before)
      if (i % 4 != 0) continue;
      final fb = b.step(naa); // only on the map's frames (now)
      expect((fb.s, fb.v, fb.inMotion, fb.alpha), (fa.s, fa.v, fa.inMotion, fa.alpha), reason: 'at ${i / 120} s');
    }
  });

  // ── fix I: the bitmap cache ────────────────────────────────────────────────────────────────────────────────────

  test('text bitmaps (box, chip) are kept for the last 24 texts; the fixed sprites for good', () async {
    final sykkel = SpLiveBilder.aegil(Kjoretoy.sykkel, venstre: true);
    await SpLiveBilder.skygge();
    final forste = SpLiveBilder.boks('1,0 km igjen', 'ca. 1 min');
    for (var i = 0; i < 40; i++) {
      await SpLiveBilder.boks('${900 - i * 10} m igjen', 'ca. 3 min');
      if (i == 20) expect(identical(await SpLiveBilder.boks('1,0 km igjen', 'ca. 1 min'), await forste), isTrue, reason: 'used again: the same bitmap, and now the newest');
    }
    await SpLiveBilder.brikke('Nygårdsgaten 5 · Hjem');
    expect(SpLiveBilder.tekstNokler, hasLength(SpLiveBilder.tekstMaks));
    expect(SpLiveBilder.tekstNokler.last, 'brikke:Nygårdsgaten 5 · Hjem');
    expect(SpLiveBilder.tekstNokler, contains('boks:1,0 km igjen|ca. 1 min'), reason: 'used at i = 20: newer than the 24th newest');
    expect(SpLiveBilder.tekstNokler, isNot(contains('boks:900 m igjen|ca. 3 min')), reason: 'the oldest went');
    expect(SpLiveBilder.tekstNokler, contains('boks:510 m igjen|ca. 3 min'));
    expect(identical(SpLiveBilder.aegil(Kjoretoy.sykkel, venstre: true), sykkel), isTrue, reason: 'a sprite is drawn once');
    expect(SpLiveBilder.fasteNokler, containsAll(['aegil:sykkel:true', 'skygge']));
  });

  // ── fix B (3): Ægil with his lines in one bitmap ───────────────────────────────────────────────────────────────

  testWidgets('pixels: Ægil\'s bitmap with the lines is the lines\' marker laid over the figure\'s', (tester) async {
    SpLiveBilder.utenTegning = false;
    SpLiveBilder.glem();
    final ut = await tester.runAsync(() async {
      Future<Uint8List> rgba(SpBilde b) async {
        final bytes = (b.bilde as BytesMapBitmap).byteData;
        final codec = await ui.instantiateImageCodec(bytes);
        final img = (await codec.getNextFrame()).image;
        return (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
      }

      final ulike = <String, int>{};
      for (final venstre in [true, false]) {
        final fig = await SpLiveBilder.aegil(Kjoretoy.sykkel, venstre: venstre);
        final lin = await SpLiveBilder.linjer(venstre: venstre);
        final hel = await SpLiveBilder.aegil(Kjoretoy.sykkel, venstre: venstre, medLinjer: true);
        expect((hel.bredde, hel.hoyde, hel.ankerX, hel.ankerY), (fig.bredde, fig.hoyde, fig.ankerX, fig.ankerY), reason: 'the same size and anchor');
        expect((lin.bredde, lin.hoyde, lin.ankerX, lin.ankerY), (fig.bredde, fig.hoyde, fig.ankerX, fig.ankerY));
        final a = await rgba(fig), b = await rgba(lin), c = await rgba(hel);
        expect((a.length, b.length), (c.length, c.length));
        // «Over», straight alpha, as the map lays one marker on another at full alpha.
        var verst = 0, synlige = 0, begge = 0;
        for (var i = 0; i < c.length; i += 4) {
          final fa = a[i + 3] / 255, la = b[i + 3] / 255;
          final ua = la + fa * (1 - la);
          if (la > 0) synlige++;
          if (la > 0 && fa > 0) begge++;
          for (var k = 0; k < 3; k++) {
            final farge = ua == 0 ? 0.0 : (b[i + k] * la + a[i + k] * fa * (1 - la)) / ua;
            final vist = farge * ua, hele = c[i + k] * c[i + 3] / 255;
            verst = verst > (vist - hele).abs().round() ? verst : (vist - hele).abs().round();
          }
          final da = (ua * 255 - c[i + 3]).abs().round();
          verst = verst > da ? verst : da;
        }
        ulike['${venstre ? 'left' : 'right'}: worst difference'] = verst;
        ulike['${venstre ? 'left' : 'right'}: line pixels'] = synlige;
        ulike['${venstre ? 'left' : 'right'}: pixels in both'] = begge;
      }
      return ulike;
    });
    debugPrint('PERF_KART_TEST baked lines: $ut');
    expect(ut!['left: line pixels'], greaterThan(500), reason: 'the lines were drawn');
    expect(ut['left: worst difference'], lessThanOrEqualTo(2), reason: 'the same picture (8-bit rounding only)');
    expect(ut['right: worst difference'], lessThanOrEqualTo(2));
    // The image's two halves share edge pixels (the cut runs through opaque pixels). Two markers at alpha a < 1 show
    // a·(2 − a) there where one bitmap shows a — so the map uses the one bitmap only when both are fully shown.
    expect(ut['left: pixels in both'], greaterThan(0));
  });
}

/// The map under the fake clock: a courier at [fart] m/s from [startS] along the route, position messages when asked.
class Kjoring {
  Kjoring(this.tester, {required this.rute, required this.polyline, required this.punkter, required this.fart, required this.hz, required double startS, required this.vedDora, required this.rolig, required this.perfScope})
    : t0 = tester.binding.clock.now().toUtc(),
      _s = startS;

  final WidgetTester tester;
  final SpRute rute;
  final String polyline;
  final List<(double, double)> punkter;
  final double hz;
  final bool vedDora, rolig, perfScope;
  final DateTime t0;
  double fart;

  final GlobalKey<SpLiveKartState> key = GlobalKey<SpLiveKartState>();
  double _s;
  DateTime? _sAt;
  int _seq = 0;

  SpLiveKartState get st => key.currentState!;
  SpKartTeller get teller => st.teller;
  Set<String> get ids => {for (final m in st.markers) m.markerId.value};
  Marker merke(String id) => st.markers.firstWhere((m) => m.markerId.value == id);

  DateTime naa() => tester.binding.clock.now().toUtc();

  /// The camera close in (zoom 17, 0.59 m per dp), as when it follows him near the house: the point [foran] metres
  /// ahead of where he starts in the middle of the card. (Without it the test's map stays on its opening frame, the
  /// whole route at about zoom 13.6, where 5 m/s is half a dp a second.)
  void naer({double foran = 40}) {
    final p = rute.punktVed((_s + foran).clamp(0.0, rute.lengde))!;
    st.debugKamera(CameraPosition(target: LatLng(p.$1, p.$2), zoom: 17));
  }

  Map<String, dynamic> _pos() {
    // The fix is half a second old when it comes.
    final fix = naa().subtract(const Duration(milliseconds: 500));
    final siden = _sAt == null ? 0.0 : fix.difference(_sAt!).inMicroseconds / 1e6;
    _s = (_s + fart * (siden < 0 ? 0 : siden)).clamp(0.0, rute.lengde);
    _sAt = fix;
    final p = rute.punktVed(_s)!;
    return {'pos_seq': ++_seq, 'lat': p.$1, 'lng': p.$2, 's_m': _s, 'speed_mps': fart, 'moving': fart > 0, 'route_v': 1, 'fix_ts': fix.toIso8601String()};
  }

  Map<String, dynamic>? _sistPos;

  Map<String, dynamic> _snap({required bool nyPos}) => {
    'v': 2,
    'seq': 12,
    'order_id': 4471,
    'server_ms': naa().millisecondsSinceEpoch,
    'state': vedDora ? 'arrived_customer' : 'picked_up',
    'stage': 2,
    'customer_status': vedDora ? 'at_door' : 'on_the_way',
    'near': false,
    'times': {
      'picked_up_at': t0.subtract(const Duration(minutes: 3)).toIso8601String(),
      if (vedDora) 'arrived_customer_at': t0.toIso8601String(),
    },
    'eta': {'kind': 'point', 'at': t0.add(const Duration(minutes: 6, seconds: 10)).toIso8601String(), 'confidence': 'high'},
    'courier': {'id': 19, 'first_name': 'Kari', 'verified': true, 'vehicle_kind': 'ebike'},
    'route': {'v': 1, 'polyline': polyline, 'distance_m': rute.lengde.round(), 'duration_s': (rute.lengde / 5).round()},
    'position': _sistPos = (nyPos || _sistPos == null ? _pos() : _sistPos),
    'stops_before': 0,
    'arrival': vedDora ? {'by': 'geofence', 'distance_m': 4} : null,
    'tracking_mode': 'live',
    'address': {'label': 'Nygårdsgaten 5', 'place': 'Hjem'},
    'store': {'id': 7, 'name': 'Burger King', 'lat': punkter.first.$1, 'lng': punkter.first.$2},
    'home': {'lat': punkter.last.$1, 'lng': punkter.last.$2},
    'config': {'stale_after_s': 20, 'lost_after_s': 120, 'arrival_far_m': 150, 'follow_resume_s': 20, 'cam_max_zoom': 17, 'cam_ladder_step': .4, 'cam_ladder_min': 11},
    'flags': {'snapshot_v2': true, 'live_marker': true, 'door_card': true, 'coming_down': true},
  };

  /// A position message: the screen rebuilds the map with it.
  Future<void> sett({bool nyPos = true}) async {
    final j = _snap(nyPos: nyPos);
    final s = TrackingSnapshot.fromJson(j);
    Widget kart = SpLiveKart(
      key: key,
      snap: s,
      live: SpLive(t: OpsTracking.fromJson(j), s: s, naa: naa(), rolig: SpRoligKlokke()),
      naa: naa,
      dekk: 60,
      budBrikke: (12, 40, 190, 84),
      apnetIStanden: vedDora,
      reduserBevegelse: rolig,
    );
    if (perfScope) kart = BergenPerfScope(child: kart);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: kart))));
  }

  double _tilPos = 0;

  /// [sekunder] of frames at [hz]; a position message every [posHvert] s (none when null). Returns what the map cost,
  /// measured from outside.
  Future<Maalt> kjor(double sekunder, {double? posHvert, VoidCallback? hverRamme}) async {
    final steg = Duration(microseconds: (1e6 / hz).round());
    final m = Maalt();
    var forrige = st.markers;
    var forrigeL = st.linjer;
    var forrigeR = st.sirkler;
    for (var i = 0; i < (sekunder * hz).round(); i++) {
      final r0 = _rammer;
      if (posHvert != null && _tilPos >= posHvert - 1e-9) {
        _tilPos = 0;
        await sett();
      }
      _tilPos += steg.inMicroseconds / 1e6;
      await tester.pump(steg);
      m.rammer += _rammer - r0;
      final naaM = st.markers, naaL = st.linjer, naaR = st.sirkler;
      if (!identical(naaM, forrige)) {
        m.sett++;
        final gml = {for (final x in forrige) x.markerId: x};
        var endret = 0;
        for (final x in naaM) {
          if (gml.remove(x.markerId) != x) endret++;
        }
        endret += gml.length;
        if (endret > 0) m.meldinger++;
        m.markorer += endret;
      }
      if (!identical(naaL, forrigeL) && !(naaL.length == forrigeL.length && naaL.containsAll(forrigeL))) m.linjer++;
      if (!identical(naaR, forrigeR) && !(naaR.length == forrigeR.length && naaR.containsAll(forrigeR))) m.ring++;
      forrige = naaM;
      forrigeL = naaL;
      forrigeR = naaR;
      hverRamme?.call();
    }
    return m;
  }
}
