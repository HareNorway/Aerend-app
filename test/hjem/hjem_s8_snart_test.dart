import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/common/home/bergen/bergen_home.dart';
import 'package:aerend_customer/screens/common/swipeAerend/swipe_aerend_dl.dart';

import '../layout/reduced_motion_harness.dart';

/// UI Polish V1 Step 8: the «kommer snart» / sample spots on Hjem.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  SwipeCardModel kort(int id, String navn, String butikk) => SwipeCardModel.fromJson({
    'product_id': id,
    'product_name': navn,
    'store_id': 95,
    'store_name': butikk,
    'amount': 129.5,
    'original_amount': 129.5,
    'discount_amount': 0,
    'discount_percent': 0,
    'description': '',
    'service_radius': 5,
    'distance': 1.2,
  });

  test('V1-S8-02 no swipe feed: no floats on the water, never the design\'s sample shops', () {
    final f = BergenHome.floatsFor(const []);

    expect(f, isEmpty);
    expect(f.where((e) => e.store == 'Torgboden' || e.storeId == 0), isEmpty);
  });

  test('V1-S8-02 the floats are the swipe feed\'s own products (first three)', () {
    final f = BergenHome.floatsFor([for (var i = 1; i <= 4; i++) kort(i, 'Rett $i', 'Red Sun (Test)')]);

    expect(f.map((e) => e.productId), [1, 2, 3]);
    expect(f.every((e) => e.storeId == 95 && e.store == 'Red Sun (Test)'), isTrue);
  });

  test('V1-S8-02 the harness key demoFloats still draws the design\'s three', () {
    expect(BergenHome.floatsFor(const [], demo: true).map((e) => e.id), ['b1', 'b3', 'b2']);
  });

  test('V1-S8-03 a failed «Varsle meg» says it did not save, not «Kommer snart til Vågen»', () {
    final src = File('lib/screens/common/home/bergen/bergen_home.dart').readAsStringSync();
    final start = src.indexOf('Future<bool> _settSnart(');
    final kropp = src.substring(start, src.indexOf('\n  }\n', start));

    expect(kropp.contains('BergenCopy.comingSoon'), isFalse);
    expect(kropp.contains('BergenRoutes.ikkeLagret'), isTrue);
  });
}
