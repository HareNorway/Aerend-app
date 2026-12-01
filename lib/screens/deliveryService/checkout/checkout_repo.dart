import 'package:dio/dio.dart';

import '../../../constant/constant.dart';
import '../../../networking/api_base_helper.dart';
import '../../../networking/feed/feed_attribution.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../common/orderCart/order_cart_repo.dart';

class CheckoutRepo {
  final ApiBaseHelper _apiBaseHelper = ApiBaseHelper();

  /// Dispatch v1 (CONTRACT-V1 §1.2): the form field that carries the dispatch quote's id in `store-place-order` and
  /// `vipps/initiate`. Not `quote_id`: that is the pricing engine's fee quote (Customer v2 Step 1), left as it is.
  static const String dispatchQuoteField = 'dispatch_quote_id';

  /// Perf review C5: placing the order, the Stripe intent and the Vipps start / confirm talk to the payment provider
  /// inside the request, so they keep the payment profile's longer wait instead of the 20 s default — a cut-off here
  /// could leave the customer paid with no answer on screen.
  static Future<T> _betaling<T>(Future<T> Function() call) => ApiTimeouts.payment.run(call);

  /// Customer v2 Step 1: [flex] asks for the «Innen 2 timer» price (pricing.flex_window); with [clientErrors]
  /// a 4xx body (e.g. 422 `OUT_OF_COVERAGE` from the pricing engine) comes back instead of throwing.
  callOrderPreviewApi({bool flex = false, bool clientErrors = false, bool? useFreeDelivery}) async {
    final ownerId = OrderCartRepo().resolveCartOwnerId();
    final body = {
        ApiParam.paramUserId:
            ownerId.isNotEmpty ? ownerId : prefGetInt(prefUserId),
        ApiParam.paramAddressId: prefGetInt(prefNewDeliveryAddressId),
        if (flex) 'flex': 1,
        // Points plan Step 4: a ready «Gratis levering» premie applies unless the customer unticked it.
        if (useFreeDelivery != null) 'use_free_delivery': useFreeDelivery ? 1 : 0,
      };
    if (clientErrors) {
      final r = await _apiBaseHelper.postAllowClientError(ApiConst.endPointOrderPreview, body: body);
      return r.data;
    }
    final response = await _apiBaseHelper.post(
      ApiConst.endPointOrderPreview,
      body: body,
    );
    return response;
  }

  callPromoCodeApi({int? serviceCateId}) async {
    final response = await _apiBaseHelper.post(
      ApiConst.endPointPromoCodeList,
      body: {
        ApiParam.paramUserId: prefGetInt(prefUserId),
        ApiParam.paramAccessToken: prefGetString(prefAccessToken),
        ApiParam.paramServiceCatId:
            serviceCateId ?? prefGetInt(prefSelectedServiceCateId),
      },
    );
    return response;
  }

  applyPromoCodeApi(
    String promoCode,
    double orderAmount,
    int serviceCategoryId,
  ) async {
    final response = await _apiBaseHelper.post(
      ApiConst.endPointApplyPromoCode,
      body: {
        ApiParam.paramUserId: prefGetInt(prefUserId),
        ApiParam.paramAccessToken: prefGetString(prefAccessToken),
        ApiParam.paramServiceCatId: serviceCategoryId,
        ApiParam.paramSelectLanguage: resolveSelectedLanguage(),
        ApiParam.paramPromoCode: promoCode,
        ApiParam.paramOrderAmount: orderAmount,
      },
    );
    return response;
  }

  callStorePlaceOrderApi(
    int storeId,
    int address,
    int paymentType,
    int takenType,
    String additionalInfo,
    String productList,
    bool credit,
    String promoCode,
    String? scheduleDateTime,
    double? tip,
    MultipartFile? multipartFile, {
    String? quoteId,
    bool flex = false,
    bool clientErrors = false,
    String? companyName,
    String? companyOrgNr,
    bool? useFreeDelivery,
    int? premieLineClaimId,
    int? dispatchQuoteId,
  }) async {
    // Customer v2 Step 1: with [clientErrors] a 422 (`QUOTE_EXPIRED`, `OUT_OF_COVERAGE`) comes back as its body.
    // Dispatch v1 (CONTRACT §1.2): the HTTP status rides along as `http_status` — 422 `DELIVERY_UNAVAILABLE` and
    // 409 `QUOTE_CHANGED` are told apart by the status and the `error` code.
    final post = clientErrors
        ? ((String url, {required Map<String, dynamic> body}) async {
            final r = await _apiBaseHelper.postFormDataAllowClientError(url, body: body);
            final data = r.data;
            return data is Map<String, dynamic> ? <String, dynamic>{...data, 'http_status': r.statusCode} : data;
          })
        : ((String url, {required Map<String, dynamic> body}) => _apiBaseHelper.postFormData(url, body: body));
    final response = await _betaling(() async => await post(
      ApiConst.endPointDsPlaceOrder,
      body: {
        ApiParam.paramUserId: prefGetInt(prefUserId),
        ApiParam.paramAccessToken: prefGetString(prefAccessToken),
        ApiParam.paramServiceCatId: prefGetInt(prefSelectedServiceCateId),
        ApiParam.paramStoreId: storeId,
        ApiParam.paramOrderId: prefGetInt('bookedOrderId') == 0
            ? null
            : prefGetInt('bookedOrderId'),
        ApiParam.paramAddress: address,
        ApiParam.paramPaymentType: paymentType,
        ApiParam.paramAdditionalInfo: additionalInfo,
        ApiParam.paramProductList: productList,
        ApiParam.paramUserTakenType: takenType,
        ApiParam.paramPromoCode: promoCode,
        ApiParam.paramCredit: credit,
        ApiParam.paramCardId: 0,
        ApiParam.paramScheduleDateTime: scheduleDateTime,
        ApiParam.paramTip: tip,
        // The feed post this basket came from (backend plan Step 9).
        if (FeedAttribution.forStore(storeId) case final post?) 'source_post_id': post,
        // Customer v2 Step 1 (pricing spec §2.4): the quote the customer saw is the fee.
        if (quoteId != null) 'quote_id': quoteId,
        if (flex) 'flex': 1,
        // Points plan Step 4: the «Gratis levering» premie, on unless unticked.
        if (useFreeDelivery != null) 'use_free_delivery': useFreeDelivery ? 1 : 0,
        // Points plan follow-up (points spec §6.2 kode): a premie from this store as a 0 kr line.
        if (premieLineClaimId != null) 'premie_line_claim_id': premieLineClaimId,
        // Dispatch v1 (CONTRACT §1.2): the dispatch quote the customer saw — only in a courier_first region.
        if (dispatchQuoteId != null) dispatchQuoteField: dispatchQuoteId,
        // Payments plan Step 3 (payments spec v1.3 §2.1): Bedriftskvittering — the company on the receipt.
        if (companyOrgNr != null && companyOrgNr.isNotEmpty) 'company_org_nr': companyOrgNr,
        if (companyOrgNr != null && companyOrgNr.isNotEmpty && (companyName ?? '').isNotEmpty) 'company_name': companyName,
        // ApiParam.paramPrescription: multipartFile
      },
    ));
    if (response is Map && (response['status'] == 1 || response['status'] == true)) {
      FeedAttribution.clear(storeId);
    }
    return response;
  }

  getPaymentIntentApi(double amount) async {
    final response = await _betaling(() => _apiBaseHelper.post(
      ApiConst.endPointPaymentIntent,
      body: {
        ApiParam.paramUserId: prefGetInt(prefUserId),
        ApiParam.paramAccessToken: prefGetString(prefAccessToken),
        ApiParam.paramAmount: amount,
      },
    ));
    return response;
  }

  /// [clientErrors] (Dispatch v1, CONTRACT §1.2): a 4xx body comes back with its `http_status` instead of throwing —
  /// `vipps/initiate` can answer 422 `DELIVERY_UNAVAILABLE`.
  initiateVippsViaBackend(int orderId, {bool clientErrors = false, int? dispatchQuoteId}) async {
    final body = {
      'order_id': orderId,
      if (dispatchQuoteId != null) dispatchQuoteField: dispatchQuoteId,
      ApiParam.paramUserId: prefGetInt(prefUserId),
      ApiParam.paramAccessToken: prefGetString(prefAccessToken),
    };
    if (clientErrors) {
      final r = await _betaling(() => _apiBaseHelper.postAllowClientError(ApiConst.endPointVippsInitiate, body: body));
      final data = r.data;
      return data is Map<String, dynamic> ? <String, dynamic>{...data, 'http_status': r.statusCode} : data;
    }
    final response = await _betaling(() => _apiBaseHelper.post(
      ApiConst.endPointVippsInitiate,
      body: body,
    ));
    return response;
  }

  confirmVippsViaBackend(int orderId) async {
    final response = await _betaling(() => _apiBaseHelper.post(
      ApiConst.endPointVippsConfirm,
      body: {
        'order_id': orderId,
        ApiParam.paramUserId: prefGetInt(prefUserId),
        ApiParam.paramAccessToken: prefGetString(prefAccessToken),
      },
    ));
    return response;
  }
}
