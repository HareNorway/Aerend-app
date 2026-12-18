import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../data/ops/dispatch_v1.dart';
import '../../data/ops/fee_quote.dart';
import '../../data/ops/kasse_models.dart';
import '../../screens/common/manageAddress/manage_address_dl.dart';
import '../../screens/common/manageAddress/manage_address_repo.dart';
import '../../screens/common/orderCart/order_cart_repo.dart';
import '../../screens/deliveryService/checkout/checkout_dl.dart';
import '../../screens/deliveryService/checkout/checkout_repo.dart';
import '../../utils/utils.dart';
import '../api_base_helper.dart';
import 'ops_customer_api.dart';

/// The cart, preview, address and order calls the Kasse group makes (AGIL-1
/// v2 Phase 5) over the app's existing endpoints, plus the guarded reads that
/// belong to the other branch (`geo.*`). Everything degrades to empty / null.
class OpsKasseApi {
  OpsKasseApi();

  static bool get _off => !OpsCustomerApi.networkEnabled;

  /// The API `payment_type` an order was placed with (1 kort, 2 Apple / Google Pay, 3 Vipps).
  static String paymentTypeKey(int orderId) => 'kasse_payment_type_$orderId';

  /// The cart lines.
  Future<KurvState> cart() async {
    lastCartFeilet = false;
    if (_off) return const KurvState();
    try {
      final json = await OrderCartRepo().callOrderCartApi();
      if (json is! Map<String, dynamic>) {
        lastCartFeilet = true;
        return const KurvState();
      }
      if (json['status'] != 1) return const KurvState();
      return KurvState.fromCartJson(json);
    } catch (_) {
      lastCartFeilet = true;
      return const KurvState();
    }
  }

  /// V1-KAS-10: the last [cart] call failed (no answer, a 5xx, a body that is not JSON) — not the same as an empty
  /// basket (`status` ≠ 1 is the server's «no cart»). Kassen keeps what it shows instead of «Kurven er tom».
  bool lastCartFeilet = false;

  /// The order preview for the selected address: totals and the store. With `pricing.engine` on, the
  /// fee is the engine's quote (`feeQuote`); [flex] prices the «Innen 2 timer» window (Customer v2 Step 1).
  /// The refusal of the last [preview]: `OUT_OF_COVERAGE` when the engine has no zone for the address.
  String? lastPreviewError;

  /// The store's «Gratis levering over» level from the last [preview], in kroner (0 = none). 03 test pass
  /// (CUS-A13): the level the price engine applies — Kassen's «Du mangler N kr» and «Gratis over» read this.
  double lastFreeDeliveryOverKr = 0;

  /// Points plan Step 4 (points spec §6.2 `auto`): the ready «Gratis levering» premie from the last [preview] —
  /// `claim_id`, `name`, `covers` (kr), `applied` — or null.
  Map<String, dynamic>? lastFreeDeliveryPremie;

  Future<OrderPreviewPojo?> preview({bool flex = false, bool? useFreeDelivery}) async {
    lastPreviewError = null;
    if (_off) return null;
    try {
      final json = await CheckoutRepo().callOrderPreviewApi(flex: flex, clientErrors: true, useFreeDelivery: useFreeDelivery);
      if (json is! Map<String, dynamic>) return null;
      if (json['status'] != 1) {
        lastPreviewError = json['error'] is String ? json['error'] as String : null;
        return null;
      }
      lastFreeDeliveryOverKr = json['free_delivery_over'] is num ? (json['free_delivery_over'] as num).toDouble() : 0;
      lastFreeDeliveryPremie = json['free_delivery_premie'] is Map ? Map<String, dynamic>.from(json['free_delivery_premie'] as Map) : null;
      return previewFromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// Today's `order-preview` answers `sub_total`, `delivery_fee` and
  /// `order_fee` (service fee + tax) — not the legacy `total_item_cost`,
  /// `delivery_cost`, `tax_cost` the pojo reads — so the fee the checkout
  /// charges was missing from Kassen's total.
  static OrderPreviewPojo previewFromJson(Map<String, dynamic> json) {
    final pojo = OrderPreviewPojo.fromJson(json);
    double? d(String k) => json[k] is num ? (json[k] as num).toDouble() : double.tryParse('${json[k] ?? ''}');
    if (!json.containsKey('delivery_cost')) pojo.deliveryCost = d('delivery_fee') ?? 0;
    if (!json.containsKey('tax_cost')) pojo.taxCost = d('order_fee') ?? 0;
    if (!json.containsKey('total_item_cost')) pojo.totalItemCost = d('sub_total') ?? 0;
    // 03 test pass (CUS-A13 b): the store's minimum order, so Kassen can say it before the server refuses.
    if (json.containsKey('order_min_amount')) pojo.minOrderAmount = d('order_min_amount') ?? 0;
    pojo.feeQuote = FeeQuoteView.fromPreview(json);
    return pojo;
  }

  Future<bool> changeQuantity(int cartId, int quantity) async {
    if (_off) return false;
    try {
      final json = await OrderCartRepo().callChangeQuantityApi(
        cartId,
        quantity,
      );
      return json is Map && json['status'] == 1;
    } catch (_) {
      return false;
    }
  }

  Future<bool> remove(int cartId) async {
    if (_off) return false;
    try {
      final json = await OrderCartRepo().deleteOrderCartApi(cartId);
      return json is Map && json['status'] == 1;
    } catch (_) {
      return false;
    }
  }

  /// Saved addresses.
  Future<List<AddressListItem>> addresses() async {
    if (_off) return const [];
    try {
      final json = await ManageAddressRepo().callAddressListApi();
      if (json is! Map<String, dynamic> || json['status'] != 1) return const [];
      final list = json['address_list'];
      return list is List
          ? [for (final a in list) AddressListItem.fromJson(a)]
          : const [];
    } catch (_) {
      return const [];
    }
  }

  /// Place the order through the legacy checkout. Returns the response as
  /// is — the screen reads `order_id`, `total_pay`, `status`, `message`, and
  /// a 422 `error` code such as `PD_OUTSIDE_RADIUS` (spec §8.2).
  Future<Map<String, dynamic>?> placeOrder({
    required int storeId,
    required int addressId,
    required int paymentType,
    required bool pickup,
    required List<int> cartIds,
    String note = '',
    String? scheduleDateTime,
    double tip = 0,
    String? quoteId,
    bool flex = false,
    String? companyName,
    String? companyOrgNr,
    bool? useFreeDelivery,
    int? premieLineClaimId,
    int? dispatchQuoteId,
  }) async {
    if (_off) return null;
    try {
      // Kassen and Hurtig always place a new order. The legacy repo sends
      // `bookedOrderId` as `order_id` (the old Stripe retry of an unpaid
      // order), and the last Bergen order is still in it — the API then
      // looks for that order unpaid and answers «Bestillingsdetaljer ikke
      // funnet».
      await prefSetInt('bookedOrderId', 0);
      final json = await CheckoutRepo().callStorePlaceOrderApi(
        storeId,
        addressId,
        paymentType,
        pickup ? 2 : 1,
        note,
        jsonEncode(cartIds),
        false,
        '',
        scheduleDateTime,
        tip,
        null,
        quoteId: quoteId,
        flex: flex,
        clientErrors: true,
        companyName: companyName,
        companyOrgNr: companyOrgNr,
        useFreeDelivery: useFreeDelivery,
        premieLineClaimId: premieLineClaimId,
        dispatchQuoteId: dispatchQuoteId,
      );
      // The order rows the app reads back carry no payment type: remember it for Bestillingsdetaljer.
      if (json is Map && json['status'] == 1) {
        final orderId = int.tryParse('${json['order_id'] ?? ''}') ?? 0;
        if (orderId > 0) await prefSetInt(paymentTypeKey(orderId), paymentType);
      }
      return json is Map<String, dynamic> ? json : null;
    } catch (e) {
      return klientFeil(e);
    }
  }

  /// V1-KAS-09: what [placeOrder] answers when the call itself fails (a 500, a bad JSON shape): no `message`, so
  /// Kassen shows its own «Prøv igjen» line, never the exception's words («Mottok ugyldig statuskode: 500», `type
  /// 'Null' is not a subtype …`); the text stays under `detail` for the log.
  @visibleForTesting
  static Map<String, dynamic> klientFeil(Object e) => {'status': 0, 'error': 'CLIENT', 'detail': e.toString()};

  /// After a card / Google Pay payment: the legacy re-check (place-order
  /// again with the order's id), where the API asks Stripe and marks the
  /// order paid. True only when it answers `payment_status: 1`.
  Future<bool> confirmStripePaid({
    required int orderId,
    required int storeId,
    required int addressId,
    required int paymentType,
    required bool pickup,
    required List<int> cartIds,
  }) async {
    if (_off) return false;
    try {
      await prefSetInt('bookedOrderId', orderId);
      final json = await CheckoutRepo().callStorePlaceOrderApi(
        storeId,
        addressId,
        paymentType,
        pickup ? 2 : 1,
        '',
        jsonEncode(cartIds),
        false,
        '',
        null,
        0,
        null,
      );
      return json is Map && json['status'] == 1 && '${json['payment_status']}' == '1';
    } catch (_) {
      return false;
    } finally {
      await prefSetInt('bookedOrderId', 0);
    }
  }

  /// The Vipps redirect for an order; null when initiation failed.
  Future<String?> vippsRedirect(int orderId) async => (await vippsInitiate(orderId)).url;

  /// Dispatch v1 (CONTRACT §1.2): Vipps' start, with the refusal kept — `vipps/initiate` re-runs the gate and can
  /// answer 422 `DELIVERY_UNAVAILABLE` (the unpaid order was cancelled; nothing was authorised), with the closed quote.
  /// [dispatchQuoteId]: the gate's quote (`dispatch_quote_id`), only for courier delivery in a courier_first region.
  Future<({String? url, int status, String? error, DispatchQuote? quote})> vippsInitiate(int orderId, {int? dispatchQuoteId}) async {
    if (_off) return (url: null, status: 0, error: null, quote: null);
    try {
      final json = await CheckoutRepo().initiateVippsViaBackend(orderId, clientErrors: true, dispatchQuoteId: dispatchQuoteId);
      final status = json is Map ? ((json['http_status'] as num?)?.toInt() ?? 200) : 0;
      if (json is Map && (json['status'] == 1 || json['status'] == true)) {
        final url = json['redirect_url'] ?? json['redirectUrl'];
        if (url != null && '$url'.isNotEmpty) {
          prefSetInt('vipps_pending_order_id', orderId);
          return (url: '$url', status: status, error: null, quote: null);
        }
      }
      if (json is Map) return (url: null, status: status, error: json['error']?.toString(), quote: DispatchQuote.fromJson(json['quote']));
    } catch (_) {
      // Fall through.
    }
    return (url: null, status: 0, error: null, quote: null);
  }

  /// Dispatch v1 (CONTRACT §1.1): the gate for courier delivery from this store to the address (`address_id`, or
  /// `lat` + `lng`). Null when the server has no answer (offline, a guest, an older server without the route) — the
  /// screen then keeps today's behaviour, as with `commit_mode` null.
  Future<DispatchQuote?> dispatchQuote({required int storeId, int? addressId, double? lat, double? lng}) async {
    if (_off) return null;
    final auth = OpsCustomerApi.authParams();
    if (auth == null || storeId <= 0) return null;
    final q = <String, String>{
      ...auth,
      'store_id': '$storeId',
      if (addressId != null && addressId > 0)
        'address_id': '$addressId'
      else if (lat != null && lng != null) ...{'lat': '$lat', 'lng': '$lng'},
    };
    try {
      final r = await ApiBaseHelper(baseUrl: BaseUrl.domain).getAllowClientError('$dispatchQuotePath?${Uri(queryParameters: q).query}');
      if (r.statusCode >= 400) return null;
      return DispatchQuote.fromJson(r.data);
    } catch (_) {
      return null;
    }
  }

  static const String dispatchQuotePath = 'api/ops/customer/dispatch/quote';
}
