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
