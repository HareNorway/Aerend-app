import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/bud_for_kjokken.dart';
import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_screen.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v3 Step 4 (spec v2.2 Annex A.1, D25; audit runs/v3/step4/AUDIT.md C2): a ready delivery reads «budet henter
/// den» only once the courier rides to the store (`courier_progress` en_route_pickup / at_pickup), never because the
/// old payload names a courier — for an order without a `dispatch` block too.

class _Customer extends OpsCustomerApi {
  _Customer(this.answer);

  final Map<String, dynamic> answer;

  @override
  Future<Map<String, dynamic>> tracking(int orderId) async => answer;

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => const [];
}

/// The old payload (snapshot_v2 off) of a ready delivery with a courier on the order, no `dispatch` (not courier_first).
Map<String, dynamic> _klar(String? progress, {bool courier = true}) => {
  'order_id': '42',
  'code': 'Æ-42K',
  'mode': 'delivery',
  'state': 'ready',
  'stage': 1,
  'stage_label': 'Tilberedes',
  'delivery_actor': 'aerend_courier',
  'finding_courier': false,
  'store': {'name': 'Bryggeloftet'},
  'courier': courier ? {'id': 9, 'first_name': 'Kari'} : null,
  'dispatch': null,
  'courier_progress': progress,
};

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);

  test('budPaa: en_route_pickup and at_pickup only', () {
    expect(BudForKjokken.budPaa({'courier_progress': 'en_route_pickup'}), isTrue);
    expect(BudForKjokken.budPaa({'courier_progress': 'at_pickup'}), isTrue);
    for (final p in ['assigned', 'none', null]) {
      expect(BudForKjokken.budPaa({'courier_progress': p, 'courier': {'first_name': 'Kari'}}), isFalse, reason: '$p');
    }
    expect(BudForKjokken.budPaa(null), isFalse);
  });

  group('Sporing, ready, a courier on the order', () {
    Future<void> sporing(WidgetTester tester, Map<String, dynamic> p) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: SporingScreen(key: UniqueKey(), orderId: 42, api: _Customer(p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('assigned (has not left): «vi finner et bud», not «budet henter den nå» (D25)', (tester) async {
      await sporing(tester, _klar('assigned'));
      expect(find.text('Maten er klar hos Bryggeloftet — vi finner et bud som henter den.'), findsWidgets);
      expect(find.textContaining('budet henter den nå'), findsNothing);
      expect(find.text('Posen står klar. Budet henter den.'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('en_route_pickup: «budet henter den nå» and the bubble «Budet henter den»', (tester) async {
      await sporing(tester, _klar('en_route_pickup'));
      expect(find.text('Maten er klar hos Bryggeloftet — budet henter den nå.'), findsWidgets);
      expect(find.text('Posen står klar. Budet henter den.'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('at_pickup without a courier object (v2 / after S4): still «budet henter den nå»', (tester) async {
      await sporing(tester, _klar('at_pickup', courier: false));
      expect(find.text('Maten er klar hos Bryggeloftet — budet henter den nå.'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
