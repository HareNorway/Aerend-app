import 'package:aerend_insights/aerend_insights.dart' show Insights;
import '../../../services/lopet_utboks.dart';
import '../lopet/lopet_data.dart';
import '../poeng/poeng_kreditert.dart';
import '../../../services/ntf/ntf_live_card.dart';
import '../meg/varsler_innst.dart' show NtfSamtykke;
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../onboarding/onb_status.dart';

import '../../../data/ops/betaling_merke.dart';
import '../../../data/ops/bud_for_kjokken.dart';
import '../../../data/ops/dispatch_v1.dart';
import '../../../data/ops/tracking_models.dart';
import '../../../data/ops/tracking_snapshot.dart';
import '../kasse/kasse_copy.dart' show KasseCopy;
import '../kasse/kurv_screen.dart' show KurvScreen;
import '../../../services/tracking/tracking_sync.dart';
import 'sporing_live.dart';
import 'live/sp_live_kart.dart';
import 'live/sp_lyd.dart';
import '../../../services/customer/beacons.dart' show CusBeacons;
import 'sporing_tid.dart';
import '../../../data/points/points_rules.dart';
import '../../../networking/ops/ops_butikk_api.dart';
import '../../../networking/ops/cus_api.dart';
import '../../../networking/ops/ops_customer_api.dart';
import '../../../networking/api_exceptions.dart' show UnauthorisedException;
import '../../../utils/utils.dart';
import 'package:aerend_customer/utils/route_names.dart';
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_widgets.dart' show LfPress;
import '../../common/auth/launch/lf_motion.dart';
import '../hjelp/demo_panel.dart';
import '../hjelp/noe_galt_sheet.dart';
import '../hjelp/support.dart' show SupportOrdre, SupportStore;
import '../hjem/hjem_harness.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_skjelett.dart';
import '../kit/live_aerend.dart' show liveFraSporing;
import '../../../ui/kit/kfolelse.dart';
import '../../../theme/lys/modus_scope.dart';
import 'bud_chat_ark.dart';
import 'hjelp_sheet.dart';
import 'leveringskode_card.dart';
import 'sporing_bits.dart';
import 'sporing_copy.dart';
import 'sporing_panel.dart';
import 'sporing_scene_disk.dart';
import 'sporing_scene_hus.dart';
import 'sporing_scene_kai.dart';
import 'sporing_scene_kart.dart';
import '../../../data/ops/kart_models.dart';
import '../kit/ae_kart.dart';
import 'sporing_scene_kjokken.dart';
import 'sporing_skifte.dart';
import 'takk_ark.dart';
import '../aegil/aegil_entry.dart' show kAegilRoute;
import '../../common/homeMainV1/home_main_v1.dart';
import '../../../ui/kit/ae_haptic.dart';
import '../onboarding/onb_tips.dart';
import '../kit/del_trygt.dart';
import '../meg/meg_copy_a4.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../../ui/kit/ae_kopi.dart';

/// `sporing` (Launch L6400–7277) at `/bergen/sporing/{id}`.
///
/// The header (back, the LIVE pill with the stage, help), the ETA block with
/// «om N min», one scene per stage (the quay, the kitchen, the counter or
/// the map, the house), the courier pill, the bottom panel (Leveringskode /
/// Ægil-veileder / vervebillett, the four stages, Sammendrag · Detaljer, the
/// actions), the Bestillingsdetaljer sheet and the stage-change overlay.
///
/// Data: `ops.customer.tracking` polled every ten seconds; the order's lines,
/// total and address from `ops.customer.orders`; the store's logo from the
/// store record. The app never maps states — the stage, its label, who
/// delivers and whether a courier is being found all come from the payload.
class SporingScreen extends StatefulWidget {
  /// TestFlight 6: the least the panel keeps (frame pt, safe area in) — its grab bar, the first card's top and a key.
  static const double panelGulv = 220;

  /// With the delivery code in the slot: the grab bar, the whole code card and the stepper.
  static const double kodeGulv = 380;

  // (Customer Step 10: `cus` is the issue / inbox client, replaced in tests.)
  const SporingScreen({super.key, this.orderId, this.api, this.cus, this.preloaded, this.poll = true, this.showMap = true, this.fersk = false});

  final int? orderId;
  final OpsCustomerApi? api;

  /// Customer Step 10: the issue and inbox client (replaced in tests).
  final CusApi? cus;

  /// Tests inject the payload and disable polling / the platform map.
  final OpsTracking? preloaded;
  final bool poll;
  final bool showMap;

  /// Right after a purchase: the vervebillett takes the panel's slot.
  final bool fersk;

  // OPS-TEMP: the stages follow the order's ops state only. Orders handled in
  // today's legacy Store/Driver apps don't move it (no legacy → ops mapping,
  // 2026-10-07), so they stay on «Bekreftet» until the new Partner/Bud apps
  // send ops transitions (backend plan Step 6).
  static const Duration pollEvery = Duration(seconds: 10);

  /// Points per stage for the Ægil-veileder chip: the order's real total
  /// (`points_preview.total` on the tracking payload, backend plan Step 3)
  /// split by the prototype's weights. Null without a preview: no numbers.
  static List<int>? stegPoeng(OpsTracking t) {
    final preview = t.raw['points_preview'];
    final total = preview is Map ? (preview['total'] as num?)?.toInt() : null;
    if (total == null || total <= 0) return null;
    return splitPointsByStage(total);
  }

  @override
  State<SporingScreen> createState() => _SporingScreenState();
}

/// V1-NET-04: only «not yours / no such order» (403 / 404, the API helper's «…: 403») or no login is «Fant ikke
/// bestillingen»; a read that failed on the way (offline, a timeout, a 5xx) is not.
bool sporingIkkeFunnet(Object e) => e is UnauthorisedException || (e is String && RegExp(r': 40[34]$').hasMatch(e));

class _SporingScreenState extends State<SporingScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool _routeRead = false;
  int _id = 0;
  OpsTracking? _t;
  bool _missing = false;

  /// V1-NET-04: nothing shown yet and the last read failed on the way (offline, a timeout, a 5xx). The poll goes on.
  bool _lastFeilet = false;
  bool _offline = false;
  bool _forceOffline = false;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _conn;
  int? _lastStage;
  // Notifications plan Step 10: the live card is read once per Sporing visit (it renews the server's «card is up»).
  bool _kortStartet = false;
  bool _shift = false;
  int _shiftSteg = 0;
  bool _waited = false;

  /// Customer Step 10: the proactive notice answered on this screen (its
  /// Varsler card is dismissed), and the C2 issue on the delivered order.
  final Set<String> _noticeAnswered = {};
  CusIssue? _issue;
  bool _issueWindow = false;
  int _issueSla = 30;
  late final CusApi _cus = widget.cus ?? CusApi();
  bool _fersk = false;
  bool _vervLukket = false;
  String? _vervKode;
  String? _vervLenke;
  // Gullbilletten's points from points/me/referral (the card said «Gi 100 kr, få 100 kr»; T3 PTS-D01).
  int _vervGi = 200;
  int _vervFaa = 200;
  SpArk? _ark;

  /// Bug-7a: the bottom panel's height as last laid out (it grows with «Verv en venn», the code slot, a case), so
  /// the map can scale to keep its arrival card above it.
  double? _panelH;
  final GlobalKey _panelKey = GlobalKey();

  /// TestFlight 6 (Levert «all blocked by the module»): the panel stops at the scene's line and scrolls; dragged up
  /// it opens to just under the clock. Closed again on every stage.
  bool _panelApen = false;
  int? _panelFor;
  final ScrollController _panelRull = ScrollController();

  /// The map's «Ankommer om» card as last laid out (its lines vary), so it can rise clear of the panel.
  double _ankommerH = SpSceneKart.ankommerHoyde;
  final GlobalKey _ankommerKey = GlobalKey();
  SpOrdre? _ordre;
  String? _logo;
  int? _poeng;
  DateTime? _levertKl;

  /// Design 21 Nov (D4): the «Poeng kreditert» check runs once per visit (the order's own once-memory is in prefs).
  bool _krSjekket = false;
  bool _harness = false;

  /// Dispatch v1.1 (customer guide §5): «Finner bud», held and the call-off are states of this screen (no screen of
  /// their own). While a courier is found the tracking is read every 2 s (CONTRACT-V1 §1.3).
  Timer? _finnerPoll;
  static const Duration finnerPollEvery = Duration(seconds: 2);

  /// Debug harness: the scripted next snapshot (`finnerBud`'s `then`).
  Timer? _harnessFase;

  /// A courier phase was on screen: «MOTTATT» sticks on at once when the store gets the order (not after 5.5 s).
  bool _harFase = false;
  bool _avbryter = false;

  /// Dispatch v3 Step 7: «Jeg henter selv» was sent (or is on its way) — the card goes at once.
  bool _henterSelv = false;

  /// The courier phase now ([BudForKjokken], DP-3): from the snapshot when there is one, else the old payload.
  BudFase? _fase(OpsTracking t) => BudForKjokken.fase(_snap?.state ?? t.state, _snap?.raw ?? t.raw);

  OpsCustomerApi get _api => widget.api ?? OpsCustomerApi();

  // ── Live Tracking Step 6 (v1.1 §4): with `tracking.snapshot_v2` the payload is the order's numbered snapshot, and
  // the screen is drawn from it (and from nothing else): TrackingSync replaces the 10 s poll with the socket, the tick
  // watchdog, the refetch and the ETag poll. Null on the old payload (flag off: today's screen, untouched).
  TrackingSync? _sync;
  TrackingSnapshot? _snap;

  /// Live Tracking Step 13: the newest position (socket or GET) for the moving map's model.
  TrackingPositionMsg? _posisjon;

  /// The first snapshot's status: opened at the door (or from the at_door push) → no door signal (MSA §9.4).
  String? _forsteStatus;

  /// «Jeg kommer ned»: one key per order on this screen (a retry after an error replays it).
  String? _kommerNedNokkel;

  /// Step 21 (MSA §10): fullscreen — one controller for the map's clip, the sheet, the top row and the courier's pill.
  /// Made at its first use (the live map's first build, or the fullscreen button). It used to be a `late final`
  /// that `dispose` touched: a screen dropped before its content was ever built (still loading) then CREATED the
  /// controller while it was being unmounted, and Flutter threw. [_fsCtl] is null until then, and its value is 0.
  AnimationController? _fsCtl;
  AnimationController get _fsC => _fsCtl ??= (AnimationController(vsync: this, duration: const Duration(milliseconds: 580))
    ..addListener(() {
      if (mounted) setState(() {});
    }));
  bool _fullskjerm = false;

  /// Step 22: Ægil's line from the map (the zoom tip, the globe's «Jeg er her nede.»); null = the snapshot's line.
  String? _kartLinje;
  Animation<double>? _fsAnim;
  String? _fsModus;

  /// `tracking.fullscreen_mode`: `clip` (580 ms, (.32,.72,0,1)) or the M12 fallback `fade` (a 250 ms cross-fade).
  bool get _fsFade => (_snap?.config.fullscreenMode ?? 'clip') == 'fade';

  Animation<double> get _fs {
    final modus = _fsFade ? 'fade' : 'clip';
    if (_fsAnim == null || _fsModus != modus) {
      _fsModus = modus;
      _fsAnim = CurvedAnimation(parent: _fsC, curve: _fsFade ? const Threshold(.5) : const Cubic(.32, .72, 0, 1));
    }
    return _fsAnim!;
  }

  /// Open or close fullscreen. A second tap while it runs is ignored; [straks] ends without animation (leaving the
  /// screen, a stage change); reduce motion is at once too (MSA §15). Client event `tracking_fullscreen {on}`.
  void _settFullskjerm(bool on, {bool straks = false}) {
    if (on == _fullskjerm) return;
    if (_fsC.isAnimating && !straks) return;
    _fsC.duration = Duration(milliseconds: _fsFade ? 250 : 580);
    setState(() => _fullskjerm = on);
    if (straks || MediaQuery.of(context).disableAnimations) {
      _fsC.value = on ? 1 : 0;
    } else if (on) {
      _fsC.forward();
    } else {
      _fsC.reverse();
    }
    CusBeacons.melde('tracking_fullscreen', screen: 'sporing', data: {'order_id': _id, 'on': on});
    if (on) Insights.i.track('tracking.viewed', <String, Object?>{'fullscreen': true}, _id > 0 ? _id : null);
  }

  /// The top row and the time block (MSA §10): fade and rise 8 dp in the first 45 % when opening; fade back in during
  /// the last 60 % when closing. Not touchable while away.
  Widget _fsVekk(Widget child) {
    final t = _fsCtl?.value ?? 0;
    if (t <= 0) return child;
    final op = _fullskjerm ? 1 - (t / .45).clamp(0.0, 1.0) : ((.6 - t) / .6).clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: t > .02,
      child: Opacity(opacity: op, child: Transform.translate(offset: Offset(0, -8 * (1 - op)), child: child)),
    );
  }
  final SpRoligKlokke _rolig = SpRoligKlokke();
  Timer? _sekund;
  String? _tikkSist;

  /// The server's clock offset for a preloaded snapshot (tests, the harness); the sync keeps its own.
  Duration _forskyvning = Duration.zero;

  /// The server's clock now (T16: «om N min» is right on a phone whose clock is wrong).
  DateTime get _naa => _sync?.serverNow ?? DateTime.now().add(_forskyvning);

  SpLive? _live(OpsTracking t) {
    final s = _snap;
    if (s == null) return null;
    final ingen = _ingen(t);
    _rolig
      ..senereMin = s.config.laterLineMin
      ..senereS = s.config.laterLineS
      // Dispatch v1.1 (guide §11): this order's floor — the window shown at checkout.
      ..ordre = _id
      ..hevGulv(s.dispatch?.promisedFrom)
      // Dispatch v3 Step 7 (guide §11): the new window raises the floor too.
      ..hevGulv(ingen.vindu?.fra);
    return SpLive(t: t, s: s, naa: _naa, rolig: _rolig, ingen: ingen, sisteFix: _posisjon?.fixTs);
  }

  /// Dispatch v3 Step 7 (CONTRACT-V3 §3.2): no courier yet / «Jeg henter selv» for this order, from the snapshot when there
  /// is one, else the old payload.
  SpIngenBud _ingen(OpsTracking t) => SpIngenBud.fra(_id, _snap?.raw ?? t.raw, hent: t.isPickup);

  /// One 1 Hz ticker (v1.1 §4.2): it only recomputes the texts the clock drives, and redraws when one of them changed.
  void _startSekund() {
    _sekund ??= Timer.periodic(const Duration(seconds: 1), (_) {
      final t = _t;
      final l = t == null ? null : _live(t);
      if (!mounted || l == null) return;
      final k = l.tikkNokkel;
      if (k != _tikkSist) setState(() => _tikkSist = k);
    });
  }

  void _startV2(Map<String, dynamic> json) {
    _timer?.cancel();
    _timer = null;
    _sync ??= TrackingSync(
      orderId: _id,
      api: _api,
      onApplied: (j, snap, {required full}) {
        if (mounted) _anvend(j, snap: snap);
      },
      onOffline: (off) {
        if (mounted && !_forceOffline && off != _offline) setState(() => _offline = off);
      },
      onPosition: (p) {
        if (mounted) setState(() => _posisjon = p);
      },
    );
    _sync!.start(first: json);
    _startSekund();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final sync = _sync;
    if (sync == null) return;
    // Everything stops when the screen is not visible (v1.1 §11); back in front it refetches at once (path 3).
    if (state == AppLifecycleState.resumed) {
      sync.start();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      sync.stop();
    }
  }

  /// 2026-11-14: the real «På vei» map (store, door, courier, road) — read while the order is on its way.
  AeKartData? _kart;
  DateTime? _kartLest;
  String? _kartFor;

  /// Read the map again when the courier has moved (the position changed) or every 30 s; once per stage otherwise.
  Future<void> _hentKart(OpsTracking t) async {
    if (!AeKart.aktiv || t.isPickup || t.stage != 2 || t.isCancelled) return;
    final pos = t.livePosition;
    final nokkel = pos == null ? 'butikk' : '${pos.lat.toStringAsFixed(4)},${pos.lng.toStringAsFixed(4)}';
    final lest = _kartLest;
    if (_kart != null && nokkel == _kartFor && lest != null && DateTime.now().difference(lest) < const Duration(seconds: 30)) return;
    _kartFor = nokkel;
    _kartLest = DateTime.now();
    final k = await _api.orderMap(_id);
    if (!mounted || k == null || (k.door == null && k.store == null)) return;
    setState(() => _kart = k);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeRead) return;
    _routeRead = true;
    final args = BergenRoutes.argsOf(context);
    _id = widget.orderId ?? int.tryParse(args['id'] ?? '') ?? 0;
    _fersk = widget.fersk || args['fersk'] == '1';
    // Insights v1.0 Step 7: once when the screen opens.
    Insights.i.track('tracking.viewed', <String, Object?>{'fullscreen': false}, _id > 0 ? _id : null);
    WidgetsBinding.instance.addObserver(this);
    final harnessSnap = kDebugMode && widget.preloaded == null && HjemHarness.sporingSnapshot != null ? _harnessPayload(HjemHarness.sporingSnapshot!) : null;
    if (harnessSnap != null) {
      _t = OpsTracking.fromJson(harnessSnap);
      _snap = TrackingSnapshot.fromJson(harnessSnap);
      _forsteStatus = _snap!.customerStatus;
      _forskyvning = Duration.zero;
      _lastStage = _t!.stage;
      if (_fase(_t!) != null) _harFase = true;
      _startSekund();
      _registerDemo();
      _harnessStart();
      // Dispatch v1.1: `finnerBud`'s scripted outcome lands as the next snapshot.
      if (HjemHarness.sporingNeste case final neste?) {
        HjemHarness.sporingNeste = null;
        _harnessFase = Timer(HjemHarness.sporingNesteEtter, () {
          if (!mounted) return;
          final j = _harnessPayload(neste);
          HjemHarness.sporingSnapshot = neste;
          _anvend(j, snap: TrackingSnapshot.fromJson(j));
        });
      }
      return;
    }
    if (widget.preloaded != null) {
      _t = widget.preloaded;
      if (TrackingSnapshot.isSnapshot(_t!.raw)) {
        _snap = TrackingSnapshot.fromJson(_t!.raw);
        _forsteStatus = _snap!.customerStatus;
        _forskyvning = Duration(milliseconds: _snap!.serverMs - DateTime.now().millisecondsSinceEpoch);
        _startSekund();
      }
      _lastStage = _t!.stage;
      if (_t!.stage == 3) _etterLevert(_t!);
    } else {
      _refresh();
    }
    if (widget.poll) {
      _timer = Timer.periodic(SporingScreen.pollEvery, (_) => _refresh());
      _conn = Connectivity().onConnectivityChanged.listen((results) {
        final down = results.every((r) => r == ConnectivityResult.none);
        if (_forceOffline) return;
        if (mounted && down != _offline) setState(() => _offline = down);
        if (!down) _refresh();
      });
      _loadOrdre();
    }
    // One fetch, not a poll (V1-SPO-16: a test without polling sees the ticket too).
    if (_fersk) _loadVerv();
    _registerDemo();
    _harnessStart();
  }

  @override
  void dispose() {
    OnbTips.instance.sett('sporing', null);
    WidgetsBinding.instance.removeObserver(this);
    _sync?.dispose();
    _fsCtl?.dispose();
    _sekund?.cancel();
    _timer?.cancel();
    _finnerPoll?.cancel();
    _harnessFase?.cancel();
    _conn?.cancel();
    _panelRull.dispose();
    super.dispose();
  }

  // ── data ────────────────────────────────────────────────────────────────

  /// «Jeg kommer ned» (Step 18, MSA §9.3): one tap, one message to the courier. On 200 the card turns to its third
  /// form at once (the snapshot with `customer_reply` follows) and the toast says the courier knows.
  Future<bool> _kommerNed(TrackingSnapshot s) async {
    final t0 = DateTime.now();
    final key = _kommerNedNokkel ??= 'coming-down-$_id-${t0.microsecondsSinceEpoch}';
    try {
      final r = await _api.comingDown(_id, key);
      final ok = r.status == 200 || (r.status == 409 && r.json?['error'] == 'ALREADY_REPLIED');
      CusBeacons.melde('tracking_coming_down', screen: 'sporing', data: {'order_id': _id, 'ms': DateTime.now().difference(t0).inMilliseconds, 'status': r.status});
      if (!ok || !mounted) return false;
      final svar = r.json?['customer_reply'];
      final naa = _snap;
      if (naa != null && naa.customerReply == null) {
        setState(() => _snap = TrackingSnapshot.fromJson({...naa.raw, 'customer_reply': svar is Map ? svar : {'kind': 'coming_down', 'at': DateTime.now().toIso8601String()}}));
      }
      showBergenToast(context, SporingCopy.live_coming_down_toast(s.courier?.firstName ?? ''));
      final sync = _sync;
      if (sync != null) unawaited(sync.refetch());
      return true;
    } catch (_) {
      CusBeacons.melde('tracking_coming_down', screen: 'sporing', data: {'order_id': _id, 'ms': DateTime.now().difference(t0).inMilliseconds, 'status': 0});
      return false;
    }
  }

  /// The door signal (MSA §9.4): a firm tap and a heavy one 120 ms later, and the door sound (silent on mute).
  void _doerSignal() {
    AeHaptikk.fast(ny: true);
    Future<void>.delayed(const Duration(milliseconds: 120), () => AeHaptikk.tung(ny: true));
    SpLyd.doer();
  }

  Future<void> _refresh() async {
    if (_forceOffline) return;
    if (_sync != null) return _sync!.refetch();
    try {
      final json = await _api.tracking(_id);
      if (!mounted || _forceOffline) return;
      if (widget.poll && TrackingSnapshot.isSnapshot(json)) {
        _startV2(json);
        return;
      }
      _anvend(json);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_t == null) {
          final ikke = sporingIkkeFunnet(e);
          _missing = ikke;
          _lastFeilet = !ikke;
        }
        _offline = true;
      });
    }
  }

  /// One payload on the screen: the old one from the poll, or (v2) a snapshot TrackingSync applied — then the stage
  /// follows the snapshot's `customer_status` (a socket snapshot is merged over the last GET's old fields).
  void _anvend(Map<String, dynamic> json, {TrackingSnapshot? snap}) {
    {
      // Design 21 Nov plan Steps 5–6 (debug harness `sporingSpill`): a played session on the snapshot for the gate.
      if (kDebugMode && HjemHarness.sporingSpill != null) json = {...json, 'game': HjemHarness.sporingSpill};
      // Dispatch v1.1 (customer guide §5): an order still being booked is shown here, as the state «Finner bud» — read
      // every 2 s until a courier said yes (or the call-off).
      final booking = BudForKjokken.fase(snap?.state ?? '${json['state'] ?? ''}', snap?.raw ?? json) == BudFase.finner;
      if (booking && widget.poll && _finnerPoll == null) {
        _finnerPoll = Timer.periodic(finnerPollEvery, (_) => _refresh());
      } else if (!booking && _finnerPoll != null) {
        _finnerPoll?.cancel();
        _finnerPoll = null;
      }
      if (snap != null && '${json['mode'] ?? 'delivery'}' != OpsTracking.modePickup) {
        json = {...json, 'state': snap.state, 'stage': SpLive.steg(snap, fallback: (json['stage'] as num?)?.toInt() ?? 0)};
      }
      final next = OpsTracking.fromJson(json);
      // Hjem's live pill follows this screen's tracking: closing Sporing on a delivered order shows «Levert!» at
      // once, not the last «På vei» until Hjem's next poll.
      liveFraSporing(_id, next);
      // Points plan Step 7: the order snapshot's Fjordløpet session drives every entry point (LopetPort).
      LopetPort.fraSporing(_id, next.raw['game']);
      // Points plan Step 8: Fjordløpet runs waiting on the phone go now (the order's points follow at delivered).
      if (next.raw['game'] != null) unawaited(LopetUtboks.send());
      final changed = _lastStage != null && next.stage != _lastStage;
      setState(() {
        _t = next;
        if (snap != null) {
          // «Like ved» (MSA §4, plan Step 16): one light tick when it comes.
          if (snap.near && snap.isOnTheWay && _snap != null && !_snap!.near) AeHaptikk.tikk(ny: true);
          _snap = snap;
          _forsteStatus ??= snap.customerStatus;
        }
        _offline = false;
        _missing = false;
        _lastFeilet = false;
        final iw = next.raw['issue_window'];
        _issueWindow = iw is Map && iw['open'] == true;
        if (iw is Map && iw['sla_minutes'] is num) _issueSla = (iw['sla_minutes'] as num).toInt();
        _issue = next.raw['issue'] is Map ? CusIssue.fromJson(Map<String, dynamic>.from(next.raw['issue'] as Map)) : null;
        if (_fase(next) != null) _harFase = true;
      });
      if (changed) _onStageChange(next);
      if (next.budTokOver && !next.isDelivered && !next.isCancelled) _meldBudTarOver();
      unawaited(_hentKart(next));
      if (_lastStage == null && next.stage == 3) _etterLevert(next);
      // Design 21 Nov plan Step 6 (D4): «Poeng kreditert», once per order, when the delivered order's runs earned
      // points — only while this screen is on top, never from a push in the background.
      // Phone test 2026-12-10: the first delivered snapshot can come before the grant is written (`credited_at` null) —
      // then the next snapshot asks again, instead of never.
      final game = next.raw['game'] is Map ? next.raw['game'] as Map : null;
      if (next.isDelivered && !_krSjekket && !PoengKreditert.venter(game) && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _krSjekket = true;
        unawaited(PoengKreditert.kanskje(context, _id, game));
      }
      // Notifications plan Step 7 (D-10): the marketing question, once, after a delivered order.
      if (next.isDelivered && mounted) unawaited(NtfSamtykke.kanskje(context));
      // Notifications plan Step 10: the live card while the order is on its way; gone when it is done.
      if (next.isDelivered || next.isCancelled) {
        unawaited(NtfLiveCard.end(_id, delivered: next.isDelivered));
      } else if (!_kortStartet || changed) {
        // The card follows the stage the screen sees too (not only the pushes).
        _kortStartet = true;
        unawaited(NtfLiveCard.start(_id));
      }
      _lastStage = next.stage;
    }
  }

  /// Partner Self-Delivery v2.1 §9: «Et Ærend-bud leverer bestillingen», once for the order (also after a restart). While
  /// another screen is on top it waits for the next update.
  void _meldBudTarOver() {
    final key = 'pd_bud_tar_over_$_id';
    if (prefGetBool(key) || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    prefSetBool(key, true);
    showBergenToast(context, SporingCopy.budTarOver);
  }

  /// The order's lines, total and address, and the store's logo.
  Future<void> _loadOrdre() async {
    try {
      final list = await _api.orders();
      final row = list.cast<Map<String, dynamic>?>().firstWhere((o) => '${o?['order_id']}' == '$_id', orElse: () => null);
      String? logo;
      String? adresse;
      final storeId = (row?['store_id'] as num?)?.toInt() ?? _t?.store?.id;
      if (storeId != null && storeId > 0) {
        final info = await OpsButikkApi().store(storeId);
        logo = info?.logoUrl;
        adresse = info?.address;
      }
      if (!mounted) return;
      setState(() {
        _logo = logo;
        if (row != null) _ordre = SpOrdre.fraJson(row, butikkAdresse: adresse, logo: logo);
      });
    } catch (_) {
      // The sheet shows what the tracking payload has.
    }
  }

  Future<void> _loadVerv() async {
    final json = await _api.referral();
    final referral = json?['referral'];
    if (!mounted || referral is! Map) return;
    final code = '${referral['code'] ?? ''}';
    if (code.isNotEmpty) {
      setState(() {
        _vervKode = code;
        final lenke = '${referral['link'] ?? ''}';
        _vervLenke = lenke.isEmpty ? null : lenke;
        _vervGi = (referral['points_for_them'] as num?)?.toInt() ?? _vervGi;
        _vervFaa = (referral['points_for_me'] as num?)?.toInt() ?? _vervFaa;
      });
    }
  }

  /// Delivered: remember when, and fetch the order's points for SPART TID.
  void _etterLevert(OpsTracking t) {
    // Onboarding Step 3: the Hjem card «Vil du se hva mer Ærend kan?» waits for a delivery.
    OnbStatus.instance.merkLevert();
    _levertKl ??= DateTime.tryParse('${t.raw['delivered_at'] ?? ''}')?.toLocal() ?? t.deliveryCode?.verifiedAt ?? DateTime.now();
    // Points plan Step 1: the snapshot's net `points` first (what a refund left); the ledger only when it has none.
    final fraSnapshot = spPoengFraSnapshot(t.raw);
    if (fraSnapshot != null) {
      if (mounted) setState(() => _poeng = fraSnapshot);
      return;
    }
    _api.pointsForOrder(_id).then((p) {
      final n = spPoengForOrdre(p, _id);
      if (mounted && n != null) setState(() => _poeng = n);
    });
  }

  Future<void> _onStageChange(OpsTracking next) async {
    // Step 21: a stage change ends fullscreen without animation.
    if (_fullskjerm) _settFullskjerm(false, straks: true);
    aeSuccess();
    if (next.stage == 3) _etterLevert(next);
    _visSkifte(next.stage);
  }

  void _visSkifte(int steg) {
    setState(() {
      _shift = true;
      _shiftSteg = steg;
    });
    Future<void>.delayed(BergenTokens.motion(context, const Duration(milliseconds: SpSkifte.dur ~/ 1)), () {
      if (mounted) setState(() => _shift = false);
    });
  }

  /// 03 test pass (CUS-A38 b): back — a Sporing opened on its own (a shortcut, a cold-started link) has nothing under
  /// it, so back goes to Hjem instead of doing nothing (and Android back no longer closes the app).
  void _tilbake() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    nav.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const HomeMainV1(homeIndex: 0)), (_) => false);
  }

  /// «Avslutt bestillingen»: back to Hjem (the separate «Levert» page is gone).
  void _avslutt() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.popUntil((r) => r.isFirst);
      return;
    }
    // Opened on its own (a push, a cold-started link): Hjem under it first.
    nav.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const HomeMainV1(homeIndex: 0)), (_) => false);
  }

  void _openHelp([HjelpState initial = HjelpState.main]) {
    final t = _t;
    final reduce = MediaQuery.disableAnimationsOf(context);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        settings: RouteSettings(name: '$appRoutePrefix/bergen/sporing/$_id/hjelp'),
        transitionDuration: Duration(milliseconds: reduce ? 0 : 380),
        reverseTransitionDuration: Duration(milliseconds: reduce ? 0 : 260),
        pageBuilder: (_, __, ___) => HjelpScreen(orderId: _id, tracking: t, api: _api, initial: initial, items: _ordre?.linjer.map((l) => l.navn).toList() ?? const [], adresse: _ordre?.adresse),
        transitionsBuilder: (context, a, _, child) {
          final p = cssSkjerm.transform(a.value);
          return Opacity(
            opacity: (.6 + .4 * p).clamp(0.0, 1.0) * (a.status == AnimationStatus.reverse ? p : 1),
            child: Transform.translate(offset: Offset(0, 26 * (1 - p)), child: child),
          );
        },
      ),
    );
  }

  /// The chat key: the dark bud chat when a courier carries the order
  /// (21 Oct `budchat`); the store's driver, the counter and an order still in
  /// the kitchen (`contact.message_target` = store, even with a courier on
  /// the run) keep the help sheet's message state.
  void _chat() {
    final t = _t;
    if (t == null || t.isPickup || t.contactIsStore || t.courier == null) {
      _openHelp(HjelpState.melding);
      return;
    }
    visBudChat(context, orderId: _id, tracking: t, api: _api, onRing: () => _openHelp(HjelpState.ring));
  }

  /// The courier's first name once they have delivered (not the store's
  /// driver, not a pickup): the thank-you note's addressee.
  String? _takkNavn(OpsTracking t) => t.isDelivered && !t.isPickup && !t.isPartner && t.courier != null ? t.courier!.firstName : null;

  /// Sent from this device (pref) or anywhere (`thanks_sent` in the payload).
  late bool _takkSendt = prefGetString(takkPref(_id)) == '1';
  bool get _takket => _takkSendt || _t?.raw['thanks_sent'] == true;

  Future<void> _takk() async {
    final navn = _t == null ? null : _takkNavn(_t!);
    if (navn == null || _takket) return;
    final ok = await visTakkArk(context, orderId: _id, navn: navn);
    if (ok && mounted) setState(() => _takkSendt = true);
  }

  /// Customer Step 10: the notice's «Vent» — the new window stands; the card is answered.
  Future<void> _noticeWait(OpsNotice n) async {
    setState(() => _noticeAnswered.add(n.key));
    unawaited(_cus.varselFjern(n.key));
    final res = await _api.problem(_id, kind: 'wait');
    if (!mounted) return;
    final v = n.wait?.window ?? '';
    showBergenToast(context, res == null ? BergenRoutes.ikkeSendt : (v.isEmpty ? SporingCopy.a1_sporing_venter : SporingCopy.cus_varsel_venter(v)));
    // 03 test pass (CUS-A31): the server has moved the promise to the accepted window — show it now.
    if (res != null && res['recorded'] == true) await _refresh();
  }

  /// The notice's «Avbestill» (policy `full_refund` before pickup): the existing cancel.
  Future<void> _noticeCancel(OpsNotice n) async {
    setState(() => _noticeAnswered.add(n.key));
    unawaited(_cus.varselFjern(n.key));
    await _cancel();
  }

  /// «Noe galt med bestillingen?» (C2) on the delivered order.
  Future<void> _noeGalt() async {
    final t = _t;
    if (t == null) return;
    final o = _ordre;
    final ordre = SupportOrdre(id: _id, kode: t.code ?? o?.kode ?? 'Æ-$_id', butikk: t.store?.name ?? o?.butikk ?? '', total: o?.total.round() ?? 0, status: t.stageLabel, linjer: o?.linjer.map((l) => l.navn).toList() ?? const [], levert: true);
    final issue = await noeGaltFlyt(context, ordre: ordre, api: _cus, linjer: [for (final l in o?.linjer ?? const <SpLinje>[]) (l.antall, l.navn, l.sum.round())]);
    if (!mounted) return;
    if (issue != null) {
      setState(() => _issue = issue);
      SupportStore.instance.settSak(issue);
    }
    await _refresh();
  }

  Future<void> _ikkeLost() async {
    final i = _issue;
    if (i == null) return;
    final r = await _cus.issueReopen(i.id);
    if (!mounted) return;
    if (r != null) {
      setState(() => _issue = r);
      SupportStore.instance.settSak(r);
    }
    showBergenToast(context, r == null ? BergenRoutes.provIgjen : CusIssueCopy.cus_sak_gjenaapnet);
  }

  // ── Dispatch v1.1: back to Kassen (customer guide §5) ───────────────────

  /// «Avbryt bestillingen» while finding or holding: `cancel_booking` (CONTRACT-V1 §1.3). 200 — called off, nothing
  /// charged, the basket is back (the server's BasketRestore): Kassen with the toast «Bestillingen er avbrutt. Du er
  /// ikke belastet.»; 409 `TOO_LATE` — the store has it: this screen shows the order as it now is.
  Future<void> _avbrytBestilling() async {
    if (_avbryter) return;
    setState(() => _avbryter = true);
    // The harness's scripted states have no order on the server.
    if (kDebugMode && HjemHarness.sporingSnapshot != null) {
      _tilKassen(henting: false, toast: SporingCopy.dsp_avbrutt_toast);
      return;
    }
    try {
      final r = await _api.cancelBooking(_id);
      if (!mounted) return;
      if (r.status == 200) {
        _tilKassen(henting: false, toast: SporingCopy.dsp_avbrutt_toast);
        return;
      }
      if (r.status == 409) {
        setState(() => _avbryter = false);
        await _refresh();
        return;
      }
    } catch (_) {
      // Offline: the toast below.
    }
    if (!mounted) return;
    setState(() => _avbryter = false);
    showBergenToast(context, BergenRoutes.provIgjen);
  }

  /// Dispatch v3 Step 7 (CONTRACT-V3 §3.2, customer guide §10): «Jeg henter selv» — `collect_instead`. 200: the order is a
  /// pickup now; the next answer shows it (in «Klar» when the food is ready, else «Tilberedes» with «Du henter selv hos
  /// {butikk}. Du betaler ikke for levering.»). 409 (`PICKED_UP` — the courier has the bag — or a courier said yes
  /// meanwhile): the screen shows the order as it now is. Offline / anything else: the card stays and «Prøv igjen».
  Future<void> _hentSelv() async {
    if (_henterSelv) return;
    setState(() => _henterSelv = true);
    // The harness's scripted states have no order on the server: the scripted pickup follows.
    if (kDebugMode && HjemHarness.sporingSnapshot != null) {
      final klar = '${HjemHarness.sporingSnapshot!['state'] ?? ''}' == 'ready';
      final neste = HjemHarness.dspSpor(klar ? 'hentSelvKlar' : 'hentSelv', store: '${(HjemHarness.sporingSnapshot!['store'] as Map?)?['name'] ?? 'Bryggeloftet'}', badge: HjemHarness.sporingBadge);
      HjemHarness.sporingSnapshot = neste;
      final j = _harnessPayload(neste);
      _anvend(j, snap: TrackingSnapshot.fromJson(j));
      return;
    }
    try {
      final r = await _api.collectInstead(_id);
      if (!mounted) return;
      // A courier has the trip (or the bag): the card goes and the order read again says so. Review K6: any other
      // refusal (BUSY, NOT_OFFERED) brings the card back with «Prøv igjen».
      if (r.status == 200 || (r.status == 409 && (r.error == 'PICKED_UP' || r.error == 'COURIER_COMING'))) {
        await _refresh();
        return;
      }
    } catch (_) {
      // Offline: the toast below.
    }
    if (!mounted) return;
    setState(() => _henterSelv = false);
    showBergenToast(context, BergenRoutes.provIgjen);
  }

  /// «Hent selv» / «Prøv igjen» on the call-off card, and a done «Avbryt bestillingen»: Kassen with the basket as it
  /// was (the server put it back), in pickup for «Hent selv».
  void _tilKassen({required bool henting, String? toast}) {
    _finnerPoll?.cancel();
    _finnerPoll = null;
    KurvScreen.apneHenting = henting;
    KurvScreen.apneToast = toast;
    final kurv = BergenRoutes.generate(const RouteSettings(name: '/bergen/kurv'));
    if (kurv == null) {
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).pushReplacement(kurv);
  }

  Future<void> _wait() async {
    final res = await _api.problem(_id, kind: 'wait');
    if (!mounted) return;
    setState(() => _waited = true);
    showBergenToast(context, res == null ? BergenRoutes.ikkeSendt : SporingCopy.a1_sporing_venter);
  }

  Future<void> _cancel() async {
    final res = await _api.problem(_id, kind: 'cancel');
    if (!mounted) return;
    if (res == null || res['error'] != null) {
      showBergenToast(context, '${res?['message'] ?? BergenRoutes.provIgjen}');
      return;
    }
    showBergenToast(context, SporingCopy.a1_sporing_refundert);
    await _refresh();
  }

  /// «Kvittering»: the order's real receipt PDF (backend plan Step 4), handed
  /// to the share sheet so the customer can mail, save or print it. Nothing is
  /// claimed as sent that was not.
  void _sporAegil() {
    setState(() => _ark = null);
    final kode = _t?.code ?? _ordre?.kode;
    BergenRoutes.push<void>(context, kAegilRoute, arguments: {'order_id': '$_id', if (kode != null && kode.isNotEmpty) 'order': kode});
  }

  Future<void> _kvittering() async {
    final pdf = await _api.receiptPdf(_id);
    if (!mounted) return;
    if (pdf == null) {
      showBergenToast(context, SporingCopy.a1_sporing_kvittering_feil);
      return;
    }
    final dir = await getTemporaryDirectory();
    final fil = File('${dir.path}/kvittering-${_t?.code ?? _id}.pdf');
    await fil.writeAsBytes(pdf, flush: true);
    if (!mounted) return;
    // iOS 26 refuses a share sheet without an anchor (sharePositionOrigin).
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    await Share.shareXFiles([XFile(fil.path, mimeType: 'application/pdf')], subject: SporingCopy.a1_sporing_kvittering, sharePositionOrigin: origin);
  }

  /// Points plan Step 7 (game spec §8): while this order's Fjordløpet session is open the button opens the game; else
  /// Fjordfiske, as today.
  void _fjordfiske() {
    final g = _t?.raw['game'];
    if (g is Map && g['open'] == true) {
      LopetPort.apne(context, orderId: _id, gameOpen: true, fraSporing: true);
      return;
    }
    BergenRoutes.pushOr(context, '/bergen/fjordfiske', orElse: () => showBergenToast(context, BergenRoutes.kommerSnart));
  }

  Future<void> _delBillett() async {
    final code = _vervKode;
    if (code == null) return;
    // TestFlight 6: the whole screen as the anchor; iOS 26 wants it inside the screen (`delTrygt` keeps it there).
    // v4 test: the same message as Meg's Gullbillett (code + `/verv` link), not the bare code.
    await delTrygt(context, A4MegCopy.a4_meg_del_tekst(_vervGi, code, _vervLenke), emne: A4MegCopy.a4_meg_gullbilletten);
  }

  Future<void> _kopierBillett() async {
    final code = _vervKode;
    if (code == null) return;
    await aeKopier(code);
    if (mounted) showBergenToast(context, 'Kopiert · $code');
  }

  // ── harness (debug only) ────────────────────────────────────────────────

  /// `sporingSnapshot` (design gate): times relative to now, so the frame reads «om 4 min» whenever it is shot.
  static Map<String, dynamic> _harnessPayload(Map<String, dynamic> m) {
    final now = DateTime.now().toUtc();
    final j = Map<String, dynamic>.from(m);
    // Dispatch v1.1 (guide §6): `sporingBadge` puts the payment badge on any scripted snapshot.
    if (HjemHarness.sporingBadge case final b?) j['payment_badge'] = {'state': b, 'at': now.subtract(const Duration(minutes: 1)).toIso8601String()};
    j['v'] ??= 2;
    j['seq'] ??= 1;
    j['server_ms'] = now.millisecondsSinceEpoch;
    final eta = Map<String, dynamic>.from((j['eta'] as Map?) ?? const {});
    if (eta['at_in_s'] is num) eta['at'] = now.add(Duration(seconds: (eta['at_in_s'] as num).toInt())).toIso8601String();
    if (eta['from_in_s'] is num) eta['from'] = now.add(Duration(seconds: (eta['from_in_s'] as num).toInt())).toIso8601String();
    if (eta['to_in_s'] is num) eta['to'] = now.add(Duration(seconds: (eta['to_in_s'] as num).toInt())).toIso8601String();
    j['eta'] = eta;
    // Dispatch v1.1 (guide §11, the clamp): `dispatch.promised_from_in_s` / `promised_to_in_s` — the checkout's window.
    if (j['dispatch'] case final Map d0) {
      final d = Map<String, dynamic>.from(d0);
      for (final k in const ['promised_from', 'promised_to', 'kitchen_start_at']) {
        if (d['${k}_in_s'] is num) d[k] = now.add(Duration(seconds: (d['${k}_in_s'] as num).toInt())).toIso8601String();
      }
      j['dispatch'] = d;
    }
    final pos = (j['position'] as Map?)?.cast<String, dynamic>();
    if (pos != null && pos['fix_age_s'] is num) j['position'] = {...pos, 'fix_ts': now.subtract(Duration(seconds: (pos['fix_age_s'] as num).toInt())).toIso8601String()};
    final times = Map<String, dynamic>.from((j['times'] as Map?) ?? const {});
    times['picked_up_at'] ??= now.subtract(const Duration(minutes: 4)).toIso8601String();
    j['times'] = times;
    return j;
  }

  void _harnessStart() {
    // Dispatch v1.1: the scripted courier phases (`finnerBud`, `holdt`, `avlyst`) take the same extras (`sporingArk` …).
    if (!kDebugMode || _harness || (HjemHarness.sporing == null && HjemHarness.sporingSnapshot == null)) return;
    _harness = true;
    if (HjemHarness.sporingFersk) _fersk = true;
    if (HjemHarness.sporingKode case final v?) prefSetString(LeveringskodeCard.prefVis('$_id'), v);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (var i = 0; i < 40 && _t == null && mounted; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (!mounted) return;
      if (HjemHarness.sporingOffline) {
        setState(() {
          _forceOffline = true;
          _offline = true;
        });
      }
      if (HjemHarness.sporingArk case final a?) {
        switch (a) {
          case 'budchat':
            _chat();
          case 'takk':
            _takk();
          default:
            setState(() => _ark = a == 'detaljer' ? SpArk.detaljer : SpArk.sammendrag);
        }
      }
      if (HjemHarness.sporingSkifte) {
        // Two seconds after the screen settles, so a screenshot can catch it.
        await Future<void>.delayed(const Duration(milliseconds: 2000));
        if (mounted) _visSkifte(_t?.stage ?? 0);
      }
      // Design 21 Nov plan Step 6: the overlay's «Spill av» cases on the emulator (debug only).
      if (HjemHarness.kreditert case final v?) {
        HjemHarness.kreditert = null;
        _krSjekket = true;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (mounted) unawaited(PoengKreditert.demo(context, v));
      }
      if (HjemHarness.sporingKvittering) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (mounted) _kvittering();
      }
      if (HjemHarness.sporingHjelp case final h?) {
        _openHelp(HjelpState.values.firstWhere((s) => s.name == h, orElse: () => HjelpState.main));
      }
      if (HjemHarness.sporingSak) {
        HjemHarness.sporingSak = false;
        for (var i = 0; i < 30 && _ordre == null && mounted; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (mounted) _noeGalt();
      }
    });
  }

  // ── demo panel (debug only) ────────────────────────────────────────────

  void _registerDemo() {
    if (!kDebugMode) return;
    Future<void> step(String to) async {
      final res = await _api.transition(_id, to);
      if (!mounted) return;
      showBergenToast(context, res == null ? BergenRoutes.provIgjen : '${res['event']?['type'] ?? to}');
      await _refresh();
    }

    BergenDemoPanel.register(DemoScenario(id: 'sporing_ny', label: SporingCopy.a1_sporing_demo_ny, run: (_) => step('accepted')));
    BergenDemoPanel.register(
      DemoScenario(
        id: 'sporing_neste',
        label: SporingCopy.a1_sporing_demo_neste,
        run: (_) async {
          const next = {'placed': 'accepted', 'accepted': 'seen', 'seen': 'ready', 'ready': 'picked_up', 'picked_up': 'arrived_customer', 'arrived_customer': 'delivered'};
          final to = next[_t?.state ?? 'placed'];
          if (to != null) await step(to);
        },
      ),
    );
    BergenDemoPanel.register(DemoScenario(id: 'sporing_usett', label: SporingCopy.a1_sporing_demo_usett, run: (_) => step('accepted')));
    BergenDemoPanel.register(
      DemoScenario(
        id: 'sporing_kode_ok',
        label: SporingCopy.a1_sporing_demo_kode_ok,
        run: (_) async {
          final pin = _t?.deliveryCode?.pin;
          if (pin == null) return;
          final res = await _api.proofPin(_id, pin, courierId: _t?.courier?.id ?? 0);
          if (mounted) showBergenToast(context, res?['ok'] == true ? SporingCopy.a1_sporing_kode_bekreftet : '${res?['message'] ?? ''}');
          await _refresh();
        },
      ),
    );
    BergenDemoPanel.register(
      DemoScenario(
        id: 'sporing_pin_feil',
        label: SporingCopy.a1_sporing_demo_pin_feil,
        run: (_) async {
          final pin = _t?.deliveryCode?.pin ?? '0000';
          final wrong = pin == '0000' ? '1111' : '0000';
          Map<String, dynamic>? res;
          for (var i = 0; i < 3; i++) {
            res = await _api.proofPin(_id, wrong, courierId: _t?.courier?.id ?? 0);
          }
          if (mounted) showBergenToast(context, '${res?['message'] ?? ''}');
          await _refresh();
        },
      ),
    );
    BergenDemoPanel.register(
      DemoScenario(
        id: 'uten_nett',
        label: SporingCopy.a1_sporing_demo_offline,
        run: (_) async {
          setState(() {
            _forceOffline = !_forceOffline;
            _offline = _forceOffline;
          });
          if (!_forceOffline) await _refresh();
        },
      ),
    );
  }

  // ── derived ─────────────────────────────────────────────────────────────

  String _etaLabel(OpsTracking t) {
    if (t.isCancelled) return SporingCopy.a1_sporing_avbestilt;
    if (t.isPickup) {
      return switch (t.stage) {
        0 || 1 => SporingCopy.a1_sporing_hentes_hos(t.store?.name ?? ''),
        2 => SporingCopy.a1_sporing_star_klar,
        _ => SporingCopy.a1_sporing_hentet_takk,
      };
    }
    if (t.stage >= 3) {
      final delivered = _levertKl;
      final end = t.promisedEnd;
      if (t.isPartner) return SporingCopy.a1_sporing_levert_av(t.deliveredByLabel);
      if (delivered != null && end != null && end.isAfter(delivered)) return SporingCopy.a1_sporing_levert_min_for(end.difference(delivered).inMinutes);
      return SporingCopy.stages(false)[3];
    }
    if (t.isPartner && t.stage == 2) return SporingCopy.a1_sporing_butikken_paa_vei;
    return SporingCopy.a1_sporing_kommer;
  }

  String _etaBig(OpsTracking t) {
    if (t.isCancelled) return '—';
    if (t.isPickup) {
      final ready = t.predictedReadyAt ?? t.promisedEnd;
      return switch (t.stage) {
        0 || 1 => ready == null ? '' : SporingCopy.a1_sporing_klar_kl(spKlokke(ready)),
        2 => SporingCopy.a1_sporing_klar_naa,
        _ => spKlokke(_levertKl ?? DateTime.now()),
      };
    }
    if (t.stage >= 3) return spKlokke(_levertKl ?? DateTime.now());
    if (t.stage == 2 && !t.isPartner && t.promisedEnd != null) return spKlokke(t.promisedEnd!);
    // Dispatch v3 Step 7 (guide §5, §11): the new window while the food is in the store (it stays after a courier took it).
    final nv = _ingen(t).vindu;
    if (nv != null) {
      return _nyttVindu(nv);
    }
    if (!t.hasWindow) return '…';
    // Dispatch v1.1 (guide §11): the old payload's window is clamped as the snapshot's is.
    _rolig
      ..ordre = _id
      ..hevGulv(TrackingDispatch.fromJson(t.raw['dispatch'])?.promisedFrom);
    final v = _rolig.vindu(t.promisedStart!, t.promisedEnd!);
    return '${spKlokke(v.fra.toLocal())}–${spKlokke(v.til.toLocal())}';
  }

  /// The step-12 window as the time block shows it (device clock, never earlier than shown) — the card's «Ny tid:
  /// {vindu}» uses the same text so the two never differ.
  String _nyttVindu(({DateTime fra, DateTime til}) nv) {
    _rolig
      ..ordre = _id
      ..hevGulv(nv.fra);
    final v = _rolig.vindu(nv.fra, nv.til);
    return '${spKlokke(v.fra.toLocal())}–${spKlokke(v.til.toLocal())}';
  }

  SpSceneInfo _info(OpsTracking t) {
    final o = _ordre;
    final now = DateTime.now();
    final end = t.promisedEnd;
    final start = t.promisedStart;
    final minLeft = t.minutesLeft(now);
    final windowSec = end != null && start != null ? math.max(60, end.difference(start).inSeconds) : 1800;
    final levert = _levertKl;
    final spart = levert != null && end != null && end.isAfter(levert) ? end.difference(levert).inSeconds : null;
    return SpSceneInfo(
      butikk: t.store?.name ?? o?.butikk ?? '',
      logo: _logo ?? o?.logo,
      linjer: o?.korteLinjer ?? const [],
      total: o == null ? '' : spKr(o.total),
      adresse: o?.adresse ?? '${t.raw['delivery_address'] ?? ''}',
      kode: t.code ?? '',
      klokke: o?.bestilt == null ? '' : spKlokke(o!.bestilt!),
      kunde: _fornavn(),
      sykkel: t.courier?.onBike ?? true,
      partner: t.isPartner,
      henting: t.isPickup,
      harKode: t.isPickup && t.deliveryCode != null,
      minIgjen: minLeft,
      pct: minLeft == null ? .62 : (1 - minLeft / 30).clamp(.1, .95),
      slutt: end,
      totalSek: windowSec,
      meterIgjen: (t.raw['distance_metres'] as num?)?.toInt(),
      spartSek: spart,
      poeng: _poeng,
      vindu: t.hasWindow ? t.windowText : null,
      posAt: t.livePosition?.recordedAt,
      // Dispatch v1.1 (guide §5): no «MOTTATT» before the store has the order; after a courier phase it sticks on at once.
      mottatt: _fase(t) == null,
      mottattMs: _harFase ? 400 : 5500,
    );
  }

  String _fornavn() {
    final n = prefGetString(prefUserName).trim();
    if (n.isEmpty) return SporingCopy.a1_sporing_Budet;
    return n.split(' ').first;
  }

  List<CssBg> _himmel(OpsTracking t) {
    final s = t.stage;
    if (s >= 3)
      return const [
        CssLinear(180, [Color(0xFF2C3B45), Color(0xFF3A4B55), Color(0xFF23405C)], [0, .13, 1]),
      ];
    if (s == 2 && !t.isPickup)
      return const [
        CssLinear(180, [Color(0xFF7E93A3), Color(0xFF9FB2BD), Color(0xFFC3CBC6)], [0, .3, 1]),
      ];
    if (s == 0)
      return const [
        CssLinear(180, [Color(0xFF35434C), Color(0xFF495A62), Color(0xFF456E7C), Color(0xFF2F5462)], [0, .14, .4, 1]),
      ];
    return const [
      CssLinear(180, [Color(0xFF7E93A3), Color(0xFF9FB2BD), Color(0xFF456E7C), Color(0xFF2F5462)], [0, .26, .4, 1]),
    ];
  }

  // ── build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = _t;
    // Onboarding Step 4: the `kode` (stage ≥ 2) and `abo` (delivered) marks.
    OnbTips.instance.sett('sporing', t?.stage);
    if (_missing && t == null) {
      return Scaffold(
        backgroundColor: BergenTokens.tealDeep,
        // V2-SPO-01: the app theme's icon colour won over `foregroundColor` (a purple back arrow on teal) and the
        // status bar kept dark text; white key and light status bar, as on the load-error state below.
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
        body: Center(
          child: Text(
            SporingCopy.a1_sporing_ikke_funnet,
            key: const Key('a1_sporing_ikke_funnet'),
            style: inter(13, weight: FontWeight.w700),
          ),
        ),
      );
    }
    if (_lastFeilet && t == null) {
      return Scaffold(
        backgroundColor: BergenTokens.tealDeep,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
        body: Center(
          child: Padding(
            key: const Key('v1_sporing_feil'),
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(SporingCopy.v1_sporing_feil_title, textAlign: TextAlign.center, style: inter(17, weight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  SporingCopy.v1_sporing_feil_text,
                  textAlign: TextAlign.center,
                  style: inter(13, weight: FontWeight.w600, color: const Color(0xA8FFFFFF)),
                ),
                const SizedBox(height: 16),
                TextButton(
                  key: const Key('v1_sporing_feil_cta'),
                  onPressed: _refresh,
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFE0662C),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(SporingCopy.v1_sporing_feil_cta, style: inter(13.5, weight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (t == null && KFolelse.skjelett) {
      // V3-P1-01: the order panel's shape in placeholders (kit skeleton, fjord like Sporing) instead of a
      // full-screen spinner; the real panel lands in the same place.
      return Scaffold(
        key: const Key('v3-sporing-skjelett'),
        backgroundColor: BergenTokens.tealDeep,
        body: Semantics(
          label: SporingCopy.a1_sporing_laster,
          child: const BergenModusScope.fjord(
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  children: [
                    Spacer(),
                    BergenSkjelettListe(hoyder: [132, 64, 64], radius: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (t == null) {
      return Scaffold(
        backgroundColor: BergenTokens.tealDeep,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: BergenTokens.mint),
              const SizedBox(height: 12),
              Text(SporingCopy.a1_sporing_laster, style: inter(12, weight: FontWeight.w700)),
            ],
          ),
        ),
      );
    }
    return PopScope(
      // 03 test pass (CUS-A38 b): Android back on a lone Sporing goes to Hjem instead of closing the app.
      // Step 21: Android back closes fullscreen first.
      canPop: !_fullskjerm && Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_fullskjerm) {
          _settFullskjerm(false);
        } else {
          _tilbake();
        }
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF173E48),
      resizeToAvoidBottomInset: false,
      body: LfFrame(
        child: LfOnce(
          ms: 340,
          builder: (context, tt, child) {
            final p = cssSkjerm.transform(kfP(tt, 0, 340));
            return Opacity(
              opacity: kf(p, const [0, .55, 1], const [0, 1, 1]),
              child: Transform(alignment: Alignment.center, transform: Matrix4.translationValues(0, 14 * (1 - p), 0)..scaleByDouble(.978 + .022 * p, .978 + .022 * p, 1, 1), child: child),
            );
          },
          child: _skjerm(context, t),
        ),
      ),
    ),
    );
  }

  Widget _skjerm(BuildContext context, OpsTracking t) {
    final mq = MediaQuery.of(context);
    // The prototype's frame has no status bar: its 12 px top margin is
    // absorbed by the device's, and the scenes sit 12 px closer to the ETA
    // block so the panel covers no more of them than in the frame.
    final topp = math.max(0.0, mq.padding.top - 12);
    final s0 = t.stage.clamp(0, 3);
    // The device's status bar and home indicator take ~60 px the frame
    // doesn't have. The house's title must clear the ETA block; the map's
    // arrival card must clear the panel with its bar and «N km igjen», so the
    // map rises 13 px above its place in the frame and slides under the ETA
    // block (which the prototype layers over the map's top edge too).
    final kart = s0 == 2 && !t.isPickup;
    final sceneTopp = kart
        ? (mq.padding.top - 75).clamp(-20.0, double.infinity)
        : math.max(0.0, mq.padding.top - (s0 == 3 ? 12 : 32));
    final bunn = mq.padding.bottom;
    final h = mq.size.height;
    // TestFlight feedback 2026-11-13 (Bug-7a, «some of the text and modules are crashing»): on the map the scene used
    // to rise ~60 px under the ETA block so its arrival card cleared the panel — and the store's label, «Fisketorget»
    // and «Torgallmenningen» slid under the clock, «om N min» and the courier's pill. Now the map keeps the frame's
    // place under the ETA block (126 below it, as the header and pill move with the status bar) and its bottom keeps the
    // frame's distance to the panel (268 above the frame's foot): where the device is shorter than the 844 pt frame the
    // scene scales down (from its top centre) to fit between the two, instead of sliding under either.
    final kartTopp = topp + 126;
    // This screen draws inside LfFrame (the 390 pt frame scaled to the device's width) while `mq` here is the device's:
    // the panel is measured in frame points, so the height is too.
    final rammeH = h / (mq.size.width / LfFrame.width);
    // Bug-8 (2026-11-14): the panel is measured on every stage (it grows with «Verv en venn», the delivered extras).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final RenderObject? ro = _panelKey.currentContext?.findRenderObject();
      final double? ph = ro is RenderBox && ro.hasSize ? ro.size.height : null;
      if (mounted && ph != null && (ph - (_panelH ?? -100)).abs() > 1) setState(() => _panelH = ph);
      final RenderObject? ak = _ankommerKey.currentContext?.findRenderObject();
      final double? ah = ak is RenderBox && ak.hasSize ? ak.size.height : null;
      if (mounted && ah != null && (ah - _ankommerH).abs() > 1) setState(() => _ankommerH = ah);
    });
    final s = t.stage.clamp(0, 3);
    final hent = t.isPickup;
    final navn = SporingCopy.stages(hent);
    final info = _info(t);
    // Dispatch v1.1 (customer guide §5, [BudForKjokken]): the courier phase before «Bekreftet».
    final fase = _fase(t);
    final faseButikk = (t.store?.name ?? _ordre?.butikk ?? '').trim();
    final kjokkenStart = TrackingDispatch.fromJson((_snap?.raw ?? t.raw)['dispatch'])?.kitchenStartAt;
    // Dispatch v3 Step 7 (customer guide §5, §10): no courier yet at step 12, and «Jeg henter selv».
    final ingen = _ingen(t);
    final String? faseLinje = switch (fase) {
      BudFase.finner => KasseCopy.dsp_finner_linje(faseButikk.isEmpty ? SporingCopy.a1_sporing_Butikken : faseButikk),
      BudFase.holdes when kjokkenStart != null => SporingCopy.dsp_held(faseButikk.isEmpty ? SporingCopy.a1_sporing_Butikken : faseButikk, DispatchTid.klokke(kjokkenStart)),
      BudFase.ikke => SporingCopy.dsp_avlyst_aegil,
      _ => null,
    } ??
        (ingen.aktiv ? SporingCopy.dsp_ingen_bud_aegil : null) ??
        (hent && ingen.hentetSelv && s < 2 && !t.isCancelled ? SporingCopy.dsp_henter_selv(faseButikk.isEmpty ? SporingCopy.a1_sporing_Butikken : faseButikk) : null) ??
        // Partner Self-Delivery v2.1 (design guide §7.6): after a courier took the store's delivery over, Ægil says the
        // same sentence as the short message, until På vei.
        (t.budTokOver && s < 2 && !t.isCancelled ? '${SporingCopy.budTarOver}.' : null);
    final lines = SporingCopy.lines(
      hent,
      kode: hent && t.deliveryCode != null,
      partner: t.isPartner,
      bike: t.courier?.onBike ?? true,
      store: t.store?.name,
      gate: hent ? t.store?.address?.split(',').first.trim() : (info.gate.isEmpty ? null : info.gate),
      minutter: t.minutesLeft(DateTime.now()),
      navn: info.kunde,
      vindu: t.hasWindow ? t.windowText : null,
      klokke: _levertKl == null ? null : spKlokke(_levertKl!),
    );
    // 03 test pass: a cancelled order says why and that the refund has started (CUS-A24); a delivery order the store
    // has made ready no longer reads as cooking (C1).
    final avbrudd = t.raw['cancellation'] is Map ? Map<String, dynamic>.from(t.raw['cancellation'] as Map) : null;
    final linje = t.isCancelled
        ? SporingCopy.avbestiltLinje(avbrudd?['reason'] as String?, avbrudd?['refund_text'] as String?)
        : (!hent && t.state == 'ready')
        ? SporingCopy.klarLinje(t.isPartner, t.store?.name, budPaa: BudForKjokken.budPaa(_snap?.raw ?? t.raw) && !t.findingCourier)
        : lines[s];
    // Dispatch v3 Step 7 (guide §11): the old payload's minutes run to the new window's end while it is shown.
    final nyttVindu = hent ? null : ingen.vindu;
    // V1-SPO-01: past the end the pill says «straks» (under a minute «under 1 min»), not «om 0 min».
    final slutt = nyttVindu?.til ?? t.promisedEnd;
    final minutter = slutt == null ? null : SpTid.sluttMinutter(slutt, DateTime.now());
    final minutes = minutter == null
        ? null
        : switch (minutter.tekst) {
            SpMinTekst.straks => SporingCopy.live_min_straks,
            SpMinTekst.under1 => SporingCopy.live_min_under,
            _ => SporingCopy.a1_sporing_om_min(minutter.n),
          };
    final klarLev = !hent && t.state == 'ready' && !t.isCancelled;
    // Live Tracking Step 6: with the snapshot every time, name and line on the screen is the snapshot's.
    final live = _live(t);
    final liveLinje = faseLinje ?? (live != null ? _kartLinje : null) ?? live?.linje(linje) ?? linje;
    final liveMin = live?.minutter();
    final liveChips = <Widget>[
      if (live?.stoppChip() case final c?) SpLiveChip(key: const Key('sp-live-stopp'), tekst: c, prikk: kSpGull),
      if (live?.alderChip() case final c?) SpLiveChip(key: const Key('sp-live-alder'), tekst: c, klokke: true),
      if (live?.nyTid() case final c?) SpLiveChip(key: const Key('sp-live-ny-tid'), tekst: c),
      // Dispatch v1 (Annex A.1): the courier fell away and the food is ready (customer guide §5: the stove chip becomes it).
      if (live?.matenKlarChip() case final c?) SpLiveChip(key: const Key('dsp-sp-maten-klar'), tekst: c),
    ];
    // Bug-7a / Bug-8 (TestFlight feedback 2026-11-13/14): the bottom panel covered the map's arrival card, the river and
    // the boat at Bekreftet, the house at Levert. A first fix scaled each scene down to fit above the measured panel —
    // and on the Vivo that left bare strips of sky at both sides of the pictures. Every scene now stays at full width:
    // the map runs on under the panel and only its «Ankommer om» card rises to stay 6 px clear above it
    // (SpSceneKart.ankommerTopp); at Levert the panel makes the room (the courier's pill on its top edge, «Takk» beside
    // «Avslutt bestillingen», a one-line «Noe galt»).
    final sceneTop = kart
        ? kartTopp
        : sceneTopp +
              (s == 0
                  ? 118
                  : s == 1
                  ? 130
                  : s == 2
                  ? 126
                  : 110);
    // Bekreftet (Bug-8a, «the module goes too high here and covers the river and the boat»): where the panel would
    // cover the boat (its hull's foot at scene 326, a strip of river under it: 340, 6 px clear), the harbour rises up
    // to 20 px under the ETA block — the roof is under it already; the store's sign keeps ~10 px below «om N min».
    final kaiLoft = s == 0 && !kart && _panelH != null ? (sceneTop + 340 + 6 - (rammeH - _panelH!)).clamp(0.0, 20.0) : 0.0;
    // The map card starts 10 into the scene; the arrival card's foot keeps 6 px above the panel.
    final ankommerTopp = _panelH == null
        ? SpSceneKart.ankommerDesign
        : (rammeH - _panelH! - 6 - sceneTop - 10 - _ankommerH).clamp(SpSceneKart.ankommerHoyest, SpSceneKart.ankommerDesign);
    final gift = '${t.raw['gift_to'] ?? ''}';
    final budTop =
        (s >= 3
            // 21 Oct (`kBudTop`): 12 px higher while the code slot shows (stage 3, sheet closed).
            ? ((hent ? s == 2 : s == 3) && _ark == null ? 432.0 : 444.0)
            : s == 2
            ? 176.0
            : 150.0) +
        // On the map the courier's pill keeps its place on the map: its foot 4 px above «Fisketorget» (the map's top at
        // scene 10, the label at 84; the pill ~43 tall) — in the frame it sits flush on the label.
        (kart ? kartTopp + 94 - 47 - 176 : sceneTopp);
    final visBud = !hent && s >= 2 && (t.courier != null || t.isPartner) && !t.isCancelled;
    // The design's stage 3, and (Customer Step 2) while the courier carries
    // the order with the code not yet used — when the courier scans it.
    final kodeUnderveis = !hent && s == 2 && (t.state == 'picked_up' || t.state == 'arrived_customer') && t.deliveryCode?.verifiedAt == null;
    // Not once the order is delivered or cancelled: the code has nothing left to open.
    final slotKode = _ark == null && t.deliveryCode != null && !t.isDelivered && !t.isCancelled && (hent ? s == 2 : s == 3 || kodeUnderveis);
    // v3 T1 IOS-01: the referral ticket gives way to the code — a customer who stayed on Sporing since paying never
    // saw «VIS DENNE TIL BUDET» at the door (the ticket held the slot until closed).
    final slotVerv = !slotKode && _fersk && !_vervLukket && _vervKode != null && !t.isCancelled;
    // TestFlight 6 feedback (Levert «all blocked by the module», every phone size): the panel may reach up to the
    // scene's line — the part of each picture that tells the stage — and no higher; past it its body scrolls (a fade
    // says more is below) and the grab bar opens it up to just under the clock. The lines are the design's: at Levert
    // its panel starts at the house's 365 (the door, the number, the courier's pill on the edge); the harbour keeps
    // its boat and a strip of river (346, lifted up to 20 by kaiLoft), the kitchen 400, the counter 360. The map runs
    // on under the panel by design (its arrival card rises instead). The delivery code always shows whole: the
    // courier scans it at the door, so it wins over the picture on a short screen.
    if (_panelFor != s) {
      _panelFor = s;
      _panelApen = false;
    }
    final double? sceneLinje = kart
        ? null
        : switch (s) {
            // V1-SPO-17: while finding a courier or held, «Avbryt bestillingen» joins the panel; in the 2 Dec design the
            // panel grows by it (F-03), here the held card's last row (Fjordfiske, chat, call) fell off the bottom.
            0 when fase == BudFase.finner || fase == BudFase.holdes => 286,
            0 => 346,
            // V1-SPO-12: the 2 Dec design's kitchen panel stands level with the map's (its scene starts 130 down: 350), not 400 —
            // there the panel's last row (Fjordløpet / «Vis veien») fell off the bottom.
            1 => 350,
            // V1-SPO-14: pickup «Klar for henting» likewise — «Vis veien» and the call button were cut at the bottom.
            _ when hent => 350,
            // V1-SPO-16: with the referral ticket (a fresh order) the 2 Dec design's Levert panel stands 70 higher — its
            // «Avslutt bestillingen» stays in sight; under the 365 line it was scrolled away.
            3 when slotVerv => 295,
            _ => 365,
          };
    final double maksApen = rammeH - (topp + 140);
    final double? panelMaks = sceneLinje == null
        ? null
        : (_panelApen ? maksApen : math.max(rammeH - ((s == 0 ? sceneTop - 20 : sceneTop) + sceneLinje), slotKode ? SporingScreen.kodeGulv : SporingScreen.panelGulv)).clamp(0.0, maksApen);
    // Dispatch v1.1: «Finner bud» / «Avlyst»; held reads «Bekreftet» (never before a courier said yes).
    final stadieNavn = fase == BudFase.finner
        ? KasseCopy.dsp_finner_tittel
        : fase == BudFase.ikke
        ? SporingCopy.dsp_avlyst_pille
        : fase == BudFase.holdes
        ? SporingCopy.stages(false)[0]
        : t.isCancelled
        ? SporingCopy.a1_sporing_avbestilt
        : t.findingCourier
        ? SporingCopy.order_status_finding_courier
        // Dispatch v3 Step 7 (guide §10): after «Jeg henter selv» the pickup's own step names.
        : hent && ingen.hentetSelv
        ? SporingCopy.stages(true)[s]
        // V1-SPO-03: a v2 snapshot may carry no `stage_label` — the pill read «LIVE» alone; the step's own name then.
        : live?.pille(_stegNavn(t, hent, s)) ?? _stegNavn(t, hent, s);

    // Live Tracking Steps 13–17 (`tracking.live_marker`): the moving map in the «På vei» card. The sheet covers its
    // bottom by [dekkKart]; the courier's pill sits 12 inside its left edge.
    final snapNaa = _snap;
    final dekkKart = _panelH == null ? 0.0 : math.max(0.0, sceneTop + 10 + 420 - (rammeH - _panelH!));
    final Widget? liveKart = live != null && snapNaa != null && snapNaa.flags.liveMarker && !hent && (live.paaVei || live.vedDora)
        ? SpLiveKart(
            key: ValueKey('sp-live-kart-$_id'),
            snap: snapNaa,
            live: live,
            naa: () => _naa,
            posisjon: _posisjon,
            dekk: dekkKart,
            budBrikke: visBud ? (12.0, budTop - sceneTop - 10, 190.0, budTop - sceneTop - 10 + 44) : null,
            apnetIStanden: _forsteStatus == TrackingSnapshot.atDoor,
            reduserBevegelse: MediaQuery.of(context).disableAnimations,
            onKommerNed: () => _kommerNed(snapNaa),
            onDoerSignal: _doerSignal,
            onHendelse: (cls, data) => CusBeacons.melde(cls, screen: 'sporing', data: data),
            // Step 21: the fullscreen button (with `tracking.fullscreen`); the map is frame-sized under the card's clip.
            onFullskjerm: snapNaa.flags.fullscreen ? () => _settFullskjerm(!_fullskjerm) : null,
            ramme: Size(LfFrame.width, rammeH),
            kort: Rect.fromLTWH(14, sceneTop + 10, 362, 420),
            fullskjerm: _fs,
            fullskjermMaal: _fullskjerm,
            toppLuft: topp,
            budBrikkeFull: (12.0, 64 + topp, 190.0, 108 + topp),
            arkKey: _panelKey,
            bunnLuft: bunn,
            onLinje: (l) {
              if (mounted && l != _kartLinje) setState(() => _kartLinje = l);
            },
            onSett: (what) => unawaited(_api.trackingSeen(_id, what)),
            klodeTvang: kDebugMode && HjemHarness.sporingKlode,
          )
        : null;
    // The moved elements' share (0 card → 1 fullscreen), curved as the clip.
    final fsE = liveKart == null ? 0.0 : _fs.value;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: CssBox(bg: _himmel(t))),
        // The scene.
        Positioned(
          left: 0,
          top: sceneTop - kaiLoft,
          child: RepaintBoundary(
            child: KeyedSubtree(
              key: ValueKey('scene-$s-$hent-$klarLev'),
              child: switch (s) {
                0 => KeyedSubtree(
                  key: const Key('a1_sporing_kort_bekreftet'),
                  child: SpSceneKai(info: info),
                ),
                // The store has said «Klar» on a delivery order: the bag waits in the counter, nothing is cooking any more.
                1 when klarLev => KeyedSubtree(
                  key: const Key('a1_sporing_kort_klar'),
                  child: SpSceneDisk(
                    info: info,
                    // Dispatch v3 Step 7 (guide §5): «Maten er klar. Nå venter vi bare på et bud.» without a courier;
                    // Step 4 (C2): «budet henter den» only from courier_progress en_route_pickup / at_pickup.
                    boble: ingen.boble ?? SporingCopy.klarBoble(partner: t.isPartner, budPaa: BudForKjokken.budPaa(_snap?.raw ?? t.raw) && !t.findingCourier, store: t.store?.name),
                    // the minutes row with a second chip («Maten er klar») reaches over the bubble's corner: it sits lower
                    bobleTopp: liveChips.isNotEmpty ? 56 : 14,
                  ),
                ),
                1 => KeyedSubtree(
                  key: const Key('a1_sporing_kort_tilberedes'),
                  child: SpSceneKjokken(info: info, boble: ingen.boble),
                ),
                // 03 test pass (CUS-A22): a pickup order ends at the counter too — not at the house with SPART TID.
                >= 2 when hent => KeyedSubtree(
                  key: Key(s == 2 ? 'a1_sporing_kort_hentklar' : 'a1_sporing_kort_hentet'),
                  child: SpSceneDisk(info: info, hentet: s >= 3),
                ),
                2 => KeyedSubtree(
                  key: const Key('a1_sporing_kort_paavei'),
                  child: SpSceneKart(info: info, linje: liveLinje, ankommerTopp: ankommerTopp, ankommerKey: _ankommerKey, kart: _kart, utenNedtelling: live != null, live: liveKart == null ? null : const SizedBox.expand()),
                ),
                _ => KeyedSubtree(
                  key: const Key('a1_sporing_kort_levert'),
                  child: SpSceneHus(info: info),
                ),
              },
            ),
          ),
        ),
        // Step 21: the moving map — frame-sized, clipped to the card (or the whole frame in fullscreen).
        if (liveKart != null) Positioned.fill(child: liveKart),
        // The header (top 12).
        Positioned(
          left: 16,
          right: 16,
          top: 12 + topp,
          child: _fsVekk(Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SpGlassKey(
                key: const Key('a1_sporing_tilbake'),
                semantics: SporingCopy.a1_sporing_tilbake_knapp,
                onTap: _tilbake,
                child: spIkon(kSpIkonTilbake, size: 16, width: 2.8),
              ),
              // Long stage names / large text: the pill gives way between the keys, never past them.
              Flexible(child: _LivePill(navn: stadieNavn, live: !t.isCancelled)),
              SpGlassKey(
                key: const Key('a1_sporing_hjelp_knapp'),
                semantics: SporingCopy.a1_sporing_hjelp_knapp,
                onTap: _openHelp,
                child: spIkon(kSpIkonHjelp, size: 18, width: 2.4, extra: '<circle cx="12" cy="12" r="9"/>'),
              ),
            ],
          )),
        ),
        if (t.isPartner) Positioned(left: 0, right: 0, top: 0, child: SizedBox(key: const Key('a1_sporing_leveres_av'), width: 0, height: 0)),
        // The ETA block (top 58) and «om N min». Dispatch v1.1: none after the call-off (no time, no minutes).
        if (fase != BudFase.ikke)
        Positioned(
          left: 0,
          right: 0,
          top: 58 + topp,
          child: _fsVekk(Column(
            children: [
              _EtaBlokk(
                label: live?.etaLabel() ?? _etaLabel(t),
                tid: live?.etaTid() ?? _etaBig(t),
                stor: live?.etaStorrelse() ?? (s == 3 ? 28 : 40),
                // Dispatch v3 Step 7 (guide §5): «Ny tid» beside the time block (the design's mint dot) — snapshot or old payload.
                merke: switch (live?.nyTidChip()) {
                  final String c => _NyTidMerke(tekst: c),
                  // Partner Self-Delivery v2.1 §8.3: the store's own time at «Kjør» ends after the promise.
                  null => (live == null && ingen.nyTid && s < 2 && !hent) || (t.butikkNyTid && s == 2) ? _NyTidMerke(tekst: SporingCopy.dsp_chip_ny_tid) : null,
                },
              ),
              if (live != null && (liveMin != null || liveChips.isNotEmpty)) ...[
                const SizedBox(height: 7),
                Row(
                  key: const Key('sp-live-minuttrad'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (liveMin != null) _MinuttPille(key: ValueKey('min-$liveMin'), tekst: liveMin),
                    for (final c in liveChips) ...[const SizedBox(width: 6), c],
                  ],
                ),
              ] else if (live == null && minutes != null && s < 3 && !hent && !t.isCancelled) ...[
                const SizedBox(height: 7),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SpEtaPopp(
                      key: ValueKey('min-$minutes'),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(11, 4, 11, 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFFFF), Color(0xFFEFF3F4)]),
                          boxShadow: [
                            BoxShadow(color: rgba(255, 255, 255, .9), spreadRadius: 1),
                            const BoxShadow(color: Color(0xFFCFDADD), offset: Offset(0, 2)),
                            BoxShadow(color: rgba(10, 40, 50, .6), offset: const Offset(0, 4), blurRadius: 8, spreadRadius: -4),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              minutes,
                              key: const Key('a1_sporing_om_min'),
                              style: inter(11, weight: FontWeight.w800, color: const Color(0xFF1B4A57)),
                            ),
                            const SizedBox(width: 5),
                            const SpPuls(size: 5, color: Color(0xFF3F8F5F), dur: 2400),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          )),
        ),
        if (_offline)
          Positioned(
            left: 16,
            right: 16,
            top: 62 + topp,
            child: Center(child: BergenOfflineBanner(key: const Key('a1_sporing_offline'), tekst: live == null ? null : SporingCopy.live_offline)),
          ),
        if (gift.isNotEmpty && s < 3)
          Positioned(
            left: 0,
            right: 0,
            top: 300 + topp,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 30),
                child: Transform.rotate(
                  angle: rad(-3),
                  child: Container(
                    key: const Key('a1_sporing_gave'),
                    padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
                    decoration: CssDecoration(
                      color: rgba(255, 255, 255, .9),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        const BoxShadow(color: Colors.white, spreadRadius: 1.5),
                        BoxShadow(color: rgba(15, 31, 43, .5), offset: const Offset(0, 6), blurRadius: 12, spreadRadius: -6),
                      ],
                    ),
                    child: Text(
                      SporingCopy.a1_sporing_gave_venter(gift),
                      style: inter(10.5, weight: FontWeight.w800, color: kSpInk),
                    ),
                  ),
                ),
              ),
            ),
          ),
        // The courier pill (stage 3: ten px above the panel); in fullscreen it glides to 12 / 64 (Step 21).
        if (visBud && s < 3)
          Positioned(
            left: 0,
            right: 0,
            top: budTop + (64 + topp - budTop) * fsE,
            child: IgnorePointer(
              child: Align(
                alignment: s == 2 ? Alignment.centerLeft : Alignment.center,
                child: Padding(
                  padding: EdgeInsets.only(left: s == 2 ? 26 - 14 * fsE : 0),
                  child: BudIdentitetPill(tracking: t),
                ),
              ),
            ),
          ),
        // «Kart kommer» marker for the tests' contract (the map scene draws
        // the courier itself).
        if (s == 2 && !hent) Positioned(left: 0, top: 0, child: SizedBox(key: Key(t.livePosition != null && !t.isPartner ? 'a1_sporing_live_marker' : 'a1_sporing_ingen_marker'), width: 0, height: 0)),
        // The bottom panel; in fullscreen it slides out by its height (Step 21).
        Positioned(
          left: 0,
          right: 0,
          bottom: -(_panelH ?? 0) * fsE,
          // Bug-8b: at Levert the courier's pill sits on the panel's top edge (in place of the grab bar) instead of
          // 10 px above it, so it no longer covers the house's door.
          child: Stack(
            key: _panelKey,
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: EdgeInsets.only(top: visBud && s >= 3 ? SpPanel.pilleSete : 0),
                child: SpPanel(
                // Fix D (heat review 2026-12-01): no backdrop blur while the live map is under the panel.
                kartUnder: liveKart != null,
                budFase: fase,
                onAvbrytBestilling: fase == BudFase.finner || fase == BudFase.holdes ? _avbrytBestilling : null,
                pilleOppe: visBud && s >= 3,
                tracking: t,
                linje: liveLinje,
                stegNavn: live?.stegNavn(),
                offline: _offline,
                slotKode: slotKode,
                slotVerv: slotVerv,
                vervKode: _vervKode ?? '',
                vervGi: _vervGi,
                vervFaa: _vervFaa,
                bunn: math.max(bunn - 24, 0),
                poengNeste: SporingScreen.stegPoeng(t),
                onSammendrag: () => setState(() => _ark = SpArk.sammendrag),
                onDetaljer: () => setState(() => _ark = SpArk.detaljer),
                onAvslutt: _avslutt,
                onFjordfiske: _fjordfiske,
                onVisVeien: () => _showMapSheet(t),
                onChat: _chat,
                onRing: _openHelp,
                onLukkVerv: () => setState(() => _vervLukket = true),
                onDelBillett: _delBillett,
                onKopierBillett: _kopierBillett,
                takkNavn: _takkNavn(t),
                takkSendt: _takket,
                onTakk: _takk,
                issue: _issue,
                onNoeGalt: _issueWindow && (_issue == null || _issue!.open) ? _noeGalt : null,
                noeGaltUnder: CusIssueCopy.cus_sak_rad_under(_issueSla),
                onIkkeLost: _ikkeLost,
                maksHoyde: panelMaks,
                rull: _panelRull,
                onApne: (opp) {
                  final apen = opp ?? !_panelApen;
                  if (!apen && _panelRull.hasClients) _panelRull.jumpTo(0);
                  setState(() => _panelApen = apen);
                },
              ),
              ),
              if (visBud && s >= 3) IgnorePointer(child: BudIdentitetPill(tracking: t)),
            ],
          ),
        ),
        // Dispatch v1.1 (customer guide §5, the prototype's `bfkKort`): the call-off card 12 above the panel — «Vi fant
        // ikke bud» / «Bestillingen er avlyst, og du er ikke belastet.» · «Hent selv» · «Prøv igjen» (back to Kassen).
        if (fase == BudFase.ikke)
          Positioned(
            left: 12,
            right: 12,
            bottom: (_panelH ?? 250) + 12,
            child: SpAvlystKort(
              onHentSelv: () => _tilKassen(henting: true),
              onProvIgjen: () => _tilKassen(henting: false),
            ),
          ),
        // Dispatch v3 Step 7 (customer guide §5 «No courier yet», the prototype's `bfkKort`): «Vi har ikke funnet et bud
        // ennå» / «Ny tid: {vindu}. Beklager at det tar tid.» · «Jeg henter selv» (with `can_collect`) · «Greit» · «Kontakt
        // kundeservice». No cancel (D28). «Greit» closes it on this device; the time block and the chip stay.
        if (ingen.kort && !_henterSelv && fase == null && !t.isCancelled)
          Positioned(
            left: 12,
            right: 12,
            bottom: (_panelH ?? 250) + 12,
            child: SpIngenBudKort(
              linje: SporingCopy.dsp_ingen_bud_linje(ingen.vindu == null ? '' : _nyttVindu(ingen.vindu!)),
              onHentSelv: ingen.kanHente ? _hentSelv : null,
              onGreit: () => setState(() => SpIngenBudMinne.lukket.add(_id)),
              onKundeservice: () => _openHelp(HjelpState.kundeservice),
            ),
          ),
        // Valg som venter — and, first, a proactive notice with its options (Customer Step 10, agent.comms).
        if (t.notice case final n? when !_noticeAnswered.contains(n.key) && !t.isCancelled && !t.isDelivered)
          Positioned(
            left: 16,
            right: 16,
            // V1-SPO-11: over Ægil's card at the panel's top, as the design — a fixed distance from the bottom put it
            // in the middle of his card where the panel sits lower (the kitchen stage), his last lines under it.
            top: _panelH == null ? null : rammeH - _panelH! + 12,
            bottom: _panelH == null ? 198 + math.max(bunn - 24, 0) : null,
            child: ValgSomVenterCard(
              key: const Key('cus-sporing-varsel'),
              storeName: t.store?.name ?? '',
              tittel: n.title,
              // V1-SPO-02: the body's window on the phone's clock, as «Vent · …» under it.
              linje: t.isPartner ? SporingCopy.cus_varsel_butikk_linje(t.store?.name ?? SporingCopy.a1_sporing_Butikken) : n.bodyLocal,
              ventLabel: (n.wait?.window ?? '').isEmpty ? null : SporingCopy.cus_varsel_vent_vindu(n.wait!.window),
              avbestill: n.cancel != null,
              onWait: () => _noticeWait(n),
              onCancel: () => _noticeCancel(n),
            ),
          )
        else if (t.unseenByStore && !_waited && !t.isCancelled && fase == null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 198 + math.max(bunn - 24, 0),
            child: ValgSomVenterCard(storeName: t.store?.name ?? '', onWait: _wait, onCancel: _cancel),
          ),
        // Bestillingsdetaljer.
        if (_ark case final ark?)
          Positioned.fill(
            child: SpDetaljerArk(
              ark: ark,
              tracking: t,
              ordre: _ordre,
              height: h,
              onLukk: () => setState(() => _ark = null),
              onDetaljer: () => setState(() => _ark = SpArk.detaljer),
              onKvittering: _kvittering,
              onKundeservice: () {
                setState(() => _ark = null);
                _openHelp(HjelpState.kundeservice);
              },
              onRingButikk: () {
                setState(() => _ark = null);
                _openHelp();
              },
              // Customer Step 5: «Spør Ægil» about this order.
              onSporAegil: _id > 0 ? _sporAegil : null,
              // Dispatch v1.1 (guide §6): «Ordrestatus» = the pill; the payment badge from the server.
              statusNavn: stadieNavn,
              betalingMerke: BetalingMerke.fra((_snap?.raw ?? t.raw)['payment_badge']),
            ),
          ),
        // The stage change.
        if (_shift)
          Positioned.fill(
            child: SpSkifte(key: ValueKey('skifte-$_shiftSteg'), steg: _shiftSteg, navn: navn[_shiftSteg.clamp(0, 3)], linje: lines[_shiftSteg.clamp(0, 3)]),
          ),
      ],
    );
  }

  /// `kArkErKart` — the pickup map sheet ("Vis veien").
  Future<void> _showMapSheet(OpsTracking t) {
    final store = t.store;
    return showBergenSheet<void>(
      context,
      builder: (ctx) => SizedBox(
        height: 320,
        child: widget.showMap && store?.lat != null && store?.lng != null
            ? GoogleMap(
                initialCameraPosition: CameraPosition(target: LatLng(store!.lat!, store.lng!), zoom: 15),
                markers: {
                  Marker(
                    markerId: const MarkerId('butikk'),
                    position: LatLng(store.lat!, store.lng!),
                    infoWindow: InfoWindow(title: store.name, snippet: store.address),
                  ),
                },
              )
            : Center(
                child: Text(
                  '${store?.name ?? ''}\n${store?.address ?? ''}',
                  textAlign: TextAlign.center,
                  style: inter(13, weight: FontWeight.w700, color: kSpInk),
                ),
              ),
      ),
    );
  }
}

/// The minute pill (step plan §3.2): white gradient, padding 4/11, 11 dp w800 #1B4A57, a 5 dp #3F8F5F pulsing dot;
/// pops in with `etaPopp` when its text changes.
/// Dispatch v1.1 (customer guide §5, the prototype's `bfkKort` card): «Vi fant ikke bud» over the panel — the mint
/// clock tile (46, radius 15), the title (Jakarta 18/800), the line (12.5/600 `#DCE9EC`), and two 46-tall keys: white
/// «Hent selv» and mint «Prøv igjen». It pops in (`lkDoerKort .6s .15s`; transform and opacity only).
class SpAvlystKort extends StatelessWidget {
  const SpAvlystKort({super.key, required this.onHentSelv, required this.onProvIgjen});

  final VoidCallback onHentSelv, onProvIgjen;

  Widget _knapp({required Key key, required String tekst, required List<Color> bg, required Color farge, required List<CssShadow> skygge, required VoidCallback onTap}) =>
      _knappAv(key: key, tekst: tekst, bg: bg, farge: farge, skygge: skygge, onTap: onTap);

  /// The card's 46-tall key (also [SpIngenBudKort]'s).
  static Widget _knappAv({required Key key, required String tekst, required List<Color> bg, required Color farge, required List<CssShadow> skygge, required VoidCallback onTap}) => Expanded(
    child: Semantics(
      button: true,
      child: LfPress(
        key: key,
        onTap: onTap,
        dy: 2,
        child: CssBox(
          height: 46,
          radius: BorderRadius.circular(14),
          bg: [CssLinear(180, bg)],
          shadows: skygge,
          child: Center(child: Text(tekst, maxLines: 1, overflow: TextOverflow.ellipsis, style: inter(15, weight: FontWeight.w800, color: farge))),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SpBobleInn(
    delay: 150,
    dur: 600,
    child: Semantics(
      liveRegion: true,
      child: CssBox(
        key: const Key('dsp_sporing_avlyst_kort'),
        radius: BorderRadius.circular(22),
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
        bg: [
          CssLinear(180, [rgba(10, 32, 42, .9), rgba(6, 22, 30, .95)]),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CssBox(
                  width: 46,
                  height: 46,
                  radius: BorderRadius.circular(15),
                  bg: const [
                    CssLinear(180, [Color(0xFFA6F7DD), Color(0xFF5CE0B8)]),
                  ],
                  shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .6)), const CssShadow(0, 3, 0, 0, Color(0xFF2FA886)), CssShadow(0, 10, 16, -8, rgba(92, 224, 184, .8))],
                  child: Center(child: spIkon('M12 7.5V12l2.8 1.8', extra: '<circle cx="12" cy="12" r="8.5"/>', size: 24, width: 2.3, color: const Color(0xFF0F2A33))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(KasseCopy.dsp_avlyst_tittel, style: jakarta(18, em: -.02, height: 1.2)),
                      const SizedBox(height: 2),
                      Text(KasseCopy.dsp_avlyst_linje, style: inter(12.5, weight: FontWeight.w600, height: 1.35, color: const Color(0xFFDCE9EC))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _knapp(
                  key: const Key('dsp_sporing_hent_selv'),
                  tekst: KasseCopy.dsp_hent_selv,
                  bg: const [Color(0xFFFFFFFF), Color(0xFFE9EEED)],
                  farge: const Color(0xFF1B4A57),
                  skygge: [CssShadow.inset(0, -3, 6, 0, rgba(30, 79, 92, .14)), const CssShadow(0, 3, 0, 0, Color(0xFFB4C6CB))],
                  onTap: onHentSelv,
                ),
                const SizedBox(width: 10),
                _knapp(
                  key: const Key('dsp_sporing_prov_igjen'),
                  tekst: KasseCopy.dsp_prov_igjen,
                  bg: const [Color(0xFFA6F7DD), Color(0xFF5CE0B8)],
                  farge: const Color(0xFF0F2A33),
                  skygge: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .55)), const CssShadow(0, 3, 0, 0, Color(0xFF2FA886))],
                  onTap: onProvIgjen,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Dispatch v3 Step 7 (customer guide §5 «No courier yet», the prototype's `bfkKort` with `bfkKortLenke`): the card «Vi
/// har ikke funnet et bud ennå» / «Ny tid: {vindu}. Beklager at det tar tid.» over the panel, as [SpAvlystKort]: white
/// «Jeg henter selv» (only with `can_collect`; never a cancel, D28) and mint «Greit», then the glass link «Kontakt
/// kundeservice» (44 tall, pill, the mint chat icon).
class SpIngenBudKort extends StatelessWidget {
  const SpIngenBudKort({super.key, required this.linje, required this.onHentSelv, required this.onGreit, required this.onKundeservice});

  final String linje;

  /// Null: the customer may not collect (no «Jeg henter selv»).
  final VoidCallback? onHentSelv;
  final VoidCallback onGreit, onKundeservice;

  @override
  Widget build(BuildContext context) => SpBobleInn(
    delay: 150,
    dur: 600,
    child: Semantics(
      liveRegion: true,
      child: CssBox(
        key: const Key('dsp_sporing_ingen_bud_kort'),
        radius: BorderRadius.circular(22),
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
        bg: [
          CssLinear(180, [rgba(10, 32, 42, .9), rgba(6, 22, 30, .95)]),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CssBox(
                  width: 46,
                  height: 46,
                  radius: BorderRadius.circular(15),
                  bg: const [
                    CssLinear(180, [Color(0xFFA6F7DD), Color(0xFF5CE0B8)]),
                  ],
                  shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .6)), const CssShadow(0, 3, 0, 0, Color(0xFF2FA886)), CssShadow(0, 10, 16, -8, rgba(92, 224, 184, .8))],
                  child: Center(child: spIkon('M12 7.5V12l2.8 1.8', extra: '<circle cx="12" cy="12" r="8.5"/>', size: 24, width: 2.3, color: const Color(0xFF0F2A33))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(SporingCopy.dsp_ingen_bud_tittel, style: jakarta(18, em: -.02, height: 1.2)),
                      const SizedBox(height: 2),
                      Text(linje, key: const Key('dsp_sporing_ingen_bud_linje'), style: inter(12.5, weight: FontWeight.w600, height: 1.35, color: const Color(0xFFDCE9EC))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (onHentSelv case final hent?) ...[
                  SpAvlystKort._knappAv(
                    key: const Key('dsp_sporing_jeg_henter_selv'),
                    tekst: SporingCopy.dsp_jeg_henter_selv,
                    bg: const [Color(0xFFFFFFFF), Color(0xFFE9EEED)],
                    farge: const Color(0xFF1B4A57),
                    skygge: [CssShadow.inset(0, -3, 6, 0, rgba(30, 79, 92, .14)), const CssShadow(0, 3, 0, 0, Color(0xFFB4C6CB))],
                    onTap: hent,
                  ),
                  const SizedBox(width: 10),
                ],
                SpAvlystKort._knappAv(
                  key: const Key('dsp_sporing_greit'),
                  tekst: SporingCopy.dsp_greit,
                  bg: const [Color(0xFFA6F7DD), Color(0xFF5CE0B8)],
                  farge: const Color(0xFF0F2A33),
                  skygge: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .55)), const CssShadow(0, 3, 0, 0, Color(0xFF2FA886))],
                  onTap: onGreit,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              button: true,
              child: LfPress(
                key: const Key('dsp_sporing_kundeservice'),
                onTap: onKundeservice,
                dy: 2,
                child: CssBox(
                  height: 44,
                  radius: BorderRadius.circular(999),
                  bg: [
                    CssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .07)]),
                  ],
                  border: Border.all(color: rgba(255, 255, 255, .26)),
                  shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .28)), CssShadow(0, 12, 18, -12, rgba(4, 18, 26, .8))],
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      spIkon('M21 12a8 8 0 0 1-11.6 7.1L4 21l1.9-5.4A8 8 0 1 1 21 12z', size: 16, width: 2.2, color: kSpMintLight),
                      const SizedBox(width: 8),
                      Text(SporingCopy.dsp_kundeservice, style: inter(14, weight: FontWeight.w800, color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MinuttPille extends StatelessWidget {
  const _MinuttPille({super.key, required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) => SpEtaPopp(
    child: Container(
      padding: const EdgeInsets.fromLTRB(11, 4, 11, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFFFF), Color(0xFFEFF3F4)]),
        boxShadow: [
          BoxShadow(color: rgba(255, 255, 255, .9), spreadRadius: 1),
          const BoxShadow(color: Color(0xFFCFDADD), offset: Offset(0, 2)),
          BoxShadow(color: rgba(10, 40, 50, .6), offset: const Offset(0, 4), blurRadius: 8, spreadRadius: -4),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tekst, key: const Key('a1_sporing_om_min'), style: inter(11, weight: FontWeight.w800, color: const Color(0xFF1B4A57))),
          const SizedBox(width: 5),
          const SpPuls(size: 5, color: Color(0xFF3F8F5F), dur: 2400),
        ],
      ),
    ),
  );
}

/// V1-SPO-03: the server's stage label, or the step's own name when the payload has none. V1 Step 9: in English
/// the label is the app's own word for it (the server sends Norwegian).
String _stegNavn(OpsTracking t, bool hent, int s) {
  if (t.stageLabel.trim().isNotEmpty) return SporingCopy.stadieEtikett(t.stageLabel, stage: s, pickup: hent);
  final navn = SporingCopy.stages(hent);
  return navn[s.clamp(0, navn.length - 1)];
}

/// The LIVE pill in the header: the flat Æ disc, «LIVE» with its pulse,
/// the stage name.
class _LivePill extends StatelessWidget {
  const _LivePill({required this.navn, this.live = true});

  final String navn;

  /// 03 test pass (CUS-A24 b): no «LIVE» pulse on a cancelled order.
  final bool live;

  /// Live Tracking Step 20 (screen readers): the stage pill is a live region — «Like ved», «Ved døra» are told.
  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, container: true, child: _bygg());

  Widget _bygg() => CssBox(
    height: 42,
    radius: BorderRadius.circular(999),
    clip: true,
    padding: const EdgeInsets.fromLTRB(5, 0, 16, 0),
    bg: [
      CssLinear(180, [rgba(255, 255, 255, .22), rgba(255, 255, 255, .07)]),
    ],
    shadows: [
      CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .42)),
      CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .14)),
      CssShadow.inset(0, -2, 0, 0, rgba(4, 20, 28, .2)),
      CssShadow(0, 3, 0, 0, rgba(4, 20, 28, .55)),
      CssShadow(0, 12, 18, -10, rgba(3, 14, 20, .85)),
    ],
    // centerStart (device report 2026-11-30): the pill gives this stack its full 42 px, and the default topStart put
    // the 32 px badge-and-text row at the top — the badge and the two lines sat high, not on the pill's middle line
    // (the design's `align-items:center`).
    child: Stack(
      alignment: AlignmentDirectional.centerStart,
      clipBehavior: Clip.none,
      children: [
        // The sheen: 14 px in from the pill's edges (the stack sits inside its 5 / 16 px padding).
        Positioned(
          left: 14 - 5,
          right: 14 - 16,
          top: 3,
          height: 42 * .42,
          child: IgnorePointer(
            child: CssBox(
              radius: const BorderRadius.vertical(top: Radius.circular(20), bottom: Radius.elliptical(20, 8)),
              bg: [
                CssLinear(180, [rgba(255, 255, 255, .22), rgba(255, 255, 255, 0)]),
              ],
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CssBox(
              width: 32,
              height: 32,
              radius: BorderRadius.circular(16),
              bg: const [
                CssRadial([Color(0xFFFFFFFF), Color(0xFFEEF4F5), Color(0xFFD3E0E3)], stops: [0, .55, 1], rx: .7, ry: .6, cx: .4, cy: .25),
              ],
              shadows: [
                const CssShadow.inset(0, 1.5, 0, 0, Color(0xFFFFFFFF)),
                CssShadow.inset(0, -2, 3, 0, rgba(30, 79, 92, .2)),
                CssShadow(0, 2, 0, 0, rgba(4, 20, 28, .4)),
                CssShadow(0, 5, 8, -3, rgba(3, 14, 20, .6)),
              ],
              child: Center(child: spMerkeFlat(w: 23, h: 18)),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (live) Row(
                  // min: inside the Flexible (long names) a full-width row would stretch the pill across the header.
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SpPuls(
                      size: 7,
                      color: Color(0xFFFF8A57),
                      gradient: RadialGradient(center: Alignment(-.3, -.4), colors: [Color(0xFFFFD9C8), Color(0xFFFF8A57), Color(0xFFC2481C)], stops: [0, .55, 1]),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      SporingCopy.a1_sporing_live_ord,
                      style: inter(8.5, weight: FontWeight.w800, em: .16, height: 1, color: const Color(0xFF9FF0D4)),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  navn,
                  key: const Key('a1_sporing_topline'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: jakarta(
                    13.5,
                    em: -.01,
                    height: 1.1,
                    shadows: [Shadow(color: rgba(3, 14, 20, .45), offset: const Offset(0, 1))],
                  ),
                ),
              ],
            ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// The ETA block: the glass with its sheen, the label with the orange
/// pulse, the time (`vekt` fading in).
/// Dispatch v3 Step 7 (guide §5): «Ny tid» beside «KOMMER» in the time block's header — the header's own line height (a
/// full chip made the block taller and pushed the scene's bubble under the minutes row on the iPhone 17 sim).
class _NyTidMerke extends StatelessWidget {
  const _NyTidMerke({required this.tekst});

  final String tekst;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('dsp-sp-ny-tid'),
    padding: const EdgeInsets.fromLTRB(7, 1, 8, 1),
    decoration: BoxDecoration(color: rgba(118, 226, 190, .16), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 5, height: 5, decoration: const BoxDecoration(color: kSpMint, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(tekst, style: inter(10, weight: FontWeight.w800, color: kSpMint)),
      ],
    ),
  );
}

class _EtaBlokk extends StatelessWidget {
  const _EtaBlokk({required this.label, required this.tid, required this.stor, this.merke});

  final String label, tid;
  final double stor;

  /// Dispatch v3 Step 7 (guide §5): the «Ny tid» chip in the block's header, beside «KOMMER» — in the row under the block
  /// it ran into the scene's own pill and bubble (sim check, iPhone 17 iOS 27).
  final Widget? merke;

  /// Live Tracking Step 20 (screen readers): the time block is a live region too (a new time, «BUDET ER HER»).
  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, container: true, child: _bygg());

  Widget _bygg() => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: CssBox(
      radius: BorderRadius.circular(20),
      clip: true,
      padding: const EdgeInsets.fromLTRB(20, 9, 20, 10),
      bg: [
        CssLinear(180, [rgba(10, 32, 42, .5), rgba(6, 22, 30, .62)]),
      ],
      shadows: [CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .26)), CssShadow.inset(0, -2, 6, 0, rgba(2, 14, 20, .5)), CssShadow(0, 10, 20, -10, rgba(4, 20, 28, .8))],
      child: Stack(
        children: [
          const SpSveip(),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpPuls(size: 6, color: kSpOrange, glow: rgba(242, 109, 61, .9)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label.toUpperCase(),
                      key: const Key('a1_sporing_eta_label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(10, weight: FontWeight.w800, em: .08, color: kSpLabel),
                    ),
                  ),
                  if (merke != null) ...[const SizedBox(width: 8), merke!],
                ],
              ),
              const SizedBox(height: 2),
              LfOnce(
                ms: 900,
                builder: (context, t, child) => Opacity(opacity: .6 + .4 * cssEaseOut.transform(kfP(t, 0, 900)), child: child),
                child: Text(tid, key: const Key('a1_sporing_eta'), style: jakarta(stor, em: -.04, height: 1)),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
