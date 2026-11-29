import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../kit/bergen_kit.dart';

/// Gamification plan Step 4: the design's texts and flights over the water during a run (game page `pop`, `ftNy` /
/// `flyt`, `ftFly`, `flyFl`, `aeg`): one pop line at top 196, six floating texts, six crates flying to the gauge, and
/// Ægil glad or sorry at the right. Painted, not built: the layer repaints with the field ([repaint]), on the game's
/// clock ([naa], ms — the shooter's frozen clock or the wall clock), so it moves in step with the field at its 60 Hz
/// and nothing is laid out per frame. Keyframes, sizes and colours are the design's.
class LopetHudFx {
  LopetHudFx({required this.naa});

  /// The game's clock in ms.
  final double Function() naa;

  // ── pop: one line, 1.5 s (opacity 0 → 1 at 16 %, scale .8 → 1.08 → 1 at 30 %, out from 78 %) ──
  String? _popTx;
  Color _popC = Colors.white;
  double _popT = -1e9;

  void pop(String tx, Color c) {
    _popTx = tx;
    _popC = c;
    _popT = naa();
  }

  // ── floating texts (six) ──
  final List<_Ft> _ft = List.generate(6, (_) => _Ft());
  int _ftI = 0;

  /// The design's `ftNy`: [tx] at ([x], [y]) rising [dy] over [ms], fading in the last 40 %.
  void ftNy(String tx, Color c, double x, double y, double dy, double ms) {
    final f = _ft[_ftI = (_ftI + 1) % 6];
    f
      ..tx = tx
      ..c = c
      ..x = x
      ..y = y
      ..dy = dy
      ..ms = ms
      ..t0 = naa()
      ..fly = false;
  }

  /// The design's `ftFly`: a gate's points at ([x], [y]), held, then flown to the gauge ([til]) in 967 ms.
  void ftFly(String tx, Color c, double x, double y, Offset til) {
    final f = _ft[_ftI = (_ftI + 1) % 6];
    f
      ..tx = tx
      ..c = c
      ..x = x
      ..y = y
      ..ms = 967
      ..t0 = naa()
      ..fly = true
      ..til = til;
  }

  // ── crates flying to a gauge field (six) ──
  final List<_Fl> _fl = List.generate(6, (_) => _Fl());
  int _flI = 0;

  /// The design's `flyFl('kasse', …)`: a crate from ([x0], [y0]) to [til] on an arc 28 px high in [ms].
  void kasse(double x0, double y0, Offset til, {double ms = 400}) {
    final f = _fl[_flI = (_flI + 1) % 6];
    f
      ..x0 = x0
      ..y0 = y0
      ..til = til
      ..ms = ms
      ..t0 = naa();
  }

  // ── Ægil (glad 1.6 s, sorry 1 s; up 24 px, held 20–80 %) ──
  bool _aegGlad = true;
  double _aegT = -1e9;

  void aeg(bool glad) {
    _aegGlad = glad;
    _aegT = naa();
  }

  /// Everything off (a new run).
  void tom() {
    _popT = -1e9;
    _aegT = -1e9;
    for (final f in _ft) {
      f.t0 = -1e9;
    }
    for (final f in _fl) {
      f.t0 = -1e9;
    }
  }

  /// True while something is still moving (tests, and the layer's own check).
  bool get aktiv {
    final n = naa();
    if (n - _popT < 1500 || n - _aegT < (_aegGlad ? 1600 : 1000)) return true;
    for (final f in _ft) {
      if (n - f.t0 < f.ms) return true;
    }
    for (final f in _fl) {
      if (n - f.t0 < f.ms) return true;
    }
    return false;
  }

  // ── text painters, kept per text ──

  /// False in tests that read pixels (as `LopetAtlas9.googleFont`): google_fonts cannot fetch there.
  static bool googleFont = true;
  final Map<String, TextPainter> _tp = {};

  /// A text at opacity [o] (16 steps): the alpha is in the text's and the shadows' colours, so no opacity layer is
  /// drawn over the field (spec T30).
  TextPainter _tekst(String tx, Color c, double size, List<Shadow> sh, [double o = 1]) {
    final steg = (o.clamp(0.0, 1.0) * 16).round();
    final key = '$tx|${c.toARGB32()}|$size|$steg';
    final hit = _tp[key];
    if (hit != null) return hit;
    if (_tp.length > 64) _tomTp();
    final a = steg / 16;
    c = c.withValues(alpha: c.a * a);
    sh = [for (final x in sh) Shadow(color: x.color.withValues(alpha: x.color.a * a), blurRadius: x.blurRadius, offset: x.offset)];
    final tp = TextPainter(
      text: TextSpan(
          text: tx,
          style: (googleFont
                  ? BergenTokens.display(size, weight: FontWeight.w800, color: c, letterSpacingEm: -.01)
                  : TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: c, letterSpacing: -.01 * size))
              .copyWith(shadows: sh)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return _tp[key] = tp;
  }

  static const List<Shadow> _popSkygge = [Shadow(color: Color.fromRGBO(4, 18, 26, .9), blurRadius: 10, offset: Offset(0, 2))];
  static const List<Shadow> _ftSkygge = [
    Shadow(color: Color.fromRGBO(10, 33, 40, .95), blurRadius: 3),
    Shadow(color: Color.fromRGBO(10, 33, 40, .8), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static double _ease(double u) => u * u * (3 - 2 * u);
  static double _easeOut(double u) => 1 - (1 - u) * (1 - u);

  // CSS «ease-in-out» is close to a smoothstep; «ease-out» to a quadratic out — within a pixel at these sizes.
  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// Paints over a field [size]; [popTop] is the pop line's top (design 196) and [aegil]/[sorry] Ægil's images.
  void paint(Canvas canvas, Size size, {required double popTop, required double aegTop, ui.Image? aegil, ui.Image? sorry}) {
    final n = naa();
    final w = size.width;

    // Ægil at the right, 58 px wide.
    final at = (n - _aegT) / (_aegGlad ? 1600 : 1000);
    final img = _aegGlad ? aegil : sorry;
    if (at >= 0 && at < 1 && img != null) {
      final u = _easeOut(at);
      final o = u < .2 ? u / .2 : u < .8 ? 1.0 : (1 - u) / .2;
      final dy = u < .2 ? 24 * (1 - u / .2) : u < .8 ? 0.0 : 24 * (u - .8) / .2;
      final iw = 58.0, ih = 58.0 * img.height / img.width;
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(w - 6 - iw, aegTop + dy, iw, ih),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, o.clamp(0.0, 1.0)));
    }

    // Crates flying to the gauge.
    for (final f in _fl) {
      final u = (n - f.t0) / f.ms;
      if (u < 0 || u >= 1) continue;
      final e = _ease(u);
      final x = _lerp(f.x0, f.til.dx, e), y = _lerp(f.y0, f.til.dy, e) - math.sin(u * math.pi) * 28;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(e * 5);
      final s = (9 - 4 * e) / 9;
      canvas.scale(s, s);
      final r = RRect.fromRectAndRadius(const Rect.fromLTWH(-8.5, -8.5, 17, 17), const Radius.circular(2.5));
      canvas.drawRRect(r, Paint()..color = const Color(0xFFDDB06E));
      canvas.drawRRect(r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF6B4420));
      canvas.drawCircle(Offset.zero, 4, Paint()..color = const Color(0xFF5CE0B8));
      canvas.restore();
    }

    // Floating texts.
    for (final f in _ft) {
      final u = (n - f.t0) / f.ms;
      if (u < 0 || u >= 1) continue;
      if (!f.fly) {
        // Linear: y → y + .6 dy at 60 % (opaque), → y + dy fading out.
        final x = math.max(70.0, math.min(w - 70, f.x));
        final y = f.y + f.dy * u;
        final o = u < .6 ? 1.0 : 1 - (u - .6) / .4;
        if (o > 0) _tegn(canvas, _tekst(f.tx, f.c, 15, _ftSkygge, o), x, y, 1);
      } else {
        // ease-in-out over 967 ms: scale .7 → 1 (12 %), held to 50 %, halfway (and 10 px up) at .84 (75 %), at the gauge .67.
        final x0 = math.max(110.0, math.min(w - 110, f.x)), y0 = f.y;
        final mx = (x0 + f.til.dx) / 2, my = (y0 + f.til.dy) / 2 - 10;
        final e = _ease(u);
        double x, y, s;
        if (e < .12) {
          x = x0;
          y = y0;
          s = _lerp(.7, 1, e / .12);
        } else if (e < .5) {
          x = x0;
          y = y0;
          s = 1;
        } else if (e < .75) {
          final t = (e - .5) / .25;
          x = _lerp(x0, mx, t);
          y = _lerp(y0, my, t);
          s = _lerp(1, .84, t);
        } else {
          final t = (e - .75) / .25;
          x = _lerp(mx, f.til.dx, t);
          y = _lerp(my, f.til.dy, t);
          s = _lerp(.84, .67, t);
        }
        _tegn(canvas, _tekst(f.tx, f.c, 21, _ftSkygge), x, y, s);
      }
    }

    // The pop line, centred at [popTop].
    final pt = (n - _popT) / 1500;
    final tx = _popTx;
    if (tx != null && pt >= 0 && pt < 1) {
      final u = _easeOut(pt);
      double o, s, dy;
      if (u < .16) {
        final t = u / .16;
        o = t;
        s = _lerp(.8, 1.08, t);
        dy = _lerp(10, 0, t);
      } else if (u < .3) {
        o = 1;
        s = _lerp(1.08, 1, (u - .16) / .14);
        dy = 0;
      } else if (u < .78) {
        o = 1;
        s = 1;
        dy = 0;
      } else {
        final t = (u - .78) / .22;
        o = 1 - t;
        s = 1;
        dy = -8 * t;
      }
      if (o > 0) {
        final tp = _tekst(tx, _popC, 22, _popSkygge, o);
        _tegn(canvas, tp, w / 2, popTop + tp.height / 2 + dy, s);
      }
    }
  }

  void _tegn(Canvas canvas, TextPainter tp, double cx, double cy, double s) {
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(s, s);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  void _tomTp() {
    for (final t in _tp.values) {
      t.dispose();
    }
    _tp.clear();
  }

  /// The screen is gone.
  void dispose() => _tomTp();
}

class _Ft {
  String tx = '';
  Color c = Colors.white;
  double x = 0, y = 0, dy = 0, ms = 1, t0 = -1e9;
  bool fly = false;
  Offset til = Offset.zero;
}

class _Fl {
  double x0 = 0, y0 = 0, ms = 1, t0 = -1e9;
  Offset til = Offset.zero;
}

/// The layer: repaints with the field.
class LopetHudFxMaler extends CustomPainter {
  LopetHudFxMaler(this.fx, {required Listenable repaint, required this.popTop, required this.aegTop, this.aegil, this.sorry}) : super(repaint: repaint);

  final LopetHudFx fx;
  final double popTop, aegTop;
  final ui.Image? aegil, sorry;

  @override
  void paint(Canvas canvas, Size size) => fx.paint(canvas, size, popTop: popTop, aegTop: aegTop, aegil: aegil, sorry: sorry);

  @override
  bool shouldRepaint(LopetHudFxMaler old) => old.fx != fx || old.popTop != popTop || old.aegTop != aegTop || old.aegil != aegil || old.sorry != sorry;
}
