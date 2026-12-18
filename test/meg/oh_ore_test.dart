import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/kit/butikk_bilder.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// V1-HIS-01: Ordrehistorikk shows money as the receipt does («149,50 kr»),
/// not rounded to whole kroner («150 kr»): list, month total, receipt lines,
/// Levering, Totalt and «Bestill igjen».
class _Ordrer extends OpsCustomerApi {
  _Ordrer(this.rows);

  final List<Map<String, dynamic>> rows;

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => rows;

  @override
  Future<List<Map<String, dynamic>>> pointsLedger() async => const [];
}

Map<String, dynamic> _ordre({required num sum, required List<Map<String, dynamic>> items}) => {
  'order_id': 41,
  'code': 'Æ-41',
  'store': {'id': 6, 'name': 'Holy Cow'},
  'ordered_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
  'total_pay': sum,
  'delivery_cost': 39,
  'state': 'delivered',
  'paid': true,
  'items': items,
};

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));
  tearDown(A3Services.reset);

  Future<void> open(WidgetTester t, Map<String, dynamic> ordre) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    ButikkBilder.hent = (id) async => null;
    addTearDown(ButikkBilder.reset);
    await t.pumpWidget(a3App(BestillingerScreen(api: _Ordrer([ordre]))));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> receipt(WidgetTester t) async {
    await t.tap(find.byKey(const Key('oh-ordre-41')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('oh-ordre-sheet')), findsOneWidget);
  }

  testWidgets('V1-HIS-01: an order of 149,50 kr reads «149,50 kr» in the list and on its receipt', (tester) async {
    await open(
      tester,
      _ordre(sum: 149.5, items: [
        {'product_id': 1, 'name': 'Classic', 'quantity': 2, 'unit_price': 39.9},
        {'product_id': 2, 'name': 'Classic Fries', 'quantity': 1, 'unit_price': 30.7},
      ]),
    );

    // The card and the month total; never «150 kr».
    expect(find.text('149,50 kr'), findsWidgets);
    expect(find.text('150 kr'), findsNothing);
    expect(find.textContaining('· 149,50 kr'), findsOneWidget);

    await receipt(tester);
    // Lines 2 × 39,90 and 1 × 30,70, Levering, Totalt and «Bestill igjen».
    expect(find.text('79,80 kr'), findsOneWidget);
    expect(find.text('30,70 kr'), findsOneWidget);
    expect(find.text('39 kr'), findsWidgets);
    expect(find.text('Bestill igjen · 149,50 kr'), findsOneWidget);
    expect(find.text('80 kr'), findsNothing);
    expect(find.text('31 kr'), findsNothing);
    expect(find.text('150 kr'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('V1-HIS-01: thousands keep the space and the øre: «1 249,50 kr»', (tester) async {
    await open(
      tester,
      _ordre(sum: 1249.5, items: [
        {'product_id': 1, 'name': 'Familiemeny', 'quantity': 1, 'unit_price': 1210.5},
      ]),
    );
    expect(find.text('1 249,50 kr'), findsWidgets);
    expect(find.text('1 250 kr'), findsNothing);

    await receipt(tester);
    expect(find.text('1 210,50 kr'), findsOneWidget);
    expect(find.text('Bestill igjen · 1 249,50 kr'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}
