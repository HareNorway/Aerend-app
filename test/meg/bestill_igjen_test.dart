import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/kasse_models.dart';
import 'package:aerend_customer/networking/ops/ops_kasse_api.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_kit.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/bestill_igjen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// V1-HIS-04: «Bestill igjen» counts the lines that really went into the basket. The server's add is not reached in
/// tests (refused), so the basket the fake returns after the adds is what «really went in».
class _Kasse extends OpsKasseApi {
  _Kasse(this.svar);

  final List<KurvState> svar;
  int _i = 0;

  @override
  Future<KurvState> cart() async => svar[(_i++).clamp(0, svar.length - 1)];

  @override
  Future<bool> remove(int cartId) async => true;
}

KurvLine _l(int pid, {int qty = 1}) => KurvLine(cartId: pid, productId: pid, name: 'P$pid', quantity: qty, unitPrice: 99, storeId: 7);

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));
  tearDown(A3Services.reset);

  Future<bool?> igjen(WidgetTester t, _Kasse kasse, List<int> pids) async {
    bool? ok;
    await t.pumpWidget(
      a3App(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => ok = await bestillIgjen(context, kasse: kasse, storeId: 7, butikk: 'Holy Cow', linjer: [for (final p in pids) {'product_id': p, 'quantity': 1}]),
            child: const Text('igjen'),
          ),
        ),
      ),
    );
    await t.tap(find.text('igjen'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return ok;
  }

  testWidgets('V1-HIS-04: two of three lines went in → «2 linjer fra Holy Cow lagt i kurven»', (tester) async {
    final kasse = _Kasse([
      KurvState(lines: [_l(5)], storeId: 7),
      KurvState(lines: [_l(5, qty: 2), _l(6)], storeId: 7),
    ]);
    expect(await igjen(tester, kasse, [5, 6, 9]), isTrue);
    expect(find.text('2 linjer fra Holy Cow lagt i kurven'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('V1-HIS-04: nothing went in beside the store\'s own lines → the «not in the basket» toast, false', (tester) async {
    final kasse = _Kasse([
      KurvState(lines: [_l(5)], storeId: 7),
      KurvState(lines: [_l(5)], storeId: 7),
    ]);
    expect(await igjen(tester, kasse, [8, 9]), isFalse);
    expect(find.text(BergenRoutes.ikkeIKurven), findsOneWidget);
    expect(find.textContaining('lagt i kurven'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });
}
