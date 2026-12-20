import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../data/ops/tracking_snapshot.dart';
import '../../../../services/oppstart.dart';
import '../../../common/auth/launch/lf_css.dart';
import '../../kit/ae_kart.dart';
import '../../kit/bergen_perf.dart';
import '../../kit/sveip_tilbake.dart';
import '../sporing_bits.dart';
import '../sporing_copy.dart';
import '../sporing_live.dart';
import '../sporing_tid.dart';
import 'globe/klode_geo.dart';
import 'globe/sp_klode.dart';
import 'sp_doer.dart';
import 'sp_lyd.dart';
import 'sp_kamera.dart';
import 'sp_live_bilder.dart';
import 'sp_live_tokens.dart';
import 'sp_merc.dart';
import 'sp_plassering.dart';
import 'sp_rute.dart';
import 'sp_skala.dart';
import 'sp_takt.dart';
import 'tracking_motion.dart';

/// The live map's pace (heat review 2026-12-01, fixes B, C, F, G): how often it works, sends and pulses. Not look:
/// the places, sizes and colours are [SpLiveTokens]'.
abstract final class SpKartTakt {
  /// A frame (the model, the places): 30 a second while something moves; 15 in the `lite` tier or on a hot phone.
  /// Nothing at all while nothing moves.
  static const double steg = 1 / 30, stegSparsom = 1 / 15;

  /// Marker updates to the platform: at most 15 a second (8 in `lite` / hot). Every changed marker is sent whole,
  /// icon included, and decoded twice on Android.
  static const double push = 1 / 15, pushSparsom = 1 / 8;

  /// While a finger is on the map (and 0.35 s after the last one lifts, Google's zoom glides on): at most 6 marker
  /// updates a second, no ring updates. Each changed marker is decoded on the platform's main thread — the thread that
  /// moves Google's camera under the pinch — and a pinch changes every marker placed in dp (the box, the chip, the
  /// wedge, Ægil in the swing-in) on every frame (live map fix 2026-12-07: 29 → 36–45 markers a second while
  /// pinching on the simulator). The ring is a circle on the ground: it scales with the map meanwhile.
  static const double pushGest = 1 / 6, gestHale = .35;

  /// The home ring: 15 updates a second (8 in `lite` / hot), as the markers. Phone test 2026-12-08: at 5 a second the
  /// 3.2-s pulse was drawn in 16 steps and stuttered. It is a plain circle (no bitmap to decode on the platform), so
  /// the marker rate costs little; during a pinch it still pauses ([pushGest]).
  static const double ring = 1 / 15, ringSparsom = 1 / 8;

  /// Without continuous animation the ring is drawn once: the pulse's frame where it is 32 dp wide.
  static const double ringStilleU = .27;

  /// How long after the last visible change the ticker keeps going (the eases' tails: the lean's last half degree
  /// comes 140 ms after the one before it; the chip is judged every 200 ms).
  static const double ro = .45;

  /// Slower than this on the screen (device pixels a second) Ægil is not «moving»: his next frame comes when he has
  /// moved a pixel.
  static const double kravlPx = 2;

  /// What counts as a change of a marker: half a degree of rotation (0° upright and −3.5° with a foot down are both
  /// exact), a hundredth of alpha (the wedge's 95 % is exact), a device pixel of anchor and half a one of place.
  static const double rotGrad = .5, alfa = .01;

  /// [x] to the nearest [steg].
  static double kv(double x, double steg) => (x / steg).roundToDouble() * steg;
}

/// The live map's counters (debug and profile builds print them as `PERF_KART` every 5 s; tests read them).
class SpKartTeller {
  /// Ticker callbacks, frames worked out (the model stepped, the places computed), setState calls.
  int tikk = 0, rammer = 0, setStates = 0;

  /// Marker messages to the platform, and the markers in them (new, changed or gone).
  int markorPush = 0, markorer = 0;

  /// Route (the three polylines) and ring (the circle) updates.
  int linjePush = 0, ringPush = 0;

  static const Duration hvert = Duration(seconds: 5);

  SpKartTeller kopi() => SpKartTeller()
    ..tikk = tikk
    ..rammer = rammer
    ..setStates = setStates
    ..markorPush = markorPush
    ..markorer = markorer
    ..linjePush = linjePush
    ..ringPush = ringPush;

  /// Per second since [fra], [sek] seconds ago.
  String linje(SpKartTeller fra, double sek, {required String modus, required bool hviler}) {
    String r(int naa, int da) => ((naa - da) / sek).toStringAsFixed(1);
    return 'PERF_KART ticks=${r(tikk, fra.tikk)}/s frames=${r(rammer, fra.rammer)}/s setState=${r(setStates, fra.setStates)}/s '
        'markerPush=${r(markorPush, fra.markorPush)}/s markers=${r(markorer, fra.markorer)}/s lines=${r(linjePush, fra.linjePush)}/s '
        'ring=${r(ringPush, fra.ringPush)}/s mode=$modus resting=$hviler';
  }
}

/// **Live Tracking · the moving map** (step plan Steps 13–17; MSA §3–§9, §12, §14; v1.1 §7–§8).
///
/// One `GoogleMap` in the «På vei» card (362 × 420, radius 28) with the design's layers (`data-lk-kort`):
///  1. the tiles in the fjord style (cloud map id when it exists, P8);
///  2. the route behind Ægil (2.4 dp at 42 %) and ahead (12 dp at 26 % under 5 dp), split at his point;
///  3. the home ring (a `Circle` sized from dp at the camera zoom), the house's gull glow at the door;
///  4. the store mark, the home pin and its address chip (11 places, MSA §7.3);
///  5. Ægil: the shadow, the wedge, the figure and the bicycle's motion lines (MSA §6), the box (12 places, §7.1);
///  6. over the map: the door flash and rings, the scale bar beside Google's logo, «Sentrer», the fullscreen button,
///     the door card and the card's inner rim.
///
/// Every place on the screen comes from Web Mercator maths on the camera ([SpVindu]), never a map call per frame. The
/// model ([TrackingMotion]) says where Ægil is drawn; the snapshot says everything else. All business numbers come
/// from the snapshot's `config`. With `tracking.live_marker` off, the screen keeps the old map ([AeKart]).
///
/// **Pace** (heat review 2026-12-01, [SpKartTakt]): everything that moves on the map is a marker, and a changed marker
/// is sent whole to the platform and its PNG decoded there, so the map works as little as the look allows. One
/// ticker, 30 frames a second on any screen ([SpTakt]) while something moves and none at all while nothing does — a
/// position, a snapshot, a touch, the camera or a timer for the next thing that is due wakes it ([_vekk], [_hvil]).
/// A marker is sent only when it would look different (half a device pixel, half a degree, a hundredth of alpha,
/// [_flett]), at most 15 times a second; the route when its split has moved; the ring 15 times a second, from a timer
/// while the ticker rests. In the app's `lite` tier or on a hot phone: 8 marker updates a second, no bob, no motion
/// lines; in `still` (reduced motion): a frame per change. Debug and profile builds print `PERF_KART` every 5 s.
class SpLiveKart extends StatefulWidget {
  const SpLiveKart({
    super.key,
    required this.snap,
    required this.live,
    required this.naa,
    this.posisjon,
    this.dekk = 0,
    this.budBrikke,
    this.bredde = SpLiveTokens.kortB,
    this.hoyde = SpLiveTokens.kortH,
    this.apnetIStanden = false,
    this.reduserBevegelse = false,
    this.onKommerNed,
    this.onDoerSignal,
    this.onHendelse,
    this.onFullskjerm,
    this.ramme,
    this.kort,
    this.fullskjerm,
    this.fullskjermMaal = false,
    this.toppLuft = 0,
    this.budBrikkeFull,
    this.arkKey,
    this.bunnLuft = 0,
    this.onLinje,
    this.onSett,
    this.klodeTvang = false,
  });

  /// Debug harness (`sporingKlode`): open the globe 3 s after the map shows (the design's tweak «Zoom → Klode»).
  final bool klodeTvang;

  /// Step 22: Ægil's line from the map — the zoom tip once per customer, «Jeg er her nede. {avstand} igjen.» on the
  /// globe; null gives the line back to the snapshot's.
  final ValueChanged<String?>? onLinje;

  /// Step 22: what was shown once (`globe_intro` per order, `globe_tip` per customer) — the server remembers.
  final void Function(String what)? onSett;

  /// The system's bottom inset (the navigation bar) in the frame: in fullscreen it stands in for the sheet's cover.
  final double bunnLuft;

  /// The sheet: its top is measured on the screen (in this widget's coordinates) for the cover over the card.
  final GlobalKey? arkKey;

  /// Step 21 (MSA §10): the frame the map fills (the screen's 390-wide frame) and the card's place in it. The map view
  /// is always frame-sized under a clip shaped like the card; fullscreen grows the clip (never a second map, never a
  /// resize of the view). Null: the widget is the card (tests).
  final Size? ramme;
  final Rect? kort;

  /// 0 = the card, 1 = fullscreen (the screen's curved animation); [fullskjermMaal] where it is going.
  final Animation<double>? fullskjerm;
  final bool fullskjermMaal;

  /// The status bar's room in the frame (the fullscreen pill sits 12 below it).
  final double toppLuft;

  /// The courier's pill in fullscreen (12 / 64 below the status bar).
  final SpRekt? budBrikkeFull;

  final TrackingSnapshot snap;
  final SpLive live;

  /// The server's clock now (v1.1 §5).
  final DateTime Function() naa;

  /// The newest position message (socket or GET); a higher `pos_seq` feeds the model.
  final TrackingPositionMsg? posisjon;

  /// How much of the card's bottom the sheet covers (dp).
  final double dekk;

  /// The courier's pill over the card (its rect in the card, dp) — the box avoids it and the camera fits under it.
  final SpRekt? budBrikke;

  final double bredde, hoyde;

  /// The screen was opened at the door (or from the at_door push): no door signal (MSA §9.4).
  final bool apnetIStanden;
  final bool reduserBevegelse;

  /// «Jeg kommer ned» (Step 18): true when sent.
  final Future<bool> Function()? onKommerNed;

  /// The door signal plays now (haptic + sound; the screen owns the player).
  final VoidCallback? onDoerSignal;

  /// Client events (`tracking_recenter`, …).
  final void Function(String cls, Map<String, Object?> data)? onHendelse;

  /// The fullscreen button (Step 21); null hides it (`tracking.fullscreen` off).
  final VoidCallback? onFullskjerm;

  @override
  State<SpLiveKart> createState() => SpLiveKartState();
}

@visibleForTesting
class SpLiveKartState extends State<SpLiveKart> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TrackingMotion _m;
  final AegilPositur _pose = AegilPositur();
  late KameraParams _kp;
  late SpKamera _kamera;
  late KameraFolger _folger;
  final SpBoks _boks = SpBoks();
  final SpBrikke _brikke = SpBrikke();
  final SpDoerSignal _signal = SpDoerSignal();

  late final Ticker _ticker;
  double _t = 0, _tegnet = -1, _vurdert = -1, _brikkeVurdert = -1, _ringOppdatert = -1;
  bool _synlig = true;

  /// The Maps renderer has answered ([Oppstart.kart]): the map may be created.
  bool _kartKlar = Oppstart.kart.ferdig;

  // ── Heat review 2026-12-01: the pace, the rest and the tiers (see «the pace» below) ───────────────────────────
  late final SpTakt _takt;
  BergenTier _tier = BergenTier.full;
  double _dpr = 3;
  ValueListenable<bool>? _modus;
  Timer? _vekker, _ringTimer, _tellerTimer;

  /// The ticker rests (muted): nothing moves. [_etterHvile]: the next frame is the first after a rest.
  bool _hviler = false, _etterHvile = false;

  /// The ticker's elapsed time at the last frame (null after a restart), the last visible change and the last
  /// marker message (the map's clock), the wall clock at the last tick.
  Duration? _tegnetE;
  double _sistEndring = -9, _sistPush = -9;
  int _klokkeVedTick = _klokkeUs();

  /// This frame's verdict: something animates (the next frame at once); else seconds until the next thing is due.
  bool _aktiv = true;
  double? _om;
  bool _ringSynlig = false, _kameraSjekk = true;
  String? _byggNokkel;

  final SpKartTeller _teller = SpKartTeller();
  SpKartTeller _tellerFra = SpKartTeller();

  /// The counters since the map appeared (tests; `PERF_KART` prints them per second).
  @visibleForTesting
  SpKartTeller get teller => _teller;

  /// The ticker rests (tests).
  @visibleForTesting
  bool get hviler => _hviler;

  GoogleMapController? _ctl;
  CameraPosition? _cam;
  CameraPosition? _startKamera;

  int? _ruteV;
  int _posSeq = -1;
  double? _delS;
  (double, double)? _delPunkt;

  // Bitmaps.
  final Map<String, SpBilde> _b = {};
  String? _boksTekst;
  SpBilde? _boksBilde;
  String? _brikkeTekst;
  SpBilde? _brikkeBilde;
  SpBilde? _butikkBilde;

  // The box's alpha (160 ms fades) and the chip's glide (300 ms).
  double _boksA = 0;
  Offset? _brikkeFra, _brikkeTil, _brikkeNaa;
  double _brikkeT0 = 0;

  // The door (Step 17).
  double? _hvileT;
  bool _vedDoraSist = false;
  String? _arrivalSist;

  Set<Marker> _markers = {};
  Set<Polyline> _linjer = {};
  Set<Circle> _sirkler = {};
  Offset? _spiss;
  SpSkala? _skala;
  MotionFrame? _f;

  // Touch (MSA §8.4).
  final Map<int, Offset> _pekere = {};
  double _oppT = -9;

  /// A finger on the map, or its glide after ([SpKartTakt.pushGest]).
  bool get _gest => _pekere.isNotEmpty || _naaT() - _oppT < SpKartTakt.gestHale;
  double? _sistNed;
  Offset? _sistNedPos;

  // ── Step 22: the world map and the globe (MSA §11) ───────────────────────────────────────────────────────────
  final KlodeStyring _klode = KlodeStyring();
  final GlobalKey<SpKlodeState> _klodeKey = GlobalKey<SpKlodeState>();
  double _klodeA = 0, _klodeSist = 0;
  bool _verdenMeldt = false, _tipsVist = false, _apningSjekket = false, _tvangGjort = false;
  double? _pinchD0;
  String? _linjeSist;

  bool get _verdensZoom => _s.flags.worldZoom;
  bool get _globus => _s.flags.globe && _verdensZoom;

  /// Not at the door, not for self-delivery or pickup (MSA §11.4).
  bool get _kanApne => _globus && _l.paaVei && !_status && !_l.likeVed;

  double get _minZoom => _verdensZoom ? _kp.mapMinZoom : math.max(_kp.mapMinZoom, _kp.ladderMin - 1);

  // The map's own floor (device pass 2026-11-30, Vivo V40): Google can stop zooming out above `map_min_zoom` — the
  // floor depends on the map view's size — and then «at min zoom» never held, so the globe never opened by zoom.
  // The floor is learnt: a zoom-out pinch that no longer moves the camera for 200 ms. Wiped when the camera goes lower.
  double? _gulv;
  double? _utZoom;

  /// The camera's zoom when this pinch's second finger came down; null once the camera zoomed in it (a pinch that
  /// moves the map is not one at the floor) or once it has been judged.
  double? _knipZ0;
  double _utT = 0;

  /// Min zoom as the globe and the world map see it: `map_min_zoom`, or the map's own higher floor once learnt.
  double get _gulvZoom => _gulv == null ? _minZoom : math.max(_minZoom, _gulv!);

  void _laerGulv(double zoom) {
    final t = _naaT();
    if (_gulv != null && zoom < _gulv! - .02) _gulv = null;
    if (_utZoom == null || zoom < _utZoom! - .005) {
      _utZoom = zoom;
      _utT = t;
    } else if (t - _utT > .2 && zoom <= _minZoom + 3) {
      _gulv = zoom;
    }
  }

  final GlobalKey _doerKey = GlobalKey();
  double? _doerH;

  // ── Step 21: the window (the card, or the frame in fullscreen) inside the frame-sized map ─────────────────────

  Size get _r => widget.ramme ?? Size(widget.bredde, widget.hoyde);
  Rect get _kortR => widget.kort ?? Offset.zero & Size(widget.bredde, widget.hoyde);
  double get _fs => (widget.fullskjerm?.value ?? 0).clamp(0.0, 1.0);

  /// The window now (the clip), and where it is going (the camera fits for that one).
  Rect get _v => Rect.lerp(_kortR, Offset.zero & _r, _fs)!;
  Rect get _vMaal => widget.fullskjermMaal ? Offset.zero & _r : _kortR;
  double get _w => _v.width;
  double get _h => _v.height;

  /// The sheet's cover over the window: it slides out with fullscreen.
  double get _dekk => _dekkKort * (1 - _fs) + widget.bunnLuft * _fs;
  double get _dekkMaal => widget.fullskjermMaal ? widget.bunnLuft : _dekkKort;

  /// The sheet's cover over the card at rest: measured when the screen gives the sheet's key, else the screen's figure.
  double? _dekkMalt;
  double get _dekkKort => _dekkMalt ?? widget.dekk;

  void _malDekk() {
    final ark = widget.arkKey?.currentContext?.findRenderObject();
    final meg = context.findRenderObject();
    if (ark is! RenderBox || meg is! RenderBox || !ark.attached || !meg.attached || _fs > 0) return;
    final topp = meg.globalToLocal(ark.localToGlobal(Offset.zero)).dy;
    final d = (_kortR.bottom - topp).clamp(0.0, _kortR.height);
    if (_dekkMalt == null || (d - _dekkMalt!).abs() > .5) {
      _sett(() => _dekkMalt = d);
      _vekk();
    }
  }

  SpRekt? get _budBrikke => widget.fullskjermMaal ? widget.budBrikkeFull : widget.budBrikke;

  /// The fullscreen pill's rect (top 12, centred, 42 high, at most window − 128 wide).
  SpRekt get _pilleRekt => (64.0, 12 + widget.toppLuft, _r.width - 64, 54 + widget.toppLuft);
  TrackingSnapshot get _s => widget.snap;
  SpLive get _l => widget.live;

  Kjoretoy get _kjoretoy => switch (_s.courier?.vehicleKind) {
    'car' || 'moped' => Kjoretoy.bil,
    'foot' => Kjoretoy.fots,
    _ => Kjoretoy.sykkel,
  };

  bool get _status => !_s.isLive;
  bool get _vedDora => _l.vedDora;
  bool get _doerKort => _vedDora && _s.flags.doorCard;

  (double, double)? get _hjem => _s.home == null ? null : (_s.home!.lat, _s.home!.lng);
  (double, double)? get _butikk => _s.store?.lat == null || _s.store?.lng == null ? null : (_s.store!.lat!, _s.store!.lng!);

  // ── life ──────────────────────────────────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lesConfig();
    _folger = KameraFolger(_kp);
    _m = TrackingMotion(params: MotionParams.fromConfig(_s.config.values));
    _nyRute();
    _nyPosisjon(widget.posisjon ?? _s.position);
    _vedDoraSist = _vedDora;
    if (_vedDora) _framme();
    _startKamera = _kameraFor(_maal() ?? KameraMaal(lat: _hjem?.$1 ?? 60.39, lng: _hjem?.$2 ?? 5.32, zoom: 15));
    _ticker = createTicker(_tick)..start();
    _takt = SpTakt(_ticker, modus: () => TickerMode.getNotifier(context));
    SpPulje.kart++;
    BergenPerf.varme.addListener(_perfEndret);
    // Perf plan Step 7 (C8): the Maps renderer is chosen a few seconds after the app starts, or here — and no map is
    // created before it has answered (a cold start straight into Sporing). Until then the card's own colour shows.
    if (!_kartKlar) {
      unawaited(Oppstart.kart.klar().then((_) {
        if (!mounted) return;
        _sett(() => _kartKlar = true);
        _vekk();
      }));
    }
    _startTeller();
    widget.fullskjerm?.addListener(_fsEndret);
    unawaited(_lastBilder());
    // The map can first appear at the door (a stage jump): the signal rule judges that arrival too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _vurderSignal();
    });
  }

  void _lesConfig() {
    _kp = KameraParams.fromConfig(_s.config.values);
    _kamera = SpKamera(_kp);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Fix F: the app's motion tier (`still` under reduced motion) and, with [BergenPerf.varme], its heat level.
    _tier = BergenPerf.of(context);
    _dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
    final m = TickerMode.getNotifier(context);
    if (!identical(m, _modus)) {
      _modus?.removeListener(_modusEndret);
      _modus = m..addListener(_modusEndret);
    }
    _vekk();
  }

  @override
  void didUpdateWidget(covariant SpLiveKart old) {
    super.didUpdateWidget(old);
    if (!identical(old.snap.config.values, _s.config.values)) {
      _lesConfig();
      _folger.p = _kp;
    }
    _nyRute();
    final p = widget.posisjon;
    if (p != null && p.posSeq > _posSeq) _nyPosisjon(p);
    if (_s.position != null && _s.position!.posSeq > _posSeq) _nyPosisjon(_s.position);
    final ved = _vedDora;
    final arr = _arrivalNokkel;
    if (ved && (!_vedDoraSist || arr != _arrivalSist)) _framme();
    if (!ved && _vedDoraSist) {
      _m.unarrive();
      _hvileT = null;
    }
    _vedDoraSist = ved;
    if (old.snap.near != _s.near || old.snap.customerStatus != _s.customerStatus) _folger.tving();
    if (old.dekk != widget.dekk) _brikkeVurdert = -1;
    if (old.fullskjerm != widget.fullskjerm) {
      old.fullskjerm?.removeListener(_fsEndret);
      widget.fullskjerm?.addListener(_fsEndret);
    }
    if (old.fullskjermMaal != widget.fullskjermMaal) _nyttVindu();
    _vurderSignal();
    if (_s.courier?.vehicleKind != old.snap.courier?.vehicleKind) unawaited(_lastBilder());
    // A new position, snapshot or layout: a frame (it rests again if nothing moves).
    _vekk();
  }

  void _fsEndret() {
    if (!mounted) return;
    _sett(() {});
    _vekk();
  }

  @override
  void dispose() {
    widget.fullskjerm?.removeListener(_fsEndret);
    WidgetsBinding.instance.removeObserver(this);
    BergenPerf.varme.removeListener(_perfEndret);
    _modus?.removeListener(_modusEndret);
    _vekker?.cancel();
    _ringTimer?.cancel();
    _tellerTimer?.cancel();
    _takt.stopp();
    SpPulje.kart--;
    PerfTakt.slipp(_ticker);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // One ticker, none when hidden (plan Step 12) — `inactive` (a notification shade, a dialog) keeps drawing.
    _synlig = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (_synlig && !_ticker.isActive) {
      // The clock runs on over the time away (the ticker's own elapsed time starts again at zero).
      _tBase = _naaT();
      _tegnetE = null;
      _hviler = false;
      _etterHvile = true;
      _kameraSjekk = true;
      _ticker.muted = !(_modus?.value ?? true);
      _ticker.start();
      _startTeller();
    } else if (!_synlig && _ticker.isActive) {
      _vekker?.cancel();
      _vekker = null;
      _ringTimer?.cancel();
      _ringTimer = null;
      _tellerTimer?.cancel();
      _tellerTimer = null;
      _takt.stopp();
      _ticker.stop();
    }
  }

  /// The map's clock (s) carried over ticker restarts.
  double _tBase = 0;

  String? get _arrivalNokkel => _vedDora ? '${_s.times.arrivedCustomerAt?.millisecondsSinceEpoch ?? 0}:${_s.arrival?.by ?? ''}' : null;

  void _vurderSignal() {
    if (!_s.flags.doorCard) return;
    if (_signal.vurder(ankomst: _arrivalNokkel, synlig: _synlig && (ModalRoute.of(context)?.isCurrent ?? true), apnetIStanden: widget.apnetIStanden)) {
      widget.onDoerSignal?.call();
      widget.onHendelse?.call('tracking_door_signal', {'order_id': _s.orderId});
    }
  }

  void _framme() {
    _arrivalSist = _arrivalNokkel;
    _m.arrive(distanceM: _s.arrival?.distanceM?.toDouble(), at: widget.naa());
    _hvileT = null;
    _folger.tving();
  }

  void _nyRute() {
    final r = _s.route;
    if (r == null || r.polyline.isEmpty || r.v == _ruteV) return;
    final rute = SpRute.fraPolyline(r.polyline);
    if (rute.tom) return;
    _ruteV = r.v;
    _m.onRoute(rute, distanceM: r.distanceM.toDouble(), durationS: r.durationS.toDouble(), v: r.v);
    _delS = null;
  }

  void _nyPosisjon(TrackingPositionMsg? p) {
    if (p == null) return;
    _posSeq = p.posSeq;
    final m = MotionPos.fraJson(p.raw.isNotEmpty ? p.raw : {'pos_seq': p.posSeq, 'lat': p.lat, 'lng': p.lng, 'fix_ts': p.fixTs?.toIso8601String(), 's_m': p.sM, 'speed_mps': p.speedMps, 'moving': p.moving, 'route_v': p.routeV, 'off_route': p.offRoute});
    if (m != null) _m.onPosition(m, at: widget.naa());
  }

  // ── bitmaps ───────────────────────────────────────────────────────────────────────────────────────────────────

  Future<void> _lastBilder() async {
    final k = _kjoretoy;
    final ut = <String, SpBilde>{
      'aegilV': await SpLiveBilder.aegil(k, venstre: true),
      'aegilH': await SpLiveBilder.aegil(k, venstre: false),
      if (k == Kjoretoy.sykkel) ...{
        'aegilVL': await SpLiveBilder.aegil(k, venstre: true, medLinjer: true),
        'aegilHL': await SpLiveBilder.aegil(k, venstre: false, medLinjer: true),
      },
      'skygge': await SpLiveBilder.skygge(),
      'kile': await SpLiveBilder.kile(),
      'glod': await SpLiveBilder.glod(),
      for (var i = 0; i < SpLiveBilder.husHopp.length; i++) 'hjem$i': await SpLiveBilder.hjem(hopp: i),
    };
    if (k == Kjoretoy.sykkel) {
      ut['linjerV'] = await SpLiveBilder.linjer(venstre: true);
      ut['linjerH'] = await SpLiveBilder.linjer(venstre: false);
    }
    final butikk = await SpLiveBilder.butikk(logo: _s.store?.logo, navn: _s.store?.name ?? '');
    if (!mounted) return;
    _sett(() {
      _b
        ..clear()
        ..addAll(ut);
      _butikkBilde = butikk;
    });
    _vekk();
  }

  Future<void> _boksTekster(String l1, String l2) async {
    final key = '$l1|$l2';
    if (key == _boksTekst) return;
    _boksTekst = key;
    final b = await SpLiveBilder.boks(l1, l2);
    if (mounted && _boksTekst == key) {
      _boksBilde = b;
      _vekk();
    }
  }

  Future<void> _brikkeTekstFor(String tekst) async {
    if (tekst == _brikkeTekst) return;
    _brikkeTekst = tekst;
    final b = await SpLiveBilder.brikke(tekst);
    if (mounted && _brikkeTekst == tekst) {
      _brikkeBilde = b;
      _vekk();
    }
  }

  /// Fullscreen on or off (Step 21): the map's padding jumps to the new window at once — the camera is moved in the
  /// same breath so nothing on the map shifts — and the new frame is fitted over the clip's 580 ms.
  EdgeInsets? _sistPad;

  void _nyttVindu() {
    final c = _cam;
    final gammel = _sistPad;
    _brikkeVurdert = -1;
    _folger.tving();
    if (c == null || gammel == null || _ctl == null) return;
    final r = _r;
    (double, double) midt(EdgeInsets p) => (p.left + (r.width - p.left - p.right) / 2, p.top + (r.height - p.top - p.bottom) / 2);
    final (ox, oy) = midt(gammel);
    final (nx, ny) = midt(_pad);
    final v0 = SpVindu(lat: c.target.latitude, lng: c.target.longitude, zoom: c.zoom, bredde: r.width, hoyde: r.height);
    final t = v0.tilVerden((nx - ox + r.width / 2, ny - oy + r.height / 2));
    final ctl = _ctl!;
    // The fit waits a moment so it starts from the moved camera.
    _vurdert = _naaT() - .3;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(ctl.moveCamera(CameraUpdate.newLatLng(LatLng(t.$1, t.$2)))));
  }

  // ── the camera's window ───────────────────────────────────────────────────────────────────────────────────────

  /// The map's padding (MSA §7.4): Google's logo 12 dp from the left, 2 dp above the sheet, or 13 dp above the door
  /// card. The camera's target is the padded area's centre, so [_vindu] and [_kameraFor] correct for it.
  EdgeInsets get _pad {
    final v = _vMaal, r = _r;
    final bunn = _dekkMaal + 2 + (_doerKort && _doerH != null ? _doerH! + 12 + 13 - 2 : 0);
    return EdgeInsets.fromLTRB(v.left + 6, v.top, r.width - v.right, (r.height - v.bottom + bunn).clamp(0.0, r.height - 40));
  }

  /// The camera's target sits at the padded area's centre of the frame-sized map.
  (double, double) get _padMidt {
    final p = _pad, r = _r;
    return (p.left + (r.width - p.left - p.right) / 2, p.top + (r.height - p.top - p.bottom) / 2);
  }

  /// The window (the clip) as the camera has it (north up, flat).
  SpVindu? get vindu {
    final c = _cam ?? _startKamera;
    if (c == null) return null;
    final r = _r, v = _v;
    final v0 = SpVindu(lat: c.target.latitude, lng: c.target.longitude, zoom: c.zoom, bredde: r.width, hoyde: r.height);
    final (cx, cy) = _padMidt;
    final m = v0.tilVerden((v.center.dx - cx + r.width / 2, v.center.dy - cy + r.height / 2));
    return SpVindu(lat: m.$1, lng: m.$2, zoom: c.zoom, bredde: v.width, hoyde: v.height);
  }

  /// A frame (the target window's centre) as the map's camera (the padded centre of the frame).
  CameraPosition _kameraFor(KameraMaal m) {
    final r = _r, w = _vMaal;
    final stor = SpVindu(lat: m.lat, lng: m.lng, zoom: m.zoom, bredde: r.width, hoyde: r.height);
    final (cx, cy) = _padMidt;
    final t = stor.tilVerden((cx - w.center.dx + r.width / 2, cy - w.center.dy + r.height / 2));
    return CameraPosition(target: LatLng(t.$1, t.$2), zoom: m.zoom);
  }

  /// The free field of the window the camera fits for (MSA §8.2): in fullscreen under the pill and the courier's pill.
  FriFelt get _felt => FriFelt.maal(
    bredde: _vMaal.width,
    hoyde: _vMaal.height,
    dekk: _dekkMaal,
    toppBrikker: widget.fullskjermMaal ? [_pilleRekt, ?widget.budBrikkeFull] : [?widget.budBrikke],
    doerKortH: _doerKort ? _doerH : null,
    fullskjerm: widget.fullskjermMaal,
  );

  /// The frame now: the door frame at the door; Ægil and the home on the way; the store and the home before Ægil
  /// is drawn or in status mode (MSA §8.2, §17.1).
  KameraMaal? _maal() {
    final hjem = _hjem;
    if (hjem == null) return null;
    if (_vedDora && !_l.langtUnna) return _kamera.doer(hjem: hjem, felt: _felt);
    final a = _aegilVis ? (_f?.punkt ?? _butikk) : _butikk;
    return _kamera.folg(aegil: a ?? hjem, hjem: hjem, felt: _felt);
  }

  // ── the pace (heat review 2026-12-01, fixes B, C, F, G) ───────────────────────────────────────────────────────

  /// `still` (also reduced motion, and a phone at critical heat): no continuous animation — a frame per change.
  bool get _stille => widget.reduserBevegelse || _tier == BergenTier.still || BergenPerf.varme.value >= 2;

  /// `lite`, or a hot phone: fewer updates, no bob, no motion lines, a slower ring.
  bool get _sparsom => !_stille && (_tier == BergenTier.lite || BergenPerf.varme.value >= 1);

  double get _steg => _sparsom ? SpKartTakt.stegSparsom : SpKartTakt.steg;
  double get _pushHvert => _sparsom ? SpKartTakt.pushSparsom : SpKartTakt.push;
  double get _ringHvert => _sparsom ? SpKartTakt.ringSparsom : SpKartTakt.ring;

  /// The map's clock now (s): [_t] is the last tick's; between ticks (a resting ticker, a touch, a timer) the wall
  /// clock carries it on.
  double _naaT() => _t + math.max(0, _klokkeUs() - _klokkeVedTick) / 1e6;

  /// The wall clock (µs); a test puts its fake clock in [debugKlokkeUs].
  @visibleForTesting
  static int Function()? debugKlokkeUs;
  static final Stopwatch _ur = Stopwatch()..start();
  static int _klokkeUs() => debugKlokkeUs?.call() ?? _ur.elapsedMicroseconds;

  void _sett(VoidCallback fn) {
    _teller.setStates++;
    setState(fn);
  }

  /// Something may have changed — a position or a snapshot, a touch, the camera, a bitmap that is ready, a timer that
  /// is due: the ticker runs again from the next vsync, and the frame after it decides whether to go on or to rest.
  void _vekk() {
    if (!mounted) return;
    _vekker?.cancel();
    _vekker = null;
    _ringTimer?.cancel();
    _ringTimer = null;
    _kameraSjekk = true;
    if (!_hviler) return;
    _hviler = false;
    _etterHvile = true;
    if (_ticker.isActive) _ticker.muted = !(_modus?.value ?? true);
  }

  /// Nothing moves (fix C): no more frames. The ticker is muted — its clock runs on — until [_vekk]; [om] seconds
  /// from now the next thing is due (the position turning old, following coming back, a pending camera fit, a slow
  /// crawl's next pixel), and the home ring pulses from a slow timer meanwhile (fix G).
  void _hvil(double? om) {
    _hviler = true;
    _takt.stopp();
    _ticker.muted = true;
    _vekker?.cancel();
    _vekker = om == null ? null : Timer(Duration(microseconds: (om * 1e6).ceil() + 2000), _vekk);
    _ringTimer?.cancel();
    _ringTimer = _ringSynlig && !_stille && (_modus?.value ?? true)
        ? Timer.periodic(Duration(microseconds: (_ringHvert * 1e6).round()), (_) => _ringTikk())
        : null;
  }

  void _modusEndret() {
    if (_modus?.value ?? true) {
      _vekk();
    } else {
      // A covered route: the ticker is muted by its TickerMode; no timers either.
      _vekker?.cancel();
      _vekker = null;
      _ringTimer?.cancel();
      _ringTimer = null;
    }
  }

  void _perfEndret() => _vekk();

  /// `PERF_KART` every 5 s in debug and profile builds (read it with `adb logcat | grep PERF_KART`): per second over
  /// the last 5 s — ticker callbacks, frames worked out, setState calls, marker messages to the platform and the
  /// markers in them (each is two PNG decodes on Android), route and ring updates — then the pace and whether the
  /// ticker rests.
  void _startTeller() {
    if (kReleaseMode || _tellerTimer != null) return;
    _tellerFra = _teller.kopi();
    _tellerTimer = Timer.periodic(SpKartTeller.hvert, (_) {
      debugPrint(_teller.linje(_tellerFra, SpKartTeller.hvert.inMicroseconds / 1e6, modus: _stille ? 'still' : (_sparsom ? 'lite' : 'full'), hviler: _hviler));
      _tellerFra = _teller.kopi();
    });
  }

  // ── the frame ─────────────────────────────────────────────────────────────────────────────────────────────────

  /// Ægil is drawn: live mode, the order on the way or at the door, and a route or a position.
  bool get _aegilVis => !_status && (_l.paaVei || _vedDora) && (_m.rute != null || _posSeq >= 0);

  void _tick(Duration e) {
    _t = _tBase + e.inMicroseconds / 1e6;
    _klokkeVedTick = _klokkeUs();
    _teller.tikk++;
    if (_hviler) {
      // Unmuted by its TickerMode (a route uncovered) while resting: as a wake.
      _vekk();
      _hviler = false;
      _etterHvile = true;
    }
    final steg = Duration(microseconds: (_steg * 1e6).round());
    const slakk = Duration(milliseconds: 4);
    // The pace first (fix C): nothing — not the model either — runs on a vsync between two frames, and the ticker is
    // muted until just before the next one (the tracking screen's shared pace, [SpPulje]), so a 120 Hz screen does
    // not call back 120 times a second.
    final sist = _tegnetE;
    final naa = e;
    if (sist != null && !_etterHvile && e - sist < steg - slakk) {
      _takt.etter(e, sist, steg);
      return;
    }
    // The model integrates on a grid anchored to the clock, not to its calls: stepping it less often gives the same
    // places (`tracking_motion_test.dart`).
    final f = _m.step(widget.naa());
    _f = f;
    final dt = _tegnet < 0 || _etterHvile ? _steg : (_t - _tegnet).clamp(0.0, .25);
    _etterHvile = false;
    _tegnet = _t;
    _tegnetE = naa;
    _teller.rammer++;
    _aktiv = false;
    _om = null;
    _ramme(f, dt);
    if (!mounted || !_ticker.isActive) return;
    final om = _om;
    if (_stille) {
      // No continuous animation: one frame per change; what is under way (a fade, the arrival) is looked at twice a
      // second until it is done.
      _hvil(_aktiv ? math.min(om ?? .5, .5) : om);
    } else if (_aktiv || _t - _sistEndring < SpKartTakt.ro || (om != null && om < 2 * _steg)) {
      _takt.etter(e, naa, steg);
    } else {
      _hvil(om);
    }
  }

  /// Route and pins fade when the route is shorter than 12–18 dp on the screen (world zoom, MSA §11.1).
  double _ruteA(SpVindu v) {
    final rute = _m.rute;
    final ruteDp = rute == null ? 999.0 : rute.lengde / v.meterPerDp;
    return ((ruteDp - 12) / 6).clamp(0.0, 1.0);
  }

  /// The home ring (32 dp, 2 dp mint, scale .5 → 1.6, opacity .75 → 0 over 3.2 s) at clock [t]; without continuous
  /// animation ([_stille]) the pulse's own frame where the ring is 32 dp wide.
  Circle _ring(SpVindu v, (double, double) hjem, double ruteA, double t) {
    final u = _stille ? SpKartTakt.ringStilleU : (t % 3.2) / 3.2;
    final skala = .5 + 1.1 * Curves.easeOut.transform(u);
    final op = u < .7 ? .75 - (.75 - .18) * (u / .7) : .18 * (1 - (u - .7) / .3);
    return Circle(
      circleId: const CircleId('ring'),
      center: LatLng(hjem.$1, hjem.$2),
      radius: 16 * skala * v.meterPerDp,
      strokeWidth: 2,
      strokeColor: SpLiveTokens.mint.withValues(alpha: (op * ruteA).clamp(0.0, 1.0)),
      fillColor: Colors.transparent,
      zIndex: 1,
    );
  }

  /// The ring's pulse while the ticker rests (fix G): from a timer, 15 × a second (8 in `lite` / hot), never a vsync.
  void _ringTikk() {
    // In the frame the screen's small loops draw anyway, when one is on its way ([SpPulje]): not a frame of its own.
    SpPulje.iNeste(() {
      final v = vindu, hjem = _hjem;
      if (!mounted || !_hviler || v == null || hjem == null) return;
      final ny = _ring(v, hjem, _ruteA(v), _naaT());
      _teller.ringPush++;
      _sett(() => _sirkler = {ny});
    });
  }

  /// What the build reads besides the map's layers: a change redraws.
  String _byggNokkelNaa() => '${_folger.visSentrer}|${_klode.apen}|${_fs > 0 ? '${_pilleLinje1()}|${_pilleLinje2()}' : ''}';

  void _byggSjekk() {
    final n = _byggNokkelNaa();
    if (n == _byggNokkel) return;
    _byggNokkel = n;
    _sistEndring = _t;
    _sett(() {});
  }

  void _ramme(MotionFrame f, double dt) {
    // Seconds until the next thing is due while the ticker rests.
    void due(double s) {
      if (!s.isFinite) return;
      final x = math.max(0.0, s);
      if (_om == null || x < _om!) _om = x;
    }

    if (_klodeRamme(f, dt)) _aktiv = true;
    if (widget.klodeTvang && !_tvangGjort) due(3.05 - _t);
    // While the globe is open the map's markers rest (snapshots and positions are still taken); the globe's own
    // clock (its idle close, the opening's hold, Ægil's line) is looked at 4 × a second.
    if (_klode.apen && _klodeA >= 1) {
      _ringSynlig = false;
      due(.25);
      _byggSjekk();
      return;
    }
    final v = vindu;
    final hjem = _hjem;
    if (v == null || hjem == null) {
      _ringSynlig = false;
      return;
    }
    final now = widget.naa();
    final stille = _stille, sparsom = _sparsom;
    // Fix B: marker updates go to the platform at most 15 × a second (8 in `lite` / hot); the frames between only
    // work out where things are.
    final gest = _gest;
    if (gest && _pekere.isEmpty) due(SpKartTakt.gestHale - (_naaT() - _oppT) + .01);
    final pushHvert = gest ? math.max(_pushHvert, SpKartTakt.pushGest) : _pushHvert;
    final kanPushe = stille || _markers.isEmpty || _t - _sistPush >= pushHvert - .004;
    final markers = <Marker>[];

    final rute = _m.rute;
    final ruteA = _ruteA(v);

    final hs = v.tilSkjerm(hjem);
    final spiss = Offset(hs.$1, hs.$2);

    // ── Ægil.
    (double, double)? aegilSkjerm;
    (double, double)? aegilGeo;
    double vedHuset = 0;
    if (_aegilVis && f.punkt != null) {
      var sk = v.tilSkjerm(f.punkt!);
      // The swing-in (MSA §6.3): in the last 60 dp, up to `tracking.swing_in_dp` left of the tip, 3 below.
      final igjenDp = (f.igjenM ?? 1e9) / v.meterPerDp;
      if (!_l.langtUnna) {
        final (andel, dx, dy) = AegilPositur.svingInn(igjenDp: igjenDp, zoom: v.zoom, svingDp: _s.config.swingInDp);
        vedHuset = andel;
        if (andel > 0) sk = (sk.$1 + dx, sk.$2 + dy);
      }
      aegilSkjerm = sk;
      aegilGeo = vedHuset > 0 ? v.tilVerden(sk) : f.punkt;
      if (f.arrived && _hvileT == null && f.v < .05 && _vedDora) {
        _hvileT = _t;
      }
      final b = f.retning;
      final skjermDx = b == null ? null : math.sin(b * math.pi / 180);
      _pose.oppdater(
        dt: dt,
        t: _t,
        f: f,
        kjoretoy: _kjoretoy,
        skjermDx: skjermDx,
        vedHuset: _vedDora ? math.max(vedHuset, 1e-3) : vedHuset,
        ankomst: _hvileT == null ? null : _t - _hvileT!,
        reduserBevegelse: widget.reduserBevegelse,
        // Standing he stands still (the 0.9 dp breathing alone kept his marker changing for ever); no bob in `lite`
        // or on a hot phone; no eases without continuous animation.
        pust: false,
        gange: !sparsom && !stille,
        brat: stille,
      );
      // Appear: fade in at the store over 400 ms, 0.5 s after pickup. Old: 50 %.
      final fra = _s.times.pickedUpAt;
      final sidenHent = fra == null ? null : now.difference(fra).inMilliseconds / 1000;
      final inn = sidenHent == null ? 1.0 : ((sidenHent - .5) / .4).clamp(0.0, 1.0);
      if (sidenHent != null && inn < 1) {
        if (inn > 0) {
          _aktiv = true;
        } else {
          due(.5 - sidenHent);
        }
      }
      if (f.alpha < 1) _aktiv = true;
      final a = (inn * f.alpha * (f.stale || _l.gammel ? .5 : 1) * math.max(ruteA, _vedDora ? 1 : 0)).clamp(0.0, 1.0);
      final pos = LatLng(aegilGeo!.$1, aegilGeo.$2);
      final venstre = _pose.venstre;
      final rot = (venstre ? 1 : -1) * (_pose.lean + _pose.sving);
      final fig = _b[venstre ? 'aegilV' : 'aegilH'];
      final sk0 = _b['skygge'];
      final ki = _b['kile'];
      // The shadow and the wedge stay markers of their own: the shadow lies on the ground while he bobs and leans
      // (in his bitmap it would lift and turn with him), and the wedge lies between the two and turns to the route.
      if (sk0 != null) markers.add(_mk('skygge', pos, sk0, a: a, z: 40));
      if (ki != null && b != null) {
        final ka = AegilPositur.kile(f.igjenM, framme: f.arrived || _vedDora) * a;
        final r = b * math.pi / 180;
        final kp = v.tilVerden((sk.$1 + SpLiveTokens.kileForan * math.sin(r), sk.$2 - SpLiveTokens.kileForan * math.cos(r)));
        if (ka > .01) markers.add(_mk('kile', LatLng(kp.$1, kp.$2), ki, a: ka, z: 41, rot: b - 90));
      }
      // The motion lines (none in `lite` / hot / still). At full strength on a fully shown Ægil they are in his own
      // bitmap — the two clips drawn one over the other, what the two markers showed — so one marker moves, not two.
      final li = _b[venstre ? 'linjerV' : 'linjerH'];
      final visLinjer = li != null && !sparsom && !stille && _pose.linjer > .01 && !f.stale;
      final hel = visLinjer && SpKartTakt.kv(a * _pose.linjer, SpKartTakt.alfa) >= 1 ? _b[venstre ? 'aegilVL' : 'aegilHL'] : null;
      if (fig != null) markers.add(_mk('aegil', pos, hel ?? fig, a: a, z: 42, rot: rot, dy: _pose.hopp));
      if (li != null && visLinjer && hel == null) markers.add(_mk('linjer', pos, li, a: a * _pose.linjer, z: 43, rot: rot, dy: _pose.hopp));

      // ── Is he moving? (fix C.) In motion, or faster than 2 device pixels a second on the screen: the next frame.
      // Slower: the frame when he has moved a pixel. Without continuous animation: the next position.
      if (!stille) {
        final px = f.v / v.meterPerDp * _dpr;
        if (f.inMotion || px >= SpKartTakt.kravlPx) {
          _aktiv = true;
        } else if (px > 1 / 30) {
          due(1 / px);
        }
      } else if (_m.framme && !f.arrived) {
        due(.3); // the arrival's glide is not drawn: looked at until he is there
      }
      // The arrival at rest: his hop, the house's hop, the glow, the turn to the house (1.44 s in all).
      if (_hvileT != null && _t - _hvileT! < 1.5) _aktiv = true;
      // «Old after 20 s»: the frame that dims him.
      final alder = _m.alder(now);
      if (alder != null && !f.stale && !_m.framme) due(_m.p.staleAfterS - alder + .03);
    }

    // ── The route: behind and ahead, split at his point. Fix G: sent again when he has moved 10 m — or, in the
    // swing-in and off the route (where his point leaves the line), 1 dp on the screen if that is less.
    Set<Polyline>? nyeLinjer;
    if (rute != null && ruteA > 0) {
      final s = _aegilVis ? f.s.clamp(0.0, rute.lengde) : 0.0;
      final punkt = aegilGeo ?? rute.punktVed(s) ?? rute.punkter.first;
      var flytt = _delS == null || _linjer.isEmpty || (s - _delS!).abs() >= 10;
      final gml = _delPunkt;
      if (!flytt && gml != null && gml != punkt && (vedHuset > 0 || f.offRoute)) {
        final p0 = v.tilSkjerm(gml), p1 = v.tilSkjerm(punkt);
        final dx = p0.$1 - p1.$1, dy = p0.$2 - p1.$2;
        flytt = dx * dx + dy * dy > 1;
      }
      if (flytt && (kanPushe || _linjer.isEmpty)) {
        _delS = s;
        _delPunkt = punkt;
        final bak = [...rute.del(0, s), punkt];
        final foran = [punkt, ...rute.del(s, rute.lengde)];
        nyeLinjer = {
          if (_aegilVis && bak.length > 1) _pl('bak', bak, SpLiveTokens.glodBak, SpLiveTokens.ruteBak, ruteA, 1),
          _pl('halo', foran, SpLiveTokens.glodHalo, SpLiveTokens.ruteHalo, ruteA, 2),
          _pl('foran', foran, SpLiveTokens.glod, SpLiveTokens.ruteForan, ruteA, 3),
        };
      } else if (flytt) {
        _aktiv = true; // waits for its turn
      }
    } else if (_linjer.isNotEmpty) {
      nyeLinjer = {};
    }

    // ── The home ring. Fix G: at most 5 updates a second (2 in `lite` / hot, one drawn ring without continuous
    // animation), none while it cannot be seen; it never keeps the ticker going ([_hvil] pulses it from a timer).
    Set<Circle>? nyRing;
    _ringSynlig = !_vedDora && ruteA > 0;
    if (_ringSynlig) {
      if (stille) {
        final c = _ring(v, hjem, ruteA, 0);
        if (_sirkler.length != 1 || _sirkler.first != c) nyRing = {c};
      } else if (_sirkler.isEmpty || (!gest && _t - _ringOppdatert >= _ringHvert - .004)) {
        _ringOppdatert = _t;
        nyRing = {_ring(v, hjem, ruteA, _t)};
      }
    } else if (_sirkler.isNotEmpty) {
      nyRing = {};
    }

    // ── The home pin; the house's hop and the gull glow at rest (Step 17).
    final hvile = _hvileT == null ? null : _t - _hvileT!;
    var hoppBilde = 0;
    if (hvile != null && !widget.reduserBevegelse) {
      final h = hvile - .14;
      if (h >= 0 && h < .68) hoppBilde = (h / .68 * SpLiveBilder.husHopp.length).floor().clamp(0, SpLiveBilder.husHopp.length - 1);
      final g = hvile - .14;
      if (g >= 0 && g < 1.3 && _b['glod'] != null) {
        final ga = g < .3 ? g / .3 : 1 - (g - .3) / 1.0;
        markers.add(_mk('glod', LatLng(hjem.$1, hjem.$2), _b['glod']!, a: ga.clamp(0.0, 1.0), z: 19));
      }
    }
    final pin = _b['hjem$hoppBilde'];
    if (pin != null) markers.add(_mk('hjem', LatLng(hjem.$1, hjem.$2), pin, a: math.max(ruteA, _vedDora ? 1 : 0), z: 20));

    // ── The store mark (the order's store, M15).
    final bu = _butikk;
    final bb = _butikkBilde;
    if (bu != null && bb != null && !_vedDora) markers.add(_mk('butikk', LatLng(bu.$1, bu.$2), bb, a: ruteA, z: 10));

    // ── The box (MSA §7.1): not at the door, not before Ægil shows (it stays over a dimmed, old Ægil — frame 06).
    BoksPlass? boksPlass;
    final visBoks = _aegilVis && !_vedDora && aegilSkjerm != null && ruteA > 0;
    if (aegilSkjerm != null && rute != null) {
      final igjen = (f.igjenM ?? _s.position?.remainingM?.toDouble() ?? rute.lengde).round();
      final min = _l.boksMinutter();
      final l1 = SporingCopy.live_distance(igjen, box: true);
      final l2 = SporingCopy.live_box_min(min ?? 0);
      unawaited(_boksTekster(l1, l2));
      final str = _boksBilde == null ? SpLiveBilder.boksStr(l1, l2) : Size(_boksBilde!.bredde - 24, _boksBilde!.hoyde - 30);
      final foran = spForan((dp) {
        final d = f.s + dp * v.meterPerDp;
        final p = d > rute.lengde ? null : rute.punktVed(d);
        return p == null ? null : v.tilSkjerm(p);
      });
      boksPlass = _boks.oppdater(
        BoksScene(
          ax: aegilSkjerm.$1,
          ay: aegilSkjerm.$2,
          bredde: str.width,
          hoyde: str.height,
          vinduB: _w,
          vinduH: _h,
          dekk: _dekk,
          fullskjerm: widget.fullskjermMaal,
          budBrikke: _budBrikke,
          knapp: _knappRekt,
          hjem: hs,
          butikk: bu == null ? null : v.tilSkjerm(bu),
          foran: foran,
        ),
        t: _t,
        // Without continuous animation the box stands at its place at once.
        dt: stille ? 1 : dt,
        skalVises: visBoks,
      );
      final maalA = boksPlass.synlig ? 1.0 : 0.0;
      _boksA = stille ? maalA : _boksA + (maalA - _boksA) * math.min(1.0, dt / .16 * 2.2);
      // Its 160 ms fade, and a move of more than 36 dp (out, jump, in), are under way.
      if ((maalA - _boksA).abs() > .005 || _boks.flytter) _aktiv = true;
      final bi = _boksBilde;
      if (bi != null && _boksA > .01) {
        final g = v.tilVerden((boksPlass.x, boksPlass.y));
        markers.add(_mk('boks', LatLng(g.$1, g.$2), bi, a: _boksA.clamp(0.0, 1.0), z: 50));
      }
    }

    // ── The address chip (MSA §7.3): judged on camera moves and 5 × a second; glides 300 ms.
    final adr = _s.address;
    if (adr != null && adr.label.isNotEmpty) {
      final tekst = [adr.label, if (adr.place.isNotEmpty) adr.place].join(' · ');
      unawaited(_brikkeTekstFor(tekst));
      if (_t - _brikkeVurdert >= .2) {
        _brikkeVurdert = _t;
        final str = SpLiveBilder.brikkeStr(tekst);
        final hind = <SpRekt>[
          if (aegilSkjerm != null) SpBoks.aegilRekt(aegilSkjerm.$1, aegilSkjerm.$2),
          if (boksPlass != null && boksPlass.synlig) (boksPlass.x, boksPlass.y, boksPlass.x + str.width, boksPlass.y + 52),
          ?_budBrikke,
          ?_knappRekt,
          if (bu != null) () {
            final p = v.tilSkjerm(bu);
            return (p.$1 - 40.0, p.$2 - 40.0, p.$1 + 16.0, p.$2 + 6.0);
          }(),
          (hs.$1 - 17, hs.$2 - 41, hs.$1 + 17, hs.$2),
        ];
        final ruteSk = rute == null ? <(double, double)>[] : [for (var d = 0.0; d <= rute.lengde; d += 6 * v.meterPerDp) v.tilSkjerm(rute.punktVed(d)!)];
        final off = _brikke.oppdater(
          BrikkeScene(hx: hs.$1, hy: hs.$2, bredde: str.width, hoyde: str.height, vinduB: _w, vinduH: _h, dekk: _dekk + (_doerKort ? (_doerH ?? 0) + 12 : 0), hindringer: hind, rute: ruteSk),
          t: _t,
        );
        final til = Offset(off.$1, off.$2);
        if (_brikkeTil != til) {
          _brikkeFra = _brikkeNaa ?? til;
          _brikkeTil = til;
          _brikkeT0 = _t;
        }
      }
      // It is judged for real when its first 1.8 s have passed: a frame then.
      final vent = _brikke.ventIgjen(_t);
      if (vent != null) due(vent + .21);
      final u = stille ? 1.0 : ((_t - _brikkeT0) / .3).clamp(0.0, 1.0);
      final e = const Cubic(.2, .9, .3, 1).transform(u);
      _brikkeNaa = _brikkeTil == null ? null : Offset.lerp(_brikkeFra, _brikkeTil, e);
      if (_brikkeNaa != _brikkeTil) _aktiv = true; // gliding
      final bi = _brikkeBilde;
      final o = _brikkeNaa;
      if (bi != null && o != null) {
        final g = v.tilVerden((hs.$1 + o.dx, hs.$2 + o.dy));
        markers.add(_mk('brikke', LatLng(g.$1, g.$2), bi, a: math.max(ruteA, _vedDora ? 1 : 0), z: 21));
      }
    }

    // ── The camera (MSA §8.3): judged 2–3 × a second and on every change — and once after every wake; while the
    // ticker rests, a timer brings the frame in which a fit is due (the refit rule, following coming back).
    if (_t - _vurdert >= .4 || _vurdert < 0) {
      _vurdert = _t;
      _kameraSjekk = false;
      _vurderKamera();
    }
    if (_ctl != null || !AeKart.aktiv) {
      final igjen = .4 - (_t - _vurdert) + .01;
      if (_kameraSjekk) due(igjen);
      final m = _maal();
      final k = m == null ? null : _folger.nesteOm(now: _t, maal: m);
      if (k != null) due(math.max(k + .01, igjen));
    }

    // ── To the map (fix B): only what changed, and a rebuild only then.
    final ny = _flett(markers, v);
    final pushM = ny != null && kanPushe;
    final skala = SpSkala.forMeterPerDp(v.meterPerDp);
    final gs = _skala;
    final skalaNy = skala?.etikett != gs?.etikett || ((skala?.bredde ?? 0) - (gs?.bredde ?? 0)).abs() > .25;
    // The door rings' tip: read only at the door (a rebuild per pinch frame for nothing on the way).
    final spissNy = _spiss == null || (_vedDora && (_spiss! - spiss).distance > .25);
    final bygg = _byggNokkelNaa();
    final byggNy = bygg != _byggNokkel;
    // A change keeps the ticker going for a moment (the eases' tails) — also one that waits for its turn.
    if (ny != null || nyeLinjer != null || skalaNy || spissNy || byggNy) _sistEndring = _t;
    if (!pushM && nyeLinjer == null && nyRing == null && !skalaNy && !spissNy && !byggNy) return;
    if (pushM) {
      _sistPush = _t;
      _teller.markorPush++;
      _teller.markorer += _flettAntall;
    }
    if (nyeLinjer != null) _teller.linjePush++;
    if (nyRing != null) _teller.ringPush++;
    _byggNokkel = bygg;
    _sett(() {
      if (pushM) _markers = ny;
      if (nyeLinjer != null) _linjer = nyeLinjer;
      if (nyRing != null) _sirkler = nyRing;
      if (skalaNy) _skala = skala;
      if (spissNy) _spiss = spiss;
    });
  }

  int _flettAntall = 0;

  /// This frame's markers against the ones on the map (fix B): a marker that would look the same — within half a
  /// device pixel of where it is, the same icon, anchor, alpha and rotation (those are quantised in [_mk]) — is kept
  /// as the object it is, so the plugin does not send it again. Null: nothing changed; else the new set, and
  /// [_flettAntall] markers in it are new, changed or gone.
  Set<Marker>? _flett(List<Marker> ny, SpVindu v) {
    final gml = {for (final m in _markers) m.markerId: m};
    final grense = .5 / _dpr;
    var funnet = 0, antall = 0;
    final ut = <Marker>{};
    // Markers on one point (Ægil, his shadow, his lines) stay on one point: a point kept for one is kept for all.
    final holdt = <LatLng, LatLng>{};
    for (var m in ny) {
      final g = gml[m.markerId];
      if (g != null) {
        funnet++;
        if (g.position != m.position) {
          final a = v.tilSkjerm((g.position.latitude, g.position.longitude)), b = v.tilSkjerm((m.position.latitude, m.position.longitude));
          final dx = a.$1 - b.$1, dy = a.$2 - b.$2;
          if (dx * dx + dy * dy < grense * grense) {
            holdt[m.position] = g.position;
            m = m.copyWith(positionParam: g.position);
          }
        }
        if (m == g) {
          ut.add(g);
          continue;
        }
      } else if (holdt[m.position] case final p?) {
        m = m.copyWith(positionParam: p);
      }
      antall++;
      ut.add(m);
    }
    final borte = gml.length - funnet;
    _flettAntall = antall + borte;
    return antall > 0 || borte > 0 ? ut : null;
  }

  Marker _mk(String id, LatLng p, SpBilde b, {double a = 1, int z = 0, double rot = 0, double dy = 0}) => Marker(
    markerId: MarkerId(id),
    position: p,
    icon: b.bilde,
    // Fix B: what changes all the time is sent in steps — a device pixel of bob, a hundredth of alpha, half a degree —
    // so a change too small to see is no change (and nothing is sent).
    anchor: b.anker(dy: SpKartTakt.kv(dy, 1 / _dpr)),
    alpha: SpKartTakt.kv(a.clamp(0.0, 1.0), SpKartTakt.alfa),
    rotation: SpKartTakt.kv(rot, SpKartTakt.rotGrad),
    zIndexInt: z,
    // M-T20: no tap handler, no info window — a tap on a marker does nothing.
    consumeTapEvents: true,
  );

  Polyline _pl(String id, List<(double, double)> p, Color c, double w, double a, int z) => Polyline(
    polylineId: PolylineId(id),
    points: [for (final q in p) LatLng(q.$1, q.$2)],
    color: c.withValues(alpha: c.a * a),
    // The plugin takes whole dp: 2.4 → 2 (within the 2 dp gate).
    width: w.round(),
    jointType: JointType.round,
    startCap: Cap.roundCap,
    endCap: Cap.roundCap,
    zIndex: z,
  );

  /// The buttons' rect (the fullscreen button, «Sentrer» 50 above it when shown).
  SpRekt? get _knappRekt {
    final b = _knappBunn;
    final x1 = _w - 12, x0 = x1 - SpLiveTokens.knapp;
    final y1 = _h - b, y0 = y1 - SpLiveTokens.knapp;
    final sentrer = _folger.visSentrer;
    if (widget.onFullskjerm == null && !sentrer) return null;
    return (x0, sentrer && widget.onFullskjerm != null ? y0 - 50 : y0, x1, y1);
  }

  double get _knappBunn => 12 + _dekk + (_doerKort && _doerH != null ? _doerH! + 10 : 0);

  void _vurderKamera() {
    final ctl = _ctl;
    // Not before the map exists: the follow rule remembers each fit it hands out (device pass, 2026-11-30 — the first
    // fit went to no map and the camera stayed on the opening frame).
    if (ctl == null && AeKart.aktiv) return;
    final maal = _maal();
    if (maal == null) return;
    final tilstand = '${_s.customerStatus}|${_s.near}|${_aegilVis}|${_l.langtUnna}';
    final m = _folger.vurder(now: _t, maal: maal, tilstand: tilstand, felt: _felt);
    if (m == null || ctl == null) return;
    final cam = _kameraFor(m);
    if (widget.reduserBevegelse) {
      unawaited(ctl.moveCamera(CameraUpdate.newCameraPosition(cam)));
    } else {
      unawaited(ctl.animateCamera(CameraUpdate.newCameraPosition(cam), duration: Duration(milliseconds: _kp.animMs)));
    }
  }

  // ── Step 22: the globe ────────────────────────────────────────────────────────────────────────────────────────

  /// True while the globe's cross-fade runs (frames at once).
  bool _klodeRamme(MotionFrame f, double dt) {
    final zoom = (_cam ?? _startKamera)?.zoom ?? 20;
    // The world map's first visit (`tracking_world_zoom`) and the tip, once per customer.
    if (_verdensZoom && zoom <= _gulvZoom * 1.03 + .01) {
      if (!_verdenMeldt) {
        _verdenMeldt = true;
        widget.onHendelse?.call('tracking_world_zoom', {'order_id': _s.orderId, 'zoom': double.parse(zoom.toStringAsFixed(2))});
      }
      if (_globus && !_tipsVist && !_klode.apen && !_folger.folger && _s.seen['globe_tip'] != true) {
        _tipsVist = true;
        widget.onSett?.call('globe_tip');
      }
    }
    // The opening (MSA §11.5): once per order, when the card first shows «På vei»; held ≥ 1.4 s.
    if (!_apningSjekket) {
      _apningSjekket = true;
      if (_s.flags.globeIntro && _kanApne && !widget.reduserBevegelse && !widget.apnetIStanden && _s.seen['globe_intro'] != true) {
        _klode.apne(_t, 'apning');
        _klode.apning = (t0: _t, hold: 1.4);
        _klodeA = 1;
        widget.onSett?.call('globe_intro');
        widget.onHendelse?.call('tracking_globe_opened', {'order_id': _s.orderId, 'source': 'apning'});
        _sett(() {});
      }
    }
    if (widget.klodeTvang && !_tvangGjort && _t > 3 && _ctl != null) {
      _tvangGjort = true;
      _klodeApne('tweak');
    }
    // «Like ved» or «Ved døra» close it at once (MSA §11.4).
    if (_klode.apen && (_l.likeVed || _vedDora || !_l.paaVei)) _klodeLukk('levering');
    final grunn = _klode.tikk(_t);
    if (grunn != null) _klodeLukket(grunn);
    final maal = _klode.apen ? 1.0 : 0.0;
    var toner = false;
    if (_klodeA != maal) {
      // Without continuous animation it is there (or gone) at once.
      _klodeA = _stille ? maal : (maal > _klodeA ? math.min(1.0, _klodeA + dt / .4) : math.max(0.0, _klodeA - dt / .4));
      toner = _klodeA != maal;
      _sett(() {});
    }
    // Ægil's line: the tip at the world map's floor, «Jeg er her nede. … igjen.» on the globe (refreshed each second).
    String? linje;
    if (_klode.apen) {
      final igjen = (f.igjenM ?? _s.position?.remainingM?.toDouble() ?? 0).round();
      linje = SporingCopy.live_line_globe(SporingCopy.live_distance(igjen));
    } else if (_tipsVist && !_folger.folger && zoom <= _minZoom * 4) {
      linje = SporingCopy.live_line_globe_tip;
    }
    if (linje != _linjeSist && (_t - _klodeSist >= 1 || linje == null || _linjeSist == null)) {
      _klodeSist = _t;
      _linjeSist = linje;
      widget.onLinje?.call(linje);
    }
    return toner;
  }

  void _klodeApne(String kilde) {
    if (!_kanApne || _klode.apen) return;
    if (_klode.apne(_naaT(), kilde)) {
      widget.onHendelse?.call('tracking_globe_opened', {'order_id': _s.orderId, 'source': kilde});
      _sett(() {});
      _vekk();
    }
  }

  void _klodeLukk(String grunn) {
    final g = _klode.lukk(_naaT(), grunn);
    if (g != null) _klodeLukket(g);
  }

  /// The way back (MSA §11.4): the map flies to the follow frame in 600 ms + 70 ms per level below 14, ≤ 1.4 s.
  void _klodeLukket(String grunn) {
    widget.onHendelse?.call('tracking_globe_closed', {'order_id': _s.orderId, 'reason': grunn});
    _folger.sentrer();
    final ctl = _ctl;
    final maal = _maal();
    if (ctl != null && maal != null) {
      final fra = (_cam ?? _startKamera)?.zoom ?? 14;
      final ms = widget.reduserBevegelse ? 0 : _kp.tilbakeMs(fra);
      _folger.vurder(now: _naaT(), maal: maal, tilstand: 'klode-tilbake', felt: _felt);
      unawaited(ctl.animateCamera(CameraUpdate.newCameraPosition(_kameraFor(maal)), duration: Duration(milliseconds: ms)));
    }
    _sett(() {});
    _vekk();
  }

  void _klodeTrykk(bool paaAegil) {
    final r = _klode.trykk(_naaT(), paaAegil: paaAegil);
    if (r == 'bjelle') {
      SpLyd.bjelle();
      _klodeKey.currentState?.ring();
      widget.onHendelse?.call('tracking_bell', {'order_id': _s.orderId});
    } else if (r != null) {
      _klodeLukket(r);
    }
  }

  // ── touch ─────────────────────────────────────────────────────────────────────────────────────────────────────

  void _ned(PointerDownEvent e) {
    _pekere[e.pointer] = e.localPosition;
    if (_pekere.length == 2) {
      _pinchD0 = (_pekere.values.first - _pekere.values.last).distance;
      _utZoom = null; // each pinch judges the floor from its own start
      _knipZ0 = (_cam ?? _startKamera)?.zoom;
    }
    // A touch: the map's clock now (the ticker may rest), and frames again.
    final naa = _naaT();
    _klode.rort(naa);
    _vekk();
    if (_pekere.length >= 2) {
      _rort();
    } else if (_sistNed != null && naa - _sistNed! < .3 && (_sistNedPos! - e.localPosition).distance < 30) {
      _rort(); // a double tap
    }
    _sistNed = naa;
    _sistNedPos = e.localPosition;
  }

  void _flytt(PointerMoveEvent e) {
    final fra = _pekere[e.pointer];
    if (fra == null) return;
    final d = e.localPosition - fra;
    _vekk();
    if (_pekere.length >= 2 || _folger.erDrag(d.dx, d.dy)) _rort();
    final d0 = _pinchD0;
    if (_pekere.length == 2 && d0 != null && d0 > 8) {
      final pk = Map.of(_pekere)..[e.pointer] = e.localPosition;
      final d1 = (pk.values.first - pk.values.last).distance;
      if (_klode.apen) {
        final g = _klode.knip(_naaT(), d1 / d0);
        if (g != null) _klodeLukket(g);
      } else if (d1 / d0 < .92) {
        final zoom = (_cam ?? _startKamera)?.zoom ?? 20;
        _laerGulv(zoom);
        final z0 = _knipZ0;
        if (z0 != null && zoom < z0 - .02) _knipZ0 = null; // the map zooms: not at the floor
        // The first new pinch out the map no longer follows opens it; [vedMin] stays for a floor reached at
        // `map_min_zoom` itself (and the design's wheel-like rule).
        final vedGulv = z0 != null && _knipZ0 != null && _klode.knipUtVedGulv(t: _naaT(), z0: z0, zoom: zoom, forhold: d1 / d0, minZoom: _minZoom, kanApne: _kanApne && _verdensZoom);
        if (vedGulv) {
          _knipZ0 = null;
          _gulv = zoom;
        }
        if (vedGulv || _klode.vedMin(t: _naaT(), zoom: zoom, minZoom: _gulvZoom, zoomerUt: true, kanApne: _kanApne && _verdensZoom)) {
          widget.onHendelse?.call('tracking_globe_opened', {'order_id': _s.orderId, 'source': 'zoom'});
          _sett(() {});
          _vekk();
        }
      }
    }
  }

  void _opp(PointerEvent e) {
    _pekere.remove(e.pointer);
    if (_pekere.length < 2) _pinchD0 = null;
    if (_pekere.isEmpty) {
      // The gesture's end: everything placed in dp is sent again once its glide is over.
      _oppT = _naaT();
      _vekk();
    }
  }

  void _rort() {
    if (_folger.beroring(_naaT())) _sett(() {});
  }

  void sentrer() {
    if (_klode.apen) {
      _klodeLukk('sentrer');
      return;
    }
    _folger.sentrer();
    widget.onHendelse?.call('tracking_recenter', {'order_id': _s.orderId});
    _vurdert = -1;
    _sett(() {});
    _vekk();
  }

  // ── build ─────────────────────────────────────────────────────────────────────────────────────────────────────

  /// The camera moved (`onCameraMove`): the box, the chip and the wedge are placed on the screen, so they follow it.
  void _kameraFlyttet(CameraPosition c) {
    _cam = c;
    _vekk();
  }

  /// Tests: the camera as the map reports it.
  @visibleForTesting
  void debugKamera(CameraPosition c) => _kameraFlyttet(c);

  @visibleForTesting
  Set<Marker> get markers => _markers;
  @visibleForTesting
  Set<Polyline> get linjer => _linjer;
  @visibleForTesting
  Set<Circle> get sirkler => _sirkler;
  @visibleForTesting
  KameraFolger get folger => _folger;

  /// Tests: whether the globe is open, and opening it the way the design's tweak does (no map controller in tests).
  @visibleForTesting
  bool get klodeApen => _klode.apen;
  @visibleForTesting
  void debugApneKlode() => _klodeApne('tweak');
  @visibleForTesting
  MotionFrame? get ramme => _f;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _malDekk();
      final ro = _doerKey.currentContext?.findRenderObject();
      final h = ro is RenderBox && ro.hasSize ? ro.size.height : null;
      if (mounted && h != _doerH && (h == null || (h - (_doerH ?? -99)).abs() > .5)) {
        _sett(() => _doerH = h);
        _vekk();
      }
    });
    final visSentrer = _folger.visSentrer || _klode.apen;
    final knappBunn = _knappBunn;
    final logoBunn = 7 + _dekk + 2 + (_doerKort && _doerH != null ? _doerH! + 12 + 13 - 9 : 0);
    final r = _r, v = _v, fs = _fs;
    _sistPad = _pad;
    final doerForm = !_doerKort
        ? null
        : _s.customerReply?.kind == 'coming_down'
        ? SpDoerForm.svart
        : _l.langtUnna
        ? SpDoerForm.langtUnna
        : SpDoerForm.her;

    return SizedBox(
      width: r.width,
      height: r.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1–5: the map and its markers — frame-sized, clipped to the window (the card's radius 28 → 0 in fullscreen).
          Positioned.fill(
            child: ClipRRect(
              clipper: _VinduKlipp(v, SpLiveTokens.kortRadius * (1 - fs)),
              child: ExcludeSemantics(
              child: Listener(
                onPointerDown: _ned,
                onPointerMove: _flytt,
                onPointerUp: _opp,
                onPointerCancel: _opp,
                child: !_kartKlar
                    ? const ColoredBox(key: Key('sp-live-kart-venter'), color: SpLiveTokens.kortBg)
                    : AeKart.aktiv
                    ? GoogleMap(
                        key: const Key('sp-live-kart'),
                        initialCameraPosition: _startKamera!,
                        style: SpLiveTokens.kartStil,
                        padding: _pad,
                        markers: _markers,
                        polylines: _linjer,
                        circles: _sirkler,
                        rotateGesturesEnabled: false,
                        tiltGesturesEnabled: false,
                        compassEnabled: false,
                        mapToolbarEnabled: false,
                        zoomControlsEnabled: false,
                        myLocationEnabled: false,
                        myLocationButtonEnabled: false,
                        buildingsEnabled: false,
                        indoorViewEnabled: false,
                        trafficEnabled: false,
                        minMaxZoomPreference: MinMaxZoomPreference(_minZoom, 20),
                        gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
                        onMapCreated: (c) {
                          _ctl = c;
                          _vurdert = -1;
                          _folger.tving();
                          _vekk();
                        },
                        onCameraMove: _kameraFlyttet,
                      )
                    : const ColoredBox(key: Key('sp-live-kart-test'), color: SpLiveTokens.kortBg),
              ),
            ),
            ),
          ),
          // V1-NAV-01: on iOS the left edge belongs to the back swipe, as in a
          // native map: the eager map gesture won every edge drag.
          if (Theme.of(context).platform == TargetPlatform.iOS && _fs == 0)
            const Positioned(key: Key('sp-live-kant'), left: 0, top: 0, bottom: 0, width: SveipTilbake.kantBredde, child: AbsorbPointer()),
          Positioned.fromRect(
            rect: v,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
          // Step 22: the globe (a 400 ms cross-fade; it starts at 116 % and leaves growing to 2.5× towards Norway).
          if (_klodeA > 0)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_klode.apen,
                // The open globe wins the hit test over the map, so the map's Listener never saw a finger on it and a
                // pinch could not close it (device report 2026-12-07: «the globe feels stuck»). The same handlers
                // here: a pinch out past 18 % closes it ([KlodeStyring.knip]), every touch keeps it open
                // ([KlodeStyring.rort]); the globe's own Listener still takes the taps (the bell, a tap to close).
                child: Listener(
                  onPointerDown: _ned,
                  onPointerMove: _flytt,
                  onPointerUp: _opp,
                  onPointerCancel: _opp,
                  child: Opacity(
                  opacity: _klodeA * _klodeA * (3 - 2 * _klodeA),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(SpLiveTokens.kortRadius * (1 - fs)),
                    child: Transform.scale(
                      scale: widget.reduserBevegelse ? 1 : (_klode.apen ? 1 + .16 * (1 - _klodeA) : 1 + 1.5 * math.pow(1 - _klodeA, 2)),
                      alignment: Alignment(0, ((_h / 2 + 40 - 53) / _h) * 2 - 1),
                      child: SpKlode(
                        key: _klodeKey,
                        bredde: _w,
                        hoyde: _h,
                        kjoretoy: _kjoretoy,
                        fart: (_f?.v ?? 0) / math.max(.1, _f?.cruise ?? 1),
                        gammel: _l.gammel,
                        venstre: _pose.venstre,
                        igjenM: _f?.igjenM ?? 3000,
                        reduserBevegelse: widget.reduserBevegelse,
                        onTrykk: _klodeTrykk,
                      ),
                    ),
                  ),
                ),
                ),
              ),
            ),
          // The door flash and rings (not for the far-away override, not after the reply).
          if (doerForm == SpDoerForm.her && _spiss != null) Positioned.fill(child: SpDoerRinger(key: ValueKey('ringer-$_arrivalSist'), spiss: _spiss!)),
          // The scale bar beside Google's logo (MSA §7.4): label 6.5 w800, bar 3 dp half bark half white, eased 300 ms.
          if (_skala != null)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: const Cubic(.2, .9, .3, 1),
              left: 12 + 70,
              bottom: logoBunn,
              child: IgnorePointer(child: _Skala(s: _skala!)),
            ),
          // «Sentrer» (50 above the fullscreen button, popping in) and the fullscreen button.
          if (visSentrer)
            Positioned(
              right: 12,
              bottom: knappBunn + (widget.onFullskjerm != null ? 50 : 0),
              child: SpBobleInn(
                key: const Key('sp-live-sentrer'),
                dur: 400,
                child: _Knapp(semantikk: SporingCopy.live_a11y_recenter, onTap: sentrer, child: const _SentrerIkon()),
              ),
            ),
          if (widget.onFullskjerm != null)
            Positioned(
              right: 12,
              bottom: knappBunn,
              child: _Knapp(
                key: const Key('sp-live-fullskjerm'),
                semantikk: SporingCopy.live_a11y_full_open,
                semantikkAv: widget.fullskjermMaal ? SporingCopy.live_a11y_full_close : null,
                onTap: widget.onFullskjerm!,
                // Each arrow turns 180° about its own centre in 500 ms (.32,.72,0,1): out ↔ in.
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: Stack(
                    children: [
                      for (final (sti, midt) in const [('M14 4h6v6 M20 4l-6 6', Alignment(17 / 12 - 1, 7 / 12 - 1)), ('M10 20H4v-6 M4 20l6-6', Alignment(7 / 12 - 1, 17 / 12 - 1))])
                        AnimatedRotation(
                          turns: widget.fullskjermMaal ? .5 : 0,
                          alignment: midt,
                          duration: Duration(milliseconds: widget.reduserBevegelse ? 0 : 500),
                          curve: const Cubic(.32, .72, 0, 1),
                          child: spIkon(sti, size: 20, width: 2.2),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          // The fullscreen pill (MSA §10): «LIVE · {stage}» over «Framme {kl} · {avstand}»; in 420 ms after 200 ms, out in 160.
          if (fs > 0)
            Positioned(
              left: 64,
              right: 64,
              top: 12 + widget.toppLuft,
              child: IgnorePointer(
                child: Opacity(
                  opacity: (widget.fullskjermMaal ? (fs - .34) / .66 : (fs - .72) / .28).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, -10 * (1 - (widget.fullskjermMaal ? (fs - .34) / .66 : 1.0).clamp(0.0, 1.0))),
                    child: Center(child: _FullPille(linje1: _pilleLinje1(), linje2: _pilleLinje2())),
                  ),
                ),
              ),
            ),
          // The door card (Step 17; its button Step 18).
          if (doerForm != null)
            Positioned(
              left: 12,
              right: 12,
              // The same cover the buttons and the logo stack above ([_knappBunn], logoBunn): the screen's card-mode
              // figure ([widget.dekk]) kept the card up in fullscreen, over the fullscreen button (design: the button
              // stays above «Budet er her!»).
              bottom: 12 + _dekk,
              child: KeyedSubtree(
                key: _doerKey,
                child: SpDoerKort(
                  key: ValueKey('doer-$_arrivalSist'),
                  form: doerForm,
                  navn: _s.courier?.firstName ?? '',
                  adresse: _s.address?.label ?? '',
                  knapp: _s.flags.comingDown && widget.onKommerNed != null,
                  onKommerNed: widget.onKommerNed,
                  reduserBevegelse: widget.reduserBevegelse,
                ),
              ),
            ),
          // The card's inner rim: inset 0 0 0 1 rgba(255,255,255,.28), inset 0 0 34 rgba(10,24,30,.35); not in fullscreen.
          if (fs < 1)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 1 - fs,
                  child: CssBox(
                    radius: BorderRadius.circular(SpLiveTokens.kortRadius * (1 - fs)),
                    shadows: [CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .28)), CssShadow.inset(0, 0, 34, 0, rgba(10, 24, 30, .35))],
                  ),
                ),
              ),
            ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _pilleLinje1() {
    final steg = _vedDora ? SporingCopy.live_stage_door : (_l.likeVed ? SporingCopy.live_stage_near : SporingCopy.stages(false)[2]);
    return SporingCopy.live_full_live(steg).toUpperCase();
  }

  String _pilleLinje2() {
    if (_vedDora) return _l.langtUnna ? SporingCopy.live_time_override : SporingCopy.live_full_pill_door;
    if (_status) return SporingCopy.live_full_pill_status;
    final k = _l.klokke;
    final igjen = (_f?.igjenM ?? _s.position?.remainingM?.toDouble())?.round();
    if (k == null || igjen == null) return SporingCopy.live_full_pill_status;
    // V1-SPO-04: the design's «Fremme 18:15 · 1,8 km igjen» — the distance as the map box words it («… km igjen»).
    return SporingCopy.live_full_pill(SpTid.klokke(k), SporingCopy.live_distance(igjen, box: true), ca: _l.gammel);
  }
}

/// The window's clip: the card's rounded rect, growing to the frame.
class _VinduKlipp extends CustomClipper<RRect> {
  _VinduKlipp(this.v, this.radius);

  final Rect v;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(v, Radius.circular(radius));

  @override
  bool shouldReclip(covariant _VinduKlipp old) => old.v != v || old.radius != radius;
}

/// The fullscreen pill (§3.2): 42 high, padding 0 16 0 6, the Æ badge 30, «LIVE · {STAGE}» 8.5 w800 +.16em `#9FF0D4`
/// with the pulsing dot, and the line in Jakarta 13.5 w800 with an ellipsis.
class _FullPille extends StatelessWidget {
  const _FullPille({required this.linje1, required this.linje2});

  final String linje1, linje2;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('sp-live-fullpille'),
    height: 42,
    padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xD60A202A), Color(0xED06161E)]),
      boxShadow: [
        BoxShadow(color: rgba(255, 255, 255, .14), spreadRadius: 1),
        BoxShadow(color: rgba(4, 18, 26, .45), offset: const Offset(0, 3)),
        BoxShadow(color: rgba(3, 14, 20, .9), offset: const Offset(0, 12), blurRadius: 18, spreadRadius: -10),
      ],
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      border: Border(top: BorderSide(color: rgba(255, 255, 255, .26), width: 1.5)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(center: Alignment(-.2, -.5), radius: .9, colors: [Colors.white, Color(0xFFEEF4F5), Color(0xFFD3E0E3)], stops: [0, .55, 1]),
            boxShadow: [BoxShadow(color: Color(0x6604141C), offset: Offset(0, 2))],
          ),
          alignment: Alignment.center,
          child: Image.asset('assets/Logo/aerend_mark_navy.png', width: 21, height: 16, fit: BoxFit.contain),
        ),
        const SizedBox(width: 9),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 7, height: 7, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFF8A57))),
                  const SizedBox(width: 5),
                  Text(linje1, style: inter(8.5, weight: FontWeight.w800, em: .16, height: 1, color: const Color(0xFF9FF0D4))),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                linje2,
                key: const Key('sp-live-fullpille-tekst'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: jakarta(13.5, em: -.01, height: 1.1, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The map buttons (§3.2): 42 × 42 (touch 48), radius 15, `rgba(10,32,42,.78)→rgba(6,22,30,.9)`, the top highlight,
/// the 1 dp ring, `0 3 0 rgba(4,18,26,.45)` and `0 12 18 −10 rgba(3,14,20,.9)`.
class _Knapp extends StatelessWidget {
  const _Knapp({super.key, required this.semantikk, required this.onTap, required this.child, this.semantikkAv});

  final String semantikk;

  /// The label while on (fullscreen: «Lukk fullskjerm»).
  final String? semantikkAv;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semantikkAv ?? semantikk,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Container(
          width: SpLiveTokens.knapp,
          height: SpLiveTokens.knapp,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SpLiveTokens.knappRadius),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SpLiveTokens.knappTopp, SpLiveTokens.knappBunn]),
            boxShadow: [
              BoxShadow(color: rgba(255, 255, 255, .16), spreadRadius: 1),
              BoxShadow(color: rgba(4, 18, 26, .45), offset: const Offset(0, 3)),
              BoxShadow(color: rgba(3, 14, 20, .9), offset: const Offset(0, 12), blurRadius: 18, spreadRadius: -10),
            ],
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SpLiveTokens.knappRadius),
            border: Border(top: BorderSide(color: rgba(255, 255, 255, .3), width: 1.5)),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(child: child),
        ),
      ),
    ),
  );
}

class _SentrerIkon extends StatelessWidget {
  const _SentrerIkon();

  @override
  Widget build(BuildContext context) => spIkon('M12 2.5v3 M12 18.5v3 M2.5 12h3 M18.5 12h3', size: 20, width: 2.2, extra: '<circle cx="12" cy="12" r="6.5"/><circle cx="12" cy="12" r="1.6" fill="#FFFFFF"/>');
}

/// The scale bar (MSA §7.4): the largest 1/2/5 × 10ⁿ that is at most 58 dp; its width eased 300 ms.
class _Skala extends StatelessWidget {
  const _Skala({required this.s});

  final SpSkala s;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('sp-live-skala'),
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        s.etikett,
        style: jakarta(6.5, color: rgba(255, 255, 255, .85), shadows: [Shadow(color: rgba(0, 0, 0, .5), offset: const Offset(0, 1), blurRadius: 2)]),
      ),
      const SizedBox(height: 2),
      AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.ease,
        width: s.bredde,
        height: 3,
        decoration: BoxDecoration(boxShadow: [BoxShadow(color: rgba(0, 0, 0, .5), offset: const Offset(0, 1), blurRadius: 2)]),
        child: const Row(
          children: [
            Expanded(child: ColoredBox(color: SpLiveTokens.bark)),
            Expanded(child: ColoredBox(color: Colors.white)),
          ],
        ),
      ),
    ],
  );
}
