import 'package:dio/dio.dart';

import '../../data/ops/fiske_models.dart';
import '../../data/ops/kart_models.dart';
import '../../data/points/points_rules.dart';
import '../../data/ops/sok_models.dart';
import '../../screens/deliveryService/home/ds_home_store_list_pojo.dart';
import '../../screens/deliveryService/searchStore/search_store_dl.dart';
import '../../screens/deliveryService/searchStore/search_store_repo.dart';
import '../../utils/utils.dart';
import '../api_base_helper.dart';
import '../feed/feed_repo.dart';

/// The customer app's calls into the monolith's `ops.customer.*` routes and
/// the few other ops / points / agent reads the Bergen screens make
/// (AGIL-CONTRACT §3.2; `lib/networking/ops/ops_customer_api.dart`).
///
/// Auth is the house `user_id` + `access_token` pair from prefs, sent as query
/// parameters the way every other customer endpoint takes them. Reads that
/// belong to the other branch (`/api/points/...`, `/api/agent/...`, `/api/geo/...`)
/// are *guarded*: a 404, a missing route or any failure returns null and the
/// screen hides the element — the endpoint may not be on this tree yet.
class OpsCustomerApi {
  OpsCustomerApi({ApiBaseHelper? helper})
    : _helper = helper ?? ApiBaseHelper(baseUrl: BaseUrl.domain);

  final ApiBaseHelper _helper;

  static const String _base = 'api/ops/customer/';

  /// False makes every call answer as if offline (null / empty) without
  /// touching the network. The route-build contract test flips it: a screen
  /// that starts a request in `initState` would otherwise leave a Dio timeout
  /// timer pending in the fake-async test zone.
  static bool networkEnabled = true;

  /// `user_id` + `access_token`, or null for a guest.
  static Map<String, String>? authParams() {
    final id = prefGetInt(prefUserId);
    final token = prefGetString(prefAccessToken).trim();
    if (id == 0 || token.isEmpty) return null;
    return {'user_id': '$id', 'access_token': token};
  }

  static String _qs(Map<String, String> params) => params.entries
      .map(
        (e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
      )
      .join('&');

  Future<Map<String, dynamic>?> _get(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) return null;
    final json = await _helper.get('$path?${_qs({...auth, ...query})}');
    return json is Map<String, dynamic> ? json : null;
  }

  Future<Map<String, dynamic>?> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) return null;
    final json = await _helper.post('$path?${_qs(auth)}', body: body);
    return json is Map<String, dynamic> ? json : null;
  }

  /// Null on 404 / missing / any failure: the caller hides the element.
  Future<Map<String, dynamic>?> _guarded(
    Future<Map<String, dynamic>?> Function() call,
  ) async {
    if (!networkEnabled) return null;
    try {
      final json = await call();
      if (json == null) return null;
      // The house envelope: status 0 is a rejection, not data.
      if (json['status'] == 0) return null;
      return json;
    } on AppException {
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── ops.customer.* (agil-1, Phase 1) ───────────────────────────────────

  /// `ops.customer.tracking` — AGIL-CONTRACT §5.1. Throws on failure so the
  /// Sporing screen can show the offline banner with its last payload.
  Future<Map<String, dynamic>> tracking(int orderId) async {
    final json = await _get('${_base}orders/$orderId/tracking');
    if (json == null) throw UnauthorisedException('Ikke innlogget');
    return json;
  }

  /// Live Tracking Step 6 (v1.1 §4.2): the snapshot read with its ETag. `status` 304 means nothing new (`json` null).
  /// Throws on failure (offline), as [tracking] does.
  Future<({int status, Map<String, dynamic>? json, String? etag})> trackingWithEtag(int orderId, {String? etag}) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) throw UnauthorisedException('Ikke innlogget');
    final r = await _helper.getWithHeaders('${_base}orders/$orderId/tracking?${_qs(auth)}', {if (etag != null) 'If-None-Match': etag});
    if (r.status == 304) return (status: 304, json: null, etag: r.etag ?? etag);
    final data = r.data;
    if (data is! Map<String, dynamic> || data['status'] == 0 || r.status >= 400) throw UnauthorisedException('Ikke innlogget');
    return (status: r.status, json: data, etag: r.etag);
  }

  /// `POST ops/customer/realtime/auth` (P3): the Pusher signature for `private-order.{id}` of the customer's own order.
  Future<String?> realtimeAuth(String socketId, String channelName) async {
    final j = await _guarded(() => _post('${_base}realtime/auth', {'socket_id': socketId, 'channel_name': channelName}));
    final auth = j?['auth'];
    return auth is String && auth.isNotEmpty ? auth : null;
  }

  /// Step 10 (v1.1 §6.1): the tracking screen is open — Bud reports faster while somebody watches.
  Future<bool> trackingWatch(int orderId) async => (await _guarded(() => _post('${_base}orders/$orderId/tracking/watch', const {}))) != null;

  /// Dispatch v1 (CONTRACT §1.3): «Avbryt bestillingen» on «Finner bud» — `POST orders/{id}/cancel_booking`. 200
  /// `{"ok": true}`, or 409 `TOO_LATE` when the store already has the order. Throws offline.
  Future<({int status, String? error})> cancelBooking(int orderId) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) throw UnauthorisedException('Ikke innlogget');
    final r = await _helper.postAllowClientError('${_base}orders/$orderId/cancel_booking?${_qs(auth)}', body: const <String, dynamic>{});
    final j = r.data;
    return (status: r.statusCode, error: j is Map ? j['error']?.toString() : null);
  }

  /// Dispatch v3 Step 7 (CONTRACT-V3 §3.2): «Jeg henter selv» on «Vi har ikke funnet et bud ennå» — `POST
  /// orders/{id}/collect_instead` (own order, idempotent). 200 `{"ok": true, "pickup": true}`; 409 `PICKED_UP` once the
  /// courier has the bag (or another refusal code). Throws offline.
  Future<({int status, String? error})> collectInstead(int orderId) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) throw UnauthorisedException('Ikke innlogget');
    final r = await _helper.postAllowClientError('${_base}orders/$orderId/collect_instead?${_qs(auth)}', body: const <String, dynamic>{});
    final j = r.data;
    return (status: r.statusCode, error: j is Map ? j['error']?.toString() : null);
  }

  /// Step 18 (MSA §9.3): «Jeg kommer ned», once per order. `status` 200 on success, 409 when not allowed; throws offline.
  Future<({int status, Map<String, dynamic>? json})> comingDown(int orderId, String idempotencyKey) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) throw UnauthorisedException('Ikke innlogget');
    final r = await _helper.postWithHeaders('${_base}orders/$orderId/tracking/coming_down?${_qs(auth)}', {'Idempotency-Key': idempotencyKey}, body: {'idempotency_key': idempotencyKey});
    return (status: r.statusCode, json: r.data is Map<String, dynamic> ? r.data as Map<String, dynamic> : null);
  }

  /// Step 22: the globe's opening (per order) or the zoom tip (per customer) was shown — the server remembers.
  Future<void> trackingSeen(int orderId, String what) async {
    await _guarded(() => _post('${_base}orders/$orderId/tracking/seen', {'what': what}));
  }

  /// `ops.customer.order_map` (2026-11-14): the store, the door, the courier and the road between — Sporing's real
  /// «På vei» map. Null when it cannot be read (the drawn scene stays).
  Future<AeKartData?> orderMap(int orderId) async {
    final j = await _guarded(() => _get('${_base}orders/$orderId/map'));
    return j == null ? null : AeKartData.fromJson(j);
  }

  /// `ops.customer.store_route` (2026-11-14): the walk from [fra] to a pickup store — Kassen's «Se fullt kart».
  Future<AeKartData?> storeRoute(int storeId, {(double, double)? fra}) async {
    final j = await _guarded(() => _get('${_base}stores/$storeId/route', query: {if (fra != null) 'from': '${fra.$1},${fra.$2}'}));
    return j == null ? null : AeKartData.fromJson(j);
  }

  /// `ops.customer.tracking.events` — the polling fallback.
  Future<Map<String, dynamic>?> events(int orderId, {int since = 0}) =>
      _guarded(
        () =>
            _get('${_base}orders/$orderId/events', query: {'since': '$since'}),
      );

  /// `ops.customer.contact` — `kind` is `call` or `message`.
  Future<Map<String, dynamic>?> contact(
    int orderId, {
    required String kind,
    String? message,
  }) => _post('${_base}orders/$orderId/contact', {
    'kind': kind,
    if (message != null) 'message': message,
  });

  // ── Support v1 (`/api/support`, backend plan Step 5) ─────────────────────

  /// The customer's login, else the guest token from «Finn bestillingen din».
  static Map<String, String>? supportAuth(String? guestToken) =>
      authParams() ?? (guestToken == null || guestToken.isEmpty ? null : {'guest_token': guestToken});

  Future<Map<String, dynamic>?> _support(String method, String path, {Map<String, dynamic> body = const {}, Map<String, String> query = const {}, String? guestToken}) =>
      _guarded(() async {
        final auth = supportAuth(guestToken);
        if (auth == null || !networkEnabled) return null;
        final url = '$path?${_qs({...auth, ...query})}';
        // A support POST (open, send, escalate) may wait for Ægil's first-line answer on the server: the AI
        // profile's longer wait (review C5). The reads and the 3–8 s poll keep the short default.
        final json = method == 'GET' ? await _helper.get(url) : await ApiTimeouts.ai.run(() => _helper.post(url, body: body));
        return json is Map<String, dynamic> ? json : null;
      });

  /// `GET /api/support/config` — public: hours, answer time, phone, e-mail.
  Future<Map<String, dynamic>?> supportConfig() => _guarded(() async {
    if (!networkEnabled) return null;
    final json = await _helper.get('api/support/config');
    return json is Map<String, dynamic> ? json : null;
  });

  Future<Map<String, dynamic>?> supportOpen({required String topic, int? orderId, String? guestToken}) =>
      _support('POST', 'api/support/conversations', body: {'topic': topic, if (orderId != null) 'order_id': orderId}, guestToken: guestToken);

  Future<Map<String, dynamic>?> supportSend(int id, String body, {String? guestToken}) =>
      _support('POST', 'api/support/conversations/$id/messages', body: {'body': body}, guestToken: guestToken);

  Future<Map<String, dynamic>?> supportPoll(int id, int after, {String? guestToken}) =>
      _support('GET', 'api/support/conversations/$id/messages', query: {'after': '$after'}, guestToken: guestToken);

  Future<Map<String, dynamic>?> supportEscalate(int id, {String? guestToken}) =>
      _support('POST', 'api/support/conversations/$id/escalate', guestToken: guestToken);

  Future<Map<String, dynamic>?> supportClose(int id, {String? guestToken}) =>
      _support('POST', 'api/support/conversations/$id/close', guestToken: guestToken);

  Future<Map<String, dynamic>?> supportCases({String? guestToken}) =>
      _support('GET', 'api/support/cases', guestToken: guestToken);

  /// `GET /api/support/conversations` — the customer's conversations (Customer
  /// Step 10: one Hjelp thread per customer continues the open one).
  Future<Map<String, dynamic>?> supportConversations({String? guestToken}) =>
      _support('GET', 'api/support/conversations', guestToken: guestToken);

  /// `POST /api/support/conversations/{id}/rating` (backend plan Step 14) —
  /// the 1-tap «Hvordan var hjelpen?» on a closed conversation, [score] 1–5.
  /// `conversation` is the updated payload (`can_rate: false`, `csat_score`)
  /// on 200, else null; `error` is the 422 code (`ALREADY_RATED`,
  /// `CONVERSATION_OPEN`) when the server refused it. Never throws.
  Future<({Map<String, dynamic>? conversation, String? error})> rateConversation(int id, int score, {String? guestToken}) async {
    const ingen = (conversation: null, error: null);
    if (score < 1 || score > 5 || !networkEnabled) return ingen;
    final auth = supportAuth(guestToken);
    if (auth == null) return ingen;
    try {
      final res = await _helper.postAllowClientError('api/support/conversations/$id/rating?${_qs(auth)}', body: {'score': score});
      final data = res.data is Map<String, dynamic> ? res.data as Map<String, dynamic> : const <String, dynamic>{};
      final c = data['conversation'];
      if (res.statusCode == 200 && data['status'] != 0 && c is Map<String, dynamic>) return (conversation: c, error: null);
      final error = data['error'];
      return (conversation: null, error: error == null ? null : '$error');
    } catch (_) {
      return ingen;
    }
  }

  /// Guest lookup / verify: `(status code, body)`, or null when the server
  /// could not be reached — a 422 is an answer («fant ikke», «feil kode»).
  Future<(int, Map<String, dynamic>)?> supportGuest(String step, Map<String, dynamic> body) async {
    if (!networkEnabled) return null;
    try {
      final res = await ApiHttp.plain.post<dynamic>(
        '${BaseUrl.domain}api/support/guest/$step',
        data: body,
        options: Options(headers: {'Accept': 'application/json'}, validateStatus: (s) => s != null && s < 500),
      );
      final data = res.data;
      return (res.statusCode ?? 0, data is Map<String, dynamic> ? data : <String, dynamic>{});
    } catch (_) {
      return null;
    }
  }

  /// `ops.customer.problem` — `kind` ∈ door, missing, wait, cancel, and the
  /// case kinds missing_item, wrong_item, quality, not_delivered (Step 5).
  Future<Map<String, dynamic>?> problem(
    int orderId, {
    required String kind,
    String? words,
    List<String>? items,
  }) => _post('${_base}orders/$orderId/problem', {
    'kind': kind,
    if (words != null) 'words': words,
    if (items != null) 'items': items,
  });

  /// `ops.customer.code` — "Kode ved levering" on the customer's own order.
  Future<Map<String, dynamic>?> requestCode(int orderId) =>
      _guarded(() => _post('${_base}orders/$orderId/code', const {}));

  // ── Push campaigns (backend plan Step 13) ───────────────────────────────

  /// `POST api/ops/customer/push/{campaign_id}/opened` — the customer opened
  /// an admin campaign push («Push-varsler»). Fire-and-forget: true when the
  /// server counted it, false for a guest, offline or any failure. Never
  /// throws.
  Future<bool> pushOpened(String campaignId) async {
    final id = campaignId.trim();
    if (id.isEmpty) return false;
    final json = await _guarded(
      () => _post('${_base}push/${Uri.encodeComponent(id)}/opened', const {}),
    );
    return json?['counted'] == true;
  }

  // ── the demo panel's real triggers (debug builds only) ───────────────

  /// `POST /api/ops/orders/{id}/transition` — the one write path, driven by
  /// the demo panel on the local stack.
  ///
  /// OPS-TEMP: debug-only and unauthenticated (it acts as the store / courier,
  /// which a customer login cannot prove). Served while `ops.auth.enforce` is
  /// `report` (logged); refused with 401 under `enforce` — the panel then
  /// gets null and shows nothing. Not a customer feature.
  Future<Map<String, dynamic>?> transition(
    int orderId,
    String to, {
    String actorType = 'store',
  }) async {
    if (!networkEnabled) return null;
    try {
      final json = await _helper.post(
        'api/ops/orders/$orderId/transition',
        body: {'to': to, 'actor_type': actorType, 'actor_id': 'demo'},
      );
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// `ops.proof.pin` — the courier's PIN check, driven by the demo panel.
  /// OPS-TEMP: debug-only, same as [transition]: refused under `enforce`.
  Future<Map<String, dynamic>?> proofPin(
    int orderId,
    String pin, {
    int courierId = 0,
  }) async {
    if (!networkEnabled) return null;
    try {
      final json = await _helper.post(
        'api/ops/proof/orders/$orderId/pin',
        body: {'pin': pin, 'courier_id': courierId},
      );
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// `ops.customer.orders`.
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async {
    final json = await ordersJson(limit: limit);
    ordreUtenSvar = json == null;
    return ordersOf(json);
  }

  /// V3-P9-03: the last [orders] call got no answer (offline, 5xx) — its empty list is not «no orders».
  bool ordreUtenSvar = false;

  /// The raw `ops.customer.orders` answer, or null when the server did not
  /// answer. Hjem's saved state (perf review C4) must tell «no orders» — an
  /// answer, which replaces the saved copy — from «offline», which keeps it;
  /// [orders] folds both into an empty list. The same holds for [poserJson],
  /// [launchCategoriesJson] and [myOffersJson].
  Future<Map<String, dynamic>?> ordersJson({int limit = 50}) => _guarded(
        () => _get('${_base}orders', query: {'limit': '$limit'}),
      );

  /// The rows of an [ordersJson] answer.
  static List<Map<String, dynamic>> ordersOf(Map<String, dynamic>? json) => _rows(json?['orders']);

  static List<Map<String, dynamic>> _rows(Object? list) => list is List ? list.whereType<Map<String, dynamic>>().toList() : const [];

  /// `ops.customer.away`.
  Future<Map<String, dynamic>?> awaySummary() =>
      _guarded(() => _get('${_base}away-summary'));

  /// `ops.customer.fiske` — Fjordfiske today: how many daily-catch points
  /// are taken and left (the count `points/me/earn` caps on) and the prize
  /// cadence. Null when offline or logged out: the screens then show no
  /// number rather than a guessed one.
  Future<FiskeDay?> fiske() async {
    final json = await _guarded(() => _get('${_base}fiske'));
    return json == null ? null : FiskeDay.fromJson(json);
  }

  /// `ops.customer.favourites` — the customer's favourite stores, newest
  /// first (`store_ids` plus a row per store). Null when offline or logged out.
  Future<Map<String, dynamic>?> favourites() =>
      _guarded(() => _get('${_base}favourites'));

  /// `ops.customer.favourites.set` — heart or un-heart one store. Null when
  /// the write did not land (offline, logged out, unknown store).
  Future<Map<String, dynamic>?> setFavourite(int storeId, bool favourite) =>
      _guarded(
        () => _post('${_base}favourites/$storeId', {
          'is_favourite': favourite ? 1 : 0,
        }),
      );

  /// `ops.customer.favourite_products` (Bergen Step 9, D4) — the customer's
  /// favourite products, newest first (`product_ids` plus a row per product
  /// with its store). Null when offline or logged out.
  Future<Map<String, dynamic>?> favouriteProducts() =>
      _guarded(() => _get('${_base}favourite-products'));

  /// Onboarding plan Step 3: `ops.customer.onboarding` — the tour / coach-mark
  /// state and the config. Null for a guest or on any failure.
  Future<Map<String, dynamic>?> onboarding() => _guarded(() => _get('${_base}onboarding'));

  /// `ops.customer.onboarding.update` — the server merges (set-once fields,
  /// union of seen sets). Fire-and-forget; null when it did not land.
  Future<Map<String, dynamic>?> setOnboarding(Map<String, Object?> body) =>
      _guarded(() => _post('${_base}onboarding', body));

  /// `ops.customer.favourite_products.set` — heart or un-heart one product.
  /// Null when the write did not land.
  Future<Map<String, dynamic>?> setFavouriteProduct(int productId, bool favourite) =>
      _guarded(
        () => _post('${_base}favourite-products/$productId', {
          'is_favourite': favourite ? 1 : 0,
        }),
      );

  // ── other agil-1 reads (Phase 2+) ───────────────────────────────────────

  /// «Populært i {kategori}» (the Hjem Ark):
  /// `GET /api/ops/products?kind=populaert&service_category_id=` — the
  /// category's live products, most ordered in the last 7 days first.
  /// Empty on failure.
  Future<List<Map<String, dynamic>>> populaert(int categoryId) async {
    final json = await _guarded(() async {
      final j = await _helper.get(
        'api/ops/products?kind=populaert&service_category_id=$categoryId',
      );
      return j is Map<String, dynamic> ? j : null;
    });
    final list = json?['products'];
    return list is List
        ? list.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  /// The Kategori store module's rail (Onboarding plan Step 5, D7):
  /// `GET /api/ops/products?kind=butikk&store_id=` — the store's own live
  /// products, most ordered first, ten at most, and the live count. Null on
  /// failure (the module then shows no rail).
  Future<({List<Map<String, dynamic>> varer, int antall})?> butikkProdukter(int storeId) async {
    final json = await _guarded(() async {
      final j = await _helper.get('api/ops/products?kind=butikk&store_id=$storeId');
      return j is Map<String, dynamic> ? j : null;
    });
    if (json == null) return null;
    final list = json['products'];
    return (
      varer: list is List ? list.whereType<Map<String, dynamic>>().toList() : const <Map<String, dynamic>>[],
      antall: (json['count'] as num?)?.toInt() ?? 0,
    );
  }

  /// Forundringsposer: `GET /api/ops/products?kind=pose`. Empty on failure.
  Future<List<Map<String, dynamic>>> poser() async => poserOf(await poserJson());

  /// The raw answer of [poser], or null when the server did not answer.
  Future<Map<String, dynamic>?> poserJson() => _guarded(() async {
        final j = await _helper.get('api/ops/products?kind=pose');
        return j is Map<String, dynamic> ? j : null;
      });

  /// The bags of a [poserJson] answer.
  static List<Map<String, dynamic>> poserOf(Map<String, dynamic>? json) => _rows(json?['products']);

  /// The pinned "Ærend · Drift" notice for Utforsk. The availability endpoint
  /// is per store and carries no weather note today, so this is null — the
  /// notice stays hidden (plan Phase 2: "else hidden").
  Future<Map<String, dynamic>?> driftNotice({int? storeId}) async {
    // No store: the feed's pinned drift notice on top of Utforsk (backend
    // plan Step 9; this used to return null every time).
    if (storeId == null) return _feedDriftNotice();
    final json = await _guarded(() async {
      final j = await _helper.get(
        'api/ops/store/availability?store_id=$storeId',
      );
      return j is Map<String, dynamic> ? j : null;
    });
    if (json == null || json['note'] == null) return null;
    return json;
  }

  /// `GET /v1/feed/notice` as the drift card reads it: `note` and
  /// `pinned_until` as «HH:mm» local time. Null when there is none or the
  /// feed does not answer.
  Future<Map<String, dynamic>?> _feedDriftNotice() async {
    try {
      final n = await FeedRepo().fetchNotice();
      final note = '${n?['note'] ?? ''}'.trim();
      if (n == null || note.isEmpty) return null;
      final until = DateTime.tryParse('${n['pinned_until'] ?? ''}')?.toLocal();
      String two(int v) => v.toString().padLeft(2, '0');
      return {
        'note': note,
        'pinned_until': until == null ? '' : '${two(until.hour)}:${two(until.minute)}',
        'post_id': n['post_id'],
      };
    } catch (_) {
      return null;
    }
  }

  // ── guarded cross-branch reads ──────────────────────────────────────────

  /// "UNDER KAIEN" finds — agil-2's suggestions tray, `context=under_kaien`.
  /// Hidden on 404 or any failure.
  Future<List<Map<String, dynamic>>> underKaien() async {
    final json = await _guarded(
      () => _get('api/agent/me/suggestions', query: {'context': 'under_kaien'}),
    );
    final list = json?['suggestions'];
    return list is List
        ? list.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  /// `GET /api/points/me/mission` (agil-2's route), guarded.
  Future<Map<String, dynamic>?> mission() =>
      _guarded(() => _get('api/points/mission'));

  /// `POST /api/points/preview` (guarded) — what a basket earns when delivered (points plan Step 1): the checkout's
  /// «+N poeng». Lines are `{product_id, qty}`. Null hides the line.
  Future<int?> pointsPreview({required int storeId, required List<Map<String, int>> lines}) async {
    if (lines.isEmpty) return null;
    final json = await _guarded(() => _post('api/points/preview', {'store_id': storeId, 'lines': lines}));
    final p = json?['points_preview'];
    if (p is! Map || p['enabled'] == false) return null;
    return (p['total'] as num?)?.toInt();
  }

  /// `GET /api/points/me` (guarded) — the Sporing stage overlay's "+X poeng".
  Future<Map<String, dynamic>?> pointsMe() =>
      _guarded(() => _get('api/points/me'));

  /// `GET /api/points/me/ledger?order={id}` (guarded) — Levert's points line.
  Future<Map<String, dynamic>?> pointsForOrder(int orderId) => _guarded(
    () => _get('api/points/me/ledger', query: {'order': '$orderId'}),
  );

  /// `GET /api/points/me/ledger` (guarded) — the latest ledger entries, for
  /// the Ærend-kroner each order earned (Ordrehistorikk).
  Future<List<Map<String, dynamic>>> pointsLedger() async {
    final json = await _guarded(() => _get('api/points/me/ledger'));
    final list = json?['ledger'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : const [];
  }

  /// `GET /api/points/me/referral` (guarded) — the vervebillett code.
  Future<Map<String, dynamic>?> referral() =>
      _guarded(() => _get('api/points/me/referral'));

  /// `GET /api/ops/customer/orders/{id}/receipt` (backend plan Step 4): the
  /// order's receipt PDF as bytes, or null (offline, not the caller's order,
  /// or the server could not render it).
  Future<List<int>?> receiptPdf(int orderId) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) return null;
    try {
      // The server renders the PDF on demand: the PDF profile's longer wait (review C5).
      final res = await ApiHttp.plain.get<List<int>>(
        '${BaseUrl.domain}api/ops/customer/orders/$orderId/receipt?${_qs(auth)}',
        options: Options(responseType: ResponseType.bytes, validateStatus: (s) => s == 200, receiveTimeout: ApiTimeouts.pdf.receive),
      );
      final ct = res.headers.value('content-type') ?? '';
      return ct.contains('pdf') ? res.data : null;
    } catch (_) {
      return null;
    }
  }

  /// `GET /api/ops/customer/documents` (payments plan Step 5): the customer's
  /// numbered kvitteringer and kreditnotaer, newest first. Empty when offline
  /// or when documents are off.
  Future<List<Map<String, dynamic>>> documents() async => await documentsSvar() ?? const [];

  /// V3-P9-10: [documents] that tells «no answer» (null: offline, 5xx) from
  /// «none» ([]): the server always answers `{ok, documents}` when reached.
  Future<List<Map<String, dynamic>>?> documentsSvar() async {
    final json = await _guarded(() => _get('${_base}documents'));
    if (json == null) return null;
    final list = json['documents'];
    return list is List ? list.whereType<Map<String, dynamic>>().toList() : const [];
  }

  /// `GET /api/ops/customer/documents/{id}`: one stored document's PDF, or null.
  Future<List<int>?> documentPdf(int documentId) async {
    final auth = authParams();
    if (auth == null || !networkEnabled) return null;
    try {
      final res = await ApiHttp.plain.get<List<int>>(
        '${BaseUrl.domain}${_base}documents/$documentId?${_qs(auth)}',
        options: Options(responseType: ResponseType.bytes, validateStatus: (s) => s == 200, receiveTimeout: ApiTimeouts.pdf.receive),
      );
      final ct = res.headers.value('content-type') ?? '';
      return ct.contains('pdf') ? res.data : null;
    } catch (_) {
      return null;
    }
  }

  /// `GET /api/points/rules` (guarded) — the Ærend-kroner percentage. Public
  /// (backend plan Step 3), so it works before login too (onboarding).
  Future<Map<String, dynamic>?> pointsRules() => _guarded(() async {
    if (!networkEnabled) return null;
    final json = await _helper.get('api/points/rules');
    return json is Map<String, dynamic> ? json : null;
  });

  static PointsRules? _rulesCache;
  static DateTime? _rulesAt;

  /// The rules as a model, fetched at most every 5 minutes per app run
  /// (the server sends `max-age=300`). Null when the server can't answer.
  Future<PointsRules?> rules() async {
    final at = _rulesAt;
    if (_rulesCache != null && at != null && DateTime.now().difference(at) < const Duration(minutes: 5)) {
      return _rulesCache;
    }
    final parsed = PointsRules.fromJson(await pointsRules());
    if (parsed != null) {
      _rulesCache = parsed;
      _rulesAt = DateTime.now();
    }
    return parsed ?? _rulesCache;
  }

  /// Søk · treff: the app's existing `search-store` and `search-product`
  /// endpoints (`api_constant.dart`), mapped for the Bergen screen. Across
  /// every category (`service_category_id: 0`), not the one last picked on
  /// Hjem. Either
  /// half failing leaves the other; both failing is an empty result marked
  /// [SokTreff.feilet] (V3-P9-02), so Søk does not call it «Ingen treff».
  Future<SokTreff> search(String query, {double? lat, double? lng}) async {
    final q = query.trim();
    if (q.length < 2 || !networkEnabled) return const SokTreff();
    final pos = prefGetLatLng();
    final la = lat ?? pos.latitude;
    final ln = lng ?? pos.longitude;
    final repo = SearchStoreRepo();

    final stores = <SokButikk>[];
    final products = <SokProdukt>[];
    var feil = 0;
    try {
      final pojo = DsHomeStoreListPojo.fromJson(
        await repo.callSearchStoreApi(la, ln, q, serviceCatId: 0),
      );
      for (final s in pojo.storeList ?? const <StoreListItem>[]) {
        if (s.storeId == null) continue;
        stores.add(
          SokButikk(
            id: s.storeId!,
            name: s.storeName ?? '',
            category: (s.storeProducts ?? '').isEmpty ? null : s.storeProducts,
            etaMinutes: (s.orderDeliveryTime ?? 0) > 0
                ? s.orderDeliveryTime
                : null,
            // "4,6"; a shop nobody has rated yet shows no stars.
            rating: switch (double.tryParse(s.averageRatings)) {
              final r? when r > 0 => r.toStringAsFixed(1).replaceAll('.', ','),
              _ => null,
            },
            feeText: null,
            bannerUrl: (s.storeBanner ?? '').isEmpty ? null : s.storeBanner,
            open: (s.storeStatus ?? 1) == 1 && !s.paused,
            paused: s.paused,
            reopensAt: s.reopensAt,
          ),
        );
      }
    } catch (_) {
      // Half a result is better than none; see above.
      feil++;
    }
    try {
      final pojo = SearchProductPojo.fromJson(
        await repo.callSearchProductApi(la, ln, 1, q, serviceCatId: 0),
      );
      for (final p in pojo.productList) {
        final id = p.productId;
        if (id == 0) continue;
        final amount = double.tryParse('${p.productAmount ?? ''}') ?? 0;
        final discount = double.tryParse('${p.discountAmount ?? ''}');
        products.add(
          SokProdukt(
            id: id,
            name: p.productName,
            storeId: p.storeId,
            storeName: p.storeName,
            price: discount != null && discount > 0 && discount < amount
                ? discount
                : amount,
            wasPrice: discount != null && discount > 0 && discount < amount
                ? amount
                : null,
            imageUrl: p.productImage.isEmpty ? null : p.productImage,
          ),
        );
      }
    } catch (_) {
      // Same.
      feil++;
    }
    return SokTreff(
      butikker: stores.take(4).toList(),
      produkter: products.take(6).toList(),
      feilet: feil == 2,
    );
  }

  /// `GET /api/ops/search/trending` (agil-1, Phase 3). Empty on failure.
  Future<List<String>> trending() async {
    final json = await _guarded(() async {
      final j = await _helper.get('api/ops/search/trending');
      return j is Map<String, dynamic> ? j : null;
    });
    final list = json?['terms'];
    return list is List
        ? list.map((e) => '$e').where((e) => e.isNotEmpty).toList()
        : const [];
  }

  /// `GET /api/ops/search/trending` with the week's counts (`items`), falling
  /// back to the bare `terms`. Empty on failure.
  Future<List<SokTrend>> trendingItems() async {
    final json = await _guarded(() async {
      final j = await _helper.get('api/ops/search/trending');
      return j is Map<String, dynamic> ? j : null;
    });
    final items = json?['items'];
    if (items is List && items.isNotEmpty) {
      return [
        for (final e in items)
          if (e is Map && '${e['term'] ?? ''}'.isNotEmpty)
            SokTrend('${e['term']}', (e['count'] as num?)?.toInt()),
      ];
    }
    final terms = json?['terms'];
    return terms is List
        ? [
            for (final t in terms)
              if ('$t'.isNotEmpty) SokTrend('$t'),
          ]
        : const [];
  }

  /// A guarded POST to a route the other branch owns: null on 404 / failure.
  Future<Map<String, dynamic>?> postGuarded(
    String path,
    Map<String, dynamic> body,
  ) => _guarded(() => _post(path, body));

  /// `GET /api/geo/coverage?lat=&lng=` (agil-3, guarded by flag and 404).
  Future<Map<String, dynamic>?> coverage(double lat, double lng) => _guarded(
    () => _get('api/geo/coverage', query: {'lat': '$lat', 'lng': '$lng'}),
  );

  /// `POST /api/geo/waitlist` (agil-3, guarded).
  Future<Map<String, dynamic>?> waitlist(
    double lat,
    double lng, {
    String? address,
  }) => _guarded(
    () => _post('api/geo/waitlist', {
      'lat': lat,
      'lng': lng,
      if (address != null) 'address': address,
    }),
  );

  /// `GET /api/ops/customer/categories/{slug}/pulse` (agil-1, Phase 4), guarded.
  Future<Map<String, dynamic>?> categoryPulse(String slug) => _guarded(
    () => _get('${_base}categories/${Uri.encodeComponent(slug)}/pulse'),
  );

  /// `GET /api/ops/customer/stores/{id}/presence` (agil-1, Phase 4), guarded.
  Future<Map<String, dynamic>?> storePresence(int storeId) =>
      _guarded(() => _get('${_base}stores/$storeId/presence'));

  // ── Backend plan Step 8: Hjem and Kategori data ───────────────────────────

  /// `GET /api/ops/customer/stores/presence?ids=` — «N nå» and each store's
  /// typical order for a whole Kategori list in one call. Public. Store id →
  /// `{viewers_now, typical_order_ore}`; empty on failure.
  Future<Map<int, Map<String, dynamic>>> storesPresence(List<int> ids) async {
    if (ids.isEmpty) return const {};
    final json = await _guarded(() async {
      final j = await _helper.get('${_base}stores/presence?ids=${ids.take(60).join(',')}');
      return j is Map<String, dynamic> ? j : null;
    });
    final list = json?['stores'];
    if (list is! List) return const {};
    return {
      for (final s in list.whereType<Map<String, dynamic>>())
        if ((s['store_id'] as num?) != null) (s['store_id'] as num).toInt(): s,
    };
  }

  /// `GET /api/ops/customer/free-delivery?lat=&lng=` — Under kaien's FRAKT
  /// card: the nearest store open now with a free-delivery threshold, or null.
  Future<Map<String, dynamic>?> freeDelivery({double? lat, double? lng}) async {
    final json = await _guarded(() async {
      final q = lat != null && lng != null ? '?lat=$lat&lng=$lng' : '';
      final j = await _helper.get('${_base}free-delivery$q');
      return j is Map<String, dynamic> ? j : null;
    });
    final store = json?['store'];
    return store is Map<String, dynamic> ? store : null;
  }

  /// `GET /api/catalog/launch-categories` — «Kommer snart»: the coming
  /// categories with their text, Ægil's line, ready/target shop counts and
  /// (logged in) whether this customer asked to be told. Empty on failure.
  Future<List<Map<String, dynamic>>> launchCategories() async => launchCategoriesOf(await launchCategoriesJson());

  /// The raw answer of [launchCategories], or null when the server did not answer.
  Future<Map<String, dynamic>?> launchCategoriesJson() => _guarded(() async {
        final auth = authParams();
        final j = await _helper.get('api/catalog/launch-categories${auth == null ? '' : '?${_qs(auth)}'}');
        return j is Map<String, dynamic> ? j : null;
      });

  /// The rows of a [launchCategoriesJson] answer.
  static List<Map<String, dynamic>> launchCategoriesOf(Map<String, dynamic>? json) => _rows(json?['categories']);

  /// `GET /api/catalog/home` (backend plan Step 12) — what «Tilbud og
  /// fremheving» put on Hjem: `featured` hero offers, the `free_delivery`
  /// FRAKT card, curated `swipe` deals and the ordered `sections`. Null on
  /// failure: Hjem falls back to what it shows without them.
  Future<Map<String, dynamic>?> catalogHome() async {
    return _guarded(() async {
      final j = await _helper.get('api/catalog/home');
      return j is Map<String, dynamic> ? j : null;
    });
  }

  /// `GET /api/catalog/showcase?category=` — this week's «Ukens utstilling»
  /// (`mote`, `gaver`, or a category slug). Null when there is none.
  Future<Map<String, dynamic>?> showcase(String category) async {
    final json = await _guarded(() async {
      final j = await _helper.get('api/catalog/showcase?${_qs({'category': category})}');
      return j is Map<String, dynamic> ? j : null;
    });
    final s = json?['showcase'];
    return s is Map<String, dynamic> ? s : null;
  }

  /// `GET /api/offers/mine` — the customer's personal / mystery offers.
  /// Empty for a guest or on failure.
  Future<List<Map<String, dynamic>>> myOffers() async => myOffersOf(await myOffersJson());

  /// The raw answer of [myOffers], or null for a guest or when the server did not answer.
  Future<Map<String, dynamic>?> myOffersJson() => _guarded(() => _get('api/offers/mine'));

  /// The offers of a [myOffersJson] answer.
  static List<Map<String, dynamic>> myOffersOf(Map<String, dynamic>? json) => _rows(json?['offers']);

  /// `POST /api/offers/{id}/reveal` — «Avslør». The revealed offer, or null.
  Future<Map<String, dynamic>?> revealOffer(int id) async {
    final json = await _guarded(() => _post('api/offers/$id/reveal', const {}));
    final o = json?['offer'];
    return o is Map<String, dynamic> ? o : null;
  }

  /// «Varsle meg når det åpner» on / off (`POST|DELETE .../{id}/notify`).
  /// False when it did not land (logged out, offline).
  Future<bool> launchNotify(int id, bool on) async {
    final json = await _guarded(() async {
      final auth = authParams();
      if (auth == null) return null;
      final url = 'api/catalog/launch-categories/$id/notify?${_qs(auth)}';
      final j = on ? await _helper.post(url, body: const {}) : await _helper.post(url, body: const {'_method': 'DELETE'});
      return j is Map<String, dynamic> ? j : null;
    });
    return json != null;
  }
}
