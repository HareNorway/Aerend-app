import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/aegil/suggestion_models.dart';
import 'package:aerend_customer/data/feed/feed_tab_item.dart';
import 'package:aerend_customer/data/ops/butikk_models.dart';
import 'package:aerend_customer/data/ops/favourite_products.dart';
import 'package:aerend_customer/data/ops/favourite_stores.dart';
import 'package:aerend_customer/screens/bergen/adresse/adr_ark.dart';
import 'package:aerend_customer/screens/bergen/butikk/kategori_kort.dart';
import 'package:aerend_customer/screens/bergen/butikk/kategori_modul.dart';
import 'package:aerend_customer/screens/bergen/butikk/kategori_produkt.dart';
import 'package:aerend_customer/screens/bergen/butikk/kategori_utstilling.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_header.dart';
import 'package:aerend_customer/screens/bergen/kit/delivery_line.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_post_card.dart';
import 'package:aerend_customer/screens/common/swipeAerend/swipe_aerend_dl.dart';
import 'package:aerend_customer/screens/deliveryService/home/ds_home_store_list_pojo.dart';
import 'package:aerend_customer/screens/deliveryService/storeDetail/store_detail_dl.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v3 Step 8 (customer guide §8; spec v2.2 §8.4): every store payload carries `delivery_state` (`open` ·
/// `later` · `closed` · null) from the server's `zone_delivery_state`; with `closed` every place that shows a store's
/// delivery time shows «Bare henting nå» through the one [DeliveryLine] rule, the fee hidden next to it — never
/// «39 kr · Bare henting nå». Checkout, Sporing, the address sheet and opening hours are unchanged.
void main() {
  setUpAll(() async {
    await bootstrapGlobals();
  });

  setUp(() {
    HjemHarness.soneStengt = false;
    LeveringsSone.nullstill();
  });

  const bare = 'Bare henting nå';

  void ingenGebyr() {
    expect(find.textContaining(RegExp(r'kr · Bare henting')), findsNothing);
    expect(find.textContaining(RegExp(r'Bare henting nå · .*kr')), findsNothing);
    expect(find.textContaining('Gratis · Bare henting'), findsNothing);
  }

  group('the rule (DeliveryLine)', () {
    test('«Bare henting nå» replaces the time and drops the fee; never «kr · Bare henting nå»', () {
      for (final fee in ['Levering 39 kr', 'Gratis levering', '45 kr']) {
        final d = DeliveryLine.deler(bareHenting: true, foran: ['Casa Maria'], eta: '25–35 min', fee: fee);
        expect(d, ['Casa Maria', bare]);
        expect(d.join(' · '), isNot(contains('kr')));
      }
      expect(DeliveryLine.deler(bareHenting: false, eta: '25–35 min', fee: '39 kr'), ['25–35 min', '39 kr']);
    });

    test('the address button: «Leverer til hjem · 25–35 min» → «Bare henting nå»', () {
      expect(DeliveryLine.adresseLinje(bareHenting: false, foran: 'Leverer til hjem', eta: '25–35 min'), 'Leverer til hjem · 25–35 min');
      expect(DeliveryLine.adresseLinje(bareHenting: true, foran: 'Leverer til hjem', eta: '25–35 min'), bare);
      expect(DeliveryLine.adresseLinje(bareHenting: false, foran: 'Leverer til hjem'), 'Leverer til hjem');
    });
  });

  group('every payload feeds the store\'s state', () {
    Map<String, dynamic> m(Object? state, {bool medNokkel = true}) => {'store_id': 41, if (medNokkel) 'delivery_state': state};

    void sjekk(String navn, void Function(Map<String, dynamic> json) les) {
      LeveringsSone.nullstill();
      les(m('closed'));
      expect(LeveringsSone.erStengt(41), isTrue, reason: '$navn closed');
      les(m(null, medNokkel: false));
      expect(LeveringsSone.erStengt(41), isTrue, reason: '$navn without the key leaves the state');
      les(m('later'));
      expect(LeveringsSone.erStengt(41), isFalse, reason: '$navn later: today\'s text with the later time');
      les(m('closed'));
      les(m(null));
      expect(LeveringsSone.erStengt(41), isFalse, reason: '$navn null: today\'s text');
    }

    test('store-list / search-store / store-details / hare-explore / favourites / suggestions / the gift showcase', () {
      sjekk('store-list row', (j) => StoreListItem.fromJson(j));
      sjekk('store-details', (j) => StoreDetailsPojo.fromJson(j));
      sjekk('hare-explore row', (j) => HareStoreListItems.fromJson(j));
      sjekk('favourites', (j) => FavouriteStore.fromJson(j));
      sjekk('favourite products', (j) => FavouriteProduct.fromJson({...j, 'product_id': 9}));
      sjekk('Ægil suggestion', (j) => Suggestion.fromJson(j));
      sjekk('gift showcase', (j) => KatUtstillingVare.fraJson({'product_id': 9, 'store': {'id': 41, if (j.containsKey('delivery_state')) 'delivery_state': j['delivery_state']}}));
    });

    test('the parsed models keep the state too', () {
      expect(StoreListItem.fromJson(m('closed')).deliveryState, 'closed');
      expect(FavouriteStore.fromJson(m('later')).deliveryState, 'later');
      expect(StoreDetailsPojo.fromJson(m(null)).deliveryState, isNull);
    });

    test('coverage: the address zone, not the sheet', () {
      final d = AdrDekning.fraJson({'covered': true, 'zone': {'status': 'active'}, 'stores': [{'store_id': 41, 'eta_minutes': 25}, {'store_id': 42, 'eta_minutes': 35}], 'fee_ore': 3900, 'delivery_state': 'closed'});
      expect(d.deliveryState, 'closed');
      LeveringsSone.settAdresse(d.deliveryState);
      expect(LeveringsSone.adresse.value, isTrue);
      // Unchanged: the address sheet's own line still says what reaches the address.
      expect(d.linje, '2 butikker leverer hit · 39 kr · 25–35 min');
      LeveringsSone.settAdresse(null);
      expect(LeveringsSone.adresse.value, isFalse);
    });
  });

  group('the places', () {
    Widget app(Widget child) => MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 390, child: child))));

    testWidgets('Home, the address button', (tester) async {
      await tester.pumpWidget(app(HjemHeader(address: 'Strandkaien 2', type: HjemAdrType.hjem, eta: '25–35 min', unread: 0, onAddress: () {}, onBell: () {})));
      expect(find.text('Leverer til hjem · 25–35 min'), findsOneWidget);
      LeveringsSone.settAdresse('closed');
      await tester.pump();
      expect(find.text(bare), findsOneWidget);
      expect(find.text('Strandkaien 2'), findsOneWidget, reason: 'the address below stays');
      expect(find.textContaining('25–35'), findsNothing);
    });

    testWidgets('category lists: the store module and the product cards', (tester) async {
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      const b = KatButikkVis(id: 41, navn: 'Casa Maria', sub: 'Pizza', nr: 0, eta: '25 min');
      await tester.pumpWidget(app(SingleChildScrollView(
        child: KatButikkModul(b: b, varer: const [], antall: 3, enhet: 'retter', provd: false, onTap: () {}, onLegg: (_) async => true, frakt: 'Levering 39 kr', ratingKort: '4,6'),
      )));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('25 min'), findsOneWidget);
      expect(find.text('Levering 39 kr'), findsOneWidget);
      LeveringsSone.fraServer(41, 'closed');
      await tester.pump();
      expect(find.text(bare), findsOneWidget);
      expect(find.text('25 min'), findsNothing);
      expect(find.text('Levering 39 kr'), findsNothing, reason: 'the fee is hidden next to it');
      expect(find.text('4,6'), findsOneWidget, reason: 'the rating stays');
      ingenGebyr();

      const p = KatProduktVis(id: 5, storeId: 41, navn: 'Margherita', butikk: 'Casa Maria', pris: '149 kr', nr: 0, fargeNr: 0, eta: '25 min');
      for (final hero in [true, false]) {
        // On a phone, natural height, as the grid lays them out: the hero across both columns, the small card in one.
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Align(alignment: Alignment.topLeft,
          child: SizedBox(width: hero ? 366 : 177, child: KatProduktKortNy(p: p, hero: hero, ant: 0, onTap: () {}, onLegg: () {}, onMinus: () {}, tilbud: 'Tilbud', ny: 'Ny')))))));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining('25 min'), findsNothing, reason: hero ? 'hero' : 'small card');
        expect(find.textContaining(bare), findsWidgets, reason: hero ? 'hero: «Casa Maria · Bare henting nå»' : 'small card');
        if (hero) expect(find.text('Casa Maria · $bare'), findsOneWidget);
      }
    });

    testWidgets('Explore posts: «Åpen · 25–35 min» → «Åpen · Bare henting nå»', (tester) async {
      tester.view.physicalSize = const Size(1206, 2622);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final item = FeedTabItem.fromJson({
        'id': '78', 'publisher': {'type': 'store', 'name': 'Casa Maria', 'logo_url': null}, 'store': {'id': 41, 'name': 'Casa Maria'}, 'post_type': 'nytt_i_hyllene',
        'headline': 'Margherita', 'caption': 'Fersk.', 'media': {'cloudinary_public_id': 'aerend/feed/demo/x', 'cloudinary_version': '1', 'format': 'jpg', 'width': 1200, 'height': 1500, 'resource_type': 'image'},
        'like_count': 0, 'comment_count': 0, 'is_liked': false, 'published_at': '2026-11-24T18:00:00Z',
      });
      const store = BergenStoreInfo(id: 41, name: 'Casa Maria', kind: BergenStoreKind.restaurant, deliveryMinutes: 25, deliveryChargeKr: 39);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(height: 760, child: FeedPostCard(item: item, store: store)))));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Åpen · 25–35 min'), findsOneWidget);
      LeveringsSone.fraServer(41, 'closed');
      await tester.pump();
      expect(find.text('Åpen · $bare'), findsOneWidget);
      expect(find.textContaining('25–35'), findsNothing);
      ingenGebyr();
    });

    testWidgets('the store page and the product page: DeliveryLine follows the zone', (tester) async {
      await tester.pumpWidget(app(const Column(children: [
        DeliveryLine(storeId: 41, foran: ['Åpent til 22:30'], eta: '25–35 min', fee: 'Levering 39 kr', style: TextStyle(fontSize: 10)),
        DeliveryLine(storeId: 41, foran: ['Casa Maria'], eta: '25–35 min', style: TextStyle(fontSize: 10)),
      ])));
      expect(find.text('Åpent til 22:30 · 25–35 min · Levering 39 kr'), findsOneWidget);
      LeveringsSone.fraServer(41, 'closed');
      await tester.pump();
      expect(find.text('Åpent til 22:30 · $bare'), findsOneWidget);
      expect(find.text('Casa Maria · $bare'), findsOneWidget);
      ingenGebyr();
      LeveringsSone.fraServer(41, 'open');
      await tester.pump();
      expect(find.text('Casa Maria · 25–35 min'), findsOneWidget);
    });

    testWidgets('the harness key `soneStengt` closes every store and the address button', (tester) async {
      HjemHarness.soneStengt = true;
      LeveringsSone.harness();
      expect(LeveringsSone.erStengt(9001), isTrue, reason: 'a store not seen before');
      expect(LeveringsSone.adresse.value, isTrue);
      LeveringsSone.fraServer(9001, 'open');
      expect(LeveringsSone.erStengt(9001), isTrue, reason: 'the key wins over the server');
      HjemHarness.soneStengt = false;
    });
  });

  // The places that are not pumped here (Søk's store row, Favoritter's cards and banner, the gift stores, Ægil's
  // cards, the Hjem store cards and «Se alle») read the same component; this keeps them on it, and keeps checkout,
  // Sporing, the address sheet and opening hours off it.
  group('every place of the guide §8 table reads DeliveryLine; the unchanged places do not', () {
    String src(String p) => File(p).readAsStringSync();

    test('the places', () {
      const steder = {
        'lib/screens/bergen/hjem/hjem_header.dart': 'LeveringsSone.adresse',
        'lib/screens/common/home/bergen/bergen_rails.dart': 'DeliveryLineBuilder(',
        'lib/screens/common/home/bergen/bergen_hjem_ark.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/utforsk/feed_post_card.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/butikk/kategori_modul.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/butikk/kategori_produkt.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/sok/sok_screen.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/meg/favoritter_screen.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/butikk/kategori_utstilling.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/aegil/aegil_chat.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/aegil/aegil_laer.dart': 'DeliveryLineBuilder(',
        'lib/screens/bergen/butikk/restaurant_body.dart': 'DeliveryLine.deler(',
        'lib/screens/bergen/butikk/mote_butikk_screen.dart': 'LeveringsSone.bareHenting(',
        'lib/screens/bergen/butikk/produkt_sheet.dart': 'DeliveryLine(',
      };
      steder.forEach((fil, bruk) => expect(src(fil), contains(bruk), reason: fil));
    });

    test('unchanged: checkout, Sporing, the address sheet', () {
      final filer = [
        ...Directory('lib/screens/bergen/kasse').listSync().whereType<File>(),
        ...Directory('lib/screens/bergen/sporing').listSync().whereType<File>(),
      ].map((f) => f.path).toList()
        ..add('lib/screens/bergen/adresse/adr_ark.dart');
      for (final f in filer) {
        final s = src(f);
        expect(s.contains('LeveringsSone') || s.contains('DeliveryLine'), isFalse, reason: f);
      }
    });
  });
}
