/// Dispatch v1.1 (design pass, DP-3; customer guide §1, §2): the one place that decides «does this order find a
/// courier before the kitchen» («Bud før kjøkken»), and the courier phase an order is in after payment. Kassen, Sporing,
/// the live button and the lock-screen card all ask here, so the rule never spreads (the prototype's `bfkPaa(st)` plus
/// `levTid === 0`).
///
/// Also here, because it reads the same quote: D9 — whether the payment will be reserved (authorised) rather than
/// taken at once, so Kassen and the «Betalt» transition say «Reserveres nå …» / «Reservert …» only where the server
/// really holds the money.
library;

import 'dispatch_v1.dart';

/// The courier phase before «Bekreftet» (guide §2). Null («empty»): no phase — a courier has said yes (or the order is
/// not courier-first), and the regular steps apply.
enum BudFase {
  /// `finner` — paid (reserved), a courier is being found; the store does not have the order.
  finner,

  /// `holdes` — a courier is booked but busy for a while; the kitchen waits so the food is fresh.
  holdes,

  /// `ikke` — no courier was found; the order is called off and the customer is not charged.
  ikke,
}

abstract final class BudForKjokken {
  /// The «Så fort som mulig» slot's id in Kassen.
  static const String snarest = 'asap';

  /// The gate decides courier delivery's times: delivery (not pickup) and the quote says `courier_first`. Kassen's
  /// slot list and the quote id sent with the order follow this (any time, «Så fort som mulig» or the flex window).
  /// A courier_first store that delivers every order itself (`courier_delivered: false`) is never booked: no gate.
  static bool portenGjelder({required bool henting, required DispatchQuote? quote}) =>
      !henting && quote?.isCourierFirst == true && quote!.courierDelivered;

  /// At checkout: delivery by an Ærend courier **and** «Så fort som mulig» **and** the quote's `commit_mode` is
  /// `courier_first`. Only then do the pay-time sheets open and does the closed gate lock the slider.
  ///
  /// «Butikken leverer» is not known in Kassen: the server's quote stands for it (see the step report).
  static bool iKassen({required bool henting, required String? slotId, required DispatchQuote? quote}) =>
      portenGjelder(henting: henting, quote: quote) && (slotId == null || slotId == snarest);

  /// After payment: the tracking snapshot (or the old payload) carries a `dispatch` block — the server sends it only
  /// for an order paid in courier_first (CONTRACT-V1 §1.3).
  static bool etterBetaling(Map<dynamic, dynamic>? tracking) => tracking != null && tracking['dispatch'] is Map;

  /// v3 Step 9 (D37, customer guide §9): a scheduled order («18:30») — the courier is booked later and the order is
  /// never called off for lack of one, so it has no courier phase: Tracking, the lock screen and the live button start
  /// in «Bekreftet» (no «Finner bud», no «Avbryt bestillingen», no missing-courier card). Read from the tracking's (or
  /// the card's) `dispatch` block, or an order list row's `scheduled`.
  static bool planlagt(Map<dynamic, dynamic>? tracking) {
    if (tracking == null) return false;
    if (tracking['scheduled'] == true) return true;
    return TrackingDispatch.fromJson(tracking['dispatch'])?.scheduled == true;
  }

  /// The courier phase for one tracking answer ([state] = the order's `state`, [tracking] its raw map); null when the
  /// order does not find a courier before the kitchen, or when a courier has said yes and the store has the order.
  static BudFase? fase(String? state, Map<dynamic, dynamic>? tracking) {
    if (!etterBetaling(tracking)) return null;
    if (planlagt(tracking)) return null;
    if (state == DispatchBooking.booking) return BudFase.finner;
    if (state == DispatchBooking.cancelled && '${tracking!['cancel_reason'] ?? ''}' == DispatchBooking.noCourierBeforeStore) return BudFase.ikke;
    if (TrackingDispatch.fromJson(tracking!['dispatch'])?.held == true) return BudFase.holdes;
    return null;
  }

  /// Dispatch v3 Step 4 (C2, Annex A.1, D25): a ready delivery reads «budet henter den» only once the courier rides to
  /// the store — `courier_progress` `en_route_pickup` or `at_pickup` (the v2 snapshot and the old payload both carry
  /// it, for every order) — never from a courier on the order: the old payload names one from accept on, the
  /// snapshot only after pickup.
  static bool budPaa(Map<dynamic, dynamic>? tracking) {
    final p = tracking?['courier_progress'];
    return p == 'en_route_pickup' || p == 'at_pickup';
  }

  /// The Android lock-screen card's phase (`ops/customer/orders/{id}/live-card`): the card carries no `dispatch` block
  /// today (see the step report), so its `state` stands in — `booking` and `booked` exist only for an order paid in
  /// courier_first (CONTRACT-V1 §1.3). Held = booked with the kitchen start (when the card has it) still ahead. A card
  /// that does carry `dispatch` is read as the tracking is.
  static BudFase? faseKort(Map<dynamic, dynamic> card, {DateTime? naa}) {
    if (planlagt(card)) return null;
    if (card['dispatch'] is Map) return fase('${card['state'] ?? ''}', card);
    final state = '${card['state'] ?? ''}';
    if (state == DispatchBooking.booking) return BudFase.finner;
    if (state == DispatchBooking.booked) {
      final kl = DispatchTid.parse(card['kitchen_start_at']);
      return kl == null || kl.isAfter(naa ?? DateTime.now()) ? BudFase.holdes : null;
    }
    return null;
  }

  /// D9 (README «Design vs spec»): the money is reserved (authorised, captured when the food is picked up) exactly
  /// where the server puts the order on the hold flow — `CaptureService` / `StoreOrderVippsPayment::holdColumns` /
  /// `StripeApiController::postPaymentSheet`: any paid order (Vipps or card, delivery or pickup) to a store whose
  /// `dispatch.commit_mode` is courier_first. The quote's `commit_mode` is that store setting
  /// (`GateService::quote` → `DispatchMode::courierFirstStore`). A zero total is never authorised.
  static bool reserveres({required DispatchQuote? quote, required double total}) => quote?.isCourierFirst == true && total > 0;
}
