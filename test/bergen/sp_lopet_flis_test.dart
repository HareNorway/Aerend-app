import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_copy.dart';
import 'package:aerend_customer/screens/bergen/sporing/sp_lopet_flis.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../layout/reduced_motion_harness.dart';

/// «Fjordløpet · flis» on Sporing (design latest; device report 2026-11-30).
void main() {
  setUpAll(() async => bootstrapGlobals());

  Future<void> pump(WidgetTester tester, int runsLeft, {VoidCallback? onTap}) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: Center(child: SizedBox(width: 240, child: SpLopetFlis(runsLeft: runsLeft, onTap: onTap ?? () {})))),
      ),
    ));
    await tester.pump();
  }

  Finder boyer(String slag) => find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('a1_sporing_lopet_boye_${slag}_'));

  testWidgets('the name, both lines and a buoy per run (at least three)', (tester) async {
    await pump(tester, 2);
    expect(find.text(LopetCopy.navn), findsOneWidget);
    expect(find.text(SporingCopy.a1_sporing_lopet_poeng), findsOneWidget);
    expect(find.text(SporingCopy.a1_sporing_lopet_premier), findsOneWidget);
    expect(boyer('paa'), findsNWidgets(2));
    expect(boyer('av'), findsOneWidget);

    await pump(tester, 5);
    expect(boyer('paa'), findsNWidgets(5));
    expect(boyer('av'), findsNothing);

    await pump(tester, 0);
    expect(boyer('av'), findsNWidgets(3));
  });

  testWidgets('70 high like the design, and a tap opens the game', (tester) async {
    var trykk = 0;
    await pump(tester, 3, onTap: () => trykk++);
    expect(tester.getSize(find.byType(SpLopetFlis)).height, closeTo(70, .5));
    await tester.tap(find.byType(SpLopetFlis));
    await tester.pump(const Duration(milliseconds: 300));
    expect(trykk, 1);
    expect(tester.takeException(), isNull);
  });

  /// Frames drawn for the tile over [loops] sweeps of 4.6 s at 60 Hz (motion on).
  var tegnet = 0;
  var teller = false;
  Future<int> rammer(WidgetTester tester, {int loops = 2}) async {
    if (!teller) {
      teller = true;
      tester.binding.addPersistentFrameCallback((_) => tegnet++);
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 240, child: SpLopetFlis(runsLeft: 2, onTap: () {})))),
    ));
    final r0 = tegnet;
    for (var i = 0; i < loops * 276; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    return tegnet - r0;
  }

  testWidgets('heat review fix C: the sweep asks for frames only while its band crosses (the last 42 % of each 4.6 s loop)', (tester) async {
    final n = await rammer(tester);
    debugPrint('PERF_FLIS_TEST frames in 9.2 s at 60 Hz: $n');
    // Before: 552 (the controller ticked on every vsync). The band is on the tile for 2 × 1.93 s, drawn 20 times a
    // second on the tracking screen's shared pace: about 80 frames.
    expect(n, inInclusiveRange(70, 95));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sweep: away for the first 58 %, then a 42 %-wide band crossing from −130 % to 330 % of its width', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 240, child: SpLopetFlis(runsLeft: 2, onTap: () {})))),
    ));
    final band = find.descendant(of: find.byType(SpLopetFlis), matching: find.byWidgetPredicate((w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient is LinearGradient && ((w.decoration as BoxDecoration).gradient! as LinearGradient).colors.first == const Color(0x00FFFFFF)));
    // The loop's clock starts with the frame it appeared in.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(band, findsNothing, reason: '22 % into the loop');
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'asleep until the band comes');
    await tester.pump(const Duration(milliseconds: 1480));
    expect(band, findsNothing, reason: '56.4 %');
    expect(tester.binding.hasScheduledFrame, isFalse);
    // Awake just before the band comes (58 % = 2668 ms): at 59 % it is on its way in from the left.
    await tester.pump(const Duration(milliseconds: 120));
    expect(band, findsOneWidget);
    // Half of the band's time (79 % of the loop, 3634 ms): eased half way, the band's left edge one band width in.
    await tester.pump(const Duration(milliseconds: 918));
    expect(band, findsOneWidget);
    final flis = tester.getRect(find.byType(SpLopetFlis));
    final bredde = flis.width * .42;
    expect(tester.getSize(band).width, closeTo(bredde, .01));
    final t = Curves.easeInOut.transform(((16 + 1000 + 100 + 1480 + 120 + 918) / 4600 - .58) / .42);
    expect(t, closeTo(.5, .01));
    expect(tester.getRect(band).left - flis.left, closeTo(bredde * (-1.3 + 4.6 * t), .5), reason: "where the design's band is at that moment");
    // The next loop starts hidden again.
    await tester.pump(const Duration(milliseconds: 1100));
    expect(band, findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('no sweep in the lite tier or on a hot phone (fix F)', (tester) async {
    addTearDown(() {
      BergenPerf.tier.value = BergenTier.full;
      BergenPerf.varme.value = 0;
    });
    Future<int> med(void Function() sett) async {
      BergenPerf.tier.value = BergenTier.full;
      BergenPerf.varme.value = 0;
      sett();
      await tester.pumpWidget(MaterialApp(
        home: BergenPerfScope(child: Scaffold(body: Center(child: SizedBox(width: 240, child: SpLopetFlis(key: UniqueKey(), runsLeft: 2, onTap: () {}))))),
      ));
      if (!teller) {
        teller = true;
        tester.binding.addPersistentFrameCallback((_) => tegnet++);
      }
      final r0 = tegnet;
      for (var i = 0; i < 300; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      return tegnet - r0;
    }

    expect(await med(() {}), greaterThan(30), reason: 'full and cool: the sweep runs');
    expect(await med(() => BergenPerf.tier.value = BergenTier.lite), 0);
    expect(await med(() => BergenPerf.varme.value = 1), 0);
  });

  testWidgets("the whole name shows at the phone's tile width (227 dp), never cut", (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: Center(child: SizedBox(width: 227, child: SpLopetFlis(runsLeft: 3, onTap: () {})))),
      ),
    ));
    await tester.pump();
    final navn = find.byKey(const Key('a1_sporing_lopet_navn'));
    expect(tester.widget<Text>(navn).data, LopetCopy.navn);
    expect(tester.widget<Text>(navn).overflow, isNull, reason: 'no fade or ellipsis on the name');
    final rad = tester.getRect(find.byType(SpLopetFlis));
    expect(tester.getRect(navn).right, lessThanOrEqualTo(rad.right));
    expect(tester.takeException(), isNull);
  });
}
