import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

import 'sp_live_tokens.dart';
import 'tracking_motion.dart' show Kjoretoy;

/// A marker bitmap and where its anchor sits (MSA §14: markers for everything on the map, each made once at 3×).
class SpBilde {
  const SpBilde(this.bilde, {required this.bredde, required this.hoyde, required this.ankerX, required this.ankerY});

  final BitmapDescriptor bilde;

  /// Logical size (dp).
  final double bredde, hoyde;

  /// The anchor in the bitmap's own dp (the point that sits on the map point).
  final double ankerX, ankerY;

  /// The marker's anchor as the map wants it (0–1), moved by [dx]/[dy] dp (the bob: negative dy = up on the screen).
  Offset anker({double dx = 0, double dy = 0}) => Offset((ankerX - dx) / bredde, (ankerY - dy) / hoyde);
}

/// Live Tracking Step 13 (step plan, MSA §6, §14): the map's bitmaps — Ægil per vehicle and side (the figure, the
/// bicycle's motion lines alone, the shadow, the wedge), the home pin (with the house's six hop frames, Step 17), the
/// store mark, the address chip and the box. Drawn once at 3× and cached; the dimmed look is the marker's alpha.
///
/// Every place is the design's (`data-lk-kort`): Ægil's 76 dp box is placed at (point − 38, point − 67).
abstract final class SpLiveBilder {
  static const double dpr = 3;

  /// The fixed sprites (Ægil, the lines, the shadow, the wedge, the pins, the glow, the store mark): kept for good.
  static final Map<String, Future<SpBilde>> _cache = {};

  /// Heat review 2026-12-01 (fix I): the text bitmaps — the box («750 m igjen» / «ca. 4 min») and the address chip —
  /// are new for every text, so only the [tekstMaks] most recently used are kept (the oldest goes first). A bitmap
  /// on the map is held by its marker, so dropping it here only means it is drawn again if that text comes back.
  static final LinkedHashMap<String, Future<SpBilde>> _tekstCache = LinkedHashMap<String, Future<SpBilde>>();
  static const int tekstMaks = 24;

  /// Tests: the text bitmaps kept, least recently used first; and the fixed sprites' keys.
  @visibleForTesting
  static List<String> get tekstNokler => _tekstCache.keys.toList();
  @visibleForTesting
  static List<String> get fasteNokler => _cache.keys.toList();

  /// The design's assets (§3.1): the same bytes as the design's images.
  static const String _sykkel = 'assets/images/aegil/bike.png', _bil = 'assets/images/dashboard/van.png', _fots = 'assets/images/aegil/find.png';

  /// Room above and below Ægil's 76 dp box for the bob and the hop (the anchor stays inside the bitmap).
  static const double _luft = 14, _bredAegil = 92;

  /// Widget tests: the markers' logic without drawing (the pixels are the device design gate's).
  @visibleForTesting
  static bool utenTegning = false;

  static Future<SpBilde> _tegn(String key, Size size, Offset anker, Future<void> Function(Canvas c) paint, {bool tekst = false}) {
    if (!tekst) return _cache.putIfAbsent(key, () => _lag(size, anker, paint));
    // Used again: the newest.
    final ut = _tekstCache.remove(key) ?? _lag(size, anker, paint);
    _tekstCache[key] = ut;
    while (_tekstCache.length > tekstMaks) {
      _tekstCache.remove(_tekstCache.keys.first);
    }
    return ut;
  }

  static Future<SpBilde> _lag(Size size, Offset anker, Future<void> Function(Canvas c) paint) =>
      utenTegning
          ? SynchronousFuture(SpBilde(BitmapDescriptor.defaultMarker, bredde: size.width, hoyde: size.height, ankerX: anker.dx, ankerY: anker.dy))
          : () async {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.scale(dpr);
        await paint(c);
        final img = await rec.endRecording().toImage((size.width * dpr).ceil(), (size.height * dpr).ceil());
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        return SpBilde(
          BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: dpr),
          bredde: size.width,
          hoyde: size.height,
          ankerX: anker.dx,
          ankerY: anker.dy,
        );
      }();

  static final Map<String, Future<ui.Image>> _bilder = {};

  static Future<ui.Image> _last(String asset, int bredde) => _bilder.putIfAbsent('$asset@$bredde', () async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: bredde);
    return (await codec.getNextFrame()).image;
  });

  static void _bildeI(Canvas c, ui.Image img, Rect til) =>
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), til, Paint()..filterQuality = FilterQuality.high);

  // ── Ægil ──────────────────────────────────────────────────────────────────────────────────────────────────────

  static Size get _aegilStr => const Size(_bredAegil, 76 + 2 * _luft);

  /// The 76 dp box's top-left inside the bitmap.
  static const Offset _boks = Offset((_bredAegil - 76) / 2, _luft);

  /// The point Ægil stands on (the box's 38 / 67).
  static Offset get _punkt => _boks + const Offset(38, 67);

  /// The figure without the motion lines (the bicycle image clipped at 69.5 % / 52 % / 76 %, §3.1), the car
  /// (86 × 56 at −5/15) or on foot (62 × 62 at 7/6). [venstre]: the images face left; right is mirrored.
  ///
  /// [medLinjer] (the bicycle only; heat review 2026-12-01, fix B): the same figure with the motion lines of
  /// [linjer] drawn over it in the same bitmap — the two clips drawn one after the other, exactly what the map shows
  /// when the lines' marker (same point, anchor, rotation, one level above) lies over the figure's at the same
  /// alpha. The map uses it while the lines are at full strength, so one marker moves instead of two.
  static Future<SpBilde> aegil(Kjoretoy k, {required bool venstre, bool medLinjer = false}) =>
      _tegn('aegil:${k.name}:$venstre${medLinjer && k == Kjoretoy.sykkel ? ':linjer' : ''}', _aegilStr, _punkt, (c) async {
        c.save();
        c.translate(_boks.dx, _boks.dy);
        if (!venstre) {
          c.translate(76, 0);
          c.scale(-1, 1);
        }
        switch (k) {
          case Kjoretoy.sykkel:
            final img = await _last(_sykkel, (76 * dpr).round());
            c.save();
            c.clipPath(_polygon(figurKlipp));
            _bildeI(c, img, const Rect.fromLTWH(0, 0, 76, 76));
            c.restore();
            if (medLinjer) {
              c.save();
              c.clipPath(_polygon(linjeKlipp));
              _bildeI(c, img, const Rect.fromLTWH(0, 0, 76, 76));
              c.restore();
            }
          case Kjoretoy.bil:
            final img = await _last(_bil, (86 * dpr).round());
            _contain(c, img, const Rect.fromLTWH(-5, 15, 86, 56));
          case Kjoretoy.fots:
            final img = await _last(_fots, (62 * dpr).round());
            _contain(c, img, const Rect.fromLTWH(7, 6, 62, 62));
        }
        c.restore();
      });

  /// The bicycle image's two halves (shares of its 76 dp box): the figure, and the motion lines right of it.
  @visibleForTesting
  static const List<(double, double)> figurKlipp = [(0, 0), (.695, 0), (.695, .52), (.76, .52), (.76, 1), (0, 1)];
  @visibleForTesting
  static const List<(double, double)> linjeKlipp = [(.695, 0), (1, 0), (1, 1), (.76, 1), (.76, .52), (.695, .52)];

  /// The bicycle's image (tests: the seam between its two halves).
  @visibleForTesting
  static const String sykkelBilde = _sykkel;

  /// The bicycle's motion lines alone (its right 30.5 %), the same size and anchor as the figure.
  static Future<SpBilde> linjer({required bool venstre}) => _tegn('linjer:$venstre', _aegilStr, _punkt, (c) async {
    c.save();
    c.translate(_boks.dx, _boks.dy);
    if (!venstre) {
      c.translate(76, 0);
      c.scale(-1, 1);
    }
    final img = await _last(_sykkel, (76 * dpr).round());
    c.clipPath(_polygon(linjeKlipp));
    _bildeI(c, img, const Rect.fromLTWH(0, 0, 76, 76));
    c.restore();
  });

  /// The shadow: 48 × 10 at the box's bottom 2, blur 3, rgba(10,20,26,.38); its centre 2 dp below the point.
  static Future<SpBilde> skygge() => _tegn('skygge', const Size(64, 26), const Offset(32, 11), (c) async {
    c.drawOval(
      Rect.fromCenter(center: const Offset(32, 13), width: 48, height: 10),
      Paint()
        ..color = SpLiveTokens.skygge
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
  });

  /// The wedge (`M3 3.5 L16 9 L3 14.5 L6.5 9 Z`, 18 dp, pointing east; the marker turns it to the route).
  static Future<SpBilde> kile() => _tegn('kile', const Size(18, 18), const Offset(9, 9), (c) async {
    final p = Path()
      ..moveTo(3, 3.5)
      ..lineTo(16, 9)
      ..lineTo(3, 14.5)
      ..lineTo(6.5, 9)
      ..close();
    c.drawPath(p, Paint()..color = SpLiveTokens.ull);
    c.drawPath(
      p,
      Paint()
        ..color = SpLiveTokens.kileKant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  });

  // ── The home pin (§3.2) ───────────────────────────────────────────────────────────────────────────────────────

  /// The house's hop at the door (MSA §9.1, Step 17): six frames of up 7, 107 %, 93 % (stretch and squash about the
  /// tip). Frame 0 is the pin at rest.
  static const List<(double, double, double)> husHopp = [(0, 1, 1), (-3, 1.04, .97), (-7, 1.07, .95), (-4, .96, 1.04), (0, .93, 1.07), (0, 1.02, .99)];

  /// The pin: teardrop 34 (radius 50 50 50 5, −45°, `#C9D8DC→#FFFFFF` at 62 %), disc 26 (`#3A8797→#1E4F5C→#163C46`),
  /// house 18, the shadow ellipse 28 × 10. The anchor is the tip (the design's 68/340 in its 40/290 crop).
  static Future<SpBilde> hjem({int hopp = 0}) => _tegn('hjem:$hopp', const Size(56, 76), const Offset(28, 68), (c) async {
    // 14 dp of room above for the hop; below, the design's crop from 40/286.
    c.translate(0, 14);
    // The shadow ellipse stays on the ground: radial-gradient(closest-side, rgba(3,16,22,.6), transparent).
    c.save();
    c.translate(28, 54);
    c.scale(1, 10 / 28);
    c.drawCircle(Offset.zero, 14, Paint()..shader = ui.Gradient.radial(Offset.zero, 14, [const Color(0x99031016), const Color(0x00031016)]));
    c.restore();
    final (dy, sy, sx) = husHopp[hopp];
    c.save();
    c.translate(28, 54 + dy);
    c.scale(sx, sy);
    c.translate(-28, -54);
    _pinHode(c);
    c.restore();
  });

  static void _pinHode(Canvas c) {
    // The teardrop (centre 28/30 in the crop: the design's 68/316).
    const ctr = Offset(28, 30);
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(-math.pi / 4);
    final r = RRect.fromRectAndCorners(
      const Rect.fromLTWH(-17, -17, 34, 34),
      topLeft: const Radius.circular(17),
      topRight: const Radius.circular(17),
      bottomRight: const Radius.circular(17),
      bottomLeft: const Radius.circular(5),
    );
    // box-shadow −4 7 12 −5 rgba(3,16,22,.9): part of the element, so it turns with it.
    c.drawRRect(r.shift(const Offset(-4, 7)).deflate(5), Paint()..color = const Color(0xE6031016)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawRRect(
      r,
      Paint()..shader = ui.Gradient.linear(const Offset(-17, 17), const Offset(17, -17), [SpLiveTokens.pinGra, SpLiveTokens.pinLys], [0, .62]),
    );
    c.drawRRect(r.deflate(.5), Paint()..color = const Color(0xB3FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1);
    c.restore();
    // The disc: radial-gradient(circle at 38% 30%, …) reaches its farthest corner (24.3 dp);
    // inset 0 2 3 rgba(2,12,18,.45), inset 0 −1 0 rgba(255,255,255,.14).
    c.drawCircle(
      ctr,
      13,
      Paint()
        ..shader = ui.Gradient.radial(
          ctr + const Offset(-13 + 26 * .38, -13 + 26 * .30),
          24.3,
          [SpLiveTokens.fjord1, SpLiveTokens.fjord2, SpLiveTokens.fjord3],
          [0, .62, 1],
        ),
    );
    final disc = RRect.fromRectAndRadius(Rect.fromCircle(center: ctr, radius: 13), const Radius.circular(13));
    _inset(c, disc, const Offset(0, 2), 1.5, const Color(0x73020C12));
    _inset(c, disc, const Offset(0, -1), 0, const Color(0x24FFFFFF));
    // The house, 18 dp in a 24 viewBox, its top-left at the design's 59/306.5 (19/20.5 in the crop).
    c.save();
    c.translate(19, 20.5);
    c.scale(18 / 24);
    final rr = Paint()..color = const Color(0xFFB9C9CD);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(15.4, 4.8, 2.8, 5), const Radius.circular(.6)), rr);
    c.drawPath(Path()..addRect(const Rect.fromLTRB(5.4, 10.4, 18.6, 20.4)), Paint()..color = SpLiveTokens.vegg);
    final tak = Path()
      ..moveTo(2.4, 12.2)
      ..lineTo(12, 3.8)
      ..lineTo(21.6, 12.2)
      ..close();
    c.drawPath(tak, Paint()..color = SpLiveTokens.tak);
    c.drawPath(tak, Paint()..color = SpLiveTokens.takKant..style = PaintingStyle.stroke..strokeWidth = .8..strokeJoin = StrokeJoin.round);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(10.2, 14.2, 3.6, 6.2), const Radius.circular(1)), Paint()..color = SpLiveTokens.fjord2);
    final vindu = Paint()..color = SpLiveTokens.vindu;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(6.9, 13.2, 2.6, 2.6), const Radius.circular(.5)), vindu);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(14.5, 13.2, 2.6, 2.6), const Radius.circular(.5)), vindu);
    c.drawLine(const Offset(4.2, 20.4), const Offset(19.8, 20.4), Paint()..color = const Color(0xFF9FB3B8)..strokeWidth = 1.2..strokeCap = StrokeCap.round);
    c.restore();
  }

  /// The gull glow that blooms behind the house when Ægil comes to rest (MSA §9.1): 60 dp,
  /// radial-gradient(closest-side, rgba(246,201,78,.7), transparent), centred on the disc (30 dp above the tip).
  static Future<SpBilde> glod() => _tegn('glod', const Size(60, 60), const Offset(30, 54), (c) async {
    c.drawCircle(const Offset(30, 30), 30, Paint()..shader = ui.Gradient.radial(const Offset(30, 30), 30, [const Color(0xB3F6C94E), const Color(0x00F6C94E)]));
  });

  // ── The store mark (§3.2) ─────────────────────────────────────────────────────────────────────────────────────

  static final Map<String, Future<ui.Image?>> _logoer = {};

  static Future<ui.Image?> _logo(String? url) {
    if (url == null || url.isEmpty) return Future.value(null);
    return _logoer.putIfAbsent(url, () async {
      try {
        final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
        if (r.statusCode != 200) return null;
        final codec = await ui.instantiateImageCodec(r.bodyBytes, targetWidth: (20 * dpr).round(), targetHeight: (20 * dpr).round());
        return (await codec.getNextFrame()).image;
      } catch (_) {
        return null;
      }
    });
  }

  /// The store where the road begins: the stem 2 × 10, the dot 8 (2 dp `#1E4F5C` border) on the store point, the
  /// disc 26 with its logo 20 (the order's store, M15), and the name chip left of the disc. Anchor: the dot.
  static Future<SpBilde> butikk({String? logo, required String navn}) async {
    await _fonter();
    final tp = _tekst(navn, inter9());
    final cw = tp.width + 14;
    // The design's 300/70 point: disc 287–313 × 33–59, chip right edge at 279, top 38.
    // The bitmap runs from the chip's shadow (279 − chip − 4) to the disc's ring and shadow (321), and from 28 to 78.
    final px = cw + 25, py = 42.0; // the point in the bitmap
    final w = px + 21, h = 50.0;
    final img = await _logo(logo);
    return _tegn('butikk:$navn:${logo ?? ''}:${img != null}', Size(w, h), Offset(px, py), (c) async {
      final dx = px - 300, dy = py - 70;
      Rect r(double l, double t, double w, double h) => Rect.fromLTWH(l + dx, t + dy, w, h);
      c.drawRect(r(299, 58, 2, 10), Paint()..color = SpLiveTokens.ull);
      c.drawCircle(Offset(px, py), 4, Paint()..color = SpLiveTokens.ull);
      c.drawCircle(Offset(px, py), 3, Paint()..color = SpLiveTokens.fjord2..style = PaintingStyle.stroke..strokeWidth = 2);
      final disc = r(287, 33, 26, 26);
      c.drawCircle(disc.center.translate(0, 6), 13 - 4, Paint()..color = const Color(0xD904141C)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      c.drawCircle(disc.center, 15, Paint()..color = SpLiveTokens.ull);
      c.drawCircle(disc.center, 13, Paint()..color = Colors.white);
      if (img != null) {
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCenter(center: disc.center, width: 20, height: 20)));
        _bildeI(c, img, Rect.fromCenter(center: disc.center, width: 20, height: 20));
        c.restore();
      } else {
        final ini = _tekst(navn.isEmpty ? '·' : navn.characters.first.toUpperCase(), jakartaStil(11, SpLiveTokens.fjord2));
        ini.paint(c, disc.center - Offset(ini.width / 2, ini.height / 2));
      }
      final chip = RRect.fromRectAndRadius(Rect.fromLTWH(279 + dx - cw, 38 + dy, cw, tp.height + 4), const Radius.circular(8));
      _chipSkygge(c, chip);
      c.drawRRect(chip, Paint()..color = SpLiveTokens.ull);
      tp.paint(c, Offset(chip.left + 7, chip.top + 2));
    });
  }

  // ── The address chip and the box ──────────────────────────────────────────────────────────────────────────────

  /// «{address} · {place}» (§3.2): 9 dp w800 bark on ull, padding 2/7, radius 8, shadow `0 3 6 −3 rgba(4,20,28,.7)`.
  /// The anchor is its top-left; the placement (MSA §7.3) gives the offset from the pin's tip.
  static Future<SpBilde> brikke(String tekst) async {
    await _fonter();
    final tp = _tekst(tekst, inter9());
    final w = tp.width + 14, h = tp.height + 4;
    const pad = 6.0;
    return _tegn('brikke:$tekst', Size(w + 2 * pad, h + 2 * pad), const Offset(pad, pad), (c) async {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(pad, pad, w, h), const Radius.circular(8));
      _chipSkygge(c, r);
      c.drawRRect(r, Paint()..color = SpLiveTokens.ull);
      tp.paint(c, const Offset(pad + 7, pad + 2));
    }, tekst: true);
  }

  /// The chip's size (dp) for the placement before its bitmap exists.
  static Size brikkeStr(String tekst) {
    final tp = _tekst(tekst, inter9());
    return Size(tp.width + 14, tp.height + 4);
  }

  /// The box (§3.2): min width 104, padding 8/11/9, radius 16, `rgba(10,32,42,.86)→rgba(6,22,30,.93)`, the top
  /// highlight, shadow `0 14 22 −12 rgba(4,20,28,.9)`; line 1 Jakarta 17 w800 −0.02em tabular, line 2 10.5 w700
  /// `#BFD8DF` 4 dp under. Redrawn only when a text changes. The anchor is its top-left.
  static Future<SpBilde> boks(String linje1, String linje2) async {
    await _fonter();
    final s = boksStr(linje1, linje2);
    const l = 12.0, t = 4.0, b = 26.0;
    return _tegn('boks:$linje1|$linje2', Size(s.width + 2 * l, s.height + t + b), const Offset(l, t), (c) async {
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(l, t, s.width, s.height), const Radius.circular(16));
      c.drawRRect(r.shift(const Offset(0, 14)).deflate(12), Paint()..color = const Color(0xE604141C)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11));
      c.drawRRect(r, Paint()..shader = ui.Gradient.linear(r.outerRect.topCenter, r.outerRect.bottomCenter, [SpLiveTokens.boksTopp, SpLiveTokens.boksBunn]));
      _inset(c, r, const Offset(0, 1.5), 0, const Color(0x38FFFFFF));
      final a = _tekst(linje1, _boks1());
      final bb = _tekst(linje2, _boks2());
      a.paint(c, Offset(l + 11, t + 8));
      bb.paint(c, Offset(l + 11, t + 8 + a.height + 4));
    }, tekst: true);
  }

  static Size boksStr(String linje1, String linje2) {
    final a = _tekst(linje1, _boks1()), b = _tekst(linje2, _boks2());
    return Size(math.max(SpLiveTokens.boksMinB, math.max(a.width, b.width) + 22), 8 + a.height + 4 + b.height + 9);
  }

  // ── Text ──────────────────────────────────────────────────────────────────────────────────────────────────────

  static Future<void>? _fontLast;

  /// Tests: the bitmaps' text without google_fonts (no fetch), as Fjordløpet's atlas (`LopetAtlas9.googleFont`).
  @visibleForTesting
  static bool googleFont = true;

  /// The bitmaps' fonts are fetched at run time (google_fonts): wait for them once, as Fjordløpet's atlas does.
  static Future<void> _fonter() => !googleFont ? SynchronousFuture(null) : _fontLast ??= () async {
    try {
      await GoogleFonts.pendingFonts([inter9(), _boks1(), _boks2()]);
    } catch (_) {}
  }();

  static TextStyle _inter({required double fontSize, required FontWeight fontWeight, required Color color, List<FontFeature>? fontFeatures}) => googleFont
      ? GoogleFonts.inter(fontSize: fontSize, fontWeight: fontWeight, color: color, fontFeatures: fontFeatures)
      : TextStyle(fontFamily: 'Inter', fontSize: fontSize, fontWeight: fontWeight, color: color, fontFeatures: fontFeatures);

  static TextStyle _jakarta({required double fontSize, required Color color, double letterSpacing = 0, double? height, List<FontFeature>? fontFeatures}) => googleFont
      ? GoogleFonts.plusJakartaSans(fontSize: fontSize, fontWeight: FontWeight.w800, color: color, letterSpacing: letterSpacing, height: height, fontFeatures: fontFeatures)
      : TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: fontSize, fontWeight: FontWeight.w800, color: color, letterSpacing: letterSpacing, height: height, fontFeatures: fontFeatures);

  static TextStyle inter9() => _inter(fontSize: 9, fontWeight: FontWeight.w800, color: SpLiveTokens.bark);

  static TextStyle jakartaStil(double size, Color color) => _jakarta(fontSize: size, color: color);

  static TextStyle _boks1() => _jakarta(
    fontSize: 17,
    letterSpacing: -.34,
    height: 1.1,
    color: Colors.white,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle _boks2() => _inter(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    color: SpLiveTokens.boksLinje2,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextPainter _tekst(String s, TextStyle st) =>
      TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr, maxLines: 1)..layout();

  static void _chipSkygge(Canvas c, RRect r) =>
      c.drawRRect(r.shift(const Offset(0, 3)).deflate(3), Paint()..color = const Color(0xB304141C)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

  /// CSS `box-shadow: inset dx dy blur color` inside [r].
  static void _inset(Canvas c, RRect r, Offset off, double sigma, Color color) {
    c.save();
    c.clipRRect(r);
    final p = Path.combine(PathOperation.difference, Path()..addRect(r.outerRect.inflate(24)), Path()..addRRect(r.shift(off)));
    final paint = Paint()..color = color;
    if (sigma > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    c.drawPath(p, paint);
    c.restore();
  }

  static Path _polygon(List<(double, double)> p) {
    final path = Path()..moveTo(p.first.$1 * 76, p.first.$2 * 76);
    for (final q in p.skip(1)) {
      path.lineTo(q.$1 * 76, q.$2 * 76);
    }
    return path..close();
  }

  /// `object-fit: contain` of a square image in [til].
  static void _contain(Canvas c, ui.Image img, Rect til) {
    final s = math.min(til.width / img.width, til.height / img.height);
    final w = img.width * s, h = img.height * s;
    _bildeI(c, img, Rect.fromLTWH(til.left + (til.width - w) / 2, til.top + (til.height - h) / 2, w, h));
  }

  /// Tests: forget the cache.
  @visibleForTesting
  static void glem() {
    _cache.clear();
    _tekstCache.clear();
    _bilder.clear();
    _logoer.clear();
    _fontLast = null;
  }
}
