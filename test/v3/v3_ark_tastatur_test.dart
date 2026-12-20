import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/bergen_ark.dart';

/// V3-P5-K1: a Bergen Ark with a text field rides up on the keyboard
/// (Møte-butikk «Spør butikken»), as `showMegArk(tastatur:)` does.
void main() {
  Future<Rect> felt(WidgetTester tester, {required bool tastatur}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showBergenArk<void>(
                  context,
                  title: 'Spør butikken',
                  tastatur: tastatur,
                  body: const TextField(key: Key('felt')),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return tester.getRect(find.byKey(const Key('felt')));
  }

  testWidgets('the field stays above the keyboard', (tester) async {
    final r = await felt(tester, tastatur: true);
    expect(r.bottom, lessThanOrEqualTo(844 - 320));
  });

  testWidgets('without tastatur the keyboard covers it (the old sheet)', (tester) async {
    final r = await felt(tester, tastatur: false);
    expect(r.bottom, greaterThan(844 - 320));
  });
}
