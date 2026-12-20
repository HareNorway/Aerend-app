import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/hjelp/noe_galt_sheet.dart';
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_ark.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P5-R2: the noe-galt sheet's height follows its step over 360 ms (it jumped); P5 off: it jumps.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  Future<List<double>> hoyder(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => visNoeGalt(
                c,
                ordre: const SupportOrdre(id: 1, kode: 'Æ-2D8', butikk: 'Red Sun', total: 750, status: 'delivered', levert: true),
                linjer: const [(1, 'Special Deluxe Menu', 750)],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The sheet's visible top edge: the Ark sits at the top of the (top-anchored) resizing box.
    double topp() => tester.getTopLeft(find.byType(MegArk)).dy;
    final h0 = topp();
    await tester.tap(find.byKey(const Key('noe-galt-quality')).hitTestable().first, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final hMid = topp();
    await tester.pumpAndSettle();
    final hEnd = topp();
    return [h0, hMid, hEnd];
  }

  testWidgets('P5 on: mid-step the sheet top is between the two step tops', (tester) async {
    final r = await hoyder(tester);
    // Step 1 (four rows) is taller than step 2 (one line): the top edge moves down, and at 120 ms it is on its way.
    expect(r[2], greaterThan(r[0] + 100));
    expect(r[1], greaterThan(r[0] + 10));
    expect(r[1], lessThan(r[2] - 10));
  });

  testWidgets('P5 off: it jumps', (tester) async {
    KFolelse.sett(const {'folP5': false}, ombygg: false);
    final r = await hoyder(tester);
    KFolelse.sett(const {}, ombygg: false);
    expect(r[2], greaterThan(r[0] + 100));
    expect(r[1], r[2]);
  });
}
