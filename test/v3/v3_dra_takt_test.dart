import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/bergen/kit/laster_dra.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P6 heat rule: the pull-to-refresh spin is status motion — when the takt is on (hot / idle) its ticker waits
/// for the 30 fps takt frames like the other status loops; off, it ticks every vsync.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  setUp(() {
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    final ekte = Stopwatch()..start();
    BergenPerf.debugTidUs = () => b.inTest ? b.clock.now().microsecondsSinceEpoch : ekte.elapsedMicroseconds;
    BergenPerf.debugNullstillStige();
  });

  tearDown(() {
    BergenPerf.debugNullstillStige();
    BergenPerf.tier.value = BergenTier.full;
  });

  Future<void> spinn(WidgetTester tester, {required bool takt}) async {
    final aldri = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      home: BergenPerfScope(
        child: Scaffold(
          body: BergenDraLaster(
            onRefresh: () => aldri.future,
            child: ListView(physics: BergenDraLaster.physics, children: [for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('$i'))]),
          ),
        ),
      ),
    ));
    BergenPerf.settStige(stige: true, nedSek: 60, ledigSek: 30, takt: takt);
    final g = await tester.startGesture(tester.getCenter(find.byType(ListView)));
    for (var i = 0; i < 22; i++) {
      await g.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.text('Oppdaterer …'), findsOneWidget);
  }

  testWidgets('takt on: the spin waits for the takt frames', (tester) async {
    await spinn(tester, takt: true);
    expect(PerfTakt.paa, isTrue);
    var venter = 0;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      venter += PerfTakt.debugVenter;
    }
    expect(venter, greaterThan(0));
    BergenPerf.settStige(stige: true, nedSek: 60, ledigSek: 30, takt: false);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('takt off: every vsync, nothing waits', (tester) async {
    await spinn(tester, takt: false);
    var venter = 0;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      venter += PerfTakt.debugVenter;
    }
    expect(venter, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
