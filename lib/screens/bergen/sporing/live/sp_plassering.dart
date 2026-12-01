import 'dart:math' as math;

/// Live tracking plan Step 14 (LT4) — where the box by Ægil and the address chip by the home pin stand (MSA §7.1,
/// §7.3), ported from the design's `lkRamme` (the box) and `gmBrikke` (the chip): the same candidate places, the same
/// penalty arithmetic, the same «keep unless beaten by …». Pure Dart; rects are (left, top, right, bottom) and points
/// (x, y), in the map window's dp (the card or, in fullscreen, the screen).
typedef SpRekt = (double, double, double, double);

/// Overlap area of [a] and [b] in dp².
double spOverlapp(SpRekt a, SpRekt b) => math.max(0.0, math.min(a.$3, b.$3) - math.max(a.$1, b.$1)) * math.max(0.0, math.min(a.$4, b.$4) - math.max(a.$2, b.$2));

/// Route points ahead sampled along the screen: [punkt] gives the screen place [dp] dp further along the route from
/// Ægil (null past the end). The box samples every 11 dp from 6 to 250 (MSA §7.1); the chip every 6 dp to the end.
List<(double, double)> spForan((double, double)? Function(double dp) punkt, {double fra = 6, double til = 250, double steg = 11}) => [
  for (var d = fra; d <= til + 1e-9; d += steg) ?punkt(d),
];

/// What the box is placed among.
class BoksScene {
  const BoksScene({
    required this.ax,
    required this.ay,
    required this.bredde,
    required this.hoyde,
    required this.vinduB,
    required this.vinduH,
    this.dekk = 0,
    this.fullskjerm = false,
    this.budBrikke,
    this.knapp,
    this.hjem,
    this.butikk,
    this.foran = const [],
  });

  /// Ægil's point on the screen (the point between the wheels, after the swing-in).
  final double ax, ay;

  /// The box's size (min width 104, about 52 high; measured).
  final double bredde, hoyde;

  /// The window.
  final double vinduB, vinduH;

  /// What covers the window's bottom (the sheet's overlap; 16 in fullscreen) — `F.dekk`.
  final double dekk;

  final bool fullskjerm;

  /// The courier chip's rect; the design's default [8, 34, 186, 88] when not measured.
  final SpRekt? budBrikke;

  /// The fullscreen button's rect (`F.kn`), when it shows.
  final SpRekt? knapp;

  /// The home pin's tip and the store's point on the screen (the store's label is placed by them).
  final (double, double)? hjem, butikk;

  /// Route points ahead ([spForan], every 11 dp over 250).
  final List<(double, double)> foran;
}

/// The box's place (MSA §7.1, `lkRamme`).
class SpBoks {
  SpBoks();

  /// Gap to Ægil's rect (8 dp, MSA §7.1).
  static const double gap = 8;

  /// Ægil's rect around his point: the design's [ax − 34, ay − 70, ax + 34, ay + 10].
  static SpRekt aegilRekt(double ax, double ay) => (ax - 34, ay - 70, ax + 34, ay + 10);

  /// The twelve places, in order (right, left, upper right, upper left, lower right, lower left, above, below, the four
  /// corners), each pushed inside the window: 8 dp from the sides, 26 from the top (62 in fullscreen), 28 above the
  /// cover. Top-left corners.
  static List<(double, double)> kandidater(BoksScene s) {
    final w = s.bredde, h = s.hoyde;
    final a = aegilRekt(s.ax, s.ay);
    final ym = s.ay - 30 - h / 2;
    final y0m = s.fullskjerm ? 62.0 : 26.0;
    final raa = <(double, double)>[
      (a.$3 + gap, ym),
      (a.$1 - gap - w, ym),
      (a.$3 + gap, a.$2 - h * .45),
      (a.$1 - gap - w, a.$2 - h * .45),
      (a.$3 + gap, a.$4 - h * .55),
      (a.$1 - gap - w, a.$4 - h * .55),
      (s.ax - w / 2, a.$2 - gap - h),
      (s.ax - w / 2, a.$4 + gap),
      (a.$3 + gap, a.$2 - gap - h),
      (a.$1 - gap - w, a.$2 - gap - h),
      (a.$3 + gap, a.$4 + gap),
      (a.$1 - gap - w, a.$4 + gap),
    ];
    return [
      for (final p in raa) (math.max(8.0, math.min(s.vinduB - 8 - w, p.$1)), math.max(y0m, math.min(s.vinduH - 28 - s.dekk - h, p.$2))),
    ];
  }

  /// The penalties: covering Ægil rules a place out (≥ 1e5); otherwise overlap dp² × 3 for the button (grown 6 dp),
  /// × 2 for the fullscreen pill, × 0.8 for the courier chip, × 0.5 for the home pin (with its chip) and the store's
  /// label; + 70 per route point ahead under the box (± 7 dp); + 0.5 × the place's number.
  static List<double> poeng(BoksScene s) {
    final w = s.bredde, h = s.hoyde;
    final a = aegilRekt(s.ax, s.ay);
    final pil = s.fullskjerm ? (s.vinduB / 2 - 125, 8.0, s.vinduB / 2 + 125, 58.0) : null;
    final bb = s.budBrikke ?? (8.0, 34.0, 186.0, 88.0);
    final kn = s.knapp;
    final hj = s.hjem, bu = s.butikk;
    final ut = <double>[];
    final kand = kandidater(s);
    for (var i = 0; i < kand.length; i++) {
      final (x, y) = kand[i];
      final r = (x, y, x + w, y + h);
      final aeg = spOverlapp(a, r);
      var p = (aeg > 0 ? 1e5 + aeg * 50 : 0.0) + i * .5;
      if (pil != null) p += spOverlapp(pil, r) * 2;
      p += spOverlapp(bb, r) * .8;
      if (kn != null) p += spOverlapp((kn.$1 - 6, kn.$2 - 6, kn.$3 + 6, kn.$4 + 6), r) * 3;
      if (hj != null) p += spOverlapp((hj.$1 - 14, hj.$2 - 34, hj.$1 + 70, hj.$2 + 8), r) * .5;
      if (bu != null) p += spOverlapp((bu.$1 - 88, bu.$2 - 40, bu.$1 + 16, bu.$2 - 8), r) * .5;
      for (final q in s.foran) {
        if (q.$1 > x - 7 && q.$1 < x + w + 7 && q.$2 > y - 7 && q.$2 < y + h + 7) p += 70;
      }
      ut.add(p);
    }
    return ut;
  }

  /// The place index now chosen, and the box's offset from Ægil's point (it hangs on him).
  int? valgt;
  double? _bx, _by;
  double? _ut;
  bool _vis = false;

  /// A move of more than 36 dp is under way: faded out, about to jump and fade in.
  bool get flytter => _ut != null;

  /// One frame: [t] the clock (s), [dt] since the last frame (s), [skalVises] false at the door, before Ægil is shown,
  /// and when the stale/arrival states hide it. Returns the box's top-left and whether it shows (the widget fades
  /// 160 ms on the change). The place is kept until it is ruled out or another is better by more than 60; it follows
  /// Ægil at rate 9; a move of more than 36 dp fades out, jumps and fades in (MSA §7.1).
  BoksPlass oppdater(BoksScene s, {required double t, required double dt, required bool skalVises}) {
    final kand = kandidater(s);
    final p = poeng(s);
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] < p[best]) best = i;
    }
    final v = valgt;
    if (v == null || p[v] >= 1e5 || p[v] > p[best] + 60) valgt = best;
    final i = valgt!;
    final fri = p[i] < 1e5;
    final ox = kand[i].$1 - s.ax, oy = kand[i].$2 - s.ay;
    if (_bx == null) {
      _bx = ox;
      _by = oy;
    }
    if (_ut == null && math.sqrt(math.pow(ox - _bx!, 2) + math.pow(oy - _by!, 2)) > 36) {
      if (_vis) {
        _ut = t;
      } else {
        _bx = ox;
        _by = oy;
      }
    }
    if (_ut != null && t - _ut! > .17) {
      _bx = ox;
      _by = oy;
      _ut = null;
    }
    if (_ut == null) {
      final a = 1 - math.exp(-dt * 9);
      _bx = _bx! + (ox - _bx!) * a;
      _by = _by! + (oy - _by!) * a;
    }
    _vis = skalVises && fri && _ut == null;
    return BoksPlass(x: s.ax + _bx!, y: s.ay + _by!, synlig: _vis, indeks: i);
  }
}

class BoksPlass {
  const BoksPlass({required this.x, required this.y, required this.synlig, required this.indeks});

  /// Top-left in window dp.
  final double x, y;

  /// Fade in (true) or out (false), 160 ms.
  final bool synlig;

  final int indeks;
}

/// What the address chip is placed among (`gmBrikke`).
class BrikkeScene {
  const BrikkeScene({
    required this.hx,
    required this.hy,
    required this.bredde,
    required this.vinduB,
    required this.vinduH,
    this.hoyde = 15,
    this.dekk = 0,
    this.hindringer = const [],
    this.rute = const [],
  });

  /// The home pin's tip on the screen.
  final double hx, hy;

  /// The chip's size (≈ 114 × 15: «Nygårdsgaten 5 · Hjem», 9 dp w800, padding 2/7).
  final double bredde, hoyde;

  final double vinduB, vinduH;

  /// The cover at the window's bottom (`F.dekk`).
  final double dekk;

  /// What the chip stays clear of: Google's logo, the box, Ægil (his 76 × 76 marker), the door card, «Sentrer», the
  /// fullscreen button and pill, and the chips at the top (not the top row and time block in fullscreen). Each is
  /// grown 3 dp here.
  final List<SpRekt> hindringer;

  /// The route ahead of Ægil on the screen, every 6 dp to its end.
  final List<(double, double)> rute;
}

/// The address chip's place (MSA §7.3, `gmBrikke`).
class SpBrikke {
  SpBrikke({this.ventS = 1.8});

  /// Not judged in the first 1.8 s after the map appeared.
  final double ventS;

  /// The eleven offsets from the pin's tip to the chip's top-left: right (level with the pin's head), left, lower
  /// right, lower left, under, above, far right, far left, further under, upper far right, upper far left.
  static List<(double, double)> kandidater(double w) => [
    (23, -30),
    (-23 - w, -30),
    (20, 12),
    (-20 - w, 12),
    (-w / 2, 12),
    (-w / 2, -58),
    (44, -16),
    (-44 - w, -16),
    (-w / 2, 16),
    (44, -50),
    (-44 - w, -50),
  ];

  /// The design's penalties: outside the window (8 dp from each edge, the bottom 4 dp above the cover) × the other
  /// side × 4; overlap with each obstacle (grown 3 dp) × 2; + 60 per route point within 4 dp of the chip.
  static List<double> poeng(BrikkeScene s) {
    final w = s.bredde, h = s.hoyde;
    final bunn = s.vinduH - 4 - s.dekk;
    final hind = [for (final o in s.hindringer) (o.$1 - 3, o.$2 - 3, o.$3 + 3, o.$4 + 3)];
    return [
      for (final k in kandidater(w))
        () {
          final x0 = s.hx + k.$1, y0 = s.hy + k.$2, x1 = x0 + w, y1 = y0 + h;
          var p = (math.max(0.0, 8 - x0) + math.max(0.0, x1 - s.vinduB + 8)) * h * 4 + (math.max(0.0, 8 - y0) + math.max(0.0, y1 - bunn)) * w * 4;
          for (final o in hind) {
            p += spOverlapp(o, (x0, y0, x1, y1)) * 2;
          }
          for (final q in s.rute) {
            if (q.$1 > x0 - 4 && q.$1 < x1 + 4 && q.$2 > y0 - 4 && q.$2 < y1 + 4) p += 60;
          }
          return p;
        }(),
    ];
  }

  int? valgt;
  double? _start;

  /// Seconds left of the first [ventS] at clock [t] (the chip is judged for real when they have passed), or null when
  /// they are over or the chip has not been placed yet.
  double? ventIgjen(double t) {
    final s = _start;
    if (s == null) return null;
    final igjen = s + ventS - t;
    return igjen > 0 ? igjen : null;
  }

  /// The chip's offset from the pin's tip (its top-left) at clock [t] (s). The first place until [ventS] after the
  /// first call; then the best, changing only when better by more than 40 (or as good and earlier in the list). The
  /// widget glides to a new place in 300 ms, (.2,.9,.3,1). Called when the camera has moved, else 5 × a second.
  (double, double) oppdater(BrikkeScene s, {required double t}) {
    _start ??= t;
    final kand = kandidater(s.bredde);
    if (t - _start! < ventS) return kand[valgt ?? 0];
    final p = poeng(s);
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] < p[best]) best = i;
    }
    final v = valgt;
    if (v == null || p[v] > p[best] + 40 || (p[v] == p[best] && best < v)) valgt = best;
    return kand[valgt!];
  }
}
