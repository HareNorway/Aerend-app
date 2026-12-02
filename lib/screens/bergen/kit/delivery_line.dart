import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../networking/ops/ops_kasse_api.dart';
import '../../../utils/shared_pref_utill.dart';
import '../../../utils/utils.dart' show languages;
import '../hjem/hjem_harness.dart';

/// Dispatch v1.1 (design pass, customer guide §8; plan Step 4.2): «Bare henting nå» wherever a store's delivery time
/// is shown. Built as one component, as the guide asks («Don't swap copy place by place»): [LeveringsSone] knows per
/// store whether delivery is closed (the dispatch quote for the customer's chosen address, CONTRACT-V1 §1.4), and
/// [DeliveryLine] writes a store's line from it — the ETA and the fee while delivery is open, «Bare henting nå» and
/// **no fee** while it is closed (never «39 kr · Bare henting nå»).
///
/// v1.1 uses it on the store page (the hero's line and «Seilasen din») and the product page; Home, Explore and the
/// lists follow in v3 Step 8 with the same component.
abstract final class LeveringsSone {
  static final Map<int, ValueNotifier<bool>> _bareHenting = {};

  /// True while delivery from [storeId] is closed for the chosen address. False without an answer (and wherever the
  /// region is not courier_first): the store's own line, as today.
  static ValueListenable<bool> bareHenting(int storeId) => _notifier(storeId);

  static ValueNotifier<bool> _notifier(int storeId) => _bareHenting.putIfAbsent(storeId, () => ValueNotifier(false));

  /// Reads the quote for (store, the chosen address); the debug key `butikkSone` (`closed` / `open`) pins it.
  static Future<bool> les(int storeId, {OpsKasseApi? api}) async {
    final n = _notifier(storeId);
    if (kDebugMode && HjemHarness.butikkSone != null) {
      n.value = HjemHarness.butikkSone == 'closed';
      return n.value;
    }
    try {
      final adr = prefGetInt(prefNewDeliveryAddressId);
      final pos = adr > 0 ? null : prefGetLatLng();
      final q = await (api ?? OpsKasseApi()).dispatchQuote(storeId: storeId, addressId: adr > 0 ? adr : null, lat: pos?.latitude, lng: pos?.longitude);
      n.value = q?.isClosed == true;
    } catch (_) {
      // No answer: the line stays as it was.
    }
    return n.value;
  }

  /// Tests and the harness.
  @visibleForTesting
  static void sett(int storeId, bool bareHenting) => _notifier(storeId).value = bareHenting;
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
