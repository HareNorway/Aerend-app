import 'dispatch_v1.dart';

/// Live Tracking v1.1 §4.1 (step plan Step 6): the order's numbered snapshot, as the server writes it
/// (Hare-AdminPanel `docs/four-plans/v3/live-tracking/CONTRACT.md` §1). The tracking screen is drawn from the newest
/// snapshot and the position messages, and from nothing else (D1): a snapshot is replaced whole, never merged — so
/// there is no `copyWith`.
class TrackingSnapshot {
  const TrackingSnapshot({
    required this.seq,
    required this.serverMs,
    required this.orderId,
    required this.state,
    required this.customerStatus,
    this.near = false,
    this.courierProgress,
    this.times = const TrackingTimes(),
    this.eta = const TrackingEta(),
    this.courier,
    this.route,
    this.position,
    this.stopsBefore = 0,
    this.arrival,
    this.trackingMode = modeStatus,
    this.customerReply,
    this.address,
    this.store,
    this.home,
    this.causeEventId,
    this.causeAt,
    this.config = const TrackingConfig(),
    this.flags = const TrackingFlags(),
    this.realtime,
    this.seen = const {},
    this.cancelReason,
    this.dispatch,
    this.raw = const {},
  });

  static const String modeLive = 'live';
  static const String modeStatus = 'status';

  // customer_status
  static const String placed = 'placed';
  static const String preparing = 'preparing';
  static const String onTheWay = 'on_the_way';
  static const String atDoor = 'at_door';
  static const String delivered = 'delivered';
  static const String cancelled = 'cancelled';

  final int seq;

  /// The server's clock when it answered (epoch ms): the app keeps `serverMs − now` as its clock offset (T16).
  final int serverMs;
  final String orderId;
  final String state;
  final String customerStatus;

  /// «Like ved» — the server's rule (`remaining_m ≤ tracking.near_m` or the time within `tracking.near_s`).
  final bool near;

  /// Before pickup only: none · assigned · en_route_pickup · at_pickup.
  final String? courierProgress;
  final TrackingTimes times;
  final TrackingEta eta;
  final TrackingCourier? courier;
  final TrackingRoute? route;
  final TrackingPositionMsg? position;
  final int stopsBefore;
  final TrackingArrival? arrival;
  final String trackingMode;
  final TrackingReply? customerReply;
  final TrackingAddress? address;
  final TrackingStore? store;
  final ({double lat, double lng})? home;
  final String? causeEventId;
  final DateTime? causeAt;
  final TrackingConfig config;
  final TrackingFlags flags;
  final TrackingRealtimeConfig? realtime;
  final Map<String, bool> seen;

  /// Dispatch v1 (CONTRACT §1.3): why a cancelled order was cancelled (`no_courier_before_store`, `no_courier`, …).
  final String? cancelReason;

  /// Dispatch v1: the courier-first block; null for an order not paid in courier_first (then nothing changes).
  final TrackingDispatch? dispatch;
  final Map<String, dynamic> raw;

  bool get isOnTheWay => customerStatus == onTheWay;
  bool get isAtDoor => customerStatus == atDoor;
  bool get isDelivered => customerStatus == delivered;
  bool get isCancelled => customerStatus == cancelled;
  bool get isLive => trackingMode == modeLive;

  /// Dispatch v1: paid, and a courier is being found («Finner bud»; the store does not have the order).
  bool get isBooking => state == DispatchBooking.booking;

  /// Dispatch v1: booked, and the store gets the order at its kitchen start.
  bool get isHeld => dispatch?.held == true;

  /// At the door by override, further away than `tracking.arrival_far_m` (MSA §4 «Ved døra, far away»).
  bool get arrivedFar => isAtDoor && arrival != null && arrival!.by == TrackingArrival.byOverride && (arrival!.distanceM ?? 0) > config.arrivalFarM;

  /// A payload is a snapshot when it carries `seq` (the old payload has none).
  static bool isSnapshot(Map<String, dynamic>? j) => j != null && j['seq'] is num && j['v'] != null;

  static DateTime? _t(dynamic v) => v == null ? null : DateTime.tryParse('$v');

  static Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

  factory TrackingSnapshot.fromJson(Map<String, dynamic> j) {
    final home = _m(j['home']);
    final seenJ = _m(j['seen']);
    return TrackingSnapshot(
      seq: (j['seq'] as num?)?.toInt() ?? 0,
      serverMs: (j['server_ms'] as num?)?.toInt() ?? (_t(j['server_ts'])?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch),
      orderId: '${j['order_id'] ?? ''}',
      state: '${j['state'] ?? 'placed'}',
      customerStatus: '${j['customer_status'] ?? placed}',
      near: j['near'] == true,
      courierProgress: j['courier_progress']?.toString(),
      times: TrackingTimes.fromJson(_m(j['times'])),
      eta: TrackingEta.fromJson(_m(j['eta'])),
      courier: j['courier'] is Map ? TrackingCourier.fromJson(_m(j['courier'])) : null,
      route: j['route'] is Map ? TrackingRoute.fromJson(_m(j['route'])) : null,
      position: j['position'] is Map ? TrackingPositionMsg.fromJson(_m(j['position'])) : null,
      stopsBefore: (j['stops_before'] as num?)?.toInt() ?? 0,
      arrival: j['arrival'] is Map ? TrackingArrival.fromJson(_m(j['arrival'])) : null,
      trackingMode: '${j['tracking_mode'] ?? modeStatus}',
      customerReply: j['customer_reply'] is Map ? TrackingReply.fromJson(_m(j['customer_reply'])) : null,
      address: j['address'] is Map ? TrackingAddress.fromJson(_m(j['address'])) : null,
      store: j['store'] is Map ? TrackingStore.fromJson(_m(j['store'])) : null,
      home: home['lat'] is num && home['lng'] is num ? (lat: (home['lat'] as num).toDouble(), lng: (home['lng'] as num).toDouble()) : null,
      causeEventId: j['cause_event_id']?.toString(),
      causeAt: _t(j['cause_at']),
      config: TrackingConfig.fromJson(_m(j['config'])),
      flags: TrackingFlags.fromJson(_m(j['flags'])),
      realtime: j['realtime'] is Map ? TrackingRealtimeConfig.fromJson(_m(j['realtime'])) : null,
      seen: {for (final e in seenJ.entries) e.key: e.value == true},
      cancelReason: j['cancel_reason']?.toString(),
      dispatch: TrackingDispatch.fromJson(j['dispatch']),
      raw: j,
    );
  }
}

class TrackingTimes {
  const TrackingTimes({this.acceptedAt, this.seenAt, this.pickedUpAt, this.arrivedCustomerAt, this.deliveredAt});

  final DateTime? acceptedAt, seenAt, pickedUpAt, arrivedCustomerAt, deliveredAt;

  factory TrackingTimes.fromJson(Map<String, dynamic> j) => TrackingTimes(
    acceptedAt: TrackingSnapshot._t(j['accepted_at']),
    seenAt: TrackingSnapshot._t(j['seen_at']),
    pickedUpAt: TrackingSnapshot._t(j['picked_up_at']),
    arrivedCustomerAt: TrackingSnapshot._t(j['arrived_customer_at']),
    deliveredAt: TrackingSnapshot._t(j['delivered_at']),
  );
}

/// v1.1 §5: before pickup a window (`from`–`to`), after pickup one point (`at`).
class TrackingEta {
  const TrackingEta({this.kind = window, this.from, this.to, this.at, this.confidence = 'medium', this.changedAt});

  static const String window = 'window';
  static const String point = 'point';

  final String kind;
  final DateTime? from, to, at;
  final String confidence;
  final DateTime? changedAt;

  bool get isPoint => kind == point && at != null;
  bool get isWindow => kind == window && from != null && to != null;

  factory TrackingEta.fromJson(Map<String, dynamic> j) => TrackingEta(
    kind: '${j['kind'] ?? window}',
    from: TrackingSnapshot._t(j['from']),
    to: TrackingSnapshot._t(j['to']),
    at: TrackingSnapshot._t(j['at']),
    confidence: '${j['confidence'] ?? 'medium'}',
    changedAt: TrackingSnapshot._t(j['changed_at']),
  );
}

class TrackingCourier {
  const TrackingCourier({required this.firstName, this.photo, this.verified = false, this.vehicleKind});

  final String firstName;
  final String? photo;
  final bool verified;

  /// bike · ebike · moped · car · foot (null: unknown, drawn as the bicycle).
  final String? vehicleKind;

  bool get onFoot => vehicleKind == 'foot';
  bool get inCar => vehicleKind == 'car' || vehicleKind == 'moped';

  factory TrackingCourier.fromJson(Map<String, dynamic> j) {
    final kind = j['vehicle_kind']?.toString();
    final old = '${j['vehicle'] ?? ''}';
    return TrackingCourier(
      firstName: '${j['first_name'] ?? ''}',
      photo: (j['photo'] ?? j['avatar_url'])?.toString(),
      verified: j['verified'] == true,
      // Before the server knew the kinds: «bil» was the car, everything else the bicycle.
      vehicleKind: kind ?? (old == 'bil' ? 'car' : (old.isEmpty ? null : 'bike')),
    );
  }
}

class TrackingRoute {
  const TrackingRoute({required this.v, required this.polyline, this.distanceM = 0, this.durationS = 0});

  final int v;
  final String polyline;
  final int distanceM, durationS;

  factory TrackingRoute.fromJson(Map<String, dynamic> j) => TrackingRoute(
    v: (j['v'] as num?)?.toInt() ?? 0,
    polyline: '${j['polyline'] ?? ''}',
    distanceM: (j['distance_m'] as num?)?.toInt() ?? 0,
    durationS: (j['duration_s'] as num?)?.toInt() ?? 0,
  );
}

/// v1.1 §6.3: where the courier is on the route.
class TrackingPositionMsg {
  const TrackingPositionMsg({
    required this.posSeq,
    required this.lat,
    required this.lng,
    this.orderId,
    this.routeV,
    this.sM,
    this.speedMps,
    this.moving,
    this.accuracyM,
    this.fixTs,
    this.offRoute = false,
    this.remainingM,
    this.etaAt,
    this.trail = const [],
    this.raw = const {},
  });

  final String? orderId;
  final int posSeq;
  final int? routeV;
  final double? sM;
  final double lat, lng;
  final double? speedMps;
  final bool? moving;
  final int? accuracyM;
  final DateTime? fixTs;
  final bool offRoute;
  final int? remainingM;
  final DateTime? etaAt;
  final List<Map<String, dynamic>> trail;
  final Map<String, dynamic> raw;

  factory TrackingPositionMsg.fromJson(Map<String, dynamic> j) => TrackingPositionMsg(
    orderId: j['order_id']?.toString(),
    posSeq: (j['pos_seq'] as num?)?.toInt() ?? 0,
    routeV: (j['route_v'] as num?)?.toInt(),
    sM: (j['s_m'] as num?)?.toDouble(),
    lat: (j['lat'] as num?)?.toDouble() ?? 0,
    lng: (j['lng'] as num?)?.toDouble() ?? 0,
    speedMps: (j['speed_mps'] as num?)?.toDouble(),
    moving: j['moving'] is bool ? j['moving'] as bool : null,
    accuracyM: (j['accuracy_m'] as num?)?.toInt(),
    fixTs: TrackingSnapshot._t(j['fix_ts']),
    offRoute: j['off_route'] == true,
    remainingM: (j['remaining_m'] as num?)?.toInt(),
    etaAt: TrackingSnapshot._t(j['eta_at']),
    trail: [for (final t in (j['trail'] is List ? j['trail'] as List : const [])) if (t is Map) Map<String, dynamic>.from(t)],
    raw: j,
  );
}

class TrackingArrival {
  const TrackingArrival({required this.by, this.distanceM, this.reason});

  static const String byGeofence = 'geofence';
  static const String byOverride = 'override';

  final String by;
  final int? distanceM;
  final String? reason;

  factory TrackingArrival.fromJson(Map<String, dynamic> j) =>
      TrackingArrival(by: '${j['by'] ?? byGeofence}', distanceM: (j['distance_m'] as num?)?.toInt(), reason: j['reason']?.toString());
}

class TrackingReply {
  const TrackingReply({required this.kind, this.at});

  final String kind;
  final DateTime? at;

  bool get comingDown => kind == 'coming_down';

  factory TrackingReply.fromJson(Map<String, dynamic> j) => TrackingReply(kind: '${j['kind'] ?? ''}', at: TrackingSnapshot._t(j['at']));
}

/// «Kong Oscars gate 5» · «Hjem» (T26: written by the server, never by the app).
class TrackingAddress {
  const TrackingAddress({required this.label, this.place = 'Hjem'});

  final String label;
  final String place;

  factory TrackingAddress.fromJson(Map<String, dynamic> j) => TrackingAddress(label: '${j['label'] ?? ''}', place: '${j['place'] ?? 'Hjem'}');
}

class TrackingStore {
  const TrackingStore({this.id, this.name, this.logo, this.lat, this.lng});

  final int? id;
  final String? name, logo;
  final double? lat, lng;

  factory TrackingStore.fromJson(Map<String, dynamic> j) => TrackingStore(
    id: (j['id'] as num?)?.toInt(),
    name: j['name']?.toString(),
    logo: j['logo']?.toString(),
    lat: (j['lat'] as num?)?.toDouble(),
    lng: (j['lng'] as num?)?.toDouble(),
  );
}

/// Where the app reaches the socket (Soketi, Pusher protocol); null in the snapshot when the server has none.
class TrackingRealtimeConfig {
  const TrackingRealtimeConfig({required this.key, required this.host, required this.port, this.tls = true, this.authPath = 'ops/customer/realtime/auth', required this.channel});

  final String key, host;
  final int port;
  final bool tls;
  final String authPath, channel;

  factory TrackingRealtimeConfig.fromJson(Map<String, dynamic> j) => TrackingRealtimeConfig(
    key: '${j['key'] ?? ''}',
    host: '${j['host'] ?? ''}',
    port: (j['port'] as num?)?.toInt() ?? 443,
    tls: j['tls'] != false,
    authPath: '${j['auth_path'] ?? 'ops/customer/realtime/auth'}',
    channel: '${j['channel'] ?? ''}',
  );
}

/// The snapshot's `flags` (keys without `tracking.`).
class TrackingFlags {
  const TrackingFlags({this.values = const {}});

  final Map<String, bool> values;

  bool get snapshotV2 => values['snapshot_v2'] ?? true;
  bool get liveMarker => values['live_marker'] ?? false;
  bool get doorCard => values['door_card'] ?? false;
  bool get comingDown => values['coming_down'] ?? false;
  bool get fullscreen => values['fullscreen'] ?? false;
  bool get worldZoom => values['world_zoom'] ?? false;
  bool get globe => values['globe'] ?? false;
  bool get globeIntro => values['globe_intro'] ?? false;

  factory TrackingFlags.fromJson(Map<String, dynamic> j) => TrackingFlags(values: {for (final e in j.entries) e.key: e.value == true});
}

/// The app-facing policies (step plan §6.1 ✓, CONTRACT §5): every number the screen runs on comes from here — the
/// defaults below are the policies' own seeds, only for a snapshot that lacks a key.
class TrackingConfig {
  const TrackingConfig({this.values = const {}});

  final Map<String, dynamic> values;

  double _d(String k, double d) => (values[k] as num?)?.toDouble() ?? d;
  int _i(String k, int d) => (values[k] as num?)?.toInt() ?? d;

  int get watchEveryS => _i('watch_every_s', 30);
  int get socketDeadS => _i('socket_dead_s', 25);
  int get pollS => _i('poll_s', 10);
  int get pollStopHealthyS => _i('poll_stop_healthy_s', 60);
  int get staleAfterS => _i('stale_after_s', 20);
  int get lostAfterS => _i('lost_after_s', 120);
  int get laterLineMin => _i('later_line_min', 3);
  int get laterLineS => _i('later_line_s', 10);
  int get arrivalFarM => _i('arrival_far_m', 150);
  int get arrivalUndoS => _i('arrival_undo_s', 10);
  double get swingInDp => _d('swing_in_dp', 42);
  int get followResumeS => _i('follow_resume_s', 20);
  double get mapMinZoom => _d('map_min_zoom', 2);
  int get globeIdleS => _i('globe_idle_s', 8);
  String get fullscreenMode => '${values['fullscreen_mode'] ?? 'clip'}';
  int get nearM => _i('near_m', 500);
  int get camAnimMs => _i('cam_anim_ms', 800);

  factory TrackingConfig.fromJson(Map<String, dynamic> j) => TrackingConfig(values: j);
}
