// Scroll perf (owner 2026-12-22: «remove all lagging in the app while scrolling»): decorative loops hold their pose
// while a scroll view moves and go on from that same pose when it stops; essential loops run on.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_motion.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_perf.dart';
import 'package:aerend_customer/screens/common/auth/launch/lf_motion.dart';

final Map<String, double> _sist = {};

Widget _side({bool essential = false}) => BergenRullVakt(
      child: MaterialApp(
        home: Scaffold(
          body: ListView(
            key: const Key('liste'),
            children: [
              BergenLoop(
                durationMs: 100000,
                essential: essential,
                builder: (context, p, _) {
                  _sist['bergen'] = p ?? -1;
                  return const SizedBox(height: 40);
                },
              ),
              LfLoop(
                essential: essential,
                builder: (context, t, _) {
                  _sist['lf'] = t;
                  return const SizedBox(height: 40);
                },
              ),
              for (var i = 0; i < 40; i++) SizedBox(height: 80, child: Text('rad $i')),
            ],
          ),
        ),
      ),
    );

/// The fling comes to rest (pumpAndSettle never settles with endless loops on the page).
Future<void> _hvil(WidgetTester tester) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  setUp(() {
    _sist.clear();
    BergenPerf.rullHoldPaa = true;
    BergenPerf.ruller.value = false;
  });
  tearDown(() => BergenPerf.rullHoldPaa = true);

  Future<TestGesture> dra(WidgetTester tester) async {
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('liste'))));
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    return g;
  }

  testWidgets('BergenRullVakt: ruller is true from the drag until the scroll comes to rest', (tester) async {
    await tester.pumpWidget(_side());
    await tester.pump(const Duration(milliseconds: 100));
    expect(BergenPerf.ruller.value, isFalse);
    final g = await dra(tester);
    expect(BergenPerf.ruller.value, isTrue);
    await g.up();
    await _hvil(tester);
    expect(BergenPerf.ruller.value, isFalse);
  });

  testWidgets('a decorative loop holds through the scroll and goes on from the same pose', (tester) async {
    await tester.pumpWidget(_side());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final g = await dra(tester);
    final holdt = Map.of(_sist);
    for (var i = 0; i < 30; i++) {
      await g.moveBy(Offset(0, i.isEven ? -6 : 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_sist, holdt, reason: 'no tick while the finger scrolls');
    await g.up();
    // Frame by frame until the fling comes to rest: still held all the way.
    for (var i = 0; i < 200 && BergenPerf.ruller.value; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (BergenPerf.ruller.value) expect(_sist, holdt, reason: 'no tick through the fling');
    }
    expect(BergenPerf.ruller.value, isFalse);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    // On again, from the held pose: the time the scroll took is not skipped.
    expect(_sist['lf']!, greaterThan(holdt['lf']!));
    expect(_sist['lf']! - holdt['lf']!, lessThan(200));
    expect(_sist['bergen']!, greaterThan(holdt['bergen']!));
  });

  testWidgets('an essential loop runs on through a scroll', (tester) async {
    await tester.pumpWidget(_side(essential: true));
    await tester.pump(const Duration(milliseconds: 16));
    final g = await dra(tester);
    final for_ = _sist['lf']!;
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(0, -4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_sist['lf']!, greaterThan(for_));
    await g.up();
    await _hvil(tester);
  });

  testWidgets('rullHoldPaa false: loops tick through a scroll as before', (tester) async {
    BergenPerf.rullHoldPaa = false;
    await tester.pumpWidget(_side());
    await tester.pump(const Duration(milliseconds: 16));
    final g = await dra(tester);
    final for_ = _sist['lf']!;
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(0, -4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_sist['lf']!, greaterThan(for_));
    await g.up();
    await _hvil(tester);
  });
}
