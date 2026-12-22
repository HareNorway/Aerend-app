import '../../data/ops/butikk_models.dart';
import '../api_base_helper.dart';
import '../../screens/common/home/bergen/bergen_store_repo.dart';
import '../../screens/common/home/home_dl.dart';
import '../../screens/common/home/home_repo.dart';
import '../../screens/deliveryService/home/ds_home_store_list_pojo.dart';
import '../../screens/deliveryService/searchStore/search_store_dl.dart';
import '../../screens/deliveryService/searchStore/search_store_repo.dart';
import '../../screens/deliveryService/storeDetail/add_on_repo.dart';
import '../../screens/deliveryService/storeDetail/store_detail_dl.dart';
import '../../screens/deliveryService/storeDetail/store_detail_repo.dart';
import '../../utils/utils.dart';
import 'ops_customer_api.dart';

/// The store, category and product reads the Bergen Butikk group makes
/// (AGIL-1 v2 Phase 4), over the app's existing endpoints. Everything is
/// nullable / empty on failure; the screens show an honest empty state.
class OpsButikkApi {
  OpsButikkApi();

  static bool get _off => !OpsCustomerApi.networkEnabled;

  /// The app's service categories (id, name, icon), for resolving a slug.
  Future<List<ServicesItem>> categories() async {
    if (_off) return const [];
    try {
      final pos = prefGetLatLng();
      final pojo = HomeCatePojo.fromJson(
        await HomeRepo().homeApi(lat: pos.latitude, lng: pos.longitude),
      );
      return pojo.services;
    } catch (_) {
      return const [];
    }
  }

  /// Stores in one category, for the Kategori page.
  Future<List<StoreListItem>> storesInCategory(int categoryId) async {
    if (_off) return const [];
    try {
      // A category page is reached from Kategorihjulet (Step 12 surface order).
      return await BergenStoreRepo().fetch(categoryId, surface: 'wheel');
    } catch (_) {
      return const [];
    }
  }

  /// Products in the selected category (the search endpoint with no text).
  Future<List<ProductList>> productsInCategory(
    int categoryId, {
    String query = '',
  }) async {
    if (_off) return const [];
    try {
      final pos = prefGetLatLng();
      final current = prefGetInt(prefSelectedServiceCateId);
      if (current != categoryId)
        prefSetInt(prefSelectedServiceCateId, categoryId);
      final pojo = SearchProductPojo.fromJson(
        await SearchStoreRepo().callSearchProductApi(
          pos.latitude,
          pos.longitude,
          1,
          query,
        ),
      );
      return pojo.productList;
    } catch (_) {
      return const [];
    }
  }

  /// One store with its menu.
  /// Stores fetched in the last 90 s (the onboarding tour prefetches the
  /// store it is about to open while the customer reads the step before).
  static final Map<int, (BergenStoreInfo, int)> _nylig = {};

  /// Fetches [storeId] into the memo (fire-and-forget).
  static void forvarm(int storeId) {
    final n = _nylig[storeId];
    if (n != null && DateTime.now().millisecondsSinceEpoch - n.$2 < 60000) return;
    OpsButikkApi().store(storeId);
  }

  /// V1-NET-02: the last [store] read failed on the way (no network, a timeout, a 5xx) — not «no such store».
  bool lastStoreFeilet = false;

  Future<BergenStoreInfo?> store(int storeId, {String? categoryHint}) async {
    lastStoreFeilet = false;
    if (_off) return null;
    final n = _nylig[storeId];
    if (n != null && DateTime.now().millisecondsSinceEpoch - n.$2 < 90000) {
      _nylig.remove(storeId);
      return n.$1;
    }
    try {
      final pos = prefGetLatLng();
      final pojo = StoreDetailsPojo.fromJson(
        await StoreDetailRepo().callStoreDetailsApi(
          storeId,
          0,
          pos.latitude,
          pos.longitude,
        ),
      );
      if (pojo.status != 1) return null;
      final info = BergenStoreInfo.fromPojo(pojo, categoryHint: categoryHint);
      _nylig[storeId] = (info, DateTime.now().millisecondsSinceEpoch);
      return info;
    } catch (_) {
      lastStoreFeilet = true;
      return null;
    }
  }

  /// Option groups, sizes and colours for a product.
  Future<BergenProductOptions> options(int productId) async {
    if (_off) return const BergenProductOptions();
    try {
      final json = await AddOnRepo().getToppingsAndOptions(productId);
      if (json is Map<String, dynamic> && json['status'] == 1) {
        return BergenProductOptions.fromJson(json);
      }
    } catch (_) {
      // Fall through.
    }
    return const BergenProductOptions();
  }

  /// `GET /api/ops/customer/products/{id}` (`ops.customer.product`): the
  /// description, allergens, prep time and «Mest bestilt». Null on failure —
  /// the sheet then shows what the menu row carries.
  Future<BergenProductDetail?> productDetail(int productId) async {
    if (_off) return null;
    try {
      final json = await ApiBaseHelper(baseUrl: BaseUrl.domain).get(
        'api/ops/customer/products/$productId',
      );
      if (json is Map<String, dynamic> && json['id'] != null) {
        return BergenProductDetail.fromJson(json);
      }
    } catch (_) {
      // Fall through.
    }
    return null;
  }

  /// Products already checked for [trengerArk] this session (product id → has choices).
  static final Map<int, bool> _harValg = {};

  /// Owner, phone test 2026-12-22: a «+» on a product with something to choose (Gyros Bowl's «Velg Kjøtt», a size, a
  /// colour) opens the product sheet instead of adding it blind. [kjent] is what the menu row already says (a size or a
  /// colour must be chosen). A failed read is not remembered and adds as before (false): «+» never gets stuck.
  Future<bool> trengerArk(int productId, {bool kjent = false}) async {
    if (kjent) return true;
    final husket = _harValg[productId];
    if (husket != null) return husket;
    if (productId == 0) return false;
    try {
      final r = await optionsResult(productId).timeout(const Duration(seconds: 3));
      if (r.failed) return false;
      return _harValg[productId] = r.value?.harValg ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Tests: forget what [trengerArk] learned.
  static void glemValg() => _harValg.clear();

  /// [options] for the product sheet: a failed request is `failed`, so the
  /// sheet can show an error with retry instead of a product without choices.
  Future<ButikkResult<BergenProductOptions>> optionsResult(int productId) async {
    if (_off) return const ButikkResult.ok(BergenProductOptions());
    try {
      final json = await AddOnRepo().getToppingsAndOptions(productId);
      if (json is Map<String, dynamic> && json['status'] == 1) {
        return ButikkResult.ok(BergenProductOptions.fromJson(json));
      }
      if (json is Map<String, dynamic>) return const ButikkResult.ok(BergenProductOptions());
      return const ButikkResult.failed();
    } catch (_) {
      return const ButikkResult.failed();
    }
  }

  /// [productDetail] for the product sheet: not found is `ok(null)`; a
  /// network or server failure is `failed`.
  Future<ButikkResult<BergenProductDetail>> productDetailResult(int productId) async {
    if (_off) return const ButikkResult.ok(null);
    try {
      final json = await ApiBaseHelper(baseUrl: BaseUrl.domain).get(
        'api/ops/customer/products/$productId',
      );
      if (json is Map<String, dynamic> && json['id'] != null) {
        return ButikkResult.ok(BergenProductDetail.fromJson(json));
      }
      return const ButikkResult.ok(null);
    } catch (e) {
      // A product the endpoint does not know (404) is not a failure: the
      // sheet shows what the menu row carries.
      if ('$e'.contains('StatusCode : 404')) return const ButikkResult.ok(null);
      return const ButikkResult.failed();
    }
  }

  /// `POST /api/agent/availability-subscriptions` (agil-2, guarded): "si fra
  /// hvis prisen faller". Null when the route is not on this tree.
  Future<bool> subscribeToPrice(int productId) async {
    if (_off) return false;
    final auth = OpsCustomerApi.authParams();
    if (auth == null) return false;
    try {
      final json = await OpsCustomerApi().postGuarded(
        'api/agent/availability-subscriptions',
        {'product_id': productId, 'kind': 'price_drop'},
      );
      return json != null;
    } catch (_) {
      return false;
    }
  }
}
