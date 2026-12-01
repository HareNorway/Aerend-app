import 'dart:math' as math;

import 'sp_rute.dart';

/// Live tracking plan Step 12 (LT3) — the motion model (v1.1 §7, MSA §5.2, §6).
///
/// The app keeps two numbers for Ægil: where he is drawn along the route ([TrackingMotion.sDraw], metres from the
/// route's start — the server's `s_m`) and how fast he goes ([TrackingMotion.vDraw], m/s). Both follow the newest
/// position message by the rules below. Pure Dart, no Flutter: the integration runs in fixed steps on a grid anchored
/// to the clock (not to frames), and a message first brings the model up to the moment it arrived, so two phones
/// given the same messages at the same times compute the same place (v1.1 §7 «a function of time alone»).
///
/// Every number is a policy from the snapshot's `config` ([MotionParams.fromConfig]); the few the specs fix in prose
/// and the contract does not carry (the 4 % / 12 % of cruise, the trail's 3× for 3 s, the 300 m fade, the 1 s glide
/// back, the arrival's metres ÷ 40 clamped 0.6–2 s) are fields of [MotionParams] with the specs' values.
class MotionParams {
  const MotionParams({
    this.maxExtrapolateS = 8,
    this.maxExtrapolateApproachS = 6,
    this.catchupGain = 1.5,
    this.topSpeedX = 5,
    this.tauUpS = .2,
    this.tauDownS = .3,
    this.brakeS = 1.2,
    this.aheadBackM = 40,
    this.arrivalFarM = 150,
    this.staleAfterS = 20,
    this.lostAfterS = 120,
    this.standPct = .04,
    this.inMotionPct = .12,
    this.trailX = 3,
    this.trailMaxS = 3,
    this.fadeGapM = 300,
    this.fadeS = .3,
    this.glideBackS = 1,
    this.arrivalMPerS = 40,
    this.arrivalMinS = .6,
    this.arrivalMaxS = 2,
    this.cruiseFallbackMps = 4,
    this.stepHz = 60,
    this.maxCatchUpS = 10,
  });

  /// `tracking.max_extrapolate_s` (MSA §17.4: 8; v1.1 had 10) and `tracking.max_extrapolate_approach_s` (6).
  final double maxExtrapolateS, maxExtrapolateApproachS;

  /// `tracking.catchup_gain`: aimed speed = courier speed + gain × gap.
  final double catchupGain;

  /// `tracking.top_speed_x`: top speed = this × cruise.
  final double topSpeedX;

  /// `tracking.tau_up_s` / `tracking.tau_down_s`: the speed's time constants towards a higher / lower aim.
  final double tauUpS, tauDownS;

  /// `tracking.brake_s`: braking into the route's end, a = cruise ÷ brake_s, v ≤ √(2·a·left).
  final double brakeS;

  /// `tracking.ahead_back_m`: more than this ahead of the truth, Ægil glides back over [glideBackS] (v1.1 §7).
  final double aheadBackM;

  /// `tracking.arrival_far_m`: an arrival within this of the pin glides him to it (M9); further, he stays.
  final double arrivalFarM;

  /// `tracking.stale_after_s` / `tracking.lost_after_s` (v1.1 §8.5, MSA §4).
  final double staleAfterS, lostAfterS;

  /// Standing: aim 0 and speed under this share of cruise → 0 (MSA §5.2). «In motion»: over [inMotionPct] of cruise.
  final double standPct, inMotionPct;

  /// A gap with a trail plays at up to [trailX] × the trail's speed, for at most [trailMaxS] (v1.1 §7).
  final double trailX, trailMaxS;

  /// A gap over [fadeGapM] without a trail: fade out and in at the new place, [fadeS] in all (v1.1 §7).
  final double fadeGapM, fadeS;

  /// The one backwards move (v1.1 §7).
  final double glideBackS;

  /// M9: the glide to the pin takes clamp(left ÷ [arrivalMPerS], [arrivalMinS], [arrivalMaxS]) s, easing out.
  final double arrivalMPerS, arrivalMinS, arrivalMaxS;

  /// Cruise before a route has told its own (route.distance_m ÷ route.duration_s).
  final double cruiseFallbackMps;

  /// The integration grid (steps per second) and how far behind the clock the model may fall before it is set to
  /// the truth instead of stepped (an app back from the background).
  final double stepHz, maxCatchUpS;

  /// The snapshot's `config` (CONTRACT §5), the plan §6.1 defaults where a key is missing.
  factory MotionParams.fromConfig(Map<String, dynamic>? config) {
    const d = MotionParams();
    double v(String key, double fallback) {
      final x = config?[key];
      return x is num && x.isFinite ? x.toDouble() : (x is String ? double.tryParse(x) ?? fallback : fallback);
    }

    return MotionParams(
      maxExtrapolateS: v('max_extrapolate_s', d.maxExtrapolateS),
      maxExtrapolateApproachS: v('max_extrapolate_approach_s', d.maxExtrapolateApproachS),
      catchupGain: v('catchup_gain', d.catchupGain),
      topSpeedX: v('top_speed_x', d.topSpeedX),
      tauUpS: v('tau_up_s', d.tauUpS),
      tauDownS: v('tau_down_s', d.tauDownS),
      brakeS: v('brake_s', d.brakeS),
      aheadBackM: v('ahead_back_m', d.aheadBackM),
      arrivalFarM: v('arrival_far_m', d.arrivalFarM),
      staleAfterS: v('stale_after_s', d.staleAfterS),
      lostAfterS: v('lost_after_s', d.lostAfterS),
    );
  }
}

/// One earlier fix of a multi-fix upload (`trail[]`, v1.1 §6.3).
class MotionSpor {
  const MotionSpor({required this.fixTs, this.sM, this.lat, this.lng});

  final DateTime fixTs;
  final double? sM, lat, lng;

  static MotionSpor? fraJson(Object? j) {
    if (j is! Map) return null;
    final ts = DateTime.tryParse('${j['fix_ts'] ?? ''}');
    if (ts == null) return null;
    return MotionSpor(fixTs: ts, sM: (j['s_m'] as num?)?.toDouble(), lat: (j['lat'] as num?)?.toDouble(), lng: (j['lng'] as num?)?.toDouble());
  }
}

/// The position message (`tracking.position`, CONTRACT §2) as the model reads it.
class MotionPos {
  const MotionPos({
    required this.fixTs,
    this.sM,
    this.speedMps,
    this.moving,
    this.routeV,
    this.offRoute = false,
    this.trail = const [],
    this.lat,
    this.lng,
    this.posSeq,
  });

  final DateTime fixTs;
  final double? sM, speedMps, lat, lng;
  final bool? moving;
  final int? routeV, posSeq;
  final bool offRoute;
  final List<MotionSpor> trail;

  static MotionPos? fraJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    final ts = DateTime.tryParse('${j['fix_ts'] ?? ''}');
    if (ts == null) return null;
    final trail = j['trail'];
    return MotionPos(
      fixTs: ts,
      sM: (j['s_m'] as num?)?.toDouble(),
      speedMps: (j['speed_mps'] as num?)?.toDouble(),
      moving: j['moving'] is bool ? j['moving'] as bool : null,
      routeV: (j['route_v'] as num?)?.toInt(),
      offRoute: j['off_route'] == true,
      trail: trail is List ? [for (final t in trail) ?MotionSpor.fraJson(t)] : const [],
      lat: (j['lat'] as num?)?.toDouble(),
      lng: (j['lng'] as num?)?.toDouble(),
      posSeq: (j['pos_seq'] as num?)?.toInt(),
    );
  }
}

/// What a frame draws.
class MotionFrame {
  const MotionFrame({
    required this.s,
    required this.v,
    required this.cruise,
    required this.inMotion,
    required this.stale,
    required this.lost,
    required this.alpha,
    required this.offRoute,
    required this.arrived,
    this.punkt,
    this.retning,
    this.igjenM,
  });

  /// Metres along the route (or along the straight off-route line while [offRoute]).
  final double s;

  /// Drawn speed, m/s.
  final double v;

  /// Cruise speed, m/s (route.distance_m ÷ route.duration_s).
  final double cruise;

  /// «In motion» (MSA §5.2): v > 12 % of cruise and the position is not old. Decides lines, lean and bobbing.
  final bool inMotion;

  /// No position for `stale_after_s` / `lost_after_s` (MSA §4).
  final bool stale, lost;

  /// 1 normally; the fade of a jump (gap > 300 m without a trail, or a trail that cannot be played in 3 s).
  final double alpha;

  final bool offRoute;

  /// At rest at the route's end after an arrival (the glide of M9 has finished, or there was none to make).
  final bool arrived;

  /// Where to draw him (lat, lng) and the route's direction there (degrees from north). Null without a route or a
  /// position.
  final (double, double)? punkt;
  final double? retning;

  /// Metres left to the route's end from the drawn point.
  final double? igjenM;
}

/// The model. Feed it [onRoute], [onPosition], [arrive]; read [step] once per frame.
class TrackingMotion {
  TrackingMotion({MotionParams? params}) : p = params ?? const MotionParams();

  MotionParams p;

  /// Bud is in APPROACH (the last 300 m): the shorter running-on limit (M8).
  bool approach = false;

  /// The drawn place and speed.
  double sDraw = 0, vDraw = 0;

  SpRute? _rute;
  int? _ruteV;
  double _cruise = 0;

  // The newest truth: s at fix time, the courier's speed, the fix time (s since epoch).
  bool _harSannhet = false;
  double _s0 = 0, _v0 = 0, _t0 = 0;
  double? _forrigeS, _forrigeT;
  bool _harTegnet = false;

  // Off route: a straight segment from where he was drawn to the raw position.
  (double, double)? _avA, _avB;
  bool _avRute = false;

  // The grid clock (s since epoch) the state is integrated to.
  double? _t;

  // Trail playback until this time, at most this speed.
  double? _sporTil;
  double _sporV = 0;

  // A fade: started at, and the jump made halfway.
  double? _fadeT0;
  bool _fadeHoppet = false;
  double? _fadeTilS;

  // The glide back (more than ahead_back_m ahead of the truth).
  double? _bakT0, _bakFra;

  // The arrival (M9).
  bool _framme = false, _glirInn = false;
  double? _innT0, _innFra, _innVarighet;

  double? _sisteFix;

  SpRute? get rute => _rute;
  int? get ruteV => _ruteV;
  double get cruise => _cruise > 0 ? _cruise : p.cruiseFallbackMps;
  double get _tot => _avRute ? SpRute.meterMellom(_avA!, _avB!) : (_rute?.lengde ?? 0);

  static double _sek(DateTime t) => t.microsecondsSinceEpoch / 1e6;

  /// A route (at pickup, or `route.v + 1` after a reroute). [distanceM] / [durationS] are the route's own estimate;
  /// cruise is their ratio. On a new version Ægil keeps his place: he is put on the new line where it passes nearest
  /// the point he is drawn at (the caller fades the old line to the new, v1.1 §7).
  void onRoute(SpRute rute, {double? distanceM, double? durationS, int? v}) {
    final fra = _harTegnet ? _punktNaa() : null;
    final sann = _avRute ? _avB : _sannPunkt;
    final ny = _rute == null || v == null || _ruteV == null || v != _ruteV;
    _rute = rute;
    _ruteV = v;
    _cruise = (distanceM != null && durationS != null && durationS > 0 && distanceM > 0) ? distanceM / durationS : 0;
    if (ny && fra != null) {
      sDraw = rute.naermesteS(fra);
      _avRute = false;
      _avA = _avB = null;
      if (_harSannhet) {
        // The truth was measured on the old line: re-measure it on the new one from its own place, or — without
        // one — so that the assumed position now is where he is drawn (no jump either way).
        if (sann != null) {
          _s0 = rute.naermesteS(sann);
        } else {
          final age = math.max(0.0, (_t ?? _t0) - _t0);
          _s0 = math.max(0.0, sDraw - _v0 * math.min(age, _cap));
        }
        _forrigeS = null;
        _forrigeT = null;
      }
    }
  }

  (double, double)? _sannPunkt;

  /// A position message, applied at [at] (the clock the caller steps with — the server-corrected time). The model is
  /// first brought up to [at], so the result does not depend on when frames were drawn.
  void onPosition(MotionPos m, {required DateTime at}) {
    final now = _sek(at);
    _advance(now);
    if (_framme) return; // v1.1 §7: at arrived_customer no more positions are drawn.
    final tFix = _sek(m.fixTs);
    if (_harSannhet && tFix < _t0) return; // older than the newest: the server filters these too.
    _sisteFix = tFix;
    _sannPunkt = m.lat != null && m.lng != null ? (m.lat!, m.lng!) : null;

    // Off route (or no s on this line): a straight line between raw positions (v1.1 §7).
    double? s = m.sM;
    final rute = _rute;
    if (s != null && m.routeV != null && _ruteV != null && m.routeV != _ruteV) {
      s = (m.lat != null && m.lng != null && rute != null) ? rute.naermesteS((m.lat!, m.lng!)) : null;
    }
    if ((m.offRoute || s == null) && m.lat != null && m.lng != null) {
      final a = _harTegnet ? _punktNaa() : (m.lat!, m.lng!);
      if (a != null) {
        _avRute = true;
        _avA = a;
        _avB = (m.lat!, m.lng!);
        final l = SpRute.meterMellom(_avA!, _avB!);
        sDraw = 0;
        _s0 = l;
        _v0 = 0;
        _t0 = tFix;
        _harSannhet = true;
        _harTegnet = true;
        _sporTil = null;
        _bakT0 = null;
        return;
      }
    }
    if (s == null) return;
    if (_avRute && rute != null) {
      // Back on the route: continue from where the straight line left him.
      final q = _punktNaa();
      _avRute = false;
      _avA = _avB = null;
      if (q != null) sDraw = rute.naermesteS(q);
    }

    // The courier's speed: the message's, else the running average between matched points; 0 when standing.
    double v;
    if (m.moving == false) {
      v = 0;
    } else if (m.speedMps != null) {
      v = math.max(0, m.speedMps!);
    } else if (_forrigeS != null && _forrigeT != null && tFix > _forrigeT!) {
      v = math.max(0, (s - _forrigeS!) / (tFix - _forrigeT!));
    } else {
      v = 0;
    }
    _forrigeS = s;
    _forrigeT = tFix;
    _s0 = s;
    _v0 = v;
    _t0 = tFix;
    final forste = !_harSannhet;
    _harSannhet = true;

    final pred = _pred(now);
    if (forste || !_harTegnet) {
      // v1.1 §6.1: opened mid-ride, he is drawn where the courier is now and moves at once.
      sDraw = pred;
      vDraw = _vF(now);
      _harTegnet = true;
      return;
    }

    final gap = pred - sDraw;
    if (m.trail.isNotEmpty && gap > 0) {
      // A gap with a trail: play it at up to 3× the trail's speed for at most 3 s; what does not fit is skipped under
      // a fade first (v1.1 §7, «it plays the trail … for at most 3 s»).
      final eldste = m.trail.first;
      double fart = cruise;
      if (eldste.sM != null) {
        final dt = tFix - _sek(eldste.fixTs);
        if (dt > .5) fart = math.max(.5, (s - eldste.sM!) / dt);
      }
      _sporV = p.trailX * math.max(fart, v);
      _sporTil = now + p.trailMaxS;
      // What 3 s at that speed can close while the courier moves on at v (less the fade's half and the speed's
      // pick-up time); the rest is skipped under the fade.
      final rekker = math.max(0.0, (_sporV - _vF(now)) * (p.trailMaxS - p.fadeS / 2 - p.tauUpS));
      if (gap > rekker + 1) _startFade(now, tilS: pred - rekker);
    } else if (m.trail.isEmpty && gap > p.fadeGapM) {
      _startFade(now);
    }
  }

  /// `arrived_customer` (M9): within `arrival_far_m` of the pin ([distanceM] from the snapshot's `arrival`) he glides
  /// along the route to its end in clamp(left ÷ 40, 0.6, 2) s, easing out; further away he stays where he is.
  void arrive({double? distanceM, required DateTime at}) {
    final now = _sek(at);
    _advance(now);
    if (_framme) return;
    _framme = true;
    _sporTil = null;
    _bakT0 = null;
    _fadeT0 = null;
    final naer = distanceM == null || distanceM <= p.arrivalFarM;
    if (naer && !_avRute && _rute != null) {
      final igjen = math.max(0.0, _tot - sDraw);
      _glirInn = true;
      _innT0 = now;
      _innFra = sDraw;
      _innVarighet = (igjen / p.arrivalMPerS).clamp(p.arrivalMinS, p.arrivalMaxS);
    } else {
      _glirInn = false;
    }
  }

  /// A withdrawn arrival («Angre» in Bud): he follows the positions again.
  void unarrive() {
    _framme = false;
    _glirInn = false;
    _innT0 = null;
  }

  bool get framme => _framme;

  /// Seconds since the newest fix, at [now].
  double? alder(DateTime now) => _sisteFix == null ? null : _sek(now) - _sisteFix!;

  /// The model at [now]: integrated to the grid step at or before it.
  MotionFrame step(DateTime now) {
    final t = _sek(now);
    _advance(t);
    final a = alder(now);
    final stale = !_framme && a != null && a > p.staleAfterS;
    final lost = !_framme && a != null && a > p.lostAfterS;
    final q = _punktNaa();
    final ret = _retningNaa();
    final ferdigInn = _framme && (!_glirInn || _tot - sDraw < .05 || (_innT0 != null && _t != null && _t! - _innT0! >= (_innVarighet ?? 0) - 1e-6));
    return MotionFrame(
      s: sDraw,
      v: vDraw,
      cruise: cruise,
      inMotion: !stale && vDraw > p.inMotionPct * cruise,
      stale: stale,
      lost: lost,
      alpha: _alpha(),
      offRoute: _avRute,
      arrived: ferdigInn,
      punkt: q,
      retning: ret,
      igjenM: _avRute ? null : (_rute == null ? null : math.max(0, _tot - sDraw)),
    );
  }

  // ── the truth ─────────────────────────────────────────────────────────

  double get _cap => approach ? p.maxExtrapolateApproachS : p.maxExtrapolateS;

  /// Where the courier is assumed to be now: s + speed × age, the age counted up to the limit (M8).
  double _pred(double now) {
    if (!_harSannhet) return sDraw;
    final age = math.max(0.0, now - _t0);
    return math.min(_tot, _s0 + _v0 * math.min(age, _cap));
  }

  double _vF(double now) => (now - _t0) < _cap ? _v0 : 0;

  // ── integration ───────────────────────────────────────────────────────

  void _advance(double now) {
    final h = 1 / p.stepHz;
    final grid = (now / h).floorToDouble() * h;
    final t = _t;
    if (t == null) {
      _t = grid;
      return;
    }
    if (grid <= t) return;
    if (grid - t > p.maxCatchUpS && !_glirInn) {
      // Back from the background: no point stepping minutes of motion — draw the truth.
      if (_harSannhet && !_framme) {
        sDraw = _pred(grid);
        vDraw = _vF(grid);
      }
      _sporTil = null;
      _bakT0 = null;
      _fadeT0 = null;
      _t = grid;
      return;
    }
    var tt = t;
    while (tt + h <= grid + 1e-9) {
      tt += h;
      _integrer(h, tt);
    }
    _t = grid;
  }

  void _integrer(double h, double now) {
    if (!_harTegnet) return;
    final tot = _tot;
    final c = cruise;

    // The arrival glide (M9).
    if (_framme) {
      if (_glirInn && _innT0 != null) {
        final u = ((now - _innT0!) / _innVarighet!).clamp(0.0, 1.0);
        final e = 1 - math.pow(1 - u, 3).toDouble();
        final ny = _innFra! + (tot - _innFra!) * e;
        vDraw = u >= 1 ? 0 : math.max(0, (ny - sDraw) / h);
        sDraw = ny;
      } else {
        vDraw = math.max(0, vDraw - vDraw * math.min(1, h / p.tauDownS));
        if (vDraw < p.standPct * c) vDraw = 0;
        sDraw = math.min(tot, sDraw + vDraw * h);
      }
      return;
    }
    if (!_harSannhet) return;

    // A fade: the jump happens halfway, at the then-truth.
    if (_fadeT0 != null) {
      final u = (now - _fadeT0!) / p.fadeS;
      if (!_fadeHoppet && u >= .5) {
        _fadeHoppet = true;
        sDraw = _fadeTilS ?? _pred(now);
        vDraw = _vF(now);
        _fadeTilS = null;
      }
      if (u >= 1) _fadeT0 = null;
    }

    final pred = _pred(now);
    final vF = _vF(now);

    // The one backwards move: more than ahead_back_m ahead, a glide back over 1 s.
    if (_bakT0 == null && sDraw - pred > p.aheadBackM) {
      _bakT0 = now;
      _bakFra = sDraw;
    }
    if (_bakT0 != null) {
      final u = ((now - _bakT0!) / p.glideBackS).clamp(0.0, 1.0);
      final e = u * u * (3 - 2 * u);
      sDraw = _bakFra! + (pred - _bakFra!) * e;
      vDraw = vF;
      if (u >= 1) _bakT0 = null;
      return;
    }

    final gap = pred - sDraw;
    final spor = _sporTil != null && now < _sporTil!;
    if (_sporTil != null && !spor) _sporTil = null;
    double maal;
    if (spor) {
      // Playing a trail: close the gap within what is left of the 3 s, never faster than 3× the trail.
      final rest = math.max(h, _sporTil! - now);
      maal = (vF + math.max(0.0, gap) / rest).clamp(0.0, _sporV);
    } else {
      final topp = p.topSpeedX * c;
      if (gap >= 0) {
        maal = math.min(topp, math.max(0.0, vF + p.catchupGain * gap));
      } else {
        // Ahead of the truth: slower, but not below a third of the courier's speed, and never backwards.
        maal = math.min(topp, math.max(vF / 3, vF + p.catchupGain * gap));
      }
    }
    final tau = maal < vDraw ? p.tauDownS : p.tauUpS;
    vDraw += (maal - vDraw) * math.min(1.0, h / tau);
    if (maal == 0 && vDraw < p.standPct * c) vDraw = 0;
    // Braking into the end: v ≤ √(2·a·left), a = cruise ÷ brake_s.
    vDraw = math.min(vDraw, math.sqrt(2 * (c / p.brakeS) * math.max(0, tot - sDraw)));
    sDraw = math.min(tot, sDraw + vDraw * h);
    if (tot - sDraw < .01) {
      sDraw = tot;
      vDraw = 0;
    }
  }

  void _startFade(double now, {double? tilS}) {
    _fadeT0 = now;
    _fadeHoppet = false;
    _fadeTilS = tilS;
  }

  double _alpha() {
    if (_fadeT0 == null || _t == null) return 1;
    final u = ((_t! - _fadeT0!) / p.fadeS).clamp(0.0, 1.0);
    return u < .5 ? 1 - u * 2 : (u - .5) * 2;
  }

  (double, double)? _punktNaa() {
    if (_avRute) return SpRute.langs(_avA!, _avB!, sDraw);
    return _rute?.punktVed(sDraw);
  }

  double? _retningNaa() {
    if (_avRute) return SpRute.meterMellom(_avA!, _avB!) < .5 ? null : SpRute.peiling(_avA!, _avB!);
    return _rute?.retningVed(sDraw);
  }
}

/// Ægil's look on the spot (MSA §6.1–6.3, plan Step 13), from the frame and the vehicle — the numbers the marker's
/// anchor, rotation and alpha carry. Worked out every frame from his speed, not as fixed loops, so riding eases into
/// breathing without a jerk (the design's `lkRamme`).
enum Kjoretoy { sykkel, bil, fots }

class AegilPositur {
  AegilPositur();

  double _gA = 0, _gP = 0, _lean = -3.5, _linjer = 0;
  bool _venstre = true;

  /// Vertical offset of the figure (dp, negative = up): the bob, the breathing and the hop at the house.
  double hopp = 0;

  /// The sway (degrees) and the lean (0 upright in motion, −3.5 back with a foot down; 600 ms).
  double sving = 0;
  double get lean => _lean;

  /// Motion lines' alpha: none up to a quarter of cruise, full from 80 % (250 ms).
  double get linjer => _linjer;

  /// He faces left (the images' own way) or right (mirrored).
  bool get venstre => _venstre;

  /// One frame of [dt] seconds at clock [t] (seconds). [skjermDx] is the route direction's x-component on the screen
  /// (unit vector; north up, so sin of the bearing). [vedHuset] is the swing-in's share (0–1, [svingInn]); [ankomst]
  /// seconds since he came to rest at the house (null before).
  ///
  /// Heat review 2026-12-01 (the map passes these; the defaults are the design's every-frame look): [pust] false
  /// leaves out the breathing while he stands (0.9 dp, 0.8° over 3 s — it alone kept the marker changing for ever);
  /// [gange] false leaves out the ride's bob and the walk's sway too (the `lite` tier, a hot phone); [brat] true
  /// jumps the lean and the lines to their targets (no continuous animation: the `still` tier, reduced motion).
  void oppdater({
    required double dt,
    required double t,
    required MotionFrame f,
    required Kjoretoy kjoretoy,
    double? skjermDx,
    double vedHuset = 0,
    double? ankomst,
    bool reduserBevegelse = false,
    bool pust = true,
    bool gange = true,
    bool brat = false,
  }) {
    final c = f.cruise <= 0 ? 1.0 : f.cruise;
    final vr = f.stale ? 0.0 : math.min(1.0, f.v / c / .45);
    final aM = vr * vr * (3 - 2 * vr);
    _gA += (aM - _gA) * math.min(1.0, dt * 5);
    final periode = switch (kjoretoy) {
      Kjoretoy.bil => 1.1,
      Kjoretoy.fots => .5,
      Kjoretoy.sykkel => .55,
    };
    _gP += dt * (.55 + .45 * math.min(1.0, f.v / c)) / periode;
    final ph = _gP * 2 * math.pi, pu = t * 2 * math.pi / 3;
    double gy, gr;
    if (kjoretoy == Kjoretoy.fots) {
      gy = -5 * math.sin(ph).abs();
      gr = -2.5 * math.cos(ph);
    } else {
      gy = -(kjoretoy == Kjoretoy.bil ? 3.5 : 5) * (1 - math.cos(ph)) / 2;
      gr = 0;
    }
    final ga = gange ? _gA : 0.0, pa = pust ? 1 - _gA : 0.0;
    gy = gy * ga + pa * (-.9 * (1 - math.cos(pu)) / 2);
    gr = gr * ga + pa * (-.8 * math.sin(pu));
    if (ankomst != null && ankomst >= 0 && ankomst < .5 && !reduserBevegelse) {
      final u = ankomst / .5;
      gy -= 6 * math.sin(math.pi * u) * (1 - u * .3);
    }
    if (f.stale) {
      gy = 0;
      gr = 0;
    }
    hopp = gy;
    sving = gr;
    final leanMaal = f.inMotion ? 0.0 : -3.5;
    _lean += (leanMaal - _lean) * (brat ? 1.0 : math.min(1.0, dt / .2)); // ≈ 600 ms to settle (3 τ)
    final linjeMaal = f.inMotion ? ((f.v / c - .25) * 1.8).clamp(0.0, 1.0) : 0.0;
    _linjer += (linjeMaal - _linjer) * (brat ? 1.0 : math.min(1.0, dt / .083)); // ≈ 250 ms
    // Facing (MSA §6.1): only when the route has passed 12° beyond straight up or down (sin 12° ≈ 0.208); beside the
    // house he faces left while swinging in and turns to the house 220 ms after coming to rest.
    if (vedHuset > 0) {
      _venstre = !(ankomst != null && ankomst > .22);
    } else if (skjermDx != null) {
      if (skjermDx < -_snu) _venstre = true;
      if (skjermDx > _snu) _venstre = false;
    }
  }

  static final double _snu = math.sin(12 * math.pi / 180);

  /// The wedge's alpha (MSA §6.1): 95 %, fading out between 45 m and 5 m before the route's end; none at the door.
  static double kile(double? igjenM, {required bool framme}) {
    if (framme || igjenM == null) return 0;
    return .95 * ((igjenM - 5) / 40).clamp(0.0, 1.0);
  }

  /// The swing-in beside the house (MSA §6.3): in the last 60 dp of route on the screen he leaves the line, up to
  /// [svingDp] (`tracking.swing_in_dp`) left of the pin's tip and 3 dp below, eased; only at zoom 14 and closer.
  /// Returns (share 0–1, dx dp, dy dp) to add to his screen place.
  static (double, double, double) svingInn({required double igjenDp, required double zoom, required double svingDp}) {
    final z = ((zoom - 13.6) / .4).clamp(0.0, 1.0);
    final p0 = (1 - igjenDp / 60).clamp(0.0, 1.0) * z;
    final e = p0 * p0 * (3 - 2 * p0);
    return (p0, -svingDp * e, 3 * e);
  }
}
