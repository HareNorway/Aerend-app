import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/globe/klode_geo.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/globe/sp_klode.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/tracking_motion.dart' show Kjoretoy;
import 'package:aerend_customer/screens/bergen/sporing/sporing_gl.dart';

/// Live Tracking Step 22 (MSA §11): the globe's geometry (the design's `gmKlodeGeo`) and when it opens and closes
/// (`gmVedMin`, `gmKlodeLukk`, the opening's hold).
void main() {
  test('geometry: 112 dp at +15/+40 from the window centre; Ægil 42° up the rim over 74° N 16° E', () {
    final g = KlodeGeo.for_(bredde: 362, hoyde: 420, psi: 0);
    expect((g.cx, g.cy, g.r), (196.0, 250.0, 112.0));
    expect(g.ay, closeTo(250 - 112 * math.sin(42 * math.pi / 180), 1e-9));
    // The point under his feet on the screen's sphere: (0, sin 42°, cos 42°) → 74° N, 16° E on the globe.
    final n = [0.0, math.sin(42 * math.pi / 180), math.cos(42 * math.pi / 180)];
    final gq = [for (var j = 0; j < 3; j++) n[0] * g.m[0][j] + n[1] * g.m[1][j] + n[2] * g.m[2][j]];
    expect(math.asin(gq[1]) * 180 / math.pi, closeTo(74, 1e-6));
    expect(math.atan2(gq[0], gq[2]) * 180 / math.pi, closeTo(16, 1e-6));
    // The rotation stays a rotation while it rolls.
    final r = KlodeGeo.for_(bredde: 390, hoyde: 844, psi: 40);
    for (var i = 0; i < 3; i++) {
      expect(r.m[i][0] * r.m[i][0] + r.m[i][1] * r.m[i][1] + r.m[i][2] * r.m[i][2], closeTo(1, 1e-9));
    }
    expect(r.cx, 196 + (390 - 362) / 2);
  });

  test('the home pin: 27° + 63° × min(1, left/3000 m), on his side of the rim', () {
    expect(KlodeGeo.pinVinkel(0), 27);
    expect(KlodeGeo.pinVinkel(1500), 58.5);
    expect(KlodeGeo.pinVinkel(9000), 90);
    final g = KlodeGeo.for_(bredde: 362, hoyde: 420, th: 90, snu: 1);
    final (x, y, _) = g.pinSkjerm();
    expect(x, lessThan(g.cx), reason: 'facing left, the home is ahead on the left');
    expect(y, closeTo(g.cy, 1e-9));
  });

  test('opens on a new zoom-out at the floor: ≥ 0.45 s after reaching it and 0.28 s after the previous one', () {
    final k = KlodeStyring();
    expect(k.vedMin(t: 0, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isFalse, reason: 'reaching the floor');
    expect(k.vedMin(t: .2, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isFalse, reason: 'the same gesture');
    expect(k.vedMin(t: .6, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: true), isTrue, reason: 'a new zoom-out');
    expect(k.apen, isTrue);
    expect(k.kilde, 'zoom');

    final ikke = KlodeStyring();
    ikke.vedMin(t: 0, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: false);
    expect(ikke.vedMin(t: .8, zoom: 2, minZoom: 2, zoomerUt: true, kanApne: false), isFalse, reason: 'not at the door, not for self-delivery');
  });

  test('opens on the first new pinch out the camera no longer follows (live map fix 2026-12-07; it took three)', () {
    final k = KlodeStyring();
    // Google's own floor above map_min_zoom (2): the camera stands at 3.4 while the fingers squeeze.
    expect(k.knipUtVedGulv(t: 1, z0: 3.4, zoom: 3.4, forhold: .9, minZoom: 2, kanApne: true), isFalse, reason: 'under 15 %: could still be noise');
    expect(k.knipUtVedGulv(t: 1, z0: 3.4, zoom: 3.25, forhold: .8, minZoom: 2, kanApne: true), isFalse, reason: 'the camera zooms: not the floor');
    expect(k.knipUtVedGulv(t: 1, z0: 9, zoom: 9, forhold: .8, minZoom: 2, kanApne: true), isFalse, reason: 'far above any floor');
    expect(k.knipUtVedGulv(t: 1, z0: 3.4, zoom: 3.4, forhold: .8, minZoom: 2, kanApne: false), isFalse, reason: 'not at the door, not for self-delivery');
    expect(k.knipUtVedGulv(t: 1, z0: 3.4, zoom: 3.39, forhold: .8, minZoom: 2, kanApne: true), isTrue);
    expect((k.apen, k.kilde), (true, 'zoom'));
    expect(k.lukk(2, 'zoom'), 'zoom');
    expect(k.knipUtVedGulv(t: 3, z0: 3.4, zoom: 3.4, forhold: .8, minZoom: 2, kanApne: true), isFalse, reason: 'locked 1.5 s after a close');
    expect(k.knipUtVedGulv(t: 3.6, z0: 3.4, zoom: 3.4, forhold: .8, minZoom: 2, kanApne: true), isTrue);
  });

  test('closes: idle globe_idle_s, a pinch past 18 %, a tap outside Ægil; a tap on him rings; touches locked 1.5 s', () {
    final k = KlodeStyring(idleS: 8)..apne(0, 'zoom');
    expect(k.tikk(7.9), isNull);
    expect(k.tikk(8.1), 'tid');
    expect(k.laast(8.5), isTrue);
    expect(k.laast(9.7), isFalse);

    k.apne(20, 'zoom');
    expect(k.knip(20.5, 1.1), isNull);
    expect(k.knip(20.6, 1.2), 'zoom');

    k.apne(30, 'zoom');
    expect(k.trykk(31, paaAegil: true), 'bjelle');
    expect(k.apen, isTrue);
    expect(k.trykk(32, paaAegil: false), 'trykk');
  });

  test('the opening is held until 450 ms after the stage transition and at least 1.4 s', () {
    final k = KlodeStyring()
      ..apne(0, 'apning')
      ..apning = (t0: 0, hold: 1.4);
    expect(k.tikk(1.0, stegSkifteT: .5), isNull);
    expect(k.tikk(1.5, stegSkifteT: 1.2), isNull, reason: '450 ms after the stage change');
    expect(k.tikk(1.7, stegSkifteT: 1.2), 'apning');
  });

  // ── Heat review 2026-12-01, fix H: the globe's pace ────────────────────────────────────────────────────────────

  group('the globe widget', () {
    final key = GlobalKey<SpKlodeState>();
    Future<void> vis(WidgetTester tester, {required double fart, double igjenM = 3000, bool gammel = false}) => tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SpKlode(key: key, bredde: 362, hoyde: 420, kjoretoy: Kjoretoy.sykkel, fart: fart, igjenM: igjenM, gammel: gammel),
        ),
      ),
    ));

    /// [sekunder] at 60 Hz; the frames drawn (a pump with nothing asked for draws none).
    var rammer = 0;
    var teller = false;
    Future<int> kjor(WidgetTester tester, double sekunder) async {
      if (!teller) {
        teller = true;
        tester.binding.addPersistentFrameCallback((_) => rammer++);
      }
      final r0 = rammer;
      for (var i = 0; i < (sekunder * 60).round(); i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      return rammer - r0;
    }

    testWidgets('riding: 30 frames a second, never on the vsyncs between; the shader at 30 fps, 2 px a dp in the card', (tester) async {
      await vis(tester, fart: 1);
      await kjor(tester, 1);
      final st = key.currentState!;
      final t0 = st.tikk, r0 = st.rammer, psi0 = st.psi;
      final n = await kjor(tester, 5);
      // Live map fix 2026-12-07: 30 a second on a cool phone (fix H had 20 everywhere: the roll read as stutter).
      expect(st.rammer - r0, inInclusiveRange(147, 152), reason: '30 a second');
      expect(st.tikk - t0, inInclusiveRange(147, 154), reason: 'no callback on the vsyncs between (300 at 60 Hz)');
      debugPrint('PERF_KLODE_TEST riding 5 s at 60 Hz: frames $n · ticks ${st.tikk - t0} · rebuilds ${st.rammer - r0}');
      // (No bound on the frames here: the test's software renderer takes longer than a step to draw the shader, so
      // its host never gets to sleep between two steps. On a phone it does.)
      expect(st.psi - psi0, closeTo(3 * 5, .2), reason: 'the globe rolls 3° a second at cruise, as before');
      expect(st.hviler, isFalse);
      final gl = tester.widget<SpGl>(find.byKey(const Key('sp-klode-gl')));
      expect(gl.fullMs, closeTo(1000 / 30, 1e-9));
      expect((gl.liteMs, gl.budsjett, gl.pause), (50.0, 620000.0, false));
      // Live map fix 2026-12-07: 150 000 was 1 px a dp in the card (blurry on a 3× screen); the land mask is sampled
      // bilinear, as the design's LINEAR — nearest showed the coast's texels as steps.
      expect(gl.budsjett / (362 * 420), greaterThanOrEqualTo(4), reason: '2 px a dp in the 362 × 420 card');
      expect(gl.tex.single.filter, FilterQuality.low);
    });

    testWidgets('standing: no ticks, no rebuilds, the shader paused — until he moves, the pin moves or the bell rings', (tester) async {
      await vis(tester, fart: 0);
      await kjor(tester, 1);
      final st = key.currentState!;
      expect(st.hviler, isTrue);
      expect(tester.widget<SpGl>(find.byKey(const Key('sp-klode-gl'))).pause, isTrue, reason: 'the clouds wait with him');
      final t0 = st.tikk, r0 = st.rammer, psi0 = st.psi;
      expect(await kjor(tester, 5), 0, reason: 'was 300 frames');
      expect((st.tikk - t0, st.rammer - r0, st.psi), (0, 0, psi0));

      // The pin has somewhere to go (the distance changed): it eases there (rate 3), then rest again.
      await vis(tester, fart: 0, igjenM: 1500);
      expect(st.hviler, isFalse);
      await kjor(tester, 4);
      expect(st.hviler, isTrue, reason: 'arrived: 58.5°');
      expect(st.rammer - r0, inInclusiveRange(20, 80));

      // The bell: he rocks for 0.8 s, then rest.
      final r1 = st.rammer;
      st.ring();
      await kjor(tester, 2);
      expect(st.rammer - r1, inInclusiveRange(22, 30), reason: '0.8 s at 30 a second');
      expect(st.hviler, isTrue);

      // An old position: he stands (50 %), whatever the speed says.
      await vis(tester, fart: 1, igjenM: 1500, gammel: true);
      await kjor(tester, 1);
      expect(st.hviler, isTrue);

      // He rides: the globe rolls again.
      await vis(tester, fart: 1, igjenM: 1500);
      final psi1 = st.psi;
      await kjor(tester, 1);
      expect(st.hviler, isFalse);
      expect(st.psi, greaterThan(psi1 + 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a warm phone keeps 20 a second while he rides, and the shader takes the same step', (tester) async {
      BergenPerf.varme.value = 1;
      addTearDown(() => BergenPerf.varme.value = 0);
      await vis(tester, fart: 1);
      await kjor(tester, 1);
      final st = key.currentState!;
      final r0 = st.rammer;
      await kjor(tester, 5);
      expect(st.rammer - r0, inInclusiveRange(97, 102), reason: '20 a second');
      expect(tester.widget<SpGl>(find.byKey(const Key('sp-klode-gl'))).fullMs, 50.0);
    });

    testWidgets('a tap on him while he stands still reaches the map; a long press does not', (tester) async {
      final trykk = <bool>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SpKlode(key: key, bredde: 362, hoyde: 420, kjoretoy: Kjoretoy.sykkel, fart: 0, onTrykk: trykk.add),
          ),
        ),
      ));
      await kjor(tester, 30);
      final st = key.currentState!;
      expect(st.hviler, isTrue);
      final g = KlodeGeo.for_(bredde: 362, hoyde: 420);
      final o = tester.getTopLeft(find.byType(SpKlode));
      await tester.tapAt(o + Offset(g.ax, g.ay - 40));
      await kjor(tester, .5);
      expect(st.hviler, isTrue);
      await tester.tapAt(o + Offset(g.ax + 10, g.ay - 50));
      await kjor(tester, .5);
      expect(trykk, [true, true], reason: 'each tap after a rest counts (its time starts at the first tick after it)');
      // A press of more than 600 ms is not a tap.
      await kjor(tester, 10);
      final lang = await tester.startGesture(o + Offset(g.ax, g.ay - 40));
      await kjor(tester, .8);
      expect(st.hviler, isFalse, reason: 'a finger is down: its 600 ms are counted');
      await lang.up();
      await kjor(tester, .5);
      expect(trykk, [true, true]);
      expect(st.hviler, isTrue);
    });
  });
}
