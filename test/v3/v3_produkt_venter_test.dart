import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/butikk_models.dart';
import 'package:aerend_customer/networking/ops/ops_butikk_api.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/butikk/butikk_copy.dart';
import 'package:aerend_customer/screens/bergen/butikk/produkt_sheet.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P1-09: «Legg i kurv» tapped while the options are still loading was a
/// dead tap. Now the sheet waits for them and then runs the add (here it
/// names the required group still short, as a normal tap would).
class _SeinApi extends OpsButikkApi {
  final svar = Completer<ButikkResult<BergenProductOptions>>();

  @override
  Future<ButikkResult<BergenProductOptions>> optionsResult(int productId) => svar.future;

  @override
  Future<ButikkResult<BergenProductDetail>> productDetailResult(int productId) async =>
      const ButikkResult.ok(BergenProductDetail());
}

class _Customer extends OpsCustomerApi {}

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);

  testWidgets('a tap while options load runs once they arrive', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _SeinApi();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ProduktSheet(
            item: const BergenMenuItem(id: 9, name: 'Pita', storeId: 1, storeName: 'S', price: 100),
            api: api,
            customerApi: _Customer(),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.byKey(const Key('a1_butikk_produkt_legg')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(ButikkCopy.a1_butikk_scr_mangler('Saus')), findsNothing);

    api.svar.complete(ButikkResult.ok(BergenProductOptions.fromJson({
      'status': 1,
      'options_list': [
        {
          'name': 'Saus',
          'selection_type': 2,
          'optional_type': 1,
          'minimum': 1,
          'maximum': 2,
          'options': [
            {'id': 1, 'name': 'Hvitløk', 'amount': 0},
            {'id': 2, 'name': 'Chili', 'amount': 0},
          ],
        },
      ],
    })));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(ButikkCopy.a1_butikk_scr_mangler('Saus')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
