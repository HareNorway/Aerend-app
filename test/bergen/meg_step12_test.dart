import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/butikk_models.dart';
import 'package:aerend_customer/data/ops/favourite_products.dart';
import 'package:aerend_customer/data/ops/favourite_stores.dart';
import 'package:aerend_customer/data/points/points_models.dart';
import 'package:aerend_customer/data/points/points_rules.dart';
import 'package:aerend_customer/networking/feed/feed_repo.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/data/points/league_models.dart';
import 'package:aerend_customer/screens/bergen/poeng/poeng_copy.dart';
import 'package:aerend_customer/screens/bergen/kit/butikk_bilder.dart';
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';
import 'package:aerend_customer/screens/bergen/meg/favoritter_screen.dart';
import 'package:aerend_customer/screens/bergen/kasse/kasse_sheets.dart' show kBetApple, kBetGoogle, kBetKort, kBetVipps, kPrefBetaling, kasseValgtBetaling;
import 'package:aerend_customer/screens/bergen/meg/konto_screen.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_copy_a4.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_sheets.dart';
import 'package:aerend_customer/screens/bergen/poeng/aegil_velger_screen.dart';
import 'package:aerend_customer/data/points/velger_api.dart';
import 'package:aerend_customer/screens/bergen/poeng/liga_screen.dart';
import 'package:aerend_customer/screens/bergen/poeng/opprykk_screen.dart';
import 'package:aerend_customer/screens/bergen/poeng/premiehylla_screen.dart';
import 'package:aerend_customer/screens/common/manageAddress/manage_address_dl.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';
import 'package:aerend_customer/ui/kit/ae_haptic.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// Launch UI Step 12 — Meg and the points screens: Premiehylla, Ægil velger,
/// Bergen-ligaen, Opprykk, Ordrehistorikk, Favoritter and Konto render from
/// the API models, and their actions reach the API.
/// «Nytt fra Ærend» on the feed (Step 9), without a network.
class _FakeAerend extends FeedRepo {
  _FakeAerend({this.following = false, this.fail = false});

  bool following;
  final bool fail;
  final List<bool> sets = [];

  @override
  Future<bool> fetchAerendFollow() async => following;

  @override
  Future<bool> setAerendFollow(bool on) async {
    sets.add(on);
    if (fail) throw StateError('offline');
    return following = on;
  }
}

class _FakeOrders extends OpsCustomerApi {
  _FakeOrders({this.rows = const [], this.ledger = const []});

  final List<Map<String, dynamic>> rows;
  final List<Map<String, dynamic>> ledger;

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => rows;

  @override
  Future<List<Map<String, dynamic>>> pointsLedger() async => ledger;
}

class _FakeFavs extends OpsCustomerApi {
  final Set<int> server = {5, 6};
  final List<String> calls = [];

  @override
  Future<Map<String, dynamic>?> favourites() async => {
    'status': 1,
    'store_ids': server.toList(),
    'total': server.length,
    'stores': [
      {'store_id': 5, 'name': 'Trattoria Del Napoli', 'address': 'Nøstegaten 51', 'eta_minutes': 15, 'open': true},
      {'store_id': 6, 'name': 'Nordnes Fisk', 'address': 'Nordnes', 'eta_minutes': 25, 'open': false, 'rating': 4.6},
    ].where((s) => server.contains(s['store_id'])).toList(),
  };

  @override
  Future<Map<String, dynamic>?> setFavourite(int storeId, bool favourite) async {
    calls.add('${favourite ? '+' : '-'}$storeId');
    favourite ? server.add(storeId) : server.remove(storeId);
    return {'status': 1, 'store_id': storeId, 'is_favourite': favourite, 'total': server.length};
  }

  final Set<int> produkter = {1, 2};

  @override
  Future<Map<String, dynamic>?> favouriteProducts() async => {
    'status': 1,
    'product_ids': produkter.toList(),
    'total': produkter.length,
    'products': [
      {'product_id': 1, 'name': 'Margherita', 'price_ore': 18900, 'store_id': 5, 'store_name': 'Trattoria Del Napoli', 'eta_minutes': 15, 'open': true},
      {'product_id': 2, 'name': 'Fiskesuppe', 'price_ore': 5900, 'store_id': 6, 'store_name': 'Nordnes Fisk', 'eta_minutes': 25, 'open': false},
    ].where((p) => produkter.contains(p['product_id'])).toList(),
  };

  @override
  Future<Map<String, dynamic>?> setFavouriteProduct(int productId, bool favourite) async {
    calls.add('${favourite ? '+' : '-'}p$productId');
    favourite ? produkter.add(productId) : produkter.remove(productId);
    return {'status': 1, 'product_id': productId, 'is_favourite': favourite};
  }
}

const _regler = PointsRules(
  kjopPer10kr: 1,
  firstOrderBonus: 0,
  referrer: 0,
  referee: 0,
  signupBonus: 0,
  signupEnabled: false,
  fiskePerCatch: 0,
  configVersion: '1',
);

Map<String, dynamic> _ordre(int id, String state, {String butikk = 'Holy Cow', int storeId = 6, num sum = 248, bool paid = true}) => {
  'order_id': id,
  'code': 'Æ-$id',
  'store': {'id': storeId, 'name': butikk},
  'ordered_at': DateTime.now().subtract(Duration(days: id)).toIso8601String(),
  'total_pay': sum,
  'delivery_cost': 39,
  'state': state,
  'paid': paid,
  'items': [
    {'product_id': 1, 'name': 'Classic', 'quantity': 1},
    {'product_id': 2, 'name': 'Classic Fries', 'quantity': 1},
  ],
};

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));
  tearDown(() {
    A3Services.reset();
    FavouriteStores.instance.reset();
  });

  // A 390-wide surface: LfFrame draws the design at 1:1.
  void phone(WidgetTester t, {double h = 2600}) {
    t.view.physicalSize = Size(390, h);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Premiehylla: points, Nivå, goal, Mine premier, the shelf, velger, locked — and Hent claims', (tester) async {
    phone(tester, h: 3200);
    final api = FakePointsApi();
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: api)));
    await settle(tester);

    expect(find.byKey(const Key('hylla-poeng')), findsOneWidget);
    expect(find.text('Premiehylla'), findsOneWidget);
    expect(find.byKey(const Key('hylla-nivaa')), findsOneWidget);
    expect(find.byKey(const Key('hylla-maal')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_hylla_mine), findsOneWidget);
    expect(find.byKey(const Key('hylla-mine')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_hylla_aapent('Fløyen')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_hylla_klare(1)), findsOneWidget);
    for (final id in [7, 8, 9]) {
      expect(find.byKey(Key('hylla-premie-$id')), findsOneWidget, reason: '$id');
    }
    expect(find.byKey(const Key('hylla-velger')), findsOneWidget);
    expect(find.byKey(const Key('hylla-laast-20')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_hylla_laast('Ulriken')), findsOneWidget);

    // The affordable prize: Hent opens the krev sheet; its CTA claims.
    await tester.ensureVisible(find.byKey(const Key('hylla-premie-7')));
    await tester.pump(const Duration(seconds: 2)); // the cards' entrance
    await tester.tap(find.descendant(of: find.byKey(const Key('hylla-premie-7')), matching: find.text(A4MegCopy.a4_hylla_hent)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('hylla-krev-sheet')), findsOneWidget);
    // Points plan Step 3: hold-to-claim (900 ms), then the celebration.
    await tester.ensureVisible(find.byKey(const Key('hylla-krev-cta')));
    await tester.pump(const Duration(milliseconds: 300));
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('hylla-krev-cta'))));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.calls, contains('claim:7'));
    expect(find.text(A4MegCopy.a4_hylla_fest_tittel), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Premiehylla: a prize out of reach is set as the goal', (tester) async {
    phone(tester, h: 3200);
    final api = FakePointsApi();
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: api)));
    await settle(tester);

    await tester.ensureVisible(find.byKey(const Key('hylla-premie-8')));
    await tester.pump(const Duration(seconds: 2)); // the cards' entrance
    // Fløibanen (900) is the goal already: its key says so and nothing is sent.
    expect(find.descendant(of: find.byKey(const Key('hylla-premie-8')), matching: find.text(A4MegCopy.a4_hylla_er_maal_kn)), findsOneWidget);
    await tester.tap(find.descendant(of: find.byKey(const Key('hylla-premie-8')), matching: find.text(A4MegCopy.a4_hylla_er_maal_kn)));
    await settle(tester);
    expect(api.calls.where((c) => c.startsWith('goal:')), isEmpty);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Ægil velger: the boat, then the server choice with its value and Hent', (tester) async {
    phone(tester, h: 900);
    final velger = _FakeVelger();
    await tester.pumpWidget(a3App(AegilVelgerScreen(api: FakePointsApi(), velger: velger)));
    await settle(tester);
    // Points plan Step 13: the choice is made on the server (points/velger/start).
    expect(velger.calls, contains('start'));
    expect(find.byKey(const Key('velger-premie')), findsNothing);

    await tester.pump(const Duration(milliseconds: 2100));
    expect(find.byKey(const Key('velger-hopp')), findsOneWidget);
    await tester.tap(find.byKey(const Key('velger-hopp')));
    await settle(tester);

    expect(find.byKey(const Key('velger-premie')), findsOneWidget);
    expect(find.text('Fiskesuppe for to'), findsOneWidget);
    expect(find.text('Verdi 360 kr'), findsOneWidget);
    await tester.tap(find.byKey(const Key('velger-hent')));
    await settle(tester);
    expect(velger.calls, contains('accept:5'));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Bergen-ligaen: place, days left, the table with your row, prizes; no filter; leaving asks first', (tester) async {
    phone(tester, h: 2000);
    final api = FakePointsApi();
    await tester.pumpWidget(a3App(LigaScreen(api: api)));
    await settle(tester);

    expect(find.byKey(const Key('liga-plass')), findsOneWidget);
    expect(find.byKey(const Key('liga-dager')), findsOneWidget);
    expect(find.text(A3PoengCopy.a3_poeng_liga_topp3), findsOneWidget);
    expect(find.byKey(const Key('liga-tabell')), findsOneWidget);
    expect(find.byKey(const Key('liga-rad-1')), findsOneWidget);
    expect(find.text('1 000'), findsOneWidget);
    // Your own row under the top list (14th), and no «Hele Bergen / Din bydel».
    expect(find.byKey(const Key('liga-rad-14')), findsOneWidget);
    expect(find.text('320'), findsOneWidget);
    expect(find.text('Din bydel'), findsNothing);
    expect(find.byKey(const Key('liga-premier')), findsOneWidget);
    // You climb to your place; the one above (13th) is not in the top list,
    // so no bubble.
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('liga-deg')), findsOneWidget);
    expect(find.text(A3PoengCopy.a3_poeng_liga_deg), findsOneWidget);
    expect(find.byKey(const Key('liga-boble')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('liga-bli-av')));
    await tester.tap(find.byKey(const Key('liga-bli-av')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('liga-av-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('liga-av-cta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.calls, contains('optin:false'));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Bergen-ligaen: in at 3rd, the bubble counts the points to 2nd', (tester) async {
    phone(tester, h: 2000);
    final api = FakePointsApi(
      leagueValue: const League(
        month: '2026-10',
        optedIn: true,
        participants: 4,
        top: [
          LeagueStanding(rank: 1, userId: 100, points: 1000, name: 'Kari'),
          LeagueStanding(rank: 2, userId: 101, points: 900, name: 'Jonas'),
          LeagueStanding(rank: 3, userId: 999, points: 820, name: 'Deg'),
          LeagueStanding(rank: 4, userId: 102, points: 700, name: 'Mette'),
        ],
        own: LeagueStanding(rank: 3, userId: 999, points: 820, name: 'Deg'),
        displayName: 'Didrik M.',
      ),
    );
    await tester.pumpWidget(a3App(LigaScreen(api: api)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));

    expect(find.text(A3PoengCopy.a3_poeng_liga_min_plass(3, 'Didrik M.')), findsOneWidget);
    expect(find.byKey(const Key('liga-boble')), findsOneWidget);
    expect(find.text(A3PoengCopy.a3_poeng_liga_til_plass(80, 2)), findsOneWidget);
    // Your dot is not drawn twice: the climbers are the other three.
    expect(find.byKey(const Key('liga-klatrer-3')), findsNothing);
    expect(find.byKey(const Key('liga-klatrer-2')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  // V2-LIGA-01: an unranked member (employee) with nobody ranked stood on the summit as «1».
  testWidgets('Bergen-ligaen: an unranked member shows «–», not «1», when nobody is ranked', (tester) async {
    phone(tester, h: 2000);
    final api = FakePointsApi(
      leagueValue: const League(
        month: '2026-12',
        optedIn: true,
        participants: 0,
        own: LeagueStanding(rank: 0, userId: 999, points: 557, name: 'Deg', employee: true),
        visibility: 'skjult',
      ),
    );
    await tester.pumpWidget(a3App(LigaScreen(api: api)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(A3PoengCopy.a3_poeng_liga_ansatt), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('liga-deg')), matching: find.text('–')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('liga-deg')), matching: find.text('1')), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Bergen-ligaen: not in, «Du?» at the foot and «Bli med» opens the dark name sheet', (tester) async {
    phone(tester, h: 2000);
    final api = FakePointsApi(
      leagueValue: const League(
        month: '2026-10',
        participants: 2,
        top: [
          LeagueStanding(rank: 1, userId: 100, points: 1000, name: 'Kari'),
          LeagueStanding(rank: 2, userId: 101, points: 900, name: 'Jonas'),
        ],
      ),
    );
    await tester.pumpWidget(a3App(LigaScreen(api: api)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));

    expect(find.text(A3PoengCopy.a3_poeng_liga_ute), findsOneWidget);
    expect(find.text(A3PoengCopy.a3_poeng_liga_du), findsOneWidget);
    // «Du ville vært nr. N · Med poengene du alt har» is left out: joining
    // starts the month at 0 points.
    expect(find.textContaining('Du ville vært'), findsNothing);
    await tester.tap(find.byKey(const Key('liga-bli-med')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('meg-liga-navn-sheet')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_meg_liga_bli_title), findsWidgets);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Opprykk: the medal, the gift and the shelf line', (tester) async {
    phone(tester, h: 900);
    final api = FakePointsApi(balanceValue: const PointsBalance(available: 900, tier: 1, tierName: 'Fløyen'));
    await tester.pumpWidget(a3App(OpprykkScreen(tierName: 'Fløyen', giftName: 'Gratis levering', api: api)));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));

    expect(find.byKey(const Key('opprykk-tittel')), findsOneWidget);
    expect(find.text('Du er på Fløyen.'), findsOneWidget);
    expect(find.byKey(const Key('opprykk-gave')), findsOneWidget);
    expect(find.text('Gratis levering'), findsOneWidget);
    expect(find.byKey(const Key('opprykk-hylla')), findsOneWidget);
    expect(find.byKey(const Key('opprykk-ferdig')), findsOneWidget);
  });

  testWidgets('Ordrehistorikk: Dine faste, months, status, and an order opens its receipt', (tester) async {
    phone(tester, h: 2400);
    final api = _FakeOrders(
      rows: [
        _ordre(41, 'delivered'),
        _ordre(40, 'cancelled', butikk: 'Torgboden', storeId: 9, sum: 486),
      ],
      ledger: [
        {'ref_type': 'order', 'ref_id': '41', 'amount': 13},
      ],
    );
    final hentet = <int>[];
    ButikkBilder.hent = (id) async {
      hentet.add(id);
      return id == 6 ? const BergenStoreInfo(id: 6, name: 'Holy Cow', kind: BergenStoreKind.restaurant, logoUrl: 'http://x/logo.png') : null;
    };
    addTearDown(ButikkBilder.reset);
    await tester.pumpWidget(a3App(BestillingerScreen(api: api)));
    await settle(tester);

    expect(find.text(OhCopy.tittel), findsOneWidget);
    expect(find.text(OhCopy.under(2, 13)), findsOneWidget);
    expect(find.text('2 bestillinger · 13 Ærend Poeng opptjent'), findsOneWidget);
    expect(find.byKey(const Key('oh-dine-faste')), findsOneWidget);
    expect(find.byKey(const Key('oh-faste')), findsOneWidget);
    expect(find.byKey(const Key('oh-fast-6')), findsOneWidget);
    expect(find.byKey(const Key('oh-ordre-41')), findsOneWidget);
    expect(find.text('+13 poeng'), findsOneWidget);
    expect(find.text(OhCopy.antVarer(2)), findsWidgets);
    expect(find.text(OhCopy.levert), findsOneWidget);
    expect(find.text(OhCopy.avbestilt), findsOneWidget);
    // One lookup per store for the logos.
    expect(hentet.toSet(), {6, 9});

    await tester.tap(find.byKey(const Key('oh-ordre-41')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('oh-ordre-sheet')), findsOneWidget);
    expect(find.text(OhCopy.arkLinje), findsOneWidget);
    expect(find.text(OhCopy.kvittering), findsOneWidget);
    expect(find.text(OhCopy.antFra(2, 'Holy Cow')), findsOneWidget);
    expect(find.text(OhCopy.betalt), findsOneWidget);
    expect(find.text('+13'), findsOneWidget);
    expect(find.text(OhCopy.kronerNavn), findsOneWidget);
    expect(find.byKey(const Key('oh-ordre-igjen')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Favoritter: tabs, a card per store with Sist bestilt, un-heart with Angre, then the empty state', (tester) async {
    phone(tester, h: 2400);
    final api = _FakeFavs();
    FavouriteStores.instance.reset(api: api);
    FavouriteProducts.instance.reset(api: api);
    A3Services.rules = () async => _regler;
    FavoritterScreen.butikkInfo = (id) async => BergenStoreInfo(
      id: id,
      name: id == 5 ? 'Trattoria Del Napoli' : 'Nordnes Fisk',
      kind: BergenStoreKind.restaurant,
      categoryName: id == 5 ? 'Italiensk' : 'Sjømat',
      open: id == 5,
      deliveryMinutes: id == 5 ? 15 : 25,
      deliveryChargeKr: id == 5 ? 39 : 0,
    );
    FavoritterScreen.ordrer = () async => [
      {
        ..._ordre(3, 'delivered', butikk: 'Trattoria Del Napoli', storeId: 5),
        'items': [
          {'product_id': 1, 'name': 'Margherita', 'quantity': 1, 'unit_price': 189},
          {'product_id': 2, 'name': 'Tiramisu', 'quantity': 1, 'unit_price': 59},
        ],
      },
      _ordre(4, 'cancelled', butikk: 'Trattoria Del Napoli', storeId: 5),
    ];
    addTearDown(FavoritterScreen.reset);
    addTearDown(FavouriteProducts.instance.reset);
    await tester.pumpWidget(a3App(const FavoritterScreen()));
    await settle(tester);

    expect(find.text(FavTekst.butikker), findsOneWidget);
    expect(find.byKey(const Key('fav-store-5')), findsOneWidget);
    expect(find.byKey(const Key('fav-store-6')), findsOneWidget);
    expect(find.text('Trattoria Del Napoli'), findsOneWidget);
    expect(find.text('Italiensk · Nøstegaten 51'), findsOneWidget);
    expect(find.text(FavTekst.aapenMin(15)), findsOneWidget);
    expect(find.text(FavTekst.stengt), findsOneWidget);
    expect(find.text(FavTekst.levering(39)), findsOneWidget);
    expect(find.text(FavTekst.gratisLevering), findsOneWidget);
    expect(find.text('Margherita, Tiramisu'), findsOneWidget);
    expect(find.text(FavTekst.bestillIgjen(248)), findsOneWidget);
    expect(find.text('+24'), findsOneWidget); // 248 kr × 1 per 10 kr
    expect(find.byKey(const Key('fav-ofte-5-1')), findsOneWidget);
    expect(find.byKey(const Key('fav-igjen-6')), findsNothing); // no order there

    await tester.tap(find.byKey(const Key('fav-fjern-5')));
    await settle(tester);
    expect(api.calls, contains('-5'));
    expect(find.byKey(const Key('fav-store-5')), findsNothing);
    expect(find.text(FavTekst.fjernet('Trattoria Del Napoli')), findsOneWidget);
    await tester.tap(find.byKey(const Key('bergen-toast-angre')));
    await settle(tester);
    expect(api.calls, contains('+5'));
    expect(find.byKey(const Key('fav-store-5')), findsOneWidget);

    await tester.tap(find.byKey(const Key('fav-fjern-5')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('fav-fjern-6')));
    await settle(tester);
    expect(find.byKey(const Key('fav-butikker-tom')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Favoritter › Produkter: the summary, a card per product, un-heart, then the empty state', (tester) async {
    phone(tester, h: 1600);
    final api = _FakeFavs();
    FavouriteStores.instance.reset(api: api);
    FavouriteProducts.instance.reset(api: api);
    A3Services.rules = () async => _regler;
    FavoritterScreen.butikkInfo = (id) async => null;
    FavoritterScreen.ordrer = () async => [];
    addTearDown(FavoritterScreen.reset);
    addTearDown(FavouriteProducts.instance.reset);
    await tester.pumpWidget(a3App(const FavoritterScreen(fane: 'produkter')));
    await settle(tester);

    expect(find.text(FavTekst.antallProdukter(2)), findsOneWidget);
    expect(find.text(FavTekst.altSammen('248 kr', 2)), findsOneWidget);
    expect(find.byKey(const Key('fav-produkt-1')), findsOneWidget);
    expect(find.text('Margherita'), findsOneWidget);
    expect(find.text('189 kr'), findsOneWidget);
    expect(find.text('+18'), findsOneWidget);
    expect(find.byKey(const Key('fav-legg-2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('fav-fjern-p1')));
    await settle(tester);
    expect(api.calls, contains('-p1'));
    expect(find.byKey(const Key('fav-produkt-1')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.byKey(const Key('fav-fjern-p2')));
    await settle(tester);
    expect(find.byKey(const Key('fav-produkter-tom')), findsOneWidget);

    await tester.tap(find.byKey(const Key('fav-fane-butikker')));
    await settle(tester);
    expect(find.byKey(const Key('fav-store-5')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Konto: name chip, addresses as radios, Vipps number, cards, switches and Logg ut', (tester) async {
    phone(tester, h: 1400);
    A3Services.addressList = () async => [
      AddressListItem.fromJson({'address_id': 1, 'type': 'home', 'address': 'Nygårdsgaten 5', 'flat_no': '3. etasje', 'landmark': 'Ring på hos Kari', 'lat': '60.38', 'long': '5.33'}),
      AddressListItem.fromJson({'address_id': 2, 'type': 'work', 'address': 'Solheimsgaten 7, N/A', 'flat_no': 'N/A', 'landmark': 'N/A', 'lat': '60.37', 'long': '5.34'}),
    ];
    A3Services.cards = () async => ['Visa •• 4412'];
    await tester.pumpWidget(a3App(KontoScreen(feedRepo: _FakeAerend())));
    await settle(tester);

    expect(find.text('Kari · Vipps-verifisert'), findsOneWidget);
    // V2-KON-06: the title on the Torg scene is white (the design's dark ink sank into the water).
    expect(tester.widget<Text>(find.byKey(const Key('torg-tittel'))).style?.color, Colors.white);
    expect(find.text('Hjem · Nygårdsgaten 5, 3. etasje'), findsOneWidget);
    expect(find.text('Ring på hos Kari'), findsOneWidget);
    expect(find.text('Jobb · Solheimsgaten 7'), findsOneWidget);
    expect(find.text('N/A'), findsNothing);
    // The saved phone (41234567) is not printed after Vipps.
    expect(find.text('Vipps'), findsOneWidget);
    expect(find.textContaining('412 34 567'), findsNothing);
    expect(find.text('Visa •• 4412'), findsOneWidget);
    // V2-KON-01: the wallet row is Apple Pay on iOS, Google Pay on Android (the test platform).
    expect(find.text(defaultTargetPlatform == TargetPlatform.iOS ? 'Apple Pay' : 'Google Pay'), findsOneWidget);
    expect(find.byKey(const Key('konto-logg-ut')), findsOneWidget);

    // A radio makes the address the delivery address.
    await tester.tap(find.byKey(const Key('konto-adresse-2')));
    await settle(tester);
    expect(prefGetInt(prefNewDeliveryAddressId), 2);

    expect(A3Services.reducedMotion.value, isFalse);
    await tester.tap(find.byKey(const Key('konto-rolig')));
    await settle(tester);
    expect(A3Services.reducedMotion.value, isTrue);

    // V2-KON-01: the payment rows pick the method Kassen uses (they did nothing before).
    await prefSetInt(kPrefBetaling, 0);
    expect(kasseValgtBetaling(), kBetVipps, reason: 'nothing chosen yet = Vipps');
    await tester.ensureVisible(find.byKey(const Key('konto-bet-wallet')));
    await tester.tap(find.byKey(const Key('konto-bet-wallet')));
    await settle(tester);
    expect(prefGetInt(kPrefBetaling), defaultTargetPlatform == TargetPlatform.iOS ? kBetApple : kBetGoogle);
    await tester.tap(find.text('Visa •• 4412'));
    await settle(tester);
    expect(prefGetInt(kPrefBetaling), kBetKort);
    await tester.tap(find.byKey(const Key('konto-bet-vipps')));
    await settle(tester);
    expect(kasseValgtBetaling(), kBetVipps);
  });

  testWidgets('Konto «Nytt fra Ærend» follows the feed, and a failed save is put back (Step 9)', (tester) async {
    phone(tester, h: 1400);
    A3Services.addressList = () async => [];
    A3Services.cards = () async => [];
    final feed = _FakeAerend(following: true);
    await tester.pumpWidget(a3App(KontoScreen(feedRepo: feed)));
    await settle(tester);

    expect(find.text('Nytt fra Ærend'), findsOneWidget);
    bool on() => tester.widget<Semantics>(find.descendant(of: find.byKey(const Key('konto-aerend-switch')), matching: find.byType(Semantics)).first).properties.toggled ?? false;
    expect(on(), isTrue, reason: 'read from the feed');

    await tester.tap(find.byKey(const Key('konto-aerend')));
    await settle(tester);
    expect(feed.sets, [false]);
    expect(on(), isFalse);

    final failing = _FakeAerend(fail: true);
    await tester.pumpWidget(a3App(KontoScreen(key: UniqueKey(), feedRepo: failing)));
    await settle(tester);
    await tester.tap(find.byKey(const Key('konto-aerend')));
    await settle(tester);
    expect(failing.sets, [true]);
    expect(on(), isFalse, reason: 'put back when the feed says no');
  });

  testWidgets('V2-NET-04: Konto says «Fikk ikke hentet adressene / kortene» when the lists fail (not only «Legg til»), and the row retries', (tester) async {
    phone(tester, h: 1400);
    var nede = true;
    A3Services.addressList = () async => nede ? throw Exception('POST address-list: 500') : [AddressListItem.fromJson({'address_id': 1, 'type': 'home', 'address': 'Torggaten 9', 'lat': '60.39', 'long': '5.32'})];
    A3Services.cards = () async => nede ? throw Exception('POST card-list: 500') : <String>[];
    await tester.pumpWidget(a3App(KontoScreen(feedRepo: _FakeAerend())));
    await settle(tester);

    expect(find.byKey(const Key('v2_konto_adr_feil')), findsOneWidget);
    expect(find.text('Fikk ikke hentet adressene'), findsOneWidget);
    expect(find.byKey(const Key('konto-legg-adresse')), findsOneWidget, reason: 'adding an address still works');
    expect(find.byKey(const Key('v2_konto_kort_feil')), findsOneWidget);
    expect(find.byKey(const Key('konto-kort')), findsNothing, reason: '«Legg til kort» would say there are none');

    nede = false;
    await tester.tap(find.byKey(const Key('v2_konto_adr_feil')));
    await settle(tester);
    expect(find.byKey(const Key('v2_konto_adr_feil')), findsNothing);
    expect(find.byKey(const Key('konto-adresse-1')), findsOneWidget);
    expect(find.byKey(const Key('v2_konto_kort_feil')), findsNothing);
    expect(find.byKey(const Key('konto-kort')), findsOneWidget, reason: 'an empty answer is «no cards»');
  });

  testWidgets('Konto «Slett konto» (V2-KON-02): a dark sheet; a failed delete keeps it with a toast, one tap = one call', (tester) async {
    phone(tester, h: 2000);
    A3Services.addressList = () async => [];
    A3Services.cards = () async => [];
    var kall = 0;
    final svar = Completer<bool>();
    await tester.pumpWidget(a3App(KontoScreen(feedRepo: _FakeAerend(), slettKonto: () {
      kall++;
      return svar.future;
    })));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('konto-slett')));
    await tester.tap(find.byKey(const Key('konto-slett')));
    await settle(tester);
    expect(find.text('Slette kontoen?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('konto-slett-cta')));
    await tester.pump();
    expect(find.text('Sletter …'), findsOneWidget);
    await tester.tap(find.byKey(const Key('konto-slett-cta')));
    await tester.pump();
    expect(kall, 1, reason: 'a second tap while it waits sends nothing');
    svar.complete(false);
    await settle(tester);
    expect(find.text('Slette kontoen?'), findsOneWidget, reason: 'the sheet stays when the server said no');
    expect(find.text('Fikk ikke slettet kontoen. Prøv igjen.'), findsOneWidget);
    expect(find.text('Slett konto'), findsWidgets);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Konto «Varsler om krysningen» off takes the lock-screen card away and keeps it off (v3 T1 NTF-07)', (tester) async {
    A3Services.addressList = () async => [];
    A3Services.cards = () async => [];
    await prefSetBool(kPrefA3KrysningAv, false);
    final borte = <int>[];
    var alle = 0;
    NtfLiveCard.reset();
    NtfLiveCard.show = (id, v) async {};
    NtfLiveCard.cancel = (id) async => borte.add(id);
    NtfLiveCard.cancelAll = () async => alle++;
    addTearDown(NtfLiveCard.reset);
    await NtfLiveCard.apply(412, const <String, dynamic>{'live': true, 'state': 'accepted', 'stage': 1});
    expect(NtfLiveCard.isShown(412), isTrue);

    await tester.pumpWidget(a3App(KontoScreen(feedRepo: _FakeAerend())));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('konto-krysning')));
    await tester.tap(find.byKey(const Key('konto-krysning')));
    await settle(tester);
    expect(prefGetBool(kPrefA3KrysningAv), isTrue);
    expect(NtfLiveCard.av, isTrue);
    expect(borte, <int>[NtfLiveCard.idFor(412)]);
    expect(alle, 1);
    expect(await NtfLiveCard.apply(412, const <String, dynamic>{'live': true, 'state': 'accepted', 'stage': 1}), isFalse);

    await tester.tap(find.byKey(const Key('konto-krysning')));
    await settle(tester);
    expect(NtfLiveCard.av, isFalse);
    expect(await NtfLiveCard.apply(412, const <String, dynamic>{'live': true, 'state': 'accepted', 'stage': 1}), isTrue);
  });

  testWidgets('Konto → «Vibrasjon» (Kunde Glatt D5): on by default, the switch saves ae_vibrasjon and silences the app', (tester) async {
    A3Services.addressList = () async => [];
    A3Services.cards = () async => [];
    await tester.pumpWidget(a3App(KontoScreen(feedRepo: _FakeAerend())));
    await settle(tester);
    expect(find.text('Vibrasjon'), findsOneWidget);
    expect(find.text('Små vibrasjoner når du trykker'), findsOneWidget);
    bool on() => tester.widget<Semantics>(find.descendant(of: find.byKey(const Key('konto-vibrasjon-switch')), matching: find.byType(Semantics)).first).properties.toggled ?? false;
    expect(on(), isTrue);
    expect(AeHaptikk.vibrasjon, isTrue);
    await tester.ensureVisible(find.byKey(const Key('konto-vibrasjon')));
    await tester.tap(find.byKey(const Key('konto-vibrasjon')));
    await settle(tester);
    expect(on(), isFalse);
    expect(AeHaptikk.vibrasjon, isFalse);
    await tester.tap(find.byKey(const Key('konto-vibrasjon')));
    await settle(tester);
    expect(AeHaptikk.vibrasjon, isTrue);
  });

  testWidgets('Meg → Betaling: Vipps shows the standard line, not the saved phone', (tester) async {
    await tester.pumpWidget(a3App(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => MegSheets.betaling(context, cards: const [], onManage: () {}),
          child: const Text('åpne'),
        ),
      ),
    )));
    await tester.tap(find.text('åpne'));
    await settle(tester);

    expect(find.byKey(const Key('meg-betaling-sheet')), findsOneWidget);
    expect(find.text(A4MegCopy.a4_meg_betaling_standard), findsOneWidget);
    expect(find.textContaining('••'), findsNothing, reason: 'no digits of 41234567 under Vipps');
  });
}

class _FakeVelger extends VelgerApi {
  final List<String> calls = [];

  @override
  Future<({Map<String, dynamic>? offer, String? error})> start() async {
    calls.add('start');
    return (offer: <String, dynamic>{'id': 5, 'premie': {'id': 9, 'name': 'Fiskesuppe for to', 'partner': 'Nordnes Fisk', 'retail_value_kr': 360}, 'points': 300}, error: null);
  }

  @override
  Future<String?> accept(int id) async {
    calls.add('accept:$id');
    return null;
  }
}
