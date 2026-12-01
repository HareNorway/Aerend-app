import 'dart:math' as math;

import 'sp_merc.dart';

/// Live tracking plan Steps 14–15 (LT4) — the ladder camera (MSA §8, the design's `lkKamMaal` / `lkMaal`).
///
/// Pure Dart. Everything is in the map window's dp (the card, 362 × 420, or the whole screen in fullscreen), the
/// camera north up and flat. The design's camera works on its own drawn map in five steps (1.0–3.1, = Google zoom
/// 13.9–15.6); the app uses Google's ladder from `tracking.cam_max_zoom` down in `cam_ladder_step` to
/// `cam_ladder_min`, and fits freely below it (MSA M4, §3.3 #1). The design's spring is replaced by one
/// `animateCamera` of `cam_anim_ms` per fit, at most one every `cam_refit_s` (M5) — [KameraFolger] decides when.
class KameraParams {
  const KameraParams({
    this.camMaxZoom = 17.0,
    this.ladderStep = .4,
    this.ladderMin = 11.0,
    this.refitS = 3,
    this.refitDp = 12,
    this.animMs = 800,
    this.followResumeS = 20,
    this.mapMinZoom = 2,
    this.sideLuft = 68,
    this.hoydeLuft = 94,
    this.minHoyde = 60,
    this.midtNed = 16,
    this.holdSide = 56,
    this.holdTopp = 80,
    this.holdBunn = 26,
    this.minSpennM = 90,
    this.doerPinHoyre = 21,
    this.doerSpissNed = 29,
    this.doerMinTopp = 72,
    this.doerMinBunn = 12,
    this.feltFlyttDp = 6,
    this.dragDp = 4,
  });

  /// `tracking.cam_max_zoom` (17.0; v1.1 had 17.5), `cam_ladder_step` (0.4), `cam_ladder_min` (11.0).
  final double camMaxZoom, ladderStep, ladderMin;

  /// `tracking.cam_refit_s` (3) and `tracking.cam_refit_dp` (12): a fit outside a change of state.
  final double refitS, refitDp;

  /// `tracking.cam_anim_ms` (800): one `animateCamera` per fit.
  final int animMs;

  /// `tracking.follow_resume_s` (20): following comes back after this long without touch.
  final double followResumeS;

  /// `tracking.map_min_zoom` (2).
  final double mapMinZoom;

  /// The design's air (MSA §8.2): 68 dp on each side, 94 above and below (the space is the window's width − 136 and
  /// the height − 188, never under 60); the midpoint 16 dp below the middle; when both cannot fit, Ægil is kept 56 dp
  /// from the sides, 80 from the top and 26 from the cover.
  final double sideLuft, hoydeLuft, minHoyde, midtNed, holdSide, holdTopp, holdBunn;

  /// The design's `Math.max(18, …)` on its 5 m-per-unit map: a pair closer than 90 m is framed as if 90 m apart.
  final double minSpennM;

  /// The door frame (MSA §8.2): the pin 21 dp right of the middle; its tip 29 dp below the middle of the free field,
  /// at least 72 dp from its top and 12 from its bottom.
  final double doerPinHoyre, doerSpissNed, doerMinTopp, doerMinBunn;

  /// MSA §8.1: the free field moved more than this → a fit at once. MSA §8.4: a drag of more than this stops following.
  final double feltFlyttDp, dragDp;

  factory KameraParams.fromConfig(Map<String, dynamic>? config) {
    const d = KameraParams();
    double v(String key, double fallback) {
      final x = config?[key];
      return x is num && x.isFinite ? x.toDouble() : (x is String ? double.tryParse(x) ?? fallback : fallback);
    }

    return KameraParams(
      camMaxZoom: v('cam_max_zoom', d.camMaxZoom),
      ladderStep: v('cam_ladder_step', d.ladderStep),
      ladderMin: v('cam_ladder_min', d.ladderMin),
      refitS: v('cam_refit_s', d.refitS),
      refitDp: v('cam_refit_dp', d.refitDp),
      animMs: v('cam_anim_ms', d.animMs.toDouble()).round(),
      followResumeS: v('follow_resume_s', d.followResumeS),
      mapMinZoom: v('map_min_zoom', d.mapMinZoom),
    );
  }

  /// The ladder, closest first: 17.0, 16.6, … 11.0 (one decimal, no float drift).
  List<double> get ladder {
    final ut = <double>[];
    if (ladderStep <= 0) return [camMaxZoom];
    for (var k = 0;; k++) {
      final z = ((camMaxZoom - k * ladderStep) * 1000).round() / 1000;
      if (z < ladderMin - 1e-6) break;
      ut.add(z);
    }
    return ut;
  }

  /// Back from the world map (MSA §8.3): 600 ms + 70 ms per zoom level below 14, at most 1.4 s.
  int tilbakeMs(double fraZoom) => (600 + 70 * math.max(0.0, 14 - fraZoom)).clamp(600, 1400).round();
}

/// The free field (MSA §8.1): where Ægil and the pin may stand in the window.
class FriFelt {
  const FriFelt({required this.bredde, required this.hoyde, required this.topp, required this.bunn, required this.dekk, this.fullskjerm = false});

  /// The window (dp).
  final double bredde, hoyde;

  /// The field's top: 6 dp under the lowest chip at the top of the map (94 down the card with only the courier chip),
  /// never above 12.
  final double topp;

  /// The field's bottom: 24 dp above the cover, or 29 above the door card.
  final double bunn;

  /// What covers the window's bottom: the sheet's overlap on the card (0–300), 16 in fullscreen.
  final double dekk;

  final bool fullskjerm;

  /// The design's `lkMaal`: [toppBrikker] are the chips' rects (left, top, right, bottom) in window dp — the courier
  /// chip, the minute row, and in fullscreen the pill and the fullscreen button; a chip counts when it reaches into
  /// the window and starts in its top half. [doerKortH] is the door card's height when it shows.
  factory FriFelt.maal({
    required double bredde,
    required double hoyde,
    required double dekk,
    List<(double, double, double, double)> toppBrikker = const [],
    double? doerKortH,
    bool fullskjerm = false,
  }) {
    var topp = 12.0;
    for (final q in toppBrikker) {
      if (q.$4 <= 0 || q.$2 >= hoyde * .5 || q.$3 <= 0 || q.$1 >= bredde) continue;
      topp = math.max(topp, q.$4 + 6);
    }
    final d = dekk.clamp(0.0, 300.0).roundToDouble();
    final bunn = hoyde - d - (doerKortH != null ? doerKortH + 41 : 24);
    return FriFelt(bredde: bredde, hoyde: hoyde, topp: topp.roundToDouble(), bunn: bunn.roundToDouble(), dekk: d, fullskjerm: fullskjerm);
  }

  /// MSA §8.1: «When its top or bottom has moved more than 6 dp, the camera is fitted again at once.»
  bool flyttetFra(FriFelt? o, {double grense = 6}) =>
      o == null || o.fullskjerm != fullskjerm || (o.topp - topp).abs() > grense || (o.bunn - bunn).abs() > grense || o.bredde != bredde || o.hoyde != hoyde;
}

/// A camera to animate to.
class KameraMaal {
  const KameraMaal({required this.lat, required this.lng, required this.zoom, this.trinn});

  final double lat, lng, zoom;

  /// The ladder rung used (0 = closest), null for a free fit or the door frame.
  final int? trinn;

  (double, double) get maal => (lat, lng);

  @override
  String toString() => 'KameraMaal($lat, $lng, z$zoom, trinn $trinn)';
}

/// The frames.
class SpKamera {
  const SpKamera(this.p);

  final KameraParams p;

  /// The follow frame (MSA §8.2): the closest ladder level at which [aegil] and [hjem] fit with the air, the midpoint
  /// 16 dp below the middle of the space; below the ladder a free fit; and Ægil kept in view when both cannot fit.
  /// Also the frame for the store and the home before pickup or in `status` mode (pass the store as [aegil]).
  KameraMaal folg({required (double, double) aegil, required (double, double) hjem, required FriFelt felt}) {
    final w = felt.bredde, h = felt.hoyde;
    final t0 = felt.fullskjerm ? felt.topp : 0.0;
    final b0 = h - felt.dekk;
    final plassB = w - 2 * p.sideLuft;
    final plassH = math.max(p.minHoyde, b0 - t0 - 2 * p.hoydeLuft);
    // The pair's span in dp at zoom 0, never less than the 90 m the design frames at its closest.
    final (dx0, dy0) = SpMerc.avstandDp(aegil, hjem, 0);
    final lat = (aegil.$1 + hjem.$1) / 2;
    final min0 = p.minSpennM / SpMerc.meterPerDp(lat, 0);
    final bx0 = math.max(min0, dx0.abs()), by0 = math.max(min0, dy0.abs());
    int? trinn;
    double z = SpMerc.zoomSomPasser(bx0, by0, plassB, plassH);
    final stige = p.ladder;
    for (var i = 0; i < stige.length; i++) {
      final s = math.pow(2, stige[i]).toDouble();
      if (bx0 * s <= plassB + 1e-6 && by0 * s <= plassH + 1e-6) {
        trinn = i;
        z = stige[i];
        break;
      }
    }
    if (trinn == null) z = math.min(z, p.ladderMin);
    z = z.clamp(p.mapMinZoom, p.camMaxZoom);

    // The midpoint (in Mercator, not in degrees) at (middle, middle of the space + 16).
    final mx = (SpMerc.normX(aegil.$2) + SpMerc.normX(hjem.$2)) / 2;
    final my = (SpMerc.normY(aegil.$1) + SpMerc.normY(hjem.$1)) / 2;
    final midt = (SpMerc.latFraNormY(my), SpMerc.lngFraNormX(mx));
    var maal = SpVindu.maalFor(midt, (w / 2, (t0 + b0) / 2 + p.midtNed), z, w, h);

    // When both cannot fit (the 60 dp floor, a free fit below map_min_zoom): Ægil stays in view.
    final v = SpVindu(lat: maal.$1, lng: maal.$2, zoom: z, bredde: w, hoyde: h);
    final (sx, sy) = v.tilSkjerm(aegil);
    final x0 = p.holdSide, x1 = w - p.holdSide, y0 = t0 + p.holdTopp, y1 = b0 - p.holdBunn;
    final nx = sx < x0 ? x0 : (sx > x1 ? x1 : sx);
    final ny = sy < y0 ? y0 : (sy > y1 ? y1 : sy);
    if (nx != sx || ny != sy) maal = SpVindu.maalFor(aegil, (nx, ny), z, w, h);
    return KameraMaal(lat: maal.$1, lng: maal.$2, zoom: z, trinn: trinn);
  }

  /// The door frame (MSA §8.2): the closest level; the pin 21 dp right of the middle; its tip 29 dp below the middle
  /// of the free field (between the chips and the door card), at least 72 from its top and 12 from its bottom.
  KameraMaal doer({required (double, double) hjem, required FriFelt felt}) {
    final z = p.camMaxZoom;
    final py = math.max(felt.topp + p.doerMinTopp, math.min(felt.bunn - p.doerMinBunn, (felt.topp + felt.bunn) / 2 + p.doerSpissNed));
    final maal = SpVindu.maalFor(hjem, (felt.bredde / 2 + p.doerPinHoyre, py), z, felt.bredde, felt.hoyde);
    return KameraMaal(lat: maal.$1, lng: maal.$2, zoom: z);
  }
}

/// When the camera moves (MSA §8.3–8.4): following, the customer's touch, «Sentrer», and the refit rule.
class KameraFolger {
  KameraFolger(this.p);

  KameraParams p;

  bool _folger = true;
  bool _tving = true;
  double? _rort;
  KameraMaal? _sist;
  double? _sistTid;
  Object? _sistTilstand;
  FriFelt? _sistFelt;

  /// The camera follows (no touch, or «Sentrer», or `follow_resume_s` since the last touch).
  bool get folger => _folger;

  /// «Sentrer» shows while the camera does not follow.
  bool get visSentrer => !_folger;

  /// The last frame animated to.
  KameraMaal? get sist => _sist;

  /// A drag of more than 4 dp, a pinch or a double tap (MSA §8.4): following stops. Returns true when it stopped now
  /// (the caller pops «Sentrer» in and reports `tracking_recenter` on its tap later).
  bool beroring(double now) {
    final fulgte = _folger;
    _folger = false;
    _rort = now;
    return fulgte;
  }

  /// A drag's distance decides whether it is one (MSA §8.4).
  bool erDrag(double dx, double dy) => math.sqrt(dx * dx + dy * dy) > p.dragDp;

  /// «Sentrer»: following again, with a fit at once.
  void sentrer() {
    _folger = true;
    _tving = true;
  }

  /// A fit at once on the next [vurder] (a change of state the caller knows of outside [tilstand], fullscreen).
  void tving() => _tving = true;

  /// Heat review 2026-12-01 (fix C): seconds until [vurder] could hand out a frame for [maal] with nothing else
  /// changing — 0 when a fit is due now (forced, or the first), the rest of `cam_refit_s` when the frame has moved
  /// past the refit rule, the rest of `follow_resume_s` after a touch — or null when it never would (the caller's
  /// ticker may rest; a change of state or of the free field comes with a rebuild).
  double? nesteOm({required double now, required KameraMaal maal}) {
    if (!_folger) return _rort == null ? null : math.max(0.0, _rort! + p.followResumeS - now);
    final s = _sist;
    if (_tving || s == null) return 0;
    final (dx, dy) = SpMerc.avstandDp(s.maal, maal.maal, maal.zoom);
    if ((s.zoom - maal.zoom).abs() <= 1e-6 && math.sqrt(dx * dx + dy * dy) <= p.refitDp) return null;
    return math.max(0.0, (_sistTid ?? now) + p.refitS - now);
  }

  /// Called 2–3 times a second and on every change: returns the frame to animate to now, or null to stay.
  /// [tilstand] is anything that names the state (På vei / Like ved / Ved døra …): a change fits at once.
  KameraMaal? vurder({required double now, required KameraMaal maal, required Object tilstand, required FriFelt felt}) {
    if (!_folger) {
      if (_rort != null && now - _rort! >= p.followResumeS) {
        _folger = true;
        _tving = true;
      } else {
        return null;
      }
    }
    var gaa = _tving || _sist == null || tilstand != _sistTilstand || felt.flyttetFra(_sistFelt, grense: p.feltFlyttDp);
    if (!gaa && _sistTid != null && now - _sistTid! >= p.refitS) {
      final s = _sist!;
      final (dx, dy) = SpMerc.avstandDp(s.maal, maal.maal, maal.zoom);
      gaa = (s.zoom - maal.zoom).abs() > 1e-6 || math.sqrt(dx * dx + dy * dy) > p.refitDp;
    }
    if (!gaa) return null;
    _tving = false;
    _sist = maal;
    _sistTid = now;
    _sistTilstand = tilstand;
    _sistFelt = felt;
    return maal;
  }
}
