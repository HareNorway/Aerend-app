import 'dart:math' as math;

/// Live Tracking Step 22 (MSA §11, v1.1 §8.8) — the globe's geometry, ported from the design's `gmKlodeGeo`: the
/// globe (radius 112 dp, centre +15/+40 from the window's centre — the design's 196/250 in its 362 × 420 card), Ægil
/// standing 42° up the rim over 74° N 16° E, the globe rolling under him only while he moves, the home pin on the
/// rim at 27° + 63° × min(1, left/3000 m) from him, and Bergen's place (the rain cloud). Pure Dart.
class KlodeGeo {
  const KlodeGeo({
    required this.cx,
    required this.cy,
    required this.r,
    required this.m,
    required this.bergen,
    required this.pin,
    required this.ax,
    required this.ay,
    required this.sa,
  });

  /// The centre and radius (dp, in the window).
  final double cx, cy, r;

  /// The rotation, row by row (the shader's uM0, uM1, uM2): a point n on the screen's sphere is the globe's g = n·M.
  final List<List<double>> m;

  /// Bergen on the screen's sphere (x right, y up, z towards the viewer).
  final List<double> bergen;

  /// The home pin's direction on the rim (x right, y up).
  final List<double> pin;

  /// Ægil's feet (dp).
  final double ax, ay;

  /// sin 42°.
  final double sa;

  static const double radius = 112, ader = 42, qLat = 74, qLon = 16;

  /// [psi]: how far the globe has rolled (degrees); [snu] 1 = he faces left (the design's `snu`), −1 right; [th] the
  /// pin's angle from him (degrees). [bredde]/[hoyde]: the window.
  factory KlodeGeo.for_({required double bredde, required double hoyde, double psi = -12, int snu = 1, double th = 90}) {
    final cx = 196 + (bredde - 362) / 2, cy = 250 + (hoyde - 420) / 2;
    const rad = math.pi / 180;
    final al = ader * rad, sa = math.sin(al), ca = math.cos(al);
    final tx = snu == 1 ? -1.0 : 1.0;
    final fi = qLat * rad - al, thq = -qLon * rad;
    final cf = math.cos(fi), sf = math.sin(fi), ct = math.cos(thq), st = math.sin(thq);
    // M0 = Rx(fi) · Ry(th): Q under Ægil, north up.
    final m0 = [
      [ct, 0.0, st],
      [sf * st, cf, -sf * ct],
      [-cf * st, sf, cf * ct],
    ];
    // Roll about A = P × T (P where he stands, T the way he rides): the ground goes back under him.
    final a = [0.0, ca * tx, -sa * tx];
    final w = -psi * rad, cw = math.cos(w), sw = math.sin(w), k = 1 - cw;
    final rr = [
      [cw + a[0] * a[0] * k, a[0] * a[1] * k - a[2] * sw, a[0] * a[2] * k + a[1] * sw],
      [a[1] * a[0] * k + a[2] * sw, cw + a[1] * a[1] * k, a[1] * a[2] * k - a[0] * sw],
      [a[2] * a[0] * k - a[1] * sw, a[2] * a[1] * k + a[0] * sw, cw + a[2] * a[2] * k],
    ];
    final m = [
      for (var i = 0; i < 3; i++) [for (var j = 0; j < 3; j++) rr[i][0] * m0[0][j] + rr[i][1] * m0[1][j] + rr[i][2] * m0[2][j]],
    ];
    const bl = 60.3925 * rad, bo = 5.3233 * rad;
    final gb = [math.cos(bl) * math.sin(bo), math.sin(bl), math.cos(bl) * math.cos(bo)];
    final b = [for (final row in m) row[0] * gb[0] + row[1] * gb[1] + row[2] * gb[2]];
    final t2 = th * rad;
    final pin = [tx * math.sin(t2), sa * math.cos(t2), ca * math.cos(t2)];
    return KlodeGeo(cx: cx, cy: cy, r: radius, m: m, bergen: b, pin: pin, ax: cx, ay: cy - radius * sa, sa: sa);
  }

  /// The pin's place on the screen (dp) and its rotation (radians, the design's atan2(x, y)).
  (double, double, double) pinSkjerm() => (cx + r * pin[0], cy - r * pin[1], math.atan2(pin[0], pin[1]));

  /// The pin's target angle (MSA §11.3): 27° + 63° × min(1, left/3000 m).
  static double pinVinkel(double igjenM) => 27 + 63 * math.min(1.0, math.max(0.0, igjenM) / 3000);
}

/// When the globe opens and closes (MSA §11.4–11.5, the design's `gmVedMin`, `gmKlodeApne`, `gmKlodeLukk`,
/// `gmApneSjekk`). Pure: the caller feeds the clock (seconds) and the facts.
class KlodeStyring {
  KlodeStyring({this.idleS = 8});

  /// `tracking.globe_idle_s`.
  double idleS;

  bool apen = false;
  String? kilde;
  double _rort = 0, _aapnet = 0;
  double? _minT, _minS;
  double _laas = 0;

  /// The opening (once per order): held until max(t0 + hold, stage change + 0.45 s).
  ({double t0, double hold})? apning;

  /// Touches are ignored this long after a close (s).
  bool laast(double t) => t < _laas;

  /// The camera's zoom against the floor (`tracking.map_min_zoom`), on every camera move. A new zoom-out at the floor
  /// opens it: ≥ 0.45 s after reaching it and 0.28 s after the previous zoom-out. Returns true when it opened.
  bool vedMin({required double t, required double zoom, required double minZoom, required bool zoomerUt, required bool kanApne}) {
    if (zoom > minZoom + .01) {
      if (zoom > minZoom + .6) _minT = _minS = null;
      return false;
    }
    if (!zoomerUt) return false;
    if (_minS != null && t - _minS! > .28 && t - _minT! > .45) {
      _minT = _minS = null;
      return kanApne && apne(t, 'zoom');
    }
    _minT ??= t;
    _minS = t;
    return false;
  }

  /// A new pinch out while the camera no longer zooms out: the map stands at its floor, so the globe opens — on the
  /// first such pinch (live map fix 2026-12-07; it took three: [vedMin] needs the floor learnt mid-pinch from a 200 ms
  /// stall, then a second gesture). [z0]: the camera's zoom when the second finger came down; [zoom]: now;
  /// [forhold]: the fingers' distance against their start. Past a 15 % squeeze the camera would have zoomed out
  /// ≥ 0.23 levels if it could; it moved less than 0.02 — the floor. Within [minZoom] + 3 only (Google's floor depends
  /// on the map view's size; higher is a camera that is simply not answering), and not in the 1.5 s after a close.
  bool knipUtVedGulv({required double t, required double z0, required double zoom, required double forhold, required double minZoom, required bool kanApne}) {
    if (apen || laast(t) || forhold > .85 || z0 > minZoom + 3 || zoom < z0 - .02) return false;
    return kanApne && apne(t, 'zoom');
  }

  bool apne(double t, String fra) {
    if (apen) return false;
    apen = true;
    kilde = fra;
    _rort = t;
    _aapnet = t;
    _minT = _minS = null;
    return true;
  }

  /// Closes, with the reason (`sentrer`, `tid`, `zoom`, `trykk`, `levering`, `apning`); touches locked 1.5 s after.
  String? lukk(double t, String grunn) {
    if (!apen) return null;
    apen = false;
    apning = null;
    _laas = t + 1.5;
    return grunn;
  }

  void rort(double t) => _rort = t;

  /// Each frame while open: idle → close; the opening's hold → close. [stegSkifteT]: when the stage transition ended.
  String? tikk(double t, {double? stegSkifteT}) {
    if (!apen) return null;
    final a = apning;
    if (a != null) {
      final til = math.max(a.t0 + a.hold, (stegSkifteT ?? 0) + .45);
      if (t > til) return lukk(t, 'apning');
      return null;
    }
    if (t - _rort > idleS) return lukk(t, 'tid');
    return null;
  }

  /// A pinch while open: closes past 18 % (and not in its first 0.5 s for a wheel-like zoom).
  String? knip(double t, double forhold) {
    if (!apen) return null;
    _rort = t;
    return forhold > 1.18 && t - _aapnet > .1 ? lukk(t, 'zoom') : null;
  }

  /// A tap (< 10 dp, < 600 ms): on Ægil → the bell (returns 'bjelle'); elsewhere → closes.
  String? trykk(double t, {required bool paaAegil}) {
    if (!apen) return null;
    _rort = t;
    if (apning != null) return lukk(t, 'berøring');
    return paaAegil ? 'bjelle' : lukk(t, 'trykk');
  }
}
