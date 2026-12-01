import 'package:dio/dio.dart' show MultipartFile;

import '../../networking/api_base_helper.dart';
import '../../utils/shared_pref_utill.dart';
import '../../utils/utils.dart';
import 'aegil_app_models.dart';
import 'chat_card_models.dart';
import 'suggestion_models.dart';

/// The Ægil screen's calls (agil-3 Phase 7): chat turns, the suggestion
/// tray by context, feedback on a suggestion, "Mens du var borte", the trust
/// ledger, C3 photo and C4 door. Same auth shape as [AegilRepo].
///
/// Screens take an [AegilAppApi] so tests can inject a fake; this class is
/// the network implementation.
abstract class AegilAppApi {
  /// One chat turn. [storeId], [category] and [recipient] (sent as `for`)
  /// are the context Ægil was opened with (D-K20).
  ///
  /// Customer Step 5: [conversationId] continues a chat (`cv_…`); [orderId]
  /// is the order «Spør Ægil» was opened from on its tracking view.
  ///
  /// Assistant cost plan Step 6: [chipId] is a tapped chip's intent id (the
  /// server answers it in code or composes without its router), [screen] is
  /// where Ægil was opened, [sessionId] the assistant session to continue.
  Future<AegilTurn?> chat({String? text, String? intent, int? storeId, String? category, String? recipient, String? conversationId, int? orderId, String? chipId, String? screen, int? sessionId});

  /// Assistant cost plan Step 6: a thumb on one answer (`POST assistant/feedback`).
  Future<bool> feedback(int turnId, {required bool up}) async => false;

  /// Customer Step 5: the customer's chats, newest first, and one chat's
  /// lines — the screen resumes the last one after a relaunch.
  Future<List<AegilSamtale>> conversations();
  Future<List<AegilSamtaleLinje>?> conversation(String id);

  /// «Ny prat»: the chat is closed; the next line starts a new one.
  Future<bool> closeConversation(String id);

  /// The customer's tap on a cart proposal (`pa_…`): the card back as a
  /// receipt — or [feil], the server's words, when it could not be done.
  Future<({AeVerktoy? kort, String? feil})> applyAction(String id);

  /// Angre: the basket as it was before the tap.
  Future<({AeVerktoy? kort, String? feil})> undoAction(String id);

  /// «Aldri dette» on a Hjem float: stored as a product exclusion.
  Future<bool> neverProduct(int storeProductId);

  Future<List<Suggestion>> suggestions({String? context});
  Future<bool> add(int suggestionId);
  Future<bool> dismiss(int suggestionId);
  Future<bool> never(int suggestionId, String reasonCode);
  Future<List<AwayItem>> away();
  /// Gap Step 1: marks Ægil's actions seen (`POST agent/me/away/seen`).
  Future<bool> awaySeen();
  /// Gap Step 3: everything Ægil did in the last [days] (`GET agent/me/actions`).
  Future<List<AwayItem>> actions({int days = 30});
  Future<TrustLedger?> trustLedger();

  /// Customer Step 12: this month's summary for Meg's row (null hides it).
  Future<MonthlySummary?> monthlySummary() async => null;
  Future<AegilTurn?> photoOrder(List<String> items);
  Future<String?> doorNote(String note);

  // agil-4: the Meg tab.
  Future<List<Occasion>> occasions();
  Future<List<Occasion>> addOccasion({required String person, required String date, String? label});
  Future<List<Occasion>> removeOccasion(int id);
  Future<List<ShoppingListItem>> shoppingList();

  // Customer Step 7: learned patterns, the level-3 merge's lines and receipts, the push invitation.
  // Plain defaults, so a fake that does not know them still compiles.
  Future<List<LearnedPatternItem>> patterns() async => const [];
  Future<LearnedPatternItem?> decidePattern(int id, {required bool confirm}) async => null;
  Future<List<AgentLine>> agentLines() async => const [];
  Future<bool> undoLine(int cartId) async => false;
  Future<bool> undoAgentAction(int actionId) async => false;
  Future<bool> pushInvite({required bool accept}) async => false;

  // Customer Step 8: Ukeshandel — the week's basket, its review, the level-3
  // checkout (one confirmation per store), the dinner plan, the list's chips.
  // `feil` carries the server's words when a call is refused.
  Future<WeeklyView?> weekly() async => null;
  Future<({WeeklyOrder? weekly, String? feil})> buildWeekly({bool force = false}) async => (weekly: null, feil: null);
  Future<WeeklyOrder?> weeklyLine(int id, int lineId, String action, {int? qty}) async => null;
  Future<WeeklyOrder?> weeklySkip(int id) async => null;
  Future<({bool ok, String? feil})> weeklyBasket(int id) async => (ok: false, feil: null);
  Future<({WeeklyConfirmation? conf, String? feil})> weeklyCheckout(int id) async => (conf: null, feil: null);
  Future<({WeeklyConfirmResult? res, String? feil})> weeklyConfirm(int id, String confirmToken, {String payment = 'vipps'}) async => (res: null, feil: null);
  Future<List<DinnerDay>?> setDinnerPlan(String week, int weekday, {String? choiceType, int? storeProductId}) async => null;
  Future<List<ShoppingListItem>?> toggleListItem(int id) async => null;
  Future<List<ShoppingListItem>?> removeListItem(int id) async => null;

  // Customer v2 Step 6: «Fast ukeshandel» (`agent/me/standing`). null: none yet, or the flag is off.
  Future<StandingView?> standing() async => null;
  Future<({StandingView? standing, String? confirmationUrl, String? feil})> standingCreate({required int scheduleDow, required String window, required int capKr, required String paymentMethod, String? paymentMethodId, required String consentVersion}) async => (standing: null, confirmationUrl: null, feil: null);
  Future<StandingView?> standingUpdate({int? scheduleDow, String? window, int? capKr}) async => null;
  Future<StandingView?> standingSync() async => null;
  Future<({StandingView? standing, String? feil})> standingPause() async => (standing: null, feil: null);
  Future<({StandingView? standing, String? feil})> standingResume() async => (standing: null, feil: null);
  Future<({StandingView? standing, String? feil})> standingEnd() async => (standing: null, feil: null);

  // Customer Step 9: the customer agents. `feil` carries the server's words when refused.
  Future<({GiftResult? gift, String? feil})> giftBrief({String text = '', Map<String, dynamic> fields = const {}}) async => (gift: null, feil: null);
  Future<GiftResult?> giftMore(int id) async => null;
  Future<GiftResult?> giftCard(int id, String action, {String? text}) async => null;
  Future<({GiftResult? gift, String? feil})> giftChoose(int id, int storeProductId) async => (gift: null, feil: null);
  Future<bool> giftAttach(int id, int orderId) async => false;
  Future<({ReorderResult? scan, String? feil})> reorderScan({String? filePath, String? dataUrl}) async => (scan: null, feil: null);
  Future<({ReorderResult? scan, String? feil})> reorderChoose(int id, {int? storeProductId, bool add = false}) async => (scan: null, feil: null);
  Future<DoorResult?> doorParse(int addressId, String text) async => null;
  Future<DoorResult?> doorConfirm(int id, {Map<String, dynamic> fields = const {}, bool codeConsent = false}) async => null;
  Future<DoorResult?> doorUndo(int id) async => null;
}

class AegilAppRepo implements AegilAppApi {
  ApiBaseHelper get _api => ApiBaseHelper(baseUrl: ApiConst.baseAgentUrl);

  /// Perf review C5: the calls where the server waits for a language model (the chat turn, the weekly basket, the
  /// dinner plan, gifts, the package scan, the door text) keep a longer wait than the 20 s default; the two that
  /// place / confirm a payment keep the payment profile's. Every other call here is a plain read or write.
  static Future<T> _ai<T>(Future<T> Function() call) => ApiTimeouts.ai.run(call);
  static Future<T> _betaling<T>(Future<T> Function() call) => ApiTimeouts.payment.run(call);

  Map<String, dynamic> _auth() => {
    ApiParam.paramUserId: prefGetInt(prefUserId),
    ApiParam.paramAccessToken: prefGetString(prefAccessToken),
  };

  Map<String, dynamic> _near() {
    final p = prefGetLatLng();
    return {'lat': p.latitude, 'lng': p.longitude};
  }

  String _query(Map<String, dynamic> params) => Uri(
    queryParameters: params.map((k, v) => MapEntry(k, v?.toString() ?? '')),
  ).query;

  Map<String, dynamic>? _ok(dynamic response) {
    if (response is! Map) return null;
    final json = response.cast<String, dynamic>();
    return json['status'] == 1 ? json : null;
  }

  @override
  Future<AegilTurn?> chat({String? text, String? intent, int? storeId, String? category, String? recipient, String? conversationId, int? orderId, String? chipId, String? screen, int? sessionId}) async {
    try {
      final json = _ok(await _ai(() => _api.post('chat', body: {
        ..._auth(),
        if (text != null) 'text': text,
        if (intent != null) 'intent': intent,
        if (chipId != null) 'chip_id': chipId,
        if (screen != null) 'screen': screen,
        if (sessionId != null) 'session_id': sessionId,
        if (storeId != null) 'store_id': storeId,
        if (category != null) 'category': category,
        if (recipient != null) 'for': recipient,
        if (conversationId != null) 'conversation_id': conversationId,
        if (orderId != null) 'order_id': orderId,
        // The delivery point Søk uses, so «billigst i nærheten» searches the stores that deliver here.
        ..._near(),
      })));
      return json == null ? null : AegilTurn.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> feedback(int turnId, {required bool up}) async {
    try {
      // /api/assistant/, next to /api/agent/ (the same domain and dev-env override).
      final api = ApiBaseHelper(baseUrl: ApiConst.baseAgentUrl.replaceFirst(RegExp(r'agent/$'), 'assistant/'));
      final json = await api.post('feedback', body: {..._auth(), 'turn_id': turnId, 'value': up ? 'up' : 'down'});
      return json is Map && json['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<AegilSamtale>> conversations() async {
    try {
      final json = _ok(await _api.get('chat/conversations?${_query(_auth())}'));
      return ((json?['conversations'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AegilSamtale.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<AegilSamtaleLinje>?> conversation(String id) async {
    try {
      final json = _ok(await _api.get('chat/conversations/$id?${_query(_auth())}'));
      if (json == null) return null;
      return ((json['messages'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AegilSamtaleLinje.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> closeConversation(String id) async {
    try {
      return _ok(await _api.post('chat/conversations/$id/close', body: _auth())) != null;
    } catch (_) {
      return false;
    }
  }

  Future<({AeVerktoy? kort, String? feil})> _action(String id, String what) async {
    try {
      final r = await _api.post('chat/actions/$id/$what', body: _auth());
      final json = _ok(r);
      if (json != null && json['card'] is Map) return (kort: AeVerktoy.fromJson((json['card'] as Map).cast<String, dynamic>()), feil: null);
      return (kort: null, feil: r is Map ? r['message'] as String? : null);
    } catch (_) {
      return (kort: null, feil: null);
    }
  }

  @override
  Future<({AeVerktoy? kort, String? feil})> applyAction(String id) => _action(id, 'apply');

  @override
  Future<({AeVerktoy? kort, String? feil})> undoAction(String id) => _action(id, 'undo');

  @override
  Future<bool> neverProduct(int storeProductId) async {
    try {
      return _ok(await _api.post('me/never', body: {..._auth(), 'store_product_id': storeProductId})) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Suggestion>> suggestions({String? context}) async {
    try {
      final json = _ok(await _api.get('me/suggestions?${_query({..._auth(), if (context != null) 'context': context})}'));
      if (json == null) return const [];
      return ((json['suggestions'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Suggestion.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> add(int suggestionId) => _feedback('me/suggestions/$suggestionId/add');

  @override
  Future<bool> dismiss(int suggestionId) => _feedback('me/suggestions/$suggestionId/dismiss');

  @override
  Future<bool> awaySeen() => _feedback('me/away/seen');

  // ── Customer Step 7 ──────────────────────────────────────────────────────

  @override
  Future<List<LearnedPatternItem>> patterns() async {
    try {
      final json = _ok(await _api.get('me/patterns?${_query(_auth())}'));
      if (json == null) return const [];
      return ((json['patterns'] as List?) ?? const []).whereType<Map>().map((e) => LearnedPatternItem.fromJson(e.cast<String, dynamic>())).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<LearnedPatternItem?> decidePattern(int id, {required bool confirm}) async {
    try {
      final json = _ok(await _api.post('me/patterns/$id/${confirm ? 'confirm' : 'reject'}', body: _auth()));
      return json != null && json['pattern'] is Map ? LearnedPatternItem.fromJson((json['pattern'] as Map).cast<String, dynamic>()) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<AgentLine>> agentLines() async {
    try {
      final json = _ok(await _api.get('me/cart/agent-lines?${_query(_auth())}'));
      if (json == null) return const [];
      return ((json['lines'] as List?) ?? const []).whereType<Map>().map((e) => AgentLine.fromJson(e.cast<String, dynamic>())).toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> undoLine(int cartId) => _feedback('me/cart/lines/$cartId/undo');

  @override
  Future<bool> undoAgentAction(int actionId) => _feedback('me/agent_actions/$actionId/undo');

  @override
  Future<bool> pushInvite({required bool accept}) => _feedback('me/push-invite', {'accept': accept});

  @override
  Future<List<AwayItem>> actions({int days = 30}) async {
    try {
      final json = _ok(await _api.get('me/actions?${_query({..._auth(), 'days': '$days'})}'));
      if (json == null) return const [];
      return ((json['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AwayItem.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> never(int suggestionId, String reasonCode) => _feedback('me/suggestions/$suggestionId/never', {'reason_code': reasonCode});

  Future<bool> _feedback(String path, [Map<String, dynamic> extra = const {}]) async {
    try {
      return _ok(await _api.post(path, body: {..._auth(), ...extra})) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<AwayItem>> away() async {
    try {
      final json = _ok(await _api.get('me/away?${_query(_auth())}'));
      if (json == null) return const [];
      return ((json['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => AwayItem.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<TrustLedger?> trustLedger() async {
    try {
      final json = _ok(await _api.get('me/trust-ledger?${_query(_auth())}'));
      final ledger = json?['ledger'];
      return ledger is Map ? TrustLedger.fromJson(ledger.cast<String, dynamic>()) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MonthlySummary?> monthlySummary() async {
    try {
      final json = _ok(await _api.get('me/monthly-summary?${_query(_auth())}'));
      final s = json?['summary'];
      return s is Map ? MonthlySummary.fromJson(s.cast<String, dynamic>()) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AegilTurn?> photoOrder(List<String> items) async {
    try {
      final json = _ok(await _ai(() => _api.post('photo-order', body: {..._auth(), 'items': items})));
      return json == null ? null : AegilTurn.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> doorNote(String note) async {
    try {
      final json = _ok(await _ai(() => _api.post('door-note', body: {..._auth(), 'note': note})));
      return json?['courier_line'] as String?;
    } catch (_) {
      return null;
    }
  }

  List<Occasion> _occasionList(Map<String, dynamic>? json) => ((json?['occasions'] as List?) ?? const [])
      .whereType<Map>()
      .map((e) => Occasion.fromJson(e.cast<String, dynamic>()))
      .toList();

  @override
  Future<List<Occasion>> occasions() async {
    try {
      return _occasionList(_ok(await _api.get('me/occasions?${_query(_auth())}')));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<Occasion>> addOccasion({required String person, required String date, String? label}) async {
    try {
      return _occasionList(_ok(await _api.post('me/occasions', body: {..._auth(), 'person': person, 'date': date, if (label != null) 'label': label})));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<Occasion>> removeOccasion(int id) async {
    try {
      return _occasionList(_ok(await _api.delete('me/occasions/$id?${_query(_auth())}')));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<ShoppingListItem>> shoppingList() async {
    try {
      final json = _ok(await _api.get('me/shopping-list?${_query(_auth())}'));
      return _items(json) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  List<ShoppingListItem>? _items(Map<String, dynamic>? json) => json == null
      ? null
      : ((json['items'] as List?) ?? const []).whereType<Map>().map((e) => ShoppingListItem.fromJson(e.cast<String, dynamic>())).toList();

  // Customer Step 8.

  /// A refused call's words (`status 0`): the message, else null.
  String? _feil(dynamic response) => response is Map && response['status'] != 1 ? (response['message'] as String?) : null;

  WeeklyOrder? _weekly(Map<String, dynamic>? json) => json?['weekly'] is Map ? WeeklyOrder.fromJson((json!['weekly'] as Map).cast<String, dynamic>()) : null;

  @override
  Future<WeeklyView?> weekly() async {
    try {
      final json = _ok(await _api.get('me/weekly?${_query(_auth())}'));
      return json == null ? null : WeeklyView.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({WeeklyOrder? weekly, String? feil})> buildWeekly({bool force = false}) async {
    try {
      final r = await _ai(() => _api.post('me/weekly/build', body: {..._auth(), if (force) 'force': true}));
      return (weekly: _weekly(_ok(r)), feil: _feil(r));
    } catch (_) {
      return (weekly: null, feil: null);
    }
  }

  @override
  Future<WeeklyOrder?> weeklyLine(int id, int lineId, String action, {int? qty}) async {
    try {
      return _weekly(_ok(await _api.post('me/weekly/$id/lines/$lineId', body: {..._auth(), 'action': action, if (qty != null) 'qty': qty})));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<WeeklyOrder?> weeklySkip(int id) async {
    try {
      return _weekly(_ok(await _api.post('me/weekly/$id/skip', body: _auth())));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({bool ok, String? feil})> weeklyBasket(int id) async {
    try {
      final r = await _api.post('me/weekly/$id/basket', body: _auth());
      return (ok: _ok(r) != null, feil: _feil(r));
    } catch (_) {
      return (ok: false, feil: null);
    }
  }

  @override
  Future<({WeeklyConfirmation? conf, String? feil})> weeklyCheckout(int id) async {
    try {
      final r = await _betaling(() => _api.post('me/weekly/$id/checkout', body: _auth()));
      final json = _ok(r);
      return (conf: json == null ? null : WeeklyConfirmation.fromJson(json), feil: _feil(r));
    } catch (_) {
      return (conf: null, feil: null);
    }
  }

  @override
  Future<({WeeklyConfirmResult? res, String? feil})> weeklyConfirm(int id, String confirmToken, {String payment = 'vipps'}) async {
    try {
      final r = await _betaling(() => _api.post('me/weekly/$id/confirm', body: {..._auth(), 'confirm_token': confirmToken, 'payment': payment}));
      final json = _ok(r);
      return (res: json == null ? null : WeeklyConfirmResult.fromJson(json), feil: _feil(r));
    } catch (_) {
      return (res: null, feil: null);
    }
  }

  // Customer v2 Step 6.

  StandingView? _standing(Map<String, dynamic>? json) => json?['standing'] is Map ? StandingView.fromJson((json!['standing'] as Map).cast<String, dynamic>()) : null;

  /// The error code of a refused call (`error`), else null.
  String? _kode(dynamic response) => response is Map && response['status'] != 1 ? (response['error'] as String? ?? response['message'] as String?) : null;

  @override
  Future<StandingView?> standing() async {
    try {
      return _standing(_ok(await _api.get('me/standing?${_query(_auth())}')));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({StandingView? standing, String? confirmationUrl, String? feil})> standingCreate({required int scheduleDow, required String window, required int capKr, required String paymentMethod, String? paymentMethodId, required String consentVersion}) async {
    try {
      final r = await _api.post('me/standing', body: {..._auth(), 'schedule_dow': scheduleDow, 'window': window, 'cap_kr': capKr, 'payment_method': paymentMethod, if (paymentMethodId != null) 'payment_method_id': paymentMethodId, 'consent_version': consentVersion});
      final json = _ok(r);
      return (standing: _standing(json), confirmationUrl: json?['confirmation_url'] as String?, feil: _kode(r));
    } catch (_) {
      return (standing: null, confirmationUrl: null, feil: null);
    }
  }

  @override
  Future<StandingView?> standingUpdate({int? scheduleDow, String? window, int? capKr}) async {
    try {
      return _standing(_ok(await _api.post('me/standing', body: {..._auth(), '_method': 'PUT', if (scheduleDow != null) 'schedule_dow': scheduleDow, if (window != null) 'window': window, if (capKr != null) 'cap_kr': capKr})));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StandingView?> standingSync() async {
    try {
      return _standing(_ok(await _api.post('me/standing/sync', body: _auth())));
    } catch (_) {
      return null;
    }
  }

  Future<({StandingView? standing, String? feil})> _standingDo(String path) async {
    try {
      final r = await _api.post('me/standing/$path', body: _auth());
      return (standing: _standing(_ok(r)), feil: _kode(r));
    } catch (_) {
      return (standing: null, feil: null);
    }
  }

  @override
  Future<({StandingView? standing, String? feil})> standingPause() => _standingDo('pause');

  @override
  Future<({StandingView? standing, String? feil})> standingResume() => _standingDo('resume');

  @override
  Future<({StandingView? standing, String? feil})> standingEnd() => _standingDo('end');

  @override
  Future<List<DinnerDay>?> setDinnerPlan(String week, int weekday, {String? choiceType, int? storeProductId}) async {
    try {
      final json = _ok(await _ai(() => _api.post('me/dinner_plans/$week', body: {
        ..._auth(),
        'weekday': weekday,
        if (choiceType != null) 'choice_type': choiceType,
        if (storeProductId != null) 'store_product_id': storeProductId,
      })));
      return json == null ? null : ((json['plan'] as List?) ?? const []).whereType<Map>().map((e) => DinnerDay.fromJson(e.cast<String, dynamic>())).toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ShoppingListItem>?> toggleListItem(int id) async {
    try {
      return _items(_ok(await _api.post('me/shopping-list/$id/toggle', body: _auth())));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ShoppingListItem>?> removeListItem(int id) async {
    try {
      return _items(_ok(await _api.post('me/shopping-list/$id/remove', body: _auth())));
    } catch (_) {
      return null;
    }
  }

  // Customer Step 9.

  GiftResult? _gift(Map<String, dynamic>? json) => json?['gift'] is Map ? GiftResult.fromJson((json!['gift'] as Map).cast<String, dynamic>()) : null;
  ReorderResult? _scan(Map<String, dynamic>? json) => json?['scan'] is Map ? ReorderResult.fromJson((json!['scan'] as Map).cast<String, dynamic>()) : null;
  DoorResult? _door(Map<String, dynamic>? json) => json?['door'] is Map ? DoorResult.fromJson((json!['door'] as Map).cast<String, dynamic>()) : null;

  @override
  Future<({GiftResult? gift, String? feil})> giftBrief({String text = '', Map<String, dynamic> fields = const {}}) async {
    try {
      final r = await _ai(() => _api.post('me/gifts/brief', body: {..._auth(), if (text.isNotEmpty) 'text': text, ...fields}));
      return (gift: _gift(_ok(r)), feil: _feil(r));
    } catch (_) {
      return (gift: null, feil: null);
    }
  }

  @override
  Future<GiftResult?> giftMore(int id) async {
    try {
      return _gift(_ok(await _ai(() => _api.post('me/gifts/$id/more', body: _auth()))));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<GiftResult?> giftCard(int id, String action, {String? text}) async {
    try {
      return _gift(_ok(await _ai(() => _api.post('me/gifts/$id/card', body: {..._auth(), 'action': action, if (text != null) 'text': text}))));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({GiftResult? gift, String? feil})> giftChoose(int id, int storeProductId) async {
    try {
      final r = await _api.post('me/gifts/$id/choose', body: {..._auth(), 'store_product_id': storeProductId});
      return (gift: _gift(_ok(r)), feil: _feil(r));
    } catch (_) {
      return (gift: null, feil: null);
    }
  }

  @override
  Future<bool> giftAttach(int id, int orderId) async {
    try {
      return _ok(await _api.post('me/gifts/$id/attach', body: {..._auth(), 'order_id': orderId})) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<({ReorderResult? scan, String? feil})> reorderScan({String? filePath, String? dataUrl}) async {
    try {
      final r = filePath != null
          ? await _ai(() async => _api.postFormData('me/reorder/scan', body: {..._auth(), 'photo': await MultipartFile.fromFile(filePath, filename: 'pakke.jpg')}))
          : await _ai(() => _api.post('me/reorder/scan', body: {..._auth(), 'image': dataUrl}));
      return (scan: _scan(_ok(r)), feil: _feil(r));
    } catch (_) {
      return (scan: null, feil: null);
    }
  }

  @override
  Future<({ReorderResult? scan, String? feil})> reorderChoose(int id, {int? storeProductId, bool add = false}) async {
    try {
      final r = await _api.post('me/reorder/$id/choose', body: {..._auth(), if (storeProductId != null) 'store_product_id': storeProductId, if (add) 'add': true});
      return (scan: _scan(_ok(r)), feil: _feil(r));
    } catch (_) {
      return (scan: null, feil: null);
    }
  }

  @override
  Future<DoorResult?> doorParse(int addressId, String text) async {
    try {
      return _door(_ok(await _ai(() => _api.post('me/addresses/$addressId/door/parse', body: {..._auth(), 'text': text}))));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<DoorResult?> doorConfirm(int id, {Map<String, dynamic> fields = const {}, bool codeConsent = false}) async {
    try {
      return _door(_ok(await _api.post('me/door/$id/confirm', body: {..._auth(), ...fields, 'code_consent': codeConsent})));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<DoorResult?> doorUndo(int id) async {
    try {
      return _door(_ok(await _api.post('me/door/$id/undo', body: _auth())));
    } catch (_) {
      return null;
    }
  }
}
