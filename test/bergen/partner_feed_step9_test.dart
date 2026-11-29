import 'dart:convert';
import 'dart:typed_data';

import 'package:aerend_customer/data/feed/feed_offer.dart';
import 'package:aerend_customer/data/feed/feed_post.dart';
import 'package:aerend_customer/data/feed/feed_post_detail.dart';
import 'package:aerend_customer/data/feed/feed_tab_item.dart';
import 'package:aerend_customer/data/feed/feed_write_results.dart';
import 'package:aerend_customer/data/ops/butikk_models.dart';
import 'package:aerend_customer/data/ops/kasse_models.dart';
import 'package:aerend_customer/networking/feed/feed_api_helper.dart';
import 'package:aerend_customer/networking/feed/feed_attribution.dart';
import 'package:aerend_customer/networking/feed/feed_repo.dart';
import 'package:aerend_customer/networking/ops/ops_butikk_api.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/networking/ops/ops_kasse_api.dart';
import 'package:aerend_customer/screens/bergen/butikk/butikk_screen.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_innlegg.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_post_card.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_tab.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_tilbud.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_tilbud_fikse.dart';
import 'package:aerend_customer/screens/bergen/utforsk/utforsk_copy.dart';
import 'package:aerend_customer/theme/lys/modus_scope.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../layout/reduced_motion_harness.dart';

/// Partner Feed Step 9 (spec §4.3, §4.5, §7, T11–T13 T15 T16 T23): the
/// customer app's offer card — parsing, the price block and end line in
/// Europe/Oslo, the swipe, the taps, «Tilbudet er over», the feature header.

/// Tue 24 Nov 2026 13:40 in Oslo (the design's clock).
final _naa = DateTime.utc(2026, 11, 24, 12, 40);

Map<String, dynamic> _offerJson({
  String id = '501',
  int count = 1,
  int price = 14900,
  int? reference = 18900,
  int? percent = 21,
  String endsAt = '2026-11-29T21:00:00.000Z',
  String? startsAt,
  String state = 'active',
  int ordinary = 18900,
  int pictures = 1,
  int? productId = 7001,
  String title = 'Skrei-filet 400 g',
}) => {
  'id': id,
  'publisher': {'type': 'store', 'name': 'Red Sun (Test)', 'logo_url': null},
  'store': {'id': '95', 'name': 'Red Sun (Test)', 'slug': 'red-sun', 'is_following': false},
  'post_type': 'tilbud',
  'category': 'restaurant',
  'headline': title,
  'caption': 'Fersk skrei fra Lofoten.',
  'media': {
    'cloudinary_public_id': '',
    'cloudinary_version': '',
    'format': 'jpg',
    'width': 0,
    'height': 0,
    'resource_type': 'image',
    'duration_ms': null,
    'thumbnail_public_id': null,
  },
  'like_count': 3,
  'comment_count': 0,
  'is_liked': false,
  'published_at': '2026-11-24T12:00:00.000Z',
  'expires_at': null,
  'store_product_id': null,
  'price_ore': null,
  'attributed_order_count': 0,
  'kind': 'offer',
  'offer': {
    'id': '77',
    'title': title,
    'offer_price_ore': price,
    'reference_price_ore': reference,
    'percent': percent,
    'ends_at': endsAt,
    'starts_at': ?startsAt,
    'product_count': count,
    'state': state,
    'ordinary_price_ore': ordinary,
  },
  'media_items': [
    for (var i = pictures - 1; i >= 0; i--)
      {'position': i, 'url': 'https://img.example/$i.jpg', 'resource_type': 'image', 'width': null, 'height': null, 'duration_ms': null},
  ],
  'product_link': {'store_id': '95', 'product_id': count == 1 && productId != null ? '$productId' : null, 'offer_section': count > 1},
};

FeedTabItem _item({
  String id = '501',
  int count = 1,
  int price = 14900,
  int? reference = 18900,
  int? percent = 21,
  String endsAt = '2026-11-29T21:00:00.000Z',
  String? startsAt,
  String state = 'active',
  int pictures = 1,
  int? productId = 7001,
}) => FeedTabItem.fromJson(_offerJson(
  id: id,
  count: count,
  price: price,
  reference: reference,
  percent: percent,
  endsAt: endsAt,
  startsAt: startsAt,
  state: state,
  pictures: pictures,
  productId: productId,
));

void _frame(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _card(WidgetTester tester, FeedTabItem item, {VoidCallback? onOpen, VoidCallback? onCta, bool detalj = false, bool lys = false}) async {
  _frame(tester);
  await tester.pumpWidget(MaterialApp(
    home: BergenModusScope(lys: lys, child: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FeedPostCard(item: item, onOpen: onOpen, onCta: onCta, detalj: detalj),
        ),
      ),
    )),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

String _text(WidgetTester tester, String key) {
  final w = tester.widget(find.byKey(Key(key)));
  if (w is Text) return w.data ?? w.textSpan!.toPlainText();
  if (w is RichText) return w.text.toPlainText();
  throw StateError('$key is ${w.runtimeType}');
}

/// Answers every feed call and remembers what was asked.
class _FakeFeed implements HttpClientAdapter {
  final List<RequestOptions> asked = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    asked.add(options);
    final body = options.path.startsWith('posts/')
        ? {..._offerJson(), 'comments': {'items': <dynamic>[], 'next_cursor': null}}
        : {'tab': 'naerheten', 'label': 'I nærheten', 'items': [_offerJson()], 'next_cursor': null};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _Repo extends FeedRepo {
  _Repo(this.items);

  final List<FeedTabItem> items;

  @override
  Future<FeedTabPage> fetchFeedTab({required String tab, String? cursor, int? limit, String? bydel, double? lat, double? lng}) async =>
      FeedTabPage(tab: tab, label: 'I nærheten', items: items);

  @override
  Future<LikeToggleResult> likePost(String postId) async => LikeToggleResult(postId: postId, isLiked: true, likeCount: 1);
}

class _Api extends OpsCustomerApi {
  @override
  Future<List<Map<String, dynamic>>> poser() async => const [];
  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => const [];
  @override
  Future<Map<String, dynamic>?> driftNotice({int? storeId}) async => null;
}

class _Butikk extends OpsButikkApi {
  @override
  Future<BergenStoreInfo?> store(int storeId, {String? categoryHint}) async => null;
  @override
  Future<BergenProductOptions> options(int productId) async => const BergenProductOptions();
}

class _Customer extends OpsCustomerApi {
  @override
  Future<Map<String, dynamic>?> storePresence(int storeId) async => null;
  @override
  Future<Map<String, dynamic>?> pointsRules() async => null;
  @override
  Future<Map<String, dynamic>?> driftNotice({int? storeId}) async => null;
  @override
  Future<List<Map<String, dynamic>>> poser() async => const [];
}

class _Kasse extends OpsKasseApi {
  @override
  Future<KurvState> cart() async => const KurvState(lines: []);
}

BergenMenuItem _menuItem(int id, String name, double price, {double? was}) =>
    BergenMenuItem(id: id, name: name, storeId: 7, storeName: 'Burger King', price: price, wasPrice: was, description: 'Beskrivelse');

BergenStoreInfo _restaurant() => BergenStoreInfo(
  id: 7,
  name: 'Burger King',
  kind: BergenStoreKind.restaurant,
  open: true,
  closeTime: '22:30',
  deliveryMinutes: 30,
  deliveryChargeKr: 39,
  minOrderKr: 150,
  offerMinAmountKr: 300,
  rating: '4,6',
  address: 'Strømgaten 8, Bergen',
  hours: const [BergenStoreHours(day: 'Mandag', opens: '10:00', closes: '22:30')],
  menu: [
    BergenMenuCategory(id: 1, name: 'Burgere', items: [
      _menuItem(1, 'Dobbel cheeseburger', 149, was: 179),
      _menuItem(2, 'Crispy chicken', 129),
      _menuItem(4, 'Whopper', 139),
      _menuItem(5, 'Long chicken', 119),
    ]),
    BergenMenuCategory(id: 2, name: 'Tilbehør', items: [
      _menuItem(3, 'Pommes frites, stor', 59),
      _menuItem(6, 'Løkringer', 49),
    ]),
  ],
);

/// A restaurant with [n] discounted items (ids 11…) and two at full price.
BergenStoreInfo _rabattert(int n) => BergenStoreInfo(
  id: 7,
  name: 'Burger King',
  kind: BergenStoreKind.restaurant,
  open: true,
  closeTime: '22:30',
  deliveryMinutes: 30,
  deliveryChargeKr: 39,
  minOrderKr: 150,
  offerMinAmountKr: 300,
  hours: const [BergenStoreHours(day: 'Mandag', opens: '10:00', closes: '22:30')],
  menu: [
    BergenMenuCategory(id: 1, name: 'Burgere', items: [
      for (var i = 0; i < n; i++) _menuItem(11 + i, 'Tilbud ${i + 1}', 100.0 + i, was: 150.0 + 2 * i),
      _menuItem(1, 'Crispy chicken', 129),
      _menuItem(2, 'Whopper', 139),
    ]),
  ],
);

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
    FeedPostCard.loadImages = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);
  setUp(() => FeedTilbud.klokke = () => _naa);
  tearDown(() {
    FeedTilbud.klokke = DateTime.now;
    FeedTilbud.aapnetTest = null;
  });

  group('parsing (contracts §4b)', () {
    test('an offer item: kind, offer, pictures in order, link', () {
      final item = _item(count: 6, pictures: 4, reference: null, percent: null, price: 11900);
      expect(item.isOffer, isTrue);
      expect(item.offer!.productCount, 6);
      expect(item.offer!.several, isTrue);
      expect(item.offer!.offerPriceOre, 11900);
      expect(item.offer!.showsBefore, isFalse);
      expect(item.offer!.endsAt, DateTime.utc(2026, 11, 29, 21));
      expect(item.offer!.ordinaryPriceOre, 18900);
      expect([for (final m in item.mediaItems) m.position], [0, 1, 2, 3]);
      expect(item.mediaItems.first.url, 'https://img.example/0.jpg');
      expect(item.productLink!.storeId, 95);
      expect(item.productLink!.productId, isNull);
      expect(item.productLink!.offerSection, isTrue);
    });

    test('a product item with the new fields stays a product post', () {
      final json = {
        ..._offerJson(),
        'kind': 'product',
        'offer': null,
        'store_product_id': '488',
        'price_ore': 17900,
        'product_link': {'store_id': '95', 'product_id': '488', 'offer_section': false},
      };
      final item = FeedTabItem.fromJson(json);
      expect(item.isOffer, isFalse);
      expect(item.storeProductId, 488);
      expect(item.productLink!.productId, 488);
    });

    test('an old payload without the fields parses as before', () {
      final json = Map<String, dynamic>.from(_offerJson())
        ..remove('kind')
        ..remove('offer')
        ..remove('media_items')
        ..remove('product_link');
      final item = FeedTabItem.fromJson(json);
      expect(item.isOffer, isFalse);
      expect(item.offer, isNull);
      expect(item.mediaItems, isEmpty);
      expect(item.productLink, isNull);
      final post = FeedPost.fromJson(json);
      expect(post.isOffer, isFalse);
    });

    test('a bad date is no date, and the page still parses', () {
      final json = _offerJson();
      (json['offer'] as Map)['ends_at'] = 'not-a-date';
      (json['offer'] as Map)['starts_at'] = '';
      final item = FeedTabItem.fromJson(json);
      expect(item.isOffer, isTrue);
      expect(item.offer!.endsAt, isNull);
      expect(item.offer!.startsAt, isNull);
      expect(FeedTilbud.sluttLinje(item.offer!), isNull);
    });

    test('kind offer without an offer object is not drawn as an offer', () {
      final item = FeedTabItem.fromJson({..._offerJson(), 'offer': null});
      expect(item.isOffer, isFalse);
    });

    test('the post page keeps the extras (FeedPostDetail → card item)', () {
      final detail = FeedPostDetail.fromJson({..._offerJson(state: 'ended'), 'comments': {'items': <dynamic>[]}});
      expect(detail.isOffer, isTrue);
      final item = feedInnleggItem(detail);
      expect(item.isOffer, isTrue);
      expect(item.offer!.ended, isTrue);
      expect(item.postType, 'tilbud');
    });

    test('a one-picture surface falls back to the first offer picture', () {
      final post = FeedPost.fromJson(_offerJson());
      expect(post.hasMedia, isTrue);
      expect(post.extras.coverUrl(post.media, 'demo'), 'https://img.example/0.jpg');
    });
  });

  group('price and end line (spec §4.3, §7, Europe/Oslo)', () {
    FeedOffer offer({String? ends = '2026-11-29T21:00:00Z', String? starts, String state = 'active'}) => FeedOffer(
      id: '1',
      offerPriceOre: 14900,
      endsAt: ends == null ? null : DateTime.parse(ends),
      startsAt: starts == null ? null : DateTime.parse(starts),
      state: state,
    );

    test('«Gjelder til søn 29. nov»', () {
      expect(FeedTilbud.sluttLinje(offer()), 'Gjelder til søn 29. nov');
    });

    test('the last day: «Slutter i kveld 22:00»', () {
      expect(FeedTilbud.sluttLinje(offer(ends: '2026-11-24T21:00:00Z')), 'Slutter i kveld 22:00');
    });

    test('Oslo, not UTC, decides the day (23:30 UTC is tomorrow 00:30 in Oslo)', () {
      expect(FeedTilbud.sluttLinje(offer(ends: '2026-11-24T23:30:00Z')), 'Gjelder til ons 25. nov');
      // Summer time: 20:00 UTC is 22:00 in Oslo.
      expect(FeedTilbud.sluttLinje(offer(ends: '2026-06-10T20:00:00Z'), naa: DateTime.utc(2026, 6, 10, 9)), 'Slutter i kveld 22:00');
    });

    test('an end at midnight belongs to the day before', () {
      expect(FeedTilbud.sluttLinje(offer(ends: '2026-11-29T23:00:00Z')), 'Gjelder til søn 29. nov');
      expect(FeedTilbud.sluttLinje(offer(ends: '2026-11-24T23:00:00Z')), 'Slutter i kveld 24:00');
    });

    test('upcoming: «Gjelder 27.–29. nov», across months «30. nov–2. des»', () {
      expect(FeedTilbud.sluttLinje(offer(starts: '2026-11-27T15:00:00Z', state: 'upcoming')), 'Gjelder 27.–29. nov');
      expect(
        FeedTilbud.sluttLinje(offer(starts: '2026-11-30T15:00:00Z', ends: '2026-12-02T21:00:00Z', state: 'upcoming')),
        'Gjelder 30. nov–2. des',
      );
    });

    test('ended: «Tilbudet er over»; no end: no line', () {
      expect(FeedTilbud.sluttLinje(offer(state: 'ended')), 'Tilbudet er over');
      expect(FeedTilbud.sluttLinje(offer(ends: null)), isNull);
    });

    test('kroner with øre only when there are some', () {
      expect(FeedTilbud.kr(14900), '149 kr');
      expect(FeedTilbud.kr(15120), '151,20 kr');
    });

    test('the before-price only above the offer price; the pill never «−0 %»', () {
      const full = FeedOffer(id: '1', offerPriceOre: 14900, referencePriceOre: 18900, percent: 21);
      expect(full.showsBefore, isTrue);
      expect(full.showsPercent, isTrue);
      const null0 = FeedOffer(id: '1', offerPriceOre: 14900, referencePriceOre: 14950, percent: 0);
      expect(null0.showsBefore, isTrue, reason: 'ref > price: the struck price stays');
      expect(null0.showsPercent, isFalse, reason: 'no «−0 %»');
      expect(const FeedOffer(id: '1', offerPriceOre: 14900, referencePriceOre: 13900, percent: 5).showsBefore, isFalse);
      expect(const FeedOffer(id: '1', offerPriceOre: 14900).showsBefore, isFalse);
    });

    test('oslo() gives UTC fields, so the device zone cannot move the day or weekday', () {
      final o = FeedTilbud.oslo(DateTime.utc(2026, 11, 28, 23, 30));
      expect(o.isUtc, isTrue);
      expect([o.year, o.month, o.day, o.hour, o.minute], [2026, 11, 29, 0, 30]);
      expect(o.weekday, DateTime.sunday);
    });
  });

  group('the offer card (PFD6)', () {
    testWidgets('one product: Tilbud pill, price, struck before-price, −21 %, «Legg i kurven»', (tester) async {
      await _card(tester, _item());
      expect(find.byKey(const Key('a1_feed_tilbud_merke_501')), findsOneWidget);
      expect(_text(tester, 'a1_feed_tilbud_belop_501'), '149 kr');
      expect(_text(tester, 'a1_feed_tilbud_foer_501'), '189 kr');
      expect(find.text('−21 %'), findsOneWidget);
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Gjelder til søn 29. nov');
      expect(_text(tester, 'a1_feed_tilbud_radnavn_501'), 'Skrei-filet 400 g');
      expect(find.text(UtforskCopy.a1_feed_tilbud_legg), findsOneWidget);
      expect(find.text(UtforskCopy.a1_feed_tilbud_fra), findsNothing);
      // One picture: no counter, no dots.
      expect(find.byKey(const Key('a1_feed_tilbud_teller_501')), findsNothing);
      expect(find.byKey(const Key('a1_feed_tilbud_prikker_501')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('six products: four pictures to swipe, dots, counter, «fra», «Se tilbudene» (T13)', (tester) async {
      await _card(tester, _item(count: 6, pictures: 4, price: 11900, reference: null, percent: null));
      expect(find.byKey(const Key('a1_feed_tilbud_prikker_501')), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(Key('a1_feed_tilbud_prikk_$i')), findsOneWidget);
      }
      expect(tester.getSize(find.byKey(const Key('a1_feed_tilbud_prikk_0'))).width, 16);
      expect(tester.getSize(find.byKey(const Key('a1_feed_tilbud_prikk_1'))).width, 6);
      expect(find.text('1/4'), findsOneWidget);
      expect(find.text(UtforskCopy.a1_feed_tilbud_fra), findsOneWidget);
      expect(_text(tester, 'a1_feed_tilbud_belop_501'), '119 kr');
      expect(_text(tester, 'a1_feed_tilbud_radnavn_501'), '6 produkter på tilbud');
      expect(find.text('fra 119 kr'), findsOneWidget);
      expect(find.text(UtforskCopy.a1_feed_tilbud_se), findsOneWidget);
      expect(find.text(UtforskCopy.a1_feed_tilbud_legg), findsNothing);

      await tester.drag(find.byKey(const Key('a1_feed_tilbud_sider_501')), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(find.text('2/4'), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('a1_feed_tilbud_prikk_1'))).width, 16);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no before-price: the price and «Tilbud» only (T12)', (tester) async {
      await _card(tester, _item(reference: null, percent: null, price: 12900));
      expect(_text(tester, 'a1_feed_tilbud_belop_501'), '129 kr');
      expect(find.byKey(const Key('a1_feed_tilbud_foer_501')), findsNothing);
      expect(find.byKey(const Key('a1_feed_tilbud_pst_501')), findsNothing);
      expect(find.byKey(const Key('a1_feed_tilbud_merke_501')), findsOneWidget);
    });

    testWidgets('a floor percent of 0: the struck price stays, no «−0 %» pill', (tester) async {
      await _card(tester, _item(price: 14900, reference: 14950, percent: 0));
      expect(_text(tester, 'a1_feed_tilbud_foer_501'), '149,50 kr');
      expect(find.byKey(const Key('a1_feed_tilbud_pst_501')), findsNothing);
      expect(find.textContaining('−0'), findsNothing);
    });

    testWidgets('upcoming: never «Legg i kurven» before it starts — the price and «Gjelder …» stay', (tester) async {
      await _card(tester, _item(state: 'upcoming', startsAt: '2026-11-27T15:00:00.000Z'));
      expect(find.text(UtforskCopy.a1_feed_tilbud_legg), findsNothing);
      expect(find.text(UtforskCopy.a1_feed_cta_store), findsOneWidget);
      expect(_text(tester, 'a1_feed_tilbud_belop_501'), '149 kr');
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Gjelder 27.–29. nov');
    });

    testWidgets('a reload with fewer pictures clamps the counter (no «4/2»)', (tester) async {
      await _card(tester, _item(count: 6, pictures: 4));
      for (var i = 0; i < 3; i++) {
        await tester.drag(find.byKey(const Key('a1_feed_tilbud_sider_501')), const Offset(-300, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('4/4'), findsOneWidget);
      await _card(tester, _item(count: 6, pictures: 2));
      await tester.pumpAndSettle();
      expect(find.text('2/2'), findsOneWidget);
      expect(find.text('4/2'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the last day: «Slutter i kveld 22:00»', (tester) async {
      await _card(tester, _item(endsAt: '2026-11-24T21:00:00.000Z'));
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Slutter i kveld 22:00');
    });

    testWidgets('upcoming: «Gjelder 27.–29. nov»', (tester) async {
      await _card(tester, _item(state: 'upcoming', startsAt: '2026-11-27T15:00:00.000Z'));
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Gjelder 27.–29. nov');
    });

    testWidgets('ended (post page): «Tilbudet er over» and the ordinary price, no offer price (§4.5)', (tester) async {
      await _card(tester, _item(state: 'ended'), detalj: true);
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Tilbudet er over');
      expect(_text(tester, 'a1_feed_tilbud_belop_501'), '189 kr');
      expect(find.text('149 kr'), findsNothing);
      expect(find.byKey(const Key('a1_feed_tilbud_foer_501')), findsNothing);
      expect(find.byKey(const Key('a1_feed_tilbud_pst_501')), findsNothing);
      expect(find.text(UtforskCopy.a1_feed_tilbud_legg), findsNothing);
      expect(find.text(UtforskCopy.a1_feed_cta_store), findsOneWidget);
    });

    testWidgets('the CTA and a tap on the picture reach the callbacks', (tester) async {
      var cta = 0, open = 0;
      await _card(tester, _item(), onCta: () => cta++, onOpen: () => open++);
      await tester.tap(find.byKey(const Key('a1_feed_cta_501')));
      await tester.tap(find.byKey(const Key('a1_feed_tilbud_sider_501')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(cta, 1);
      expect(open, 1);
    });

    testWidgets('Lys draws it too', (tester) async {
      await _card(tester, _item(count: 6, pictures: 4, reference: null, percent: null), lys: true);
      expect(find.text('−21 %'), findsNothing, reason: 'six products, no before-price on all');
      expect(find.text('1/4'), findsOneWidget);
      await _card(tester, _item(state: 'ended'), lys: true, detalj: true);
      expect(_text(tester, 'a1_feed_tilbud_slutt_501'), 'Tilbudet er over');
      expect(tester.takeException(), isNull);
    });
  });

  group('taps (spec §7, T13, T23)', () {
    test('one product → the store on that product; several → its Tilbud section', () {
      final one = _item();
      final m1 = FeedTilbud.maal(offer: one.offer!, lenke: one.productLink, butikkNavn: 'Red Sun')!;
      expect(m1.rute, '/bergen/butikk/95');
      expect(m1.args, {'name': 'Red Sun', 'product_id': '7001'});

      final six = _item(count: 6, pictures: 4);
      final m6 = FeedTilbud.maal(offer: six.offer!, lenke: six.productLink)!;
      expect(m6.rute, '/bergen/butikk/95');
      expect(m6.args['section'], FeedTilbud.seksjonTilbud);
      expect(m6.args.containsKey('product_id'), isFalse);

      // Over: the product at its ordinary price, or the store without the section.
      final over = _item(count: 6, state: 'ended');
      expect(FeedTilbud.maal(offer: over.offer!, lenke: over.productLink)!.args.containsKey('section'), isFalse);
      final overEn = _item(state: 'ended');
      expect(FeedTilbud.maal(offer: overEn.offer!, lenke: overEn.productLink)!.args['product_id'], '7001');
    });

    testWidgets('the feed tab: title → product, «Se tilbudene» → section, the post id rides along', (tester) async {
      final pushed = <(String, Map<String, String>)>[];
      FeedTilbud.aapnetTest = (r, a) => pushed.add((r, a));
      _frame(tester);
      final ended = _item(id: '503', state: 'ended');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UtforskFeedTab(
            bottomReserve: 0,
            repo: _Repo([_item(id: '501'), _item(id: '502', count: 6, pictures: 4), ended]),
            api: _Api(),
            butikkApi: _Butikk(),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));

      // The stream never shows an offer that is over.
      expect(find.byKey(const Key('a1_feed_post_503')), findsNothing);

      await tester.tap(find.text('Skrei-filet 400 g').first);
      await tester.pump();
      expect(pushed.last.$1, '/bergen/butikk/95');
      expect(pushed.last.$2['product_id'], '7001');
      expect(FeedAttribution.forStore(95), '501');

      await tester.ensureVisible(find.byKey(const Key('a1_feed_cta_502')));
      await tester.tap(find.byKey(const Key('a1_feed_cta_502')));
      await tester.pump();
      expect(pushed.last.$2['section'], 'tilbud');
      expect(FeedAttribution.forStore(95), '502', reason: 'the order is attributed to the post (T23)');
    });

    testWidgets('upcoming one product: the CTA opens the product instead of adding to the basket', (tester) async {
      final pushed = <(String, Map<String, String>)>[];
      FeedTilbud.aapnetTest = (r, a) => pushed.add((r, a));
      _frame(tester);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UtforskFeedTab(
            bottomReserve: 0,
            repo: _Repo([_item(id: '504', state: 'upcoming', startsAt: '2026-11-27T15:00:00.000Z')]),
            api: _Api(),
            butikkApi: _Butikk(),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.ensureVisible(find.byKey(const Key('a1_feed_cta_504')));
      await tester.tap(find.byKey(const Key('a1_feed_cta_504')));
      await tester.pump();
      expect(pushed, hasLength(1), reason: 'opened, not put in the basket (BergenCart would ask for login)');
      expect(pushed.single.$2['product_id'], '7001');
    });

    testWidgets('Butikk with section tilbud opens the Tilbud orb and scrolls to the offers', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: ButikkScreen(storeId: 7, section: 'tilbud', preloaded: _restaurant(), api: _Butikk(), customerApi: _Customer(), kasseApi: _Kasse()),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsOneWidget);
      final scroll = tester.widget<SingleChildScrollView>(find.byKey(const Key('a1_butikk_scroll')));
      expect(scroll.controller!.offset, greaterThan(0));
      final top = tester.getTopLeft(find.byKey(const Key('a1_butikk_tilbud'))).dy;
      expect(top, lessThan(844), reason: 'the offers are on screen');
    });

    Future<void> butikk(WidgetTester tester, BergenStoreInfo store, {String? section}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: ButikkScreen(storeId: 7, section: section, preloaded: store, api: _Butikk(), customerApi: _Customer(), kasseApi: _Kasse()),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('section tilbud shows every discounted item, not only the top three', (tester) async {
      await butikk(tester, _rabattert(5), section: 'tilbud');
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsOneWidget);
      for (final id in [11, 12, 13, 14, 15]) {
        expect(find.byKey(Key('a1_butikk_tilbud_$id'), skipOffstage: false), findsOneWidget, reason: 'item $id');
      }
    });

    testWidgets('normal Butikk: the Tilbud orb still shows the top three', (tester) async {
      await butikk(tester, _rabattert(5));
      await tester.tap(find.byKey(const Key('a1_butikk_kat_1')));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsOneWidget);
      var n = 0;
      for (final id in [11, 12, 13, 14, 15]) {
        n += find.byKey(Key('a1_butikk_tilbud_$id'), skipOffstage: false).evaluate().length;
      }
      expect(n, 3);
    });

    testWidgets('section tilbud with nothing discounted: the Tilbud orb opens on its empty grid', (tester) async {
      await butikk(tester, _rabattert(0), section: 'tilbud');
      expect(find.byKey(const Key('a1_butikk_kat_1')), findsOneWidget);
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsOneWidget);
      expect(find.byKey(const Key('a1_butikk_tilbud_11'), skipOffstage: false), findsNothing);
    });

    testWidgets('normal Butikk with nothing discounted has no Tilbud orb', (tester) async {
      await butikk(tester, _rabattert(0));
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsNothing);
      expect(find.text('Tilbud'), findsNothing);
    });

    testWidgets('Butikk without the section stays on Alt at the top', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: ButikkScreen(storeId: 7, preloaded: _restaurant(), api: _Butikk(), customerApi: _Customer(), kasseApi: _Kasse()),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('a1_butikk_tilbud')), findsNothing);
      final scroll = tester.widget<SingleChildScrollView>(find.byKey(const Key('a1_butikk_scroll')));
      expect(scroll.controller!.offset, 0);
    });
  });

  group('X-Feed-Features (contracts §4b)', () {
    test('every feed call announces offer_posts', () async {
      final fake = _FakeFeed();
      final repo = FeedRepo(helper: FeedApiHelper.withDio(Dio()..httpClientAdapter = fake));
      final page = await repo.fetchFeedTab(tab: 'naerheten');
      await repo.fetchExploreFeed();
      await repo.fetchFeed();
      await repo.fetchStorePosts('95');
      final detail = await repo.fetchPostDetail('501');
      expect(fake.asked, hasLength(5));
      for (final o in fake.asked) {
        expect(o.headers['X-Feed-Features'], 'offer_posts', reason: o.path);
      }
      expect(page.items.single.isOffer, isTrue);
      expect(detail.isOffer, isTrue);
    });

    test('the app-wide client carries it', () {
      expect(FeedApiHelper.instance.dio.options.headers[FeedApiHelper.featuresHeader], 'offer_posts');
    });
  });

  group('attribution stays as it was (T23)', () {
    test('the remembered post is what checkout reads, per store, for a day', () {
      FeedAttribution.remember(storeId: 95, postId: '501', now: _naa);
      expect(FeedAttribution.forStore(95, now: _naa.add(const Duration(hours: 2))), '501');
      expect(FeedAttribution.forStore(95, now: _naa.add(const Duration(hours: 25))), isNull);
    });

    test('an offer that is over carries no post into the basket', () async {
      FeedAttribution.clear(95);
      FeedTilbud.aapnetTest = (_, _) {};
      final over = _item(id: '600', state: 'ended');
      await FeedTilbud.aapne(_DummyContext(), postId: over.id, offer: over.offer!, lenke: over.productLink);
      expect(FeedAttribution.forStore(95), isNull);
    });
  });

  group('debug harness fixtures (feedFikse)', () {
    test('each fixture reaches its state', () {
      String? linje(String n) => FeedTilbud.sluttLinje(FeedTilbudFikse.item(n, naa: _naa, produktId: 7001, bilder: const ['a', 'b', 'c', 'd', 'e']).offer!, naa: _naa);
      expect(linje('t1'), startsWith('Gjelder til'));
      expect(linje('siste'), 'Slutter i kveld 22:00');
      expect(linje('kommende'), 'Gjelder 27.–29. nov');
      expect(linje('over'), 'Tilbudet er over');
      final t2 = FeedTilbudFikse.item('t2', naa: _naa, bilder: const ['a', 'b', 'c', 'd', 'e']);
      expect(t2.mediaItems, hasLength(4));
      expect(t2.offer!.several, isTrue);
      expect(t2.productLink!.offerSection, isTrue);
      expect(FeedTilbudFikse.item('t4', naa: _naa).offer!.showsBefore, isFalse);
      expect(FeedTilbudFikse.item('t1', naa: _naa, produktId: 7001).productLink!.productId, 7001);
    });
  });
}

class _DummyContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
