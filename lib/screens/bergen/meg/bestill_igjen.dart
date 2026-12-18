import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../data/ops/kasse_models.dart' show KurvLine;
import '../../../networking/ops/ops_kasse_api.dart';
import '../../../ui/kit/ae_haptic.dart';
import '../../../utils/utils.dart';
import '../../common/homeMainV1/home_main_v1.dart';
import '../../deliveryService/storeDetail/store_detail_repo.dart';
import '../kit/bergen_kit.dart';

/// «Bestill igjen»: an earlier order's lines into the basket, then the
/// basket. Shared by Ordrehistorikk and Hjem's Vindu (backend plan Step 8).
/// The basket holds one store, so another store's lines make way. Paying
/// stays in Kurv.
///
/// [linjer] are the order's rows from `ops.customer.orders` (`product_id`,
/// `quantity`). Returns false when nothing could be added (the toast says
/// «Kommer snart», as before).
Future<bool> bestillIgjen(
  BuildContext context, {
  required OpsKasseApi kasse,
  required int storeId,
  required String butikk,
  required List<Map<String, dynamic>> linjer,
}) async {
  var cart = await kasse.cart();
  if (!cart.isEmpty && cart.storeId != storeId) {
    for (final l in cart.lines) {
      await kasse.remove(l.cartId);
    }
  }
  // V1-HIS-04: what the basket held before, per product — the toast counts the lines that really went in (a sold-out
  // or removed product is refused by the server), and «nothing added» no longer hides behind the store's own lines.
  Map<int, int> antall(Iterable<KurvLine> ls) {
    final m = <int, int>{};
    for (final l in ls) {
      m[l.productId] = (m[l.productId] ?? 0) + l.quantity;
    }
    return m;
  }

  final for0 = cart.storeId == storeId ? antall(cart.lines) : const <int, int>{};
  for (final l in linjer) {
    final pid = (l['product_id'] as num?)?.toInt();
    if (pid == null) continue;
    prefSetInt('checkedSize', 0);
    prefSetInt('checkedColor', 0);
    prefSetString('checkedOptionList', jsonEncode(const <int>[]));
    try {
      await StoreDetailRepo().callOrderCartApi(storeId, pid, ((l['quantity'] ?? 1) as num).toInt());
    } catch (_) {}
  }
  cart = await kasse.cart();
  if (!context.mounted) return false;
  prefSetInt(prefCartCount, cart.lines.length);
  BergenCart.syncBadge(context, cart.lines.length);
  final etter = antall(cart.lines);
  final n = {
    for (final l in linjer)
      if ((l['product_id'] as num?)?.toInt() case final pid? when (etter[pid] ?? 0) > (for0[pid] ?? 0)) pid,
  }.length;
  if (cart.isEmpty || n == 0) {
    showBergenToast(context, BergenRoutes.ikkeIKurven);
    return false;
  }
  aeConfirm();
  showBergenToast(context, '$n ${n == 1 ? 'linje' : 'linjer'} fra $butikk lagt i kurven');
  final shell = HomeMainV1State.current;
  Navigator.of(context).popUntil((r) => r.isFirst);
  shell?.switchToTab(2);
  return true;
}
