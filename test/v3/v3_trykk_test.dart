import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/meg/meg_ark.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P3-01/02: the light MegArk CTA sinks while held, as the dark one does; with P3 off it stays put
/// (the old light look).
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  Future<double> synk(WidgetTester tester, {required bool mork}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showMegArk<void>(
                c,
                title: 'T',
                mork: mork,
                body: (ctx, s) => Column(children: [MegArkRow(title: 'Rad', onTap: () {})]),
                primary: MegArkButton(key: const Key('cta'), label: 'Lukk', onTap: () {}),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final tekst = find.descendant(of: find.byKey(const Key('cta')), matching: find.text('Lukk'));
    final y0 = tester.getRect(tekst).top;
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('cta'))));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 200));
    final y1 = tester.getRect(tekst).top;
    await g.up();
    await tester.pumpAndSettle();
    return y1 - y0;
  }

  testWidgets('light CTA sinks 3 px while held', (tester) async {
    expect(await synk(tester, mork: false), 3);
  });

  testWidgets('the dark CTA, as before: 3 px', (tester) async {
    expect(await synk(tester, mork: true), 3);
  });

  testWidgets('P3 off: the light CTA keeps the old still look', (tester) async {
    KFolelse.sett(const {'folP3': false}, ombygg: false);
    final d = await synk(tester, mork: false);
    KFolelse.sett(const {}, ombygg: false);
    expect(d, 0);
  });
}
