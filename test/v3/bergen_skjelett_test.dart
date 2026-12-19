import 'package:aerend_customer/screens/bergen/kit/bergen_skjelett.dart';
import 'package:aerend_customer/theme/lys/modus_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(Widget child, {bool rolig = false, bool lys = false}) => MediaQuery(
        data: MediaQueryData(size: const Size(390, 844), disableAnimations: rolig),
        child: Directionality(textDirection: TextDirection.ltr, child: BergenModusScope(lys: lys, child: Center(child: SizedBox(width: 300, child: child)))),
      );

  test('the sweep follows aiSkim: 1.4 s period, staggered start', () {
    expect(BergenSkjelett.fase(0, 0), 0);
    expect(BergenSkjelett.fase(700, 0), closeTo(.5, 1e-9));
    expect(BergenSkjelett.fase(1400, 0), closeTo(0, 1e-9));
    expect(BergenSkjelett.fase(150, 150), 0);
    expect(BergenSkjelett.fase(0, 150), closeTo(1 - 150 / 1400, 1e-9));
  });

  testWidgets('the list has the design cards (64 / 64 / 120) in dark and Lys', (t) async {
    for (final lys in [false, true]) {
      await t.pumpWidget(host(const BergenSkjelettListe(hoyder: [64, 64, 120]), lys: lys));
      final kort = find.byKey(const ValueKey('bergen-skjelett'));
      expect(kort, findsNWidgets(3));
      expect([for (var i = 0; i < 3; i++) t.getSize(find.descendant(of: kort.at(i), matching: find.byType(ClipRRect))).height + 2], [64, 64, 120]); // + the 1 px border (CSS border-box)
    }
  });

  testWidgets('Reduce Motion: no ticker runs (the sweep stands still)', (t) async {
    await t.pumpWidget(host(const BergenSkjelettListe(hoyder: [64, 64]), rolig: true));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('with motion the sweep runs while shown and stops when the content replaces it', (t) async {
    await t.pumpWidget(host(const BergenSkjelett(hoyde: 64)));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.binding.transientCallbackCount, greaterThan(0));
    await t.pumpWidget(host(const Text('innhold')));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.binding.transientCallbackCount, 0);
  });
}
