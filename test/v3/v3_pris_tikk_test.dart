import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kasse/kurv_parts.dart' show KurvAaBetale;
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P8: the Kassen total takes the design's prisTikk (.28 s ease-out, from .3 and 6 px down) when it changes —
/// never on the first show, the new amount on screen from the first frame; P8 off / Reduce Motion: plain.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  Future<void> vis(WidgetTester tester, double total, {bool rolig = false}) => tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: rolig),
          child: Scaffold(body: Center(child: KurvAaBetale(total: total, points: 12))),
        ),
      ));

  double? tone(WidgetTester tester) {
    final o = find.ancestor(of: find.byKey(const Key('a1_kasse_total')), matching: find.byType(Opacity));
    return o.evaluate().isEmpty ? null : tester.widget<Opacity>(o.first).opacity;
  }

  testWidgets('first show: plain; a new total ticks in and settles', (tester) async {
    await vis(tester, 298);
    expect(tone(tester), isNull);
    await vis(tester, 447);
    await tester.pump(const Duration(milliseconds: 60));
    final t = tone(tester);
    expect(t, isNotNull);
    expect(t!, inExclusiveRange(.3, 1));
    expect(find.text('447'), findsOneWidget, reason: 'the real amount is there at once');
    await tester.pump(const Duration(milliseconds: 400));
    expect(tone(tester) ?? 1, 1);
  });

  testWidgets('P8 off and Reduce Motion: plain', (tester) async {
    KFolelse.sett(const {'folP8': false}, ombygg: false);
    await vis(tester, 298);
    await vis(tester, 447);
    await tester.pump(const Duration(milliseconds: 60));
    KFolelse.sett(const {}, ombygg: false);
    expect(tone(tester), isNull);
    await vis(tester, 100, rolig: true);
    await vis(tester, 200, rolig: true);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tone(tester), isNull);
  });
}
