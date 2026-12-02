import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../networking/ops/ops_kasse_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../../utils/utils.dart' show languages;
import '../hjem/hjem_harness.dart';

/// Dispatch v1.1 (design pass, customer guide §8; plan Step 4.2): «Bare henting nå» wherever a store's delivery time
/// is shown. Built as one component, as the guide asks («Don't swap copy place by place»): [LeveringsSone] knows per
/// store whether delivery is closed, and [DeliveryLine] writes a store's line from it — the ETA and the fee while
/// delivery is open, «Bare henting nå» and **no fee** while it is closed (never «39 kr · Bare henting nå»).
///
/// Two sources say «closed» (either is enough):
/// - v1.1: the dispatch quote for the customer's chosen address ([les], CONTRACT-V1 §1.4) on the store page;
/// - v3 Step 8: `delivery_state` (`open` · `later` · `closed` · null) that every store payload now carries — the store's
///   zone from `zone_delivery_state` ([fraServer]). Null (no row, not courier_first) = today's text.
/// The Home address button follows the zone of the chosen address ([adresse], `/api/geo/coverage`'s `delivery_state`).
///
/// Debug key `soneStengt: true` closes every store and the address button; `butikkSone` (`closed` / `open`) pins the
/// store page's quote as in v1.1.
abstract final class LeveringsSone {
  static final Map<int, ValueNotifier<bool>> _bareHenting = {};
  static final Map<int, bool> _quote = {};
  static final Map<int, bool> _sone = {};
  static final ValueNotifier<bool> _adresse = ValueNotifier(kDebugMode && HjemHarness.soneStengt);

  static bool get _alleStengt => kDebugMode && HjemHarness.soneStengt;

  /// True while delivery from [storeId] is closed. False without an answer (and wherever the region is not
  /// courier_first): the store's own line, as today.
  static ValueListenable<bool> bareHenting(int storeId) => _notifier(storeId);

  /// Is delivery from [storeId] closed right now (the value [bareHenting] holds)?
  static bool erStengt(int storeId) => _notifier(storeId).value;

  /// True while the zone of the chosen address is closed: the Home address button reads «Bare henting nå».
  static ValueListenable<bool> get adresse => _adresse;

  static ValueNotifier<bool> _notifier(int storeId) => _bareHenting.putIfAbsent(storeId, () => ValueNotifier(_alleStengt));

  /// The harness's `soneStengt` was read: every store known so far and the address button follow at once.
  static void harness() {
    if (!_alleStengt) return;
    for (final n in _bareHenting.values) {
      n.value = true;
    }
    _adresse.value = true;
  }

  static void _oppdater(int storeId) =>
      _notifier(storeId).value = _alleStengt || (_quote[storeId] ?? false) || (_sone[storeId] ?? false);

  /// Is a payload's `delivery_state` «closed»?
  static bool stengt(Object? deliveryState) => deliveryState?.toString() == 'closed';

  /// v3 Step 8: a store payload's `delivery_state` (`open` · `later` · `closed` · null) for [storeId]. Every list that
  /// reads a store calls it, so each place showing the store follows.
  static void fraServer(int storeId, Object? deliveryState) {
    if (storeId <= 0) return;
    _sone[storeId] = stengt(deliveryState);
    _oppdater(storeId);
  }

  /// [fraServer] from a store payload that carries `delivery_state` (an answer without the key — an older server, or an
  /// endpoint that does not send it — leaves the store as it was).
  static void fraJson(int storeId, Object? json) {
    if (json is Map && json.containsKey('delivery_state')) fraServer(storeId, json['delivery_state']);
  }

  /// v3 Step 8: the chosen address's zone (`/api/geo/coverage` `delivery_state`).
  static void settAdresse(Object? deliveryState) => _adresse.value = _alleStengt || stengt(deliveryState);

  /// Reads the quote for (store, the chosen address); the debug key `butikkSone` (`closed` / `open`) pins it.
  static Future<bool> les(int storeId, {OpsKasseApi? api}) async {
    if (kDebugMode && HjemHarness.butikkSone != null) {
      _quote[storeId] = HjemHarness.butikkSone == 'closed';
      _oppdater(storeId);
      return erStengt(storeId);
    }
    try {
      final adr = prefGetInt(prefNewDeliveryAddressId);
      final pos = adr > 0 ? null : prefGetLatLng();
      final q = await (api ?? OpsKasseApi()).dispatchQuote(storeId: storeId, addressId: adr > 0 ? adr : null, lat: pos?.latitude, lng: pos?.longitude);
      _quote[storeId] = q?.isClosed == true;
      _oppdater(storeId);
    } catch (_) {
      // No answer: the line stays as it was.
    }
    return erStengt(storeId);
  }

  /// Tests and the harness: pins the store's state (both sources).
  @visibleForTesting
  static void sett(int storeId, bool bareHenting) {
    _quote[storeId] = bareHenting;
    _sone[storeId] = bareHenting;
    _oppdater(storeId);
  }

  /// Tests: forget every answer.
  @visibleForTesting
  static void nullstill() {
    _quote.clear();
    _sone.clear();
    for (final n in _bareHenting.values) {
      n.value = false;
    }
    _adresse.value = false;
  }
}

/// A store's delivery line: [foran] (the store's name, «Åpent til 22:30» …), then the ETA and the fee — or, while
/// delivery is closed, «Bare henting nå» in their place and no fee.
class DeliveryLine extends StatelessWidget {
  const DeliveryLine({super.key, required this.storeId, this.foran = const [], this.eta, this.fee, required this.style, this.skille = ' · ', this.maxLines = 1, this.textKey});

  final int storeId;
  final List<String> foran;

  /// «25–35 min» / «25 min»; null when the place shows none.
  final String? eta;

  /// «Levering 39 kr» / «Gratis levering»; null when the place shows none.
  final String? fee;
  final TextStyle style;
  final String skille;
  final int maxLines;
  final Key? textKey;

  /// «Bare henting nå».
  static String get bareHentingTekst => languages.ops_dispatch_pickup_only;

  /// v3 Step 8 (guide §8): the Home address button — «Leverer til hjem · 25–35 min», or «Bare henting nå» alone
  /// while the address's zone is closed (the address below it stays).
  static String adresseLinje({required bool bareHenting, required String foran, String? eta}) =>
      bareHenting ? bareHentingTekst : ((eta ?? '').isEmpty ? foran : '$foran · $eta');

  /// The rule in one place: the segments of a delivery line.
  static List<String> deler({required bool bareHenting, List<String> foran = const [], String? eta, String? fee}) => [
    ...foran,
    if (bareHenting) bareHentingTekst else ...[if (eta != null) eta, if (fee != null) fee],
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: LeveringsSone.bareHenting(storeId),
    builder: (context, bare, _) {
      final d = deler(bareHenting: bare, foran: foran, eta: eta, fee: fee);
      if (d.isEmpty) return const SizedBox.shrink();
      return Text(d.join(skille), key: textKey, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    },
  );
}

/// v3 Step 8: a store's delivery state for places that lay the ETA and the fee out in widgets of their own (a card's
/// time pill and fee chip): [builder] gets whether delivery is closed, and builds the place from [DeliveryLine.deler]
/// or hides its ETA and fee itself.
class DeliveryLineBuilder extends StatelessWidget {
  const DeliveryLineBuilder({super.key, required this.storeId, required this.builder});

  final int storeId;
  final Widget Function(BuildContext context, bool bareHenting) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: LeveringsSone.bareHenting(storeId),
    builder: (context, bare, _) => builder(context, bare),
  );
}
