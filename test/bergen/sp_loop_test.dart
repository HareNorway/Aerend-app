import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_doer.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_takt.dart';
import 'package:aerend_customer/screens/bergen/sporing/sp_loop.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_bits.dart';

import '../layout/reduced_motion_harness.dart';

/// Heat review 2026-12-01: the tracking screen's small loops (the «LIVE» dot, the time block's dots and sheen, Ægil's
/// glow, the door card's glow, bell and rings) on the screen's shared pace ([SpPulje]) — 20 frames a second instead
/// of every vsync, the same pose for the same moment.
int _rammer = 0;
bool _teller = false;

void main() {
  setUpAll(() async => bootstrapGlobals());
  tearDown(() {
    BergenPerf.tier.value = BergenTier.full;
    BergenPerf.varme.value = 0;
  });

  /// [sekunder] at [hz]; the frames drawn (a pump with nothing asked for draws none).
  Future<int> kjor(WidgetTester tester, double sekunder, {double hz = 60}) async {
    if (!_teller) {
      _teller = true;
      tester.binding.addPersistentFrameCallback((_) => _rammer++);
    }
    final r0 = _rammer;
    for (var i = 0; i < (sekunder * hz).round(); i++) {
      await tester.pump(Duration(microseconds: (1e6 / hz).round()));
    }
    return _rammer - r0;
  }

  Widget app(Widget child, {bool rolig = false}) => MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: rolig),
        child: BergenPerfScope(child: Scaffold(body: Center(child: child))),
      ),
    ),
  );

  for (final hz in const [60.0, 120.0]) {
    testWidgets('a loop is drawn 20 times a second at ${hz.round()} Hz (was every vsync), with the time of each frame', (tester) async {
      tester.view.display.refreshRate = hz;
      addTearDown(tester.view.display.reset);
      final tider = <double>[];
      await tester.pumpWidget(app(SpLoop(builder: (context, t, _) {
        tider.add(t);
        return const SizedBox(width: 10, height: 10);
      })));
      await kjor(tester, 1, hz: hz);
      tider.clear();
      final n = await kjor(tester, 5, hz: hz);
      expect(n, inInclusiveRange(98, 103), reason: '20 a second (was ${(5 * hz).round()})');
      expect(tider.length, n);
      for (var i = 1; i < tider.length; i++) {
        expect(tider[i] - tider[i - 1], closeTo(50, 9), reason: 'the clock is the ticker\'s own: 50 ms on, whatever the screen');
      }
      expect(tider.last, closeTo(6000, 60), reason: 'six seconds after it appeared it shows the pose of six seconds');
      expect(SpPulje.debugVenter, 1, reason: 'between frames it waits, muted');
    });
  }

  testWidgets('loops that appeared at different moments share their frames: five dots are still 20 frames a second', (tester) async {
    Widget prikker(int n) => app(Column(
      mainAxisSize: MainAxisSize.min,
      children: [for (var i = 0; i < n; i++) SpPuls(key: ValueKey(i), size: 6, color: const Color(0xFF3F8F5F), dur: 1800.0 + 200 * i)],
    ));
    for (var i = 1; i <= 5; i++) {
      await tester.pumpWidget(prikker(i));
      await tester.pump(Duration(milliseconds: 7 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await kjor(tester, 1);
    expect(await kjor(tester, 5), inInclusiveRange(98, 104), reason: 'one frame serves them all (five unpaced loops: 300; five on paces of their own: up to 300 too)');
    expect(SpPulje.debugVenter, 5);
  });

  testWidgets('the pulse is the design\'s at every frame: scale .6 → 1.9 and opacity .9 → 0 over its 1.8 s, ease-out', (tester) async {
    await tester.pumpWidget(app(const SpPuls(size: 6, color: Color(0xFF3F8F5F))));
    await tester.pump(const Duration(milliseconds: 900));
    final skala = tester.widget<Transform>(find.descendant(of: find.byType(SpPuls), matching: find.byType(Transform)));
    final p = Curves.easeOut.transform(.5);
    expect(skala.transform.getMaxScaleOnAxis(), closeTo(.6 + 1.3 * p, .02), reason: 'half way through its 1.8 s');
  });

  testWidgets('lite tier and a hot phone: 10 frames a second for a loop that carries meaning; a decorative one rests, as before', (tester) async {
    for (final sett in <void Function()>[() => BergenPerf.tier.value = BergenTier.lite, () => BergenPerf.varme.value = 1]) {
      BergenPerf.tier.value = BergenTier.full;
      BergenPerf.varme.value = 0;
      sett();
      await tester.pumpWidget(app(SpLoop(key: UniqueKey(), essential: true, builder: (context, t, _) => const SizedBox(width: 10, height: 10))));
      await kjor(tester, 1);
      expect(await kjor(tester, 5), inInclusiveRange(48, 53));
    }
    BergenPerf.varme.value = 0;
    BergenPerf.tier.value = BergenTier.lite;
    double? vist;
    await tester.pumpWidget(app(SpLoop(key: UniqueKey(), frozenMs: 700, builder: (context, t, _) {
      vist = t;
      return const SizedBox(width: 10, height: 10);
    })));
    await kjor(tester, .5);
    expect(await kjor(tester, 3), 0, reason: 'decorative in lite: it rests');
    expect(vist, 700, reason: 'on its still frame');
  });

  testWidgets('reduced motion: the still frame and no frames, as before', (tester) async {
    double? vist;
    await tester.pumpWidget(app(rolig: true, SpLoop(frozenMs: 1200, essential: true, builder: (context, t, _) {
      vist = t;
      return const SizedBox(width: 10, height: 10);
    })));
    await kjor(tester, .5);
    expect(await kjor(tester, 3), 0);
    expect(vist, 1200);
    expect(SpPulje.debugVenter, 0);
  });

  // ── the door ───────────────────────────────────────────────────────────────────────────────────────────────────

  testWidgets('the door card: its glow and bell are drawn 20 times a second (was every vsync); still under reduced motion', (tester) async {
    Widget kort({bool rolig = false}) => app(SizedBox(
      width: 338,
      child: SpDoerKort(key: ValueKey(rolig), form: SpDoerForm.her, navn: 'Kari', adresse: 'Nygårdsgaten 5', knapp: true, onKommerNed: () async => true, reduserBevegelse: rolig),
    ));
    await tester.pumpWidget(kort());
    // The entrance (750 ms) keeps every frame.
    expect(await kjor(tester, .7), greaterThan(38));
    await kjor(tester, 1.3);
    expect(await kjor(tester, 5), inInclusiveRange(98, 104), reason: 'was 300');
    expect(find.text('Budet er her!'), findsOneWidget);

    await tester.pumpWidget(kort(rolig: true));
    await kjor(tester, .5);
    expect(await kjor(tester, 3), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the door\'s rings: 20 frames a second (was every vsync), each ring where its 2.4 s say', (tester) async {
    await tester.pumpWidget(app(const SizedBox(width: 362, height: 420, child: SpDoerRinger(spiss: Offset(200, 250)))));
    await kjor(tester, 1);
    expect(await kjor(tester, 5), inInclusiveRange(98, 104), reason: 'was 300');
    expect(SpPulje.debugVenter, 1);
    await tester.pumpWidget(app(const SizedBox()));
    expect(SpPulje.debugVenter, 0, reason: 'gone: nothing waits, no timer');
    expect(SpPulje.venter, isFalse);
  });
}
