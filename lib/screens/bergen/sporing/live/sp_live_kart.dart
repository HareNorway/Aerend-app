import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../data/ops/tracking_snapshot.dart';
import '../../../common/auth/launch/lf_css.dart';
import '../../kit/ae_kart.dart';
import '../sporing_bits.dart';
import '../sporing_copy.dart';
import '../sporing_live.dart';
import 'sp_doer.dart';
import 'sp_kamera.dart';
import 'sp_live_bilder.dart';
import 'sp_live_tokens.dart';
import 'sp_merc.dart';
import 'sp_plassering.dart';
import 'sp_rute.dart';
import 'sp_skala.dart';
import 'tracking_motion.dart';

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
  });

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
  double? _sistNed;
  Offset? _sistNedPos;

  final GlobalKey _doerKey = GlobalKey();
  double? _doerH;

  double get _w => widget.bredde;
  double get _h => widget.hoyde;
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
    _vurderSignal();
    if (_s.courier?.vehicleKind != old.snap.courier?.vehicleKind) unawaited(_lastBilder());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // One ticker, none when hidden (plan Step 12).
    _synlig = state == AppLifecycleState.resumed;
    if (_synlig && !_ticker.isActive) {
      _ticker.start();
    } else if (!_synlig && _ticker.isActive) {
      _ticker.stop();
    }
  }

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
    setState(() {
      _b
        ..clear()
        ..addAll(ut);
      _butikkBilde = butikk;
    });
  }

  Future<void> _boksTekster(String l1, String l2) async {
    final key = '$l1|$l2';
    if (key == _boksTekst) return;
    _boksTekst = key;
    final b = await SpLiveBilder.boks(l1, l2);
    if (mounted && _boksTekst == key) _boksBilde = b;
  }

  Future<void> _brikkeTekstFor(String tekst) async {
    if (tekst == _brikkeTekst) return;
    _brikkeTekst = tekst;
    final b = await SpLiveBilder.brikke(tekst);
    if (mounted && _brikkeTekst == tekst) _brikkeBilde = b;
  }

  // ── the camera's window ───────────────────────────────────────────────────────────────────────────────────────

  /// The map's padding (MSA §7.4): Google's logo 12 dp from the left, 2 dp above the sheet, or 13 dp above the door
  /// card. The camera's target is the padded area's centre, so [_vindu] and [_kameraFor] correct for it.
  EdgeInsets get _pad {
    final bunn = widget.dekk + 2 + (_doerKort && _doerH != null ? _doerH! + 12 + 13 - 2 : 0);
    return EdgeInsets.only(left: 6, bottom: bunn.clamp(0, _h - 40));
  }

  (double, double) get _padMidt {
    final p = _pad;
    return (p.left + (_w - p.left - p.right) / 2, p.top + (_h - p.top - p.bottom) / 2);
  }

  /// The window as the camera has it (north up, flat).
  SpVindu? get vindu {
    final c = _cam ?? _startKamera;
    if (c == null) return null;
    final v0 = SpVindu(lat: c.target.latitude, lng: c.target.longitude, zoom: c.zoom, bredde: _w, hoyde: _h);
    final (cx, cy) = _padMidt;
    final m = v0.tilVerden((_w - cx, _h - cy));
    return SpVindu(lat: m.$1, lng: m.$2, zoom: c.zoom, bredde: _w, hoyde: _h);
  }

  /// A frame (window-centre target) as the map's camera (padded-centre target).
  CameraPosition _kameraFor(KameraMaal m) {
    final v = SpVindu(lat: m.lat, lng: m.lng, zoom: m.zoom, bredde: _w, hoyde: _h);
    final t = v.tilVerden(_padMidt);
    return CameraPosition(target: LatLng(t.$1, t.$2), zoom: m.zoom);
  }

  FriFelt get _felt => FriFelt.maal(
    bredde: _w,
    hoyde: _h,
    dekk: widget.dekk,
    toppBrikker: [?widget.budBrikke],
    doerKortH: _doerKort ? _doerH : null,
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

  // ── the frame ─────────────────────────────────────────────────────────────────────────────────────────────────

  /// Ægil is drawn: live mode, the order on the way or at the door, and a route or a position.
  bool get _aegilVis => !_status && (_l.paaVei || _vedDora) && (_m.rute != null || _posSeq >= 0);

  void _tick(Duration e) {
    _t = e.inMicroseconds / 1e6;
    final f = _m.step(widget.naa());
    _f = f;
    // ≥ 30 fps while he moves, 10 fps standing (plan Step 12).
    final rytme = f.inMotion || _hvileT != null && _t - _hvileT! < 2 || _brikkeNaa != _brikkeTil ? 1 / 30 : 1 / 10;
    if (_tegnet >= 0 && _t - _tegnet < rytme - .004) return;
    final dt = _tegnet < 0 ? 1 / 30 : (_t - _tegnet).clamp(0.0, .25);
    _tegnet = _t;
    _ramme(f, dt);
  }

  void _ramme(MotionFrame f, double dt) {
    final v = vindu;
    final hjem = _hjem;
    if (v == null || hjem == null) return;
    final now = widget.naa();
    final markers = <Marker>{};
    final linjer = <Polyline>{};
    final sirkler = <Circle>{};

    // Route and pins fade when the route is shorter than 12–18 dp on the screen (world zoom, MSA §11.1).
    final rute = _m.rute;
    final ruteDp = rute == null ? 999.0 : rute.lengde / v.meterPerDp;
    final ruteA = ((ruteDp - 12) / 6).clamp(0.0, 1.0);

    final hs = v.tilSkjerm(hjem);
    _spiss = Offset(hs.$1, hs.$2);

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
      );
      // Appear: fade in at the store over 400 ms, 0.5 s after pickup. Old: 50 %.
      final fra = _s.times.pickedUpAt;
      final inn = fra == null ? 1.0 : ((now.difference(fra).inMilliseconds / 1000 - .5) / .4).clamp(0.0, 1.0);
      final a = (inn * f.alpha * (f.stale || _l.gammel ? .5 : 1) * math.max(ruteA, _vedDora ? 1 : 0)).clamp(0.0, 1.0);
      final pos = LatLng(aegilGeo!.$1, aegilGeo.$2);
      final venstre = _pose.venstre;
      final rot = (venstre ? 1 : -1) * (_pose.lean + _pose.sving);
      final fig = _b[venstre ? 'aegilV' : 'aegilH'];
      final sk0 = _b['skygge'];
      final ki = _b['kile'];
      if (sk0 != null) markers.add(_mk('skygge', pos, sk0, a: a, z: 40));
      if (ki != null && b != null) {
        final ka = AegilPositur.kile(f.igjenM, framme: f.arrived || _vedDora) * a;
        final r = b * math.pi / 180;
        final kp = v.tilVerden((sk.$1 + SpLiveTokens.kileForan * math.sin(r), sk.$2 - SpLiveTokens.kileForan * math.cos(r)));
        if (ka > .01) markers.add(_mk('kile', LatLng(kp.$1, kp.$2), ki, a: ka, z: 41, rot: b - 90));
      }
      if (fig != null) markers.add(_mk('aegil', pos, fig, a: a, z: 42, rot: rot, dy: _pose.hopp));
      final li = _b[venstre ? 'linjerV' : 'linjerH'];
      if (li != null && _pose.linjer > .01 && !f.stale) markers.add(_mk('linjer', pos, li, a: a * _pose.linjer, z: 43, rot: rot, dy: _pose.hopp));
    }

    // ── The route: behind and ahead, split at his point (updated when he has moved 10 m, every frame in the swing-in).
    if (rute != null && ruteA > 0) {
      final s = _aegilVis ? f.s.clamp(0.0, rute.lengde) : 0.0;
      final punkt = aegilGeo ?? rute.punktVed(s) ?? rute.punkter.first;
      final flytt = _delS == null || (s - _delS!).abs() >= 10 || vedHuset > 0 || _delPunkt != punkt && f.offRoute;
      if (flytt || _linjer.isEmpty) {
        _delS = s;
        _delPunkt = punkt;
        final bak = [...rute.del(0, s), punkt];
        final foran = [punkt, ...rute.del(s, rute.lengde)];
        linjer.addAll([
          if (_aegilVis && bak.length > 1) _pl('bak', bak, SpLiveTokens.glodBak, SpLiveTokens.ruteBak, ruteA, 1),
          _pl('halo', foran, SpLiveTokens.glodHalo, SpLiveTokens.ruteHalo, ruteA, 2),
          _pl('foran', foran, SpLiveTokens.glod, SpLiveTokens.ruteForan, ruteA, 3),
        ]);
      } else {
        linjer.addAll(_linjer);
      }
    }

    // ── The home ring (32 dp, 2 dp mint, scale .5 → 1.6, opacity .75 → 0 over 3.2 s; updated 10 × a second).
    if (!_vedDora && ruteA > 0) {
      if (_t - _ringOppdatert >= .1 || _sirkler.isEmpty) {
        _ringOppdatert = _t;
        final u = (_t % 3.2) / 3.2;
        final skala = .5 + 1.1 * Curves.easeOut.transform(u);
        final op = u < .7 ? .75 - (.75 - .18) * (u / .7) : .18 * (1 - (u - .7) / .3);
        sirkler.add(Circle(
          circleId: const CircleId('ring'),
          center: LatLng(hjem.$1, hjem.$2),
          radius: 16 * skala * v.meterPerDp,
          strokeWidth: 2,
          strokeColor: SpLiveTokens.mint.withValues(alpha: (op * ruteA).clamp(0.0, 1.0)),
          fillColor: Colors.transparent,
          zIndex: 1,
        ));
      } else {
        sirkler.addAll(_sirkler);
      }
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

    // ── The box (MSA §7.1): not at the door, not before Ægil shows, not old.
    BoksPlass? boksPlass;
    final visBoks = _aegilVis && !_vedDora && !f.stale && !_l.gammel && aegilSkjerm != null && ruteA > 0;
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
          dekk: widget.dekk,
          budBrikke: widget.budBrikke,
          knapp: _knappRekt,
          hjem: hs,
          butikk: bu == null ? null : v.tilSkjerm(bu),
          foran: foran,
        ),
        t: _t,
        dt: dt,
        skalVises: visBoks,
      );
      final maalA = boksPlass.synlig ? 1.0 : 0.0;
      _boksA += (maalA - _boksA) * math.min(1.0, dt / .16 * 2.2);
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
          ?widget.budBrikke,
          ?_knappRekt,
          if (bu != null) () {
            final p = v.tilSkjerm(bu);
            return (p.$1 - 40.0, p.$2 - 40.0, p.$1 + 16.0, p.$2 + 6.0);
          }(),
          (hs.$1 - 17, hs.$2 - 41, hs.$1 + 17, hs.$2),
        ];
        final ruteSk = rute == null ? <(double, double)>[] : [for (var d = 0.0; d <= rute.lengde; d += 6 * v.meterPerDp) v.tilSkjerm(rute.punktVed(d)!)];
        final off = _brikke.oppdater(
          BrikkeScene(hx: hs.$1, hy: hs.$2, bredde: str.width, hoyde: str.height, vinduB: _w, vinduH: _h, dekk: widget.dekk + (_doerKort ? (_doerH ?? 0) + 12 : 0), hindringer: hind, rute: ruteSk),
          t: _t,
        );
        final til = Offset(off.$1, off.$2);
        if (_brikkeTil != til) {
          _brikkeFra = _brikkeNaa ?? til;
          _brikkeTil = til;
          _brikkeT0 = _t;
        }
      }
      final u = ((_t - _brikkeT0) / .3).clamp(0.0, 1.0);
      final e = const Cubic(.2, .9, .3, 1).transform(u);
      _brikkeNaa = _brikkeTil == null ? null : Offset.lerp(_brikkeFra, _brikkeTil, e);
      final bi = _brikkeBilde;
      final o = _brikkeNaa;
      if (bi != null && o != null) {
        final g = v.tilVerden((hs.$1 + o.dx, hs.$2 + o.dy));
        markers.add(_mk('brikke', LatLng(g.$1, g.$2), bi, a: math.max(ruteA, _vedDora ? 1 : 0), z: 21));
      }
    }

    // ── The camera (MSA §8.3): judged 2–3 × a second and on every change.
    if (_t - _vurdert >= .4 || _vurdert < 0) {
      _vurdert = _t;
      _vurderKamera();
    }

    final skala = SpSkala.forMeterPerDp(v.meterPerDp);
    setState(() {
      _markers = markers;
      _linjer = linjer;
      _sirkler = sirkler;
      _skala = skala;
    });
  }

  Marker _mk(String id, LatLng p, SpBilde b, {double a = 1, int z = 0, double rot = 0, double dy = 0}) => Marker(
    markerId: MarkerId(id),
    position: p,
    icon: b.bilde,
    anchor: b.anker(dy: dy),
    alpha: a.clamp(0.0, 1.0),
    rotation: rot,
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

  double get _knappBunn => 12 + widget.dekk + (_doerKort && _doerH != null ? _doerH! + 10 : 0);

  void _vurderKamera() {
    final ctl = _ctl;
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

  // ── touch ─────────────────────────────────────────────────────────────────────────────────────────────────────

  void _ned(PointerDownEvent e) {
    _pekere[e.pointer] = e.localPosition;
    final naa = _t;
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
    if (_pekere.length >= 2 || _folger.erDrag(d.dx, d.dy)) _rort();
  }

  void _opp(PointerEvent e) => _pekere.remove(e.pointer);

  void _rort() {
    if (_folger.beroring(_t)) setState(() {});
  }

  void sentrer() {
    _folger.sentrer();
    widget.onHendelse?.call('tracking_recenter', {'order_id': _s.orderId});
    _vurdert = -1;
    setState(() {});
  }

  // ── build ─────────────────────────────────────────────────────────────────────────────────────────────────────

  @visibleForTesting
  Set<Marker> get markers => _markers;
  @visibleForTesting
  Set<Polyline> get linjer => _linjer;
  @visibleForTesting
  KameraFolger get folger => _folger;
  @visibleForTesting
  MotionFrame? get ramme => _f;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ro = _doerKey.currentContext?.findRenderObject();
      final h = ro is RenderBox && ro.hasSize ? ro.size.height : null;
      if (mounted && h != _doerH && (h == null || (h - (_doerH ?? -99)).abs() > .5)) setState(() => _doerH = h);
    });
    final visSentrer = _folger.visSentrer;
    final knappBunn = _knappBunn;
    final logoBunn = 7 + widget.dekk + 2 + (_doerKort && _doerH != null ? _doerH! + 12 + 13 - 9 : 0);
    final doerForm = !_doerKort
        ? null
        : _s.customerReply?.kind == 'coming_down'
        ? SpDoerForm.svart
        : _l.langtUnna
        ? SpDoerForm.langtUnna
        : SpDoerForm.her;

    return SizedBox(
      width: _w,
      height: _h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1–5: the map and its markers.
          Positioned.fill(
            child: ExcludeSemantics(
              child: Listener(
                onPointerDown: _ned,
                onPointerMove: _flytt,
                onPointerUp: _opp,
                onPointerCancel: _opp,
                child: AeKart.aktiv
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
                        minMaxZoomPreference: MinMaxZoomPreference(_kp.mapMinZoom, 20),
                        gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
                        onMapCreated: (c) => _ctl = c,
                        onCameraMove: (c) => _cam = c,
                      )
                    : const ColoredBox(key: Key('sp-live-kart-test'), color: SpLiveTokens.kortBg),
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
                onTap: widget.onFullskjerm!,
                child: spIkon('M14 4h6v6 M20 4l-6 6 M10 20H4v-6 M4 20l6-6', size: 20, width: 2.2),
              ),
            ),
          // The door card (Step 17; its button Step 18).
          if (doerForm != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12 + widget.dekk,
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
          // The card's inner rim: inset 0 0 0 1 rgba(255,255,255,.28), inset 0 0 34 rgba(10,24,30,.35).
          Positioned.fill(
            child: IgnorePointer(
              child: CssBox(
                radius: BorderRadius.circular(SpLiveTokens.kortRadius),
                shadows: [CssShadow.inset(0, 0, 0, 1, rgba(255, 255, 255, .28)), CssShadow.inset(0, 0, 34, 0, rgba(10, 24, 30, .35))],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The map buttons (§3.2): 42 × 42 (touch 48), radius 15, `rgba(10,32,42,.78)→rgba(6,22,30,.9)`, the top highlight,
/// the 1 dp ring, `0 3 0 rgba(4,18,26,.45)` and `0 12 18 −10 rgba(3,14,20,.9)`.
class _Knapp extends StatelessWidget {
  const _Knapp({super.key, required this.semantikk, required this.onTap, required this.child});

  final String semantikk;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semantikk,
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
