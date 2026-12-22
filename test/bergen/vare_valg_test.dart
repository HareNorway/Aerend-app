// Owner, phone test 2026-12-22:
//  • a product in a store's preview on the category page opens its product sheet right there (not the store);
//  • «+» on a product with something to choose (Gyros Bowl's «Velg Kjøtt», a size, a colour) opens the sheet
//    instead of adding it without the choice — on the store page and on the category page.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/butikk_models.dart';
import 'package:aerend_customer/data/ops/kasse_models.dart';
import 'package:aerend_customer/networking/ops/ops_butikk_api.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/networking/ops/ops_kasse_api.dart';
import 'package:aerend_customer/screens/bergen/butikk/butikk_screen.dart';
import 'package:aerend_customer/screens/bergen/butikk/kategori_screen.dart';
import 'package:aerend_customer/screens/deliveryService/home/ds_home_store_list_pojo.dart';

import '../layout/reduced_motion_harness.dart';

/// Product 2 (Gyros Bowl) has «Velg Kjøtt»; product 1 has nothing to choose.
class _Butikk extends OpsButikkApi {
  _Butikk({this.feiler = false});

  final bool feiler;
  final List<int> spurt = [];

  @override
  Future<List<StoreListItem>> storesInCategory(int categoryId) async => [_store()];
  @override
  Future<BergenStoreInfo?> store(int storeId, {String? categoryHint}) async => _restaurant();
  @override
  Future<ButikkResult<BergenProductOptions>> optionsResult(int productId) async {
    spurt.add(productId);
    if (feiler) return const ButikkResult.failed();
    if (productId != 2) return const ButikkResult.ok(BergenProductOptions());
    return const ButikkResult.ok(BergenProductOptions(groups: [
      BergenOptionGroup(
        name: 'Velg Kjøtt',
        single: true,
        max: 1,
        options: [BergenVariant(id: 1325, name: 'Svin'), BergenVariant(id: 1326, name: 'Kylling', priceDelta: 20)],
      ),
    ]));
  }
  @override
  Future<BergenProductOptions> options(int productId) async =>
      (await optionsResult(productId)).value ?? const BergenProductOptions();
  @override
  Future<BergenProductDetail?> productDetail(int productId) async => null;
  @override
  Future<ButikkResult<BergenProductDetail>> productDetailResult(int productId) async => const ButikkResult.ok(null);
}

class _Kunde extends OpsCustomerApi {
  @override
  Future<({List<Map<String, dynamic>> varer, int antall})?> butikkProdukter(int storeId) async => (
        varer: [
          {'id': 1, 'name': 'Dobbel cheeseburger', 'price_ore': 14900},
          {'id': 2, 'name': 'Gyros Bowl', 'price_ore': 14320},
        ],
        antall: 2,
      );
}

class _Kasse extends OpsKasseApi {
  @override
  Future<KurvState> cart() async => const KurvState(lines: []);
}

StoreListItem _store() => StoreListItem.fromJson({
      'store_id': 7,
      'store_name': 'Burger King',
      'store_banner': '',
      'store_products': 'Burgere · Bowls',
      'average_ratings': 4.6,
      'total_reviews': 12,
      'store_open_time': '10:00',
      'offer': '',
      'order_delivery_time': 25,
      'order_min_amount': 150,
      'store_status': 1,
      'distance': 1.2,
    });

BergenMenuItem _item(int id, String name, double price) =>
    BergenMenuItem(id: id, name: name, storeId: 7, storeName: 'Burger King', price: price, description: 'Beskrivelse');

BergenStoreInfo _restaurant() => BergenStoreInfo(
      id: 7,
      name: 'Burger King',
      kind: BergenStoreKind.restaurant,
      open: true,
      closeTime: '22:30',
      deliveryMinutes: 30,
      deliveryChargeKr: 39,
      menu: [
        BergenMenuCategory(id: 1, name: 'Burgere', items: [_item(1, 'Dobbel cheeseburger', 149), _item(2, 'Gyros Bowl', 143.2)]),
      ],
    );

void _frame(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _vent(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _ark = find.byKey(const Key('a1_butikk_produkt_sheet'));

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);
  setUp(OpsButikkApi.glemValg);

  group('trengerArk', () {
    test('a size or colour from the menu row needs the sheet without asking', () async {
      final api = _Butikk();
      expect(await api.trengerArk(1, kjent: true), isTrue);
      expect(api.spurt, isEmpty);
    });

    test('a choice group needs the sheet; the answer is remembered', () async {
      final api = _Butikk();
      expect(await api.trengerArk(2), isTrue);
      expect(await api.trengerArk(2), isTrue);
      expect(await api.trengerArk(1), isFalse);
      expect(api.spurt, [2, 1]);
    });

    test('a failed read adds as before and is not remembered', () async {
      final api = _Butikk(feiler: true);
      expect(await api.trengerArk(2), isFalse);
      expect(await api.trengerArk(2), isFalse);
      expect(api.spurt, [2, 2]);
    });
  });

  testWidgets('store page: «+» on Gyros Bowl opens its sheet', (tester) async {
    _frame(tester);
    await tester.pumpWidget(MaterialApp(
      home: ButikkScreen(storeId: 7, preloaded: _restaurant(), api: _Butikk(), customerApi: _Kunde(), kasseApi: _Kasse()),
    ));
    await _vent(tester);
    final pluss = find.byKey(const Key('a1_butikk_legg_2'));
    await tester.dragUntilVisible(pluss, find.byKey(const Key('a1_butikk_scroll')), const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(pluss);
    await _vent(tester);
    expect(_ark, findsOneWidget);
    expect(find.text('Velg Kjøtt'), findsWidgets);
  });

  group('category page', () {
    Future<void> vis(WidgetTester tester) async {
      _frame(tester);
      await tester.pumpWidget(MaterialApp(
        home: KategoriScreen(slug: 'restaurant', categoryId: 3, name: 'Restaurant', api: _Butikk(), customerApi: _Kunde()),
      ));
      await _vent(tester);
    }

    testWidgets('a product in the store preview opens its sheet over the category', (tester) async {
      await vis(tester);
      final flis = find.byKey(const ValueKey('kat-flis-apne-1'));
      expect(flis, findsOneWidget);
      await tester.tap(flis);
      await _vent(tester);
      expect(_ark, findsOneWidget);
      expect(find.byType(KategoriScreen), findsOneWidget, reason: 'still on the category page, under the sheet');
    });
  });
}
