/// Dispatch v1 (courier before kitchen, `Aerend-dispatch/runs/CONTRACT-V1.md` §1): what the customer app reads from
/// the dispatch quote and from the tracking snapshot's new fields. Every field is additive: a region that is not
/// `courier_first` sends none of it, and then every getter here answers «as today» (no gate, no booking).
library;

/// Times in the apps are Oslo clock times `HH:mm` (CONTRACT, top). The EU rule, as `FeedTilbud.oslo`: summer time
/// from the last Sunday of March 01:00 UTC to the last Sunday of October 01:00 UTC — no time-zone database needed,
/// and the phone's own zone never shifts it.
abstract final class DispatchTid {
  static DateTime oslo(DateTime t) {
    final u = t.toUtc();
    final start = DateTime.utc(u.year, 3, _sisteSondag(u.year, 3), 1);
    final slutt = DateTime.utc(u.year, 10, _sisteSondag(u.year, 10), 1);
    final sommer = !u.isBefore(start) && u.isBefore(slutt);
    final v = u.add(Duration(hours: sommer ? 2 : 1));
    return DateTime.utc(v.year, v.month, v.day, v.hour, v.minute, v.second);
  }

  static int _sisteSondag(int year, int month) {
    final last = DateTime.utc(year, month + 1, 0);
    return last.day - (last.weekday % 7);
  }

  /// «18:12» in Oslo.
  static String klokke(DateTime t) {
    final o = oslo(t);
    return '${o.hour.toString().padLeft(2, '0')}:${o.minute.toString().padLeft(2, '0')}';
  }

  /// «18:12–18:22» in Oslo.
  static String vindu(DateTime fra, DateTime til) => '${klokke(fra)}–${klokke(til)}';

  static DateTime? parse(Object? v) => v == null ? null : DateTime.tryParse('$v');
}

/// Dispatch v3 Step 9 (D37, customer guide §9): one slot scheduled courier delivery can be sold for — the quote's
/// `scheduled_slots` item `{from, to}`.
class DispatchSlot {
  const DispatchSlot({required this.from, required this.to});

  final DateTime from, to;

  /// The Kassen slot id of this slot.
  String get id => 'dsp:${from.toUtc().toIso8601String()}';

  static DispatchSlot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fra = DispatchTid.parse(raw['from']), til = DispatchTid.parse(raw['to']);
    return fra == null || til == null ? null : DispatchSlot(from: fra, to: til);
  }
}

/// `GET api/ops/customer/dispatch/quote` (CONTRACT §1.1).
class DispatchQuote {
  const DispatchQuote({
    this.commitMode,
    this.status = open,
    this.windowFrom,
    this.windowTo,
    this.kitchenStartAt,
    this.quoteId,
    this.busy = false,
    this.reason,
    this.storeOpensAt,
    this.validUntil,
    this.courierDelivered = true,
    this.scheduledSlots,
    this.deliveryActor,
    this.actorReason,
    this.scheduledActor,
  });

  static const String actorPartner = 'partner';
  static const String reasonOutsideRadius = 'outside_radius';

  static const String courierFirst = 'courier_first';
  static const String open = 'open';
  static const String later = 'later';
  static const String closed = 'closed';

  /// Null: the region is not `courier_first` — the app keeps today's behaviour (the fixed 30 min).
  final String? commitMode;

  /// open · later · closed (always «open» with [commitMode] null).
  final String status;
  final DateTime? windowFrom, windowTo, kitchenStartAt;

  /// Sent with `store-place-order`; null when closed.
  final int? quoteId;
  final bool busy;

  /// closed: `min_couriers` · `no_plan` (the couriers) · `store_not_live` (the store is closed, paused or off) ·
  /// `store_closing` (it closes before the food would be ready; 2026-12-10).
  final String? reason;

  /// `store_not_live` by the store's hours only: when it opens next (today or tomorrow); null otherwise.
  final DateTime? storeOpensAt;

  static const String reasonStoreNotLive = 'store_not_live';
  static const String reasonStoreClosing = 'store_closing';

  /// Closed because of the store, not the couriers: the cart names the store and offers no «Hent selv».
  bool get storeIsReason => isClosed && (reason == reasonStoreNotLive || reason == reasonStoreClosing);
  final DateTime? validUntil;

  /// v1.1: false for a courier_first store that delivers every order itself — it is never booked and has no courier
  /// window, but its payment is still held (so [commitMode] stays for the money row).
  final bool courierDelivered;

  /// v3 Step 9 (D37): the slots courier delivery can be sold for now (against couriers who accepted a shift); null =
  /// not sold here (ASAP only, UD3), empty = none free now.
  final List<DispatchSlot>? scheduledSlots;

  /// Partner Self-Delivery v2.1 §9: who delivers an order placed now (`aerend_courier` | `partner`) and why. Null: the
  /// store's flag is off — everything as before v2.1.
  final String? deliveryActor, actorReason;

  /// v2.1 (SD14): who would deliver an order for later (the store's default, never the live choice).
  final String? scheduledActor;

  /// The server decides who delivers when the customer orders.
  bool get hasActor => deliveryActor != null;

  /// The store delivers an order placed now.
  bool get isOwn => deliveryActor == actorPartner;

  /// The store delivers an order for later.
  bool get scheduledOwn => hasActor && (scheduledActor ?? deliveryActor) == actorPartner;

  /// A store with own delivery only, and the address is outside its radius: no delivery at any time.
  bool get outsideRadius => isClosed && reason == reasonOutsideRadius;

  /// The gate is on for this store and address.
  bool get isCourierFirst => commitMode == courierFirst;
  bool get isOpen => isCourierFirst && status == open;
  bool get isLater => isCourierFirst && status == later;
  bool get isClosed => (isCourierFirst || isOwn) && status == closed;
  bool get hasWindow => (isCourierFirst || isOwn) && !isClosed && windowFrom != null && windowTo != null;

  /// «18:12–18:22» (Oslo), or null without a window.
  String? get vindu => hasWindow ? DispatchTid.vindu(windowFrom!, windowTo!) : null;

  /// Null for anything that is not a quote object (a 404 from a server without the route, an error body).
  static DispatchQuote? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    // The house error envelope (`status: 0`, an `error` code) is not a quote.
    if (j['status'] is num || j['error'] != null && j['commit_mode'] == null && j['window_from'] == null) return null;
    final id = j['quote_id'];
    final slots = j['scheduled_slots'];
    return DispatchQuote(
      commitMode: j['commit_mode']?.toString(),
      status: '${j['status'] ?? open}',
      windowFrom: DispatchTid.parse(j['window_from']),
      windowTo: DispatchTid.parse(j['window_to']),
      kitchenStartAt: DispatchTid.parse(j['kitchen_start_at']),
      quoteId: id is num ? id.toInt() : int.tryParse('${id ?? ''}'),
      busy: j['busy'] == true,
      reason: j['reason']?.toString(),
      storeOpensAt: DispatchTid.parse(j['store_opens_at']),
      validUntil: DispatchTid.parse(j['valid_until']),
      courierDelivered: j['courier_delivered'] != false,
      scheduledSlots: slots is List ? [for (final s in slots) ?DispatchSlot.fromJson(s)] : null,
      deliveryActor: j['delivery_actor']?.toString(),
      actorReason: j['actor_reason']?.toString(),
      scheduledActor: j['scheduled_actor']?.toString(),
    );
  }
}

/// The tracking snapshot's `dispatch` block (CONTRACT §1.3); null for an order not paid in courier_first.
class TrackingDispatch {
  const TrackingDispatch({
    this.commitMode,
    this.bookingStartedAt,
    this.bookingDeadlineAt,
    this.kitchenStartAt,
    this.held = false,
    this.handedBack = false,
    this.promisedFrom,
    this.promisedTo,
    this.searchStep,
    this.noCourier,
    this.newWindow,
    this.collected = false,
    this.scheduled = false,
    this.scheduledFor,
  });

  final String? commitMode;
  final DateTime? bookingStartedAt;

  /// booking_started_at + 90 s: «Finner bud» never lasts longer.
  final DateTime? bookingDeadlineAt;

  /// Set once a courier said yes.
  final DateTime? kitchenStartAt;

  /// Booked, and the store does not have the order yet.
  final bool held;

  /// The booked courier handed the trip back; a new one is being found.
  final bool handedBack;

  /// Dispatch v1.1 (CONTRACT «v1.1», customer guide §11): the window shown at checkout — no ETA is shown earlier.
  final DateTime? promisedFrom, promisedTo;

  /// Dispatch v3 Step 7 (CONTRACT-V3 §3.2): the last rescue step reached (3 | 5 | 8 | 10 | 12); null without it.
  final int? searchStep;

  /// From step 12: the new window and whether «Jeg henter selv» is offered; null = no such card (today).
  final DispatchNoCourier? noCourier;

  /// Review K2 (guide §11): the step-12 window the customer was given; the server keeps it after a courier's yes, so
  /// the time block and «Ny tid» survive a restart. Null without one.
  final ({DateTime fra, DateTime til})? newWindow;

  /// The customer chose «Jeg henter selv»: a pickup order now.
  final bool collected;
  /// v3 Step 9 (D37, customer guide §9): a scheduled order sold against accepted shifts — confirmed from the start, never
  /// called off for lack of a courier (no «Finner bud», no cancel link, no missing-courier card).
  final bool scheduled;
  final DateTime? scheduledFor;

  static TrackingDispatch? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    return TrackingDispatch(
      commitMode: j['commit_mode']?.toString(),
      bookingStartedAt: DispatchTid.parse(j['booking_started_at']),
      bookingDeadlineAt: DispatchTid.parse(j['booking_deadline_at']),
      kitchenStartAt: DispatchTid.parse(j['kitchen_start_at']),
      held: j['held'] == true,
      handedBack: j['handed_back'] == true,
      promisedFrom: DispatchTid.parse(j['promised_from']),
      promisedTo: DispatchTid.parse(j['promised_to']),
      searchStep: (j['search_step'] as num?)?.toInt(),
      noCourier: DispatchNoCourier.fromJson(j['no_courier']),
      newWindow: switch (j['new_window']) {
        final Map w when DispatchTid.parse(w['from']) != null && DispatchTid.parse(w['to']) != null =>
          (fra: DispatchTid.parse(w['from'])!, til: DispatchTid.parse(w['to'])!),
        _ => null,
      },
      collected: j['collected'] == true,
      scheduled: j['scheduled'] == true,
      scheduledFor: DispatchTid.parse(j['scheduled_for']),
    );
  }
}

/// Dispatch v3 Step 7 (CONTRACT-V3 §3.2 `dispatch.no_courier`, customer guide §5 «No courier yet»): no courier has taken
/// the trip by step 12 — the new window the customer is given and whether «Jeg henter selv» is offered (never a cancel,
/// D28).
class DispatchNoCourier {
  const DispatchNoCourier({required this.windowFrom, required this.windowTo, this.canCollect = false});

  final DateTime windowFrom, windowTo;
  final bool canCollect;

  /// «18:24–18:34» (Oslo).
  String get vindu => DispatchTid.vindu(windowFrom, windowTo);

  /// Null without both ends of the window (nothing to show).
  static DispatchNoCourier? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final fra = DispatchTid.parse(raw['window_from']);
    final til = DispatchTid.parse(raw['window_to']);
    if (fra == null || til == null) return null;
    return DispatchNoCourier(windowFrom: fra, windowTo: til, canCollect: raw['can_collect'] == true);
  }
}

/// What «Finner bud» reads from one tracking answer (the v2 snapshot or the old payload — both carry `state`).
class DispatchBooking {
  const DispatchBooking({required this.state, this.cancelReason, this.dispatch, this.storeName});

  static const String booking = 'booking';
  static const String booked = 'booked';
  static const String cancelled = 'cancelled';

  /// The call-off reason the customer sees as «Vi fant ikke bud».
  static const String noCourierBeforeStore = 'no_courier_before_store';

  final String state;
  final String? cancelReason;
  final TrackingDispatch? dispatch;
  final String? storeName;

  bool get isBooking => state == booking;

  /// The courier said yes (held or with the store): Sporing takes over.
  bool get toSporing => !isBooking && !isCalledOff && state != cancelled;

  /// Called off in booking: «Vi fant ikke bud».
  bool get isCalledOff => state == cancelled && cancelReason == noCourierBeforeStore;

  static DispatchBooking fromTracking(Map<String, dynamic> j) {
    final store = j['store'];
    return DispatchBooking(
      state: '${j['state'] ?? 'placed'}',
      cancelReason: j['cancel_reason']?.toString(),
      dispatch: TrackingDispatch.fromJson(j['dispatch']),
      storeName: store is Map ? store['name']?.toString() : null,
    );
  }
}
