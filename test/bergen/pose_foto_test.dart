import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/feed/feed_tab_item.dart';
import 'package:aerend_customer/networking/feed/feed_repo.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/utforsk/feed_post_card.dart';
import 'package:aerend_customer/screens/bergen/utforsk/pose_segment.dart';
import 'package:aerend_customer/screens/bergen/utforsk/utforsk_screen.dart';

import '../a3/a3_fakes.dart';
import '../layout/reduced_motion_harness.dart';

/// Partner Feed Step 8 (plan PFD4): the photo the store took of its bag (`photo_url` from
/// `GET /api/ops/products?kind=pose`) is the bag picture on the Utforsk «Forundringspose» card and in the bag sheet;
/// without one the picture falls back exactly as before (`image_url`, then the store's banner).

const _foto = 'https://res.cloudinary.com/dybew1yxr/image/upload/v1764420000/aerend/stores/10/post/pose_1.jpg';
const _vare = 'https://cdn.example.no/products/bakst.jpg';

Map<String, dynamic> _bag({String? photo, String? image}) => {
  'id': '793', 'name': 'Forundringspose', 'description': 'Det som ble igjen av dagens bakst.', 'category': 'Bakst', 'store_id': 10,
  'store_name': 'Sandviken Bakeri', 'price_ore': 9900, 'value_ore': 25000, 'pickup_window': 'til 18:00', 'left': 2, 'capacity': 5,
  'pickup_from': '16:00', 'pickup_to': '18:00', 'image_url': image, 'photo_url': photo,
};

class _Api extends OpsCustomerApi {
  _Api(this.bags);

  final List<Map<String, dynamic>> bags;

  @override
  Future<List<Map<String, dynamic>>> poser() async => bags;

  @override
  Future<Map<String, dynamic>?> driftNotice({int? storeId}) async => null;

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => const [];
}

class _Repo extends FeedRepo {
  @override
  Future<FeedTabPage> fetchFeedTab({required String tab, String? cursor, int? limit, String? bydel, double? lat, double? lng}) async =>
      const FeedTabPage(tab: 'naerheten', label: 'I nærheten', items: []);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 600));
}

/// The network pictures on screen, by URL as the CDN is asked (perf plan Step 7: a Cloudinary picture carries the
/// width it is decoded at, `w_<px>,c_limit`).
List<String> _bilderRaa(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((i) => i.image)
    .map((p) => p is ResizeImage ? p.imageProvider : p)
    .whereType<NetworkImage>()
    .map((n) => n.url)
    .toList();

/// The network pictures on screen, by the picture's own URL (the CDN width taken out again).
List<String> _bilder(WidgetTester tester) => _bilderRaa(tester).map((u) => u.replaceFirst(RegExp(r'w_\d+,c_limit/'), '')).toList();

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
    FeedPostCard.loadImages = false;
  });

  setUp(() {
    A3Services.points = () => FakePointsApi();
    A3Services.aegil = () => FakeAegilApi();
  });
  tearDown(A3Services.reset);

  group('UtfPose.fra', () {
    test('the store\'s photo comes first', () {
      expect(UtfPose.fra(_bag(photo: _foto, image: _vare), null).bildeUrl, _foto);
    });

    test('without a photo the picture is what it was: image_url, else nothing (no store loaded)', () {
      expect(UtfPose.fra(_bag(image: _vare), null).bildeUrl, _vare);
      expect(UtfPose.fra(_bag(photo: '  ', image: _vare), null).bildeUrl, _vare);
      expect(UtfPose.fra(_bag(), null).bildeUrl, isNull);
      final old = Map<String, dynamic>.from(_bag(image: _vare))..remove('photo_url');
      expect(UtfPose.fra(old, null).bildeUrl, _vare, reason: 'an older server sends no photo_url');
    });
  });

  group('Forundringspose card and sheet', () {
    Future<void> vis(WidgetTester tester, Map<String, dynamic> bag) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: UtforskScreen(api: _Api([bag]), feedRepo: _Repo(), initialTab: UtforskScreen.tabPose)));
      await _settle(tester);
    }

    testWidgets('the card and the sheet show the bag photo', (tester) async {
      await vis(tester, _bag(photo: _foto, image: _vare));
      expect(_bilder(tester), contains(_foto));
      expect(_bilder(tester), isNot(contains(_vare)));
      // Perf plan Step 7: the card decodes at 720 px and asks the CDN for no more.
      expect(_bilderRaa(tester), contains(_foto.replaceFirst('/upload/', '/upload/w_720,c_limit/')));

      await tester.tap(find.text('Sandviken Bakeri'));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(_bilder(tester).where((u) => u == _foto).length, greaterThanOrEqualTo(2), reason: 'card + sheet');
    });

    testWidgets('no photo: the card falls back to the bag picture as before', (tester) async {
      await vis(tester, _bag(image: _vare));
      expect(_bilder(tester), contains(_vare));
      expect(_bilder(tester), isNot(contains(_foto)));
    });
  });
}
