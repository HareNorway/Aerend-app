import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../data/ops/kasse_models.dart';
import '../../common/auth/onboarding_kit.dart';
import '../../common/home/bergen/bergen_kit.dart';
import '../kit/bergen_css.dart';
import '../kit/bergen_kit.dart';
import '../kit/bergen_motion.dart';
import '../kit/svg_sti.dart';
import 'kasse_copy.dart';
import '../kit/bergen_perf.dart';
import 'kurv_beskjed.dart' show KurvTipsEget;
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';
import '../../common/auth/launch/lf_css.dart' show CssShadow;
import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../kit/bergen_bilde.dart';
import '../kit/bergen_pris_tikk.dart';

/// The pieces of the Kurv panel (design L5047–5228), each with the
/// prototype's sizes, colours and shadows. Glass = `linear-gradient(180deg,
/// rgba(255,255,255,.13), rgba(255,255,255,.06))`, `1px rgba(255,255,255,.18)`,
/// `inset 0 1.5px 0 rgba(255,255,255,.28)` and the deep drop shadow, drawn
/// through [BergenCssShadow] so the glass stays clear.

// ── icons ───────────────────────────────────────────────────────────────────

typedef KurvDraw = void Function(Canvas c, Paint p);

class KurvIcon extends StatelessWidget {
  const KurvIcon(this.size, this.draw, {super.key, this.color = Colors.white, this.width = 2, this.fill});

  final double size;
  final KurvDraw draw;
  final Color color;
  final double width;
  final Color? fill;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _IconPainter(draw, color, width, fill));
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.draw, this.color, this.width, this.fill);

  final KurvDraw draw;
  final Color color;
  final double width;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    if (fill != null) draw(canvas, Paint()..color = fill!);
    draw(
      canvas,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.color != color || old.width != width || old.fill != fill;
}

abstract final class KurvIcons {
  /// `M2.8 6.5h10.4v9.2H2.8z · M13.2 9.8h3.5l2.9 3v2.9h-6.4z · wheels`.
  static void truck(Canvas c, Paint p) {
    c.drawRect(const Rect.fromLTWH(2.8, 6.5, 10.4, 9.2), p);
    c.drawPath(
      Path()
        ..moveTo(13.2, 9.8)
        ..lineTo(16.7, 9.8)
        ..lineTo(19.6, 12.8)
        ..lineTo(19.6, 15.7)
        ..lineTo(13.2, 15.7)
        ..close(),
      p,
    );
    c.drawCircle(const Offset(7, 17.8), 1.9, p);
    c.drawCircle(const Offset(16.4, 17.8), 1.9, p);
  }

  /// `M4 9.5h16v10.5H4z · M4 9.5 6.5 4h11L20 9.5 · M9.5 13.5h5`.
  static void bag(Canvas c, Paint p) {
    c.drawRect(const Rect.fromLTWH(4, 9.5, 16, 10.5), p);
    c.drawPath(
      Path()
        ..moveTo(4, 9.5)
        ..lineTo(6.5, 4)
        ..lineTo(17.5, 4)
        ..lineTo(20, 9.5),
      p,
    );
    c.drawLine(const Offset(9.5, 13.5), const Offset(14.5, 13.5), p);
  }

  static void pin(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(12, 21.5)
        ..cubicTo(12, 21.5, 5.5, 15.5, 5.5, 10.5)
        ..arcToPoint(const Offset(18.5, 10.5), radius: const Radius.circular(6.5), largeArc: true)
        ..cubicTo(18.5, 15.5, 12, 21.5, 12, 21.5)
        ..close(),
      p,
    );
    c.drawCircle(const Offset(12, 10.5), 2.3, p);
  }

  static void clock(Canvas c, Paint p) {
    c.drawCircle(const Offset(12, 12), 8.5, p);
    c.drawPath(
      Path()
        ..moveTo(12, 7.5)
        ..lineTo(12, 12)
        ..lineTo(14.8, 13.8),
      p,
    );
  }

  static void card(Canvas c, Paint p) {
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 6, 17, 12.5), const Radius.circular(2.5)), p);
    c.drawLine(const Offset(3.5, 10), const Offset(20.5, 10), p);
  }

  /// Design 21 Nov (A2): the door — the frame on the floor line and the knob (`M6 21V4.5…M3.5 21h17M14.5 12.5h.01`).
  static void door(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(6, 21)
        ..lineTo(6, 4.5)
        ..arcToPoint(const Offset(7.5, 3), radius: const Radius.circular(1.5))
        ..lineTo(16.5, 3)
        ..arcToPoint(const Offset(18, 4.5), radius: const Radius.circular(1.5))
        ..lineTo(18, 21),
      p,
    );
    c.drawLine(const Offset(3.5, 21), const Offset(20.5, 21), p);
    c.drawLine(const Offset(14.5, 12.5), const Offset(14.6, 12.5), p);
  }

  static void map(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(9, 4.5)
        ..lineTo(3.5, 6.6)
        ..lineTo(3.5, 19.6)
        ..lineTo(9, 17.4)
        ..lineTo(15, 19.5)
        ..lineTo(20.5, 17.4)
        ..lineTo(20.5, 4.4)
        ..lineTo(15, 6.6)
        ..close(),
      p,
    );
    c.drawLine(const Offset(9, 4.5), const Offset(9, 17.4), p);
    c.drawLine(const Offset(15, 6.6), const Offset(15, 19.5), p);
  }

  static void chevron(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(9, 5)
        ..lineTo(16, 12)
        ..lineTo(9, 19),
      p,
    );
  }

  static void chevronDown(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(6, 9)
        ..lineTo(12, 15)
        ..lineTo(18, 9),
      p,
    );
  }

  static void plus(Canvas c, Paint p) {
    c.drawLine(const Offset(12, 5), const Offset(12, 19), p);
    c.drawLine(const Offset(5, 12), const Offset(19, 12), p);
  }

  static void minus(Canvas c, Paint p) => c.drawLine(const Offset(6, 12), const Offset(18, 12), p);

  static void cross(Canvas c, Paint p) {
    c.drawLine(const Offset(6, 6), const Offset(18, 18), p);
    c.drawLine(const Offset(18, 6), const Offset(6, 18), p);
  }

  static void check(Canvas c, Paint p) {
    c.drawPath(
      Path()
        ..moveTo(4.5, 12.5)
        ..lineTo(9.5, 17.5)
        ..lineTo(19.5, 6.5),
      p,
    );
  }

  /// `M12 3v18M7 8h7a3 3 0 0 1 0 6H9a3 3 0 0 0 0 6h8` — the kroner sign.
  static void kroner(Canvas c, Paint p) {
    c.drawLine(const Offset(12, 3), const Offset(12, 21), p);
    c.drawPath(
      Path()
        ..moveTo(7, 8)
        ..lineTo(14, 8)
        ..arcToPoint(const Offset(14, 14), radius: const Radius.circular(3))
        ..lineTo(9, 14)
        ..arcToPoint(const Offset(9, 20), radius: const Radius.circular(3), clockwise: false)
        ..lineTo(17, 20),
      p,
    );
  }
}

// ── Lys ─────────────────────────────────────────────────────────────────────

/// Lys plan: the stroke the design gives the mint icons in Lys (`.mk1i`
/// `stroke:#0B6B57`) and the fjord glyphs (`.mku` `stroke:#1E4F5C`).
const Color kurvLysIkon = Color(0xFF0B6B57);
const Color kurvLysGlyf = LysPalett.fjord;

/// Lys plan: a design shadow list (`--lys-kortskygge`, …) as box shadows at
/// scale [s] (outer shadows only; the light cards have no inset).
List<BoxShadow> kurvLysSkygger(List<CssShadow> l, double s) => [
  for (final c in l)
    if (!c.inset)
      BoxShadow(color: c.color, offset: Offset(c.dx * s, c.dy * s), blurRadius: onbBlur(c.blur * s), spreadRadius: c.spread * s),
];

/// Lys plan: `0 4px 8px -5px rgba(23,62,72,.5)` — the light thumbs (`.mk7h`,
/// `.mkbi`, `.mkbd`: `--lys-fjord-fyll`).
List<BoxShadow> kurvLysTommelSkygge(double s) => [
  BoxShadow(color: const Color.fromRGBO(23, 62, 72, .5), offset: Offset(0, 4 * s), blurRadius: onbBlur(8 * s), spreadRadius: -5 * s),
];

/// `--lys-fjord-fyll` as a gradient.
final LinearGradient kurvLysFjordFyll = cssLinear(180, const [Color(0xFF235E6D), Color(0xFF124A58)]);

// ── glass ───────────────────────────────────────────────────────────────────

/// A glass card of the panel: `radius`, glass gradient, `.18` border, inset
/// top highlight and the deep shadow (`0 18px 30px -18px` for the tall cards,
/// `0 14px 22px -14px` for the flat ones).
class KurvGlass extends StatelessWidget {
  const KurvGlass({
    super.key,
    required this.radius,
    required this.padding,
    required this.child,
    this.deep = true,
    this.transparent = false,
    this.lysSkygge = true,
  });

  final double radius;
  final EdgeInsetsGeometry padding;
  final Widget child;
  final bool deep;

  /// `kurvKortBg: transparent` — the lines card in the empty state.
  final bool transparent;

  /// Lys plan: the card's light shadow — `--lys-kortskygge` (`kurvKortSh`,
  /// `.mk7d`, `.mk77`), or none (`.mk79`, the Endre card).
  final bool lysSkygge;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // Lys plan: `--lys-hvit` with `--lys-kant` and no inset (`.mk71`, `.mk79`,
    // `.mk7d`, `.mk77`, `kurvKortBg` / `kurvKortSh`).
    final lys = context.lys;
    return BergenCssShadow(
      radius: radius,
      shadows: transparent
          ? const []
          : lys
          ? (lysSkygge ? kurvLysSkygger(LysPalett.kortskygge, s) : const [])
          : [
              BoxShadow(
                color: rgba(4, 18, 26, .9),
                offset: Offset(0, (deep ? 18 : 14) * s),
                blurRadius: onbBlur((deep ? 30 : 22) * s),
                spreadRadius: -(deep ? 18 : 14) * s,
              ),
            ],
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: !transparent && lys ? LysPalett.hvit : null,
          gradient: transparent || lys ? null : cssLinear(180, [rgba(255, 255, 255, .13), rgba(255, 255, 255, .06)]),
          border: Border.all(color: context.aeM(rgba(255, 255, 255, .18), LysPalett.kantFarge)),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            child,
            // On the card's edge: the Stack sits inside the padding.
            if (!transparent)
              bergenInsetTop(radius: radius, height: 1.5 * s, alpha: lys ? 0 : .28, pad: padding.resolve(TextDirection.ltr)),
          ],
        ),
      ),
    );
  }
}

/// The frosted paper card of Flere valg (`rgba(255,255,255,.62)`, blur 26,
/// `1px rgba(255,255,255,.9)`, `stigOpp .3s cubic-bezier(.2,.9,.3,1)`).
class KurvFrost extends StatelessWidget {
  const KurvFrost({super.key, required this.child, this.radius = 22, this.blur = true});

  final Widget child;
  final double radius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return BergenOnce(
      durationMs: 300,
      child: BergenCssShadow(
        radius: radius * s,
        shadows: [
          BoxShadow(
            color: rgba(120, 80, 40, .14),
            offset: Offset(0, 2 * s),
            blurRadius: onbBlur(3 * s),
            spreadRadius: -1 * s,
          ),
          BoxShadow(
            color: rgba(90, 60, 30, .5),
            offset: Offset(0, 18 * s),
            blurRadius: onbBlur(30 * s),
            spreadRadius: -18 * s,
          ),
        ],
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius * s),
          child: BackdropFilter(
            enabled: BergenPerf.blurOn(context, secondary: true),
            filter: blur
                ? BergenPerf.blur(context, 26 * s, 26 * s)
                : ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0),
            child: Container(
              padding: EdgeInsets.fromLTRB(14 * s, 12 * s, 14 * s, 12 * s),
              decoration: BoxDecoration(
                color: rgba(255, 255, 255, .62),
                borderRadius: BorderRadius.circular(radius * s),
                border: Border.all(color: rgba(255, 255, 255, .9)),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  child,
                  bergenInsetTop(radius: radius * s, height: 1.5 * s, alpha: .95, pad: EdgeInsets.fromLTRB(14 * s, 12 * s, 14 * s, 12 * s)),
                ],
              ),
            ),
          ),
        ),
      ),
      builder: (context, p, child) {
        final q = const Cubic(.2, .9, .3, 1).transform(p);
        return Opacity(
          opacity: q,
          child: Transform.translate(offset: Offset(0, 26 * (1 - q) * s), child: child),
        );
      },
    );
  }
}

// ── Levering / Henting ──────────────────────────────────────────────────────

/// The thumb toggle (design L5049–5054): `#EEE9DF` track with inset shadows,
/// the teal thumb (`165deg #2A6272→#1E4F5C`, `inset 0 1.5px 0 …, 0 2px 0
/// rgba(11,38,45,.85), 0 7px 11px -5px …`) sliding `.5s cubic-bezier(.3,1.25,.4,1)`;
/// labels 12.5px 800 white / `#55504A` with the truck and bag icons.
class KurvModus extends StatelessWidget {
  const KurvModus({super.key, required this.pickup, required this.onMode, this.leveringAv = false});

  final bool pickup;
  final ValueChanged<bool> onMode;

  /// Dispatch v1: delivery the gate has closed — the Levering side is greyed and a tap on it does nothing.
  final bool leveringAv;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      padding: EdgeInsets.all(4 * s),
      decoration: BoxDecoration(
        color: const Color(0xFFEEE9DF),
        borderRadius: BorderRadius.circular(999),
        boxShadow: [BoxShadow(color: rgba(255, 255, 255, .7), offset: Offset(0, 1 * s))],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 5 * s) / 2;
          final halv = box.maxWidth / 2;
          // Bug-11 (TestFlight feedback 2026-11-14, «the toggle here has a bug»): the labels used to flip white/dark the
          // moment you tapped while the thumb took .5 s to slide over — mid-way the leaving label went dark on the dark
          // thumb and the arriving one white on the cream track, so both vanished. The thumb's position is animated here
          // and each label is drawn twice: dark on the track, white clipped to where the thumb is on this frame.
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: pickup ? 1 : 0),
            duration: BergenTokens.motion(context, const Duration(milliseconds: 500)),
            curve: const Cubic(.3, 1.25, .4, 1),
            builder: (context, t, _) {
              final venstre = t * (w + 5 * s);
              Widget etikett(bool m, String label, KurvDraw draw, {required bool lys}) {
                final farge = lys ? Colors.white : const Color(0xFF55504A);
                final stil = bText(context, 12.5, weight: FontWeight.w800, letterSpacingEm: -.01, color: farge);
                return Padding(
                  padding: EdgeInsets.symmetric(vertical: 10 * s),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      KurvIcon(15 * s, draw, color: farge),
                      SizedBox(width: 7 * s),
                      // The white copy is a RichText: the screen reader and the finders see one label.
                      if (lys) RichText(text: TextSpan(text: label, style: stil), textScaler: MediaQuery.textScalerOf(context)) else Text(label, style: stil),
                    ],
                  ),
                );
              }

              // Not clipped, as in the design (the track has no `overflow:hidden`): the thumb's spring curve
              // overshoots its end by ~7 % and must stay round while it does — the default hard-edge clip sliced
              // its end flat on the way to «Henting» — and its drop shadow must not be cut at the ends.
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // inset 0 1.5px 3px rgba(35,32,29,.14) — the track's dip.
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            rgba(35, 32, 29, .14),
                            rgba(35, 32, 29, 0),
                            rgba(255, 255, 255, 0),
                            rgba(255, 255, 255, .9),
                          ],
                          stops: const [0, .18, .9, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    key: const Key('a1_kasse_modus_tommel'),
                    left: venstre,
                    top: 0,
                    bottom: 0,
                    width: w,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: cssLinear(165, const [Color(0xFF2A6272), Color(0xFF1E4F5C)]),
                        boxShadow: [
                          BoxShadow(color: rgba(11, 38, 45, .85), offset: Offset(0, 2 * s)),
                          BoxShadow(
                            color: rgba(15, 45, 55, .7),
                            offset: Offset(0, 7 * s),
                            blurRadius: onbBlur(11 * s),
                            spreadRadius: -5 * s,
                          ),
                        ],
                      ),
                      child: Stack(children: [bergenInsetTop(radius: 999, height: 1.5 * s, alpha: .28)]),
                    ),
                  ),
                  Row(
                    children: [
                      for (final (m, label, draw) in [
                        (false, KasseCopy.a1_kasse_levering, KurvIcons.truck),
                        (true, KasseCopy.a1_kasse_henting, KurvIcons.bag),
                      ])
                        Expanded(
                          child: OnbPressable(
                            key: Key(m ? 'a1_kasse_henting' : 'a1_kasse_levering'),
                            onTap: () {
                              if (!m && leveringAv) return;
                              onMode(m);
                            },
                            pressDy: !m && leveringAv ? 0 : 1.5,
                            child: Opacity(
                              opacity: !m && leveringAv ? .45 : 1,
                              child: Stack(
                                children: [
                                  etikett(m, label, draw, lys: false),
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: ExcludeSemantics(
                                        child: ClipRect(
                                          clipper: KasseTommelKlipp(venstre - (m ? halv : 0), w),
                                          child: etikett(m, label, draw, lys: true),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Bug-11: the part of a Levering / Henting label that lies under the sliding thumb, in the label's own coordinates
/// ([venstre] the thumb's left edge from the label's, [bredde] its width) — the white copy shows only there.
class KasseTommelKlipp extends CustomClipper<Rect> {
  const KasseTommelKlipp(this.venstre, this.bredde);

  final double venstre, bredde;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(venstre, -size.height, bredde, size.height * 3);

  @override
  bool shouldReclip(KasseTommelKlipp oldClipper) => oldClipper.venstre != venstre || oldClipper.bredde != bredde;
}

// ── lines ───────────────────────────────────────────────────────────────────

/// One cart line (L6194): the 48 tile, then name (13.5px 800) and «n stk. ·
/// pris kr per stk.» (11px 700 white .6) with the sum on the right (Plus
/// Jakarta 14.5px + «kr» 10px white .5), and under them the dark stepper
/// (`rgba(0,0,0,.2)`, inset) with its two 32 glass keys.
class KurvLinje extends StatelessWidget {
  const KurvLinje({super.key, required this.line, required this.onMinus, required this.onPlus});

  final KurvLine line;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  /// A secured Forundringspose just landed on its row (`upTilKurv`, new
  /// Bergen L19960): the row with this product greets it — its picture
  /// bounces and the row glows mint. Set by the flight, cleared here.
  static final ValueNotifier<int?> landet = ValueNotifier<int?>(null);

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // Lys plan (`(erKurv)`): `.mkb` / `.mk2m` / `.mk73` text, `.mk72` rule,
    // `.mk74` stepper, `.mk75` keys with the `.mku` glyphs.
    final lys = context.lys;
    Widget button(String label, KurvDraw draw, VoidCallback onTap, Key key) => Semantics(
      button: true,
      label: label,
      child: OnbPressable(
        key: key,
        onTap: onTap,
        pressDy: 1.5,
        child: Container(
          width: 32 * s,
          height: 32 * s,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: lys ? LysPalett.hvit : null,
            gradient: lys ? null : cssLinear(180, [rgba(255, 255, 255, .2), rgba(255, 255, 255, .1)]),
            boxShadow: lys ? [BoxShadow(color: LysPalett.kantFarge, spreadRadius: 1 * s)] : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const SizedBox.expand(),
              bergenInsetTop(radius: 16 * s, height: 1 * s, alpha: lys ? 0 : .3),
              KurvIcon(11 * s, draw, width: 3, color: context.aeM(Colors.white, kurvLysGlyf)),
            ],
          ),
        ),
      ),
    );
    return _LandGlod(
      productId: line.productId,
      child: Container(
      key: Key('a1_kasse_linje_${line.cartId}'),
      padding: EdgeInsets.symmetric(vertical: 12 * s),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.aeM(rgba(255, 255, 255, .1), LysPalett.skille))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The flight's target (found by this key) and its bounce.
          KeyedSubtree(key: ValueKey('kurv_flis_${line.productId}'), child: _LandHopp(productId: line.productId, child: KurvFlis(imageUrl: line.imageUrl))),
          SizedBox(width: 12 * s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            line.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: bText(context, 13.5, weight: FontWeight.w800, letterSpacingEm: -.01, color: context.aeM(Colors.white, LysPalett.tittel)),
                          ),
                          SizedBox(height: 2 * s),
                          Text(
                            KasseCopy.a1_kasse_stk_pris(line.quantity, KasseCopy.tall(line.unitPrice)),
                            style: bText(context, 11, color: context.aeM(rgba(255, 255, 255, .6), LysPalett.dempet)),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10 * s),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(KasseCopy.tall(line.sum), style: bDisplay(context, 14.5, letterSpacingEm: -.02, color: context.aeM(Colors.white, LysPalett.tittel))),
                        SizedBox(width: 2 * s),
                        Text(
                          'kr',
                          style: bText(context, 10, weight: FontWeight.w800, color: context.aeM(rgba(255, 255, 255, .5), LysPalett.dempet)),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 9 * s),
                Container(
                  padding: EdgeInsets.all(3 * s),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: lys ? LysPalett.dis : null,
                    gradient: lys
                        ? null
                        : LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [rgba(0, 0, 0, .34), rgba(0, 0, 0, .2), rgba(0, 0, 0, .2), rgba(255, 255, 255, .1)],
                            stops: const [0, .14, .96, 1],
                          ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button(
                        KasseCopy.a1_kasse_en_mindre,
                        KurvIcons.minus,
                        onMinus,
                        Key('a1_kasse_minus_${line.cartId}'),
                      ),
                      SizedBox(width: 2 * s),
                      ConstrainedBox(
                        constraints: BoxConstraints(minWidth: 24 * s),
                        child: Text(
                          '${line.quantity}',
                          key: Key('a1_kasse_antall_${line.cartId}'),
                          textAlign: TextAlign.center,
                          style: bText(context, 12.5, weight: FontWeight.w800, color: context.aeM(Colors.white, LysPalett.tittel)),
                        ),
                      ),
                      SizedBox(width: 2 * s),
                      button(KasseCopy.a1_kasse_en_mer, KurvIcons.plus, onPlus, Key('a1_kasse_plus_${line.cartId}')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// The row's mint glow when its bag lands (1.3 s, ease-out): `box-shadow 0 0
/// 0 2px rgba(92,224,184,.55), 0 0 22px .35` and `rgba(92,224,184,.12)`,
/// peaking at 30 %.
class _LandGlod extends StatefulWidget {
  const _LandGlod({required this.productId, required this.child});

  final int productId;
  final Widget child;

  @override
  State<_LandGlod> createState() => _LandGlodState();
}

class _LandGlodState extends State<_LandGlod> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  @override
  void initState() {
    super.initState();
    KurvLinje.landet.addListener(_paa);
  }

  void _paa() {
    if (KurvLinje.landet.value != widget.productId) return;
    _c.forward(from: 0);
    // The picture's bounce reads the same signal; clear it after both start.
    WidgetsBinding.instance.addPostFrameCallback((_) => KurvLinje.landet.value = null);
  }

  @override
  void dispose() {
    KurvLinje.landet.removeListener(_paa);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      if (!_c.isAnimating) return child!;
      final k = kf(Curves.easeOut.transform(_c.value), const [0, .3, 1], const [0, 1, 0], const Cubic(0, 0, 1, 1));
      return DecoratedBox(
        decoration: CssDecoration(
          color: Color.fromRGBO(92, 224, 184, .12 * k),
          boxShadow: [
            BoxShadow(color: Color.fromRGBO(92, 224, 184, .55 * k), spreadRadius: 2),
            BoxShadow(color: Color.fromRGBO(92, 224, 184, .35 * k), blurRadius: 11),
          ],
        ),
        child: child,
      );
    },
  );
}

/// The row picture's bounce when its bag lands (520 ms, cubic-bezier(.3,1.3,
/// .5,1)): scale 1 → 1.18 / −5° (35 %) → .95 / 2° (70 %) → 1.
class _LandHopp extends StatefulWidget {
  const _LandHopp({required this.productId, required this.child});

  final int productId;
  final Widget child;

  @override
  State<_LandHopp> createState() => _LandHoppState();
}

class _LandHoppState extends State<_LandHopp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    KurvLinje.landet.addListener(_paa);
  }

  void _paa() {
    if (KurvLinje.landet.value == widget.productId) _c.forward(from: 0);
  }

  @override
  void dispose() {
    KurvLinje.landet.removeListener(_paa);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      if (!_c.isAnimating) return child!;
      final p = const Cubic(.3, 1.3, .5, 1).transform(_c.value);
      const at = [0.0, .35, .7, 1.0];
      final sc = kf(p, at, const [1, 1.18, .95, 1], const Cubic(0, 0, 1, 1));
      final r = kf(p, at, const [0, -5, 2, 0], const Cubic(0, 0, 1, 1));
      return Transform.rotate(angle: r * 3.14159265 / 180, child: Transform.scale(scale: sc, child: child));
    },
  );
}

/// The product tile (`48 r16 {{tint}}`, the white rim and plate shadow, the
/// radial sheen): the product photo when there is one, else the design's
/// cloche (`#ico-mat`) on the warm tint.
class KurvFlis extends StatelessWidget {
  const KurvFlis({super.key, this.imageUrl, this.size = 48, this.radius = 16});

  final String? imageUrl;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final d = size * s;
    return Container(
      width: d,
      height: d,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius * s),
        gradient: cssLinear(165, const [Color(0xFFF6D9B4), Color(0xFFD2854A)]),
        boxShadow: [
          BoxShadow(color: rgba(255, 255, 255, .6), spreadRadius: 1 * s),
          BoxShadow(color: rgba(190, 170, 140, .6), offset: Offset(0, 2 * s)),
          BoxShadow(
            color: rgba(60, 35, 10, .55),
            offset: Offset(0, 8 * s),
            blurRadius: onbBlur(13 * s),
            spreadRadius: -7 * s,
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: d * 8 / 48,
            top: d * 9 / 48,
            width: d * 30 / 48,
            height: d * 28 / 48,
            child: bergenSvg('ico_mat', fit: BoxFit.contain),
          ),
          if (imageUrl != null && imageUrl!.isNotEmpty)
            BergenBilde.nett(cacheWidth: BergenPerf.decodeWidth, imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          Positioned(
            left: -.14 * d,
            top: -.3 * d,
            width: .74 * d,
            height: .8 * d,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [rgba(255, 255, 255, .5), rgba(255, 255, 255, 0)],
                  stops: const [0, .7],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: d * 15 / 48,
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: cssLinear(180, [rgba(60, 35, 10, 0), rgba(60, 35, 10, .2)])),
            ),
          ),
          bergenInsetTop(radius: radius * s, height: 2 * s, alpha: .7),
        ],
      ),
    );
  }
}

/// «Legg til noe mer · Glemte du drikke?» (design L5150).
class KurvLeggMer extends StatelessWidget {
  const KurvLeggMer({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return GestureDetector(
      key: const Key('a1_kasse_legg_mer'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 10 * s),
        child: Row(
          children: [
            KurvIcon(13 * s, KurvIcons.plus, color: context.aeM(const Color(0xFF5CE0B8), kurvLysIkon), width: 2.6),
            SizedBox(width: 8 * s),
            Flexible(
              child: Text(
                KasseCopy.a1_kasse_legg_mer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bText(context, 12, weight: FontWeight.w800, color: context.aeM(const Color(0xFF5CE0B8), LysPalett.mintTekst)),
              ),
            ),
            SizedBox(width: 8 * s),
            const Spacer(),
            Flexible(
              child: Text(
                KasseCopy.a1_kasse_glemte_drikke,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: bText(context, 10.5, color: context.aeM(rgba(255, 255, 255, .5), LysPalett.dempet)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── empty ───────────────────────────────────────────────────────────────────

/// `tomKurv` (design L5101–5120): Ægil pushing the empty cart (`aegSkyv`,
/// `tomVipp`), the glow and the two `damp` dots, the ÆGIL bubble on
/// `bobleInn .38s cubic-bezier(.25,1.25,.45,1)` and the «Bla gjennom Bergen»
/// 3D button.
class KurvTom extends StatelessWidget {
  const KurvTom({super.key, required this.onBrowse, this.tilbud = const []});

  final VoidCallback onBrowse;

  /// «Tilbud i kveld · Rett i kurven» (L6215): the night's offers.
  final List<Widget> tilbud;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // Lys plan (`(tomKurv)`): the `.mk76` bubble, `.mk13` kicker, `.mkb` /
    // `.mkd` text; the stage and the orange CTA are the same in both.
    final lys = context.lys;
    return Column(
      key: const Key('a1_kasse_tom'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(0, 6 * s, 0, 18 * s),
          child: Column(
            children: [
              SizedBox(
                width: 244 * s,
                height: 150 * s,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 22 * s,
                      top: 22 * s,
                      width: 200 * s,
                      height: 104 * s,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [rgba(220, 233, 236, .55), rgba(220, 233, 236, 0)],
                            stops: const [0, .7],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18 * s,
                      bottom: 6 * s,
                      width: 196 * s,
                      height: 16 * s,
                      child: onbBlurred(
                        2 * s,
                        DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [rgba(35, 32, 29, .26), rgba(35, 32, 29, 0)],
                              stops: const [0, .72],
                            ),
                          ),
                        ),
                      ),
                    ),
                    for (final (l, t, d, a, delay) in [(24.0, 18.0, 8.0, .18, 0.0), (206.0, 30.0, 6.0, .14, 1800.0)])
                      Positioned(
                        left: l * s,
                        top: t * s,
                        width: d * s,
                        height: d * s,
                        child: BergenLoop(
                          durationMs: 4600,
                          delayMs: delay,
                          builder: (context, p, _) => Opacity(
                            opacity: p == null
                                ? 0
                                : kf(Curves.easeOut.transform(p), const [0, .2, 1], const [0, .7, 0]),
                            child: DecoratedBox(
                              decoration: BoxDecoration(shape: BoxShape.circle, color: rgba(30, 79, 92, a)),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: -2 * s,
                      bottom: 8 * s,
                      width: 128 * s,
                      child: BergenLoop(
                        durationMs: 3400,
                        child: Image.asset('assets/images/dashboard/side.png', width: 128 * s, fit: BoxFit.contain),
                        builder: (context, p, child) {
                          final q = p ?? 0;
                          return Transform(
                            alignment: Alignment.bottomCenter,
                            transform: Matrix4.identity()
                              ..scale(-1.0, 1.0)
                              ..translate(0.0, kf(q, const [0, .5, 1], const [0, -2.5, 0], Curves.easeInOut) * s)
                              ..rotateZ(kf(q, const [0, .5, 1], const [1, -1.5, 1], Curves.easeInOut) * math.pi / 180),
                            child: child,
                          );
                        },
                      ),
                    ),
                    Positioned(
                      left: 86 * s,
                      bottom: 10 * s,
                      width: 112 * s,
                      height: 86 * s,
                      child: BergenLoop(
                        durationMs: 3400,
                        child: CustomPaint(painter: _CartPainter(s)),
                        builder: (context, p, child) {
                          final q = p ?? 0;
                          return Transform(
                            alignment: const Alignment(.4, 1),
                            transform: Matrix4.identity()
                              ..rotateZ(kf(q, const [0, .5, 1], const [-7, -2, -7], Curves.easeInOut) * math.pi / 180)
                              ..translate(0.0, kf(q, const [0, .5, 1], const [0, -3, 0], Curves.easeInOut) * s),
                            child: child,
                          );
                        },
                      ),
                    ),
                    // Gamification plan Step 10 (design «Kurv · Ægils arm»): the three-part arm over the cart, waving in
                    // the same 3.4 s as Ægil and the cart (aegArmO / aegArmU / aegArmH).
                    Positioned.fill(
                      child: IgnorePointer(
                        child: BergenLoop(
                          durationMs: 3400,
                          builder: (context, p, _) => CustomPaint(key: const Key('kurv-aegil-arm'), painter: _AegilArm(p ?? 0, s)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 2 * s),
              BergenOnce(
                durationMs: 380,
                builder: (context, p, child) {
                  final q = const Cubic(.25, 1.25, .45, 1).transform(p);
                  return Opacity(
                    opacity: q.clamp(0, 1),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..translate(0.0, 8 * (1 - q) * s)
                        ..scale(.6 + .4 * q),
                      child: child,
                    ),
                  );
                },
                child: ConstrainedBox(
                  // `max-width:270px` on the content box, plus the 14px padding and border.
              constraints: BoxConstraints(maxWidth: 300 * s),
                  child: BergenCssShadow(
                    radius: 18 * s,
                    shadows: lys
                        ? const []
                        : [
                            BoxShadow(
                              color: rgba(4, 18, 26, .85),
                              offset: Offset(0, 16 * s),
                              blurRadius: onbBlur(24 * s),
                              spreadRadius: -14 * s,
                            ),
                          ],
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 11 * s),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(18 * s),
                          topRight: Radius.circular(18 * s),
                          bottomRight: Radius.circular(18 * s),
                          bottomLeft: Radius.circular(6 * s),
                        ),
                        color: lys ? LysPalett.mintDis : null,
                        gradient: lys ? null : cssLinear(180, [rgba(255, 255, 255, .16), rgba(255, 255, 255, .08)]),
                        border: Border.all(color: context.aeM(rgba(255, 255, 255, .24), LysPalett.kantFarge)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            KasseCopy.a1_kasse_tom_kicker,
                            style: bText(
                              context,
                              9,
                              weight: FontWeight.w800,
                              letterSpacingEm: .06,
                              color: context.aeM(const Color(0xFF5CE0B8), LysPalett.mintTekst),
                            ),
                          ),
                          SizedBox(height: 2 * s),
                          Text(
                            KasseCopy.a1_kasse_tom_title,
                            style: bDisplay(context, 13, letterSpacingEm: -.015, height: 1.3, color: context.aeM(Colors.white, LysPalett.tittel)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 14 * s),
              OnbPressable(
                onTap: onBrowse,
                pressDy: 3,
                child: Container(
                  key: const Key('a1_kasse_tom_cta'),
                  padding: EdgeInsets.symmetric(horizontal: 20 * s, vertical: 12 * s),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16 * s),
                    gradient: cssLinear(160, const [Color(0xFFF2884E), Color(0xFFE0662C)]),
                    boxShadow: [
                      BoxShadow(color: rgba(150, 60, 15, .8), offset: Offset(0, 3 * s)),
                      BoxShadow(
                        color: rgba(120, 50, 10, .9),
                        offset: Offset(0, 14 * s),
                        blurRadius: onbBlur(22 * s),
                        spreadRadius: -12 * s,
                      ),
                    ],
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(KasseCopy.a1_kasse_tom_cta, style: bDisplay(context, 13.5, letterSpacingEm: 0)),
                          SizedBox(width: 8 * s),
                          KurvIcon(13 * s, KurvIcons.chevron, width: 3.2),
                        ],
                      ),
                      bergenInsetTop(radius: 16 * s, height: 1.5 * s, alpha: .35, pad: EdgeInsets.symmetric(horizontal: 20 * s, vertical: 12 * s)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (tilbud.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(4 * s, 6 * s, 4 * s, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(KasseCopy.a1_kasse_tom_tilbud, style: bDisplay(context, 14, letterSpacingEm: -.015, color: context.aeM(Colors.white, LysPalett.tittel))),
                ),
                Text(KasseCopy.a1_kasse_tom_rett, style: bText(context, 10.5, color: context.aeM(rgba(255, 255, 255, .55), LysPalett.dempet))),
              ],
            ),
          ),
          SizedBox(height: 9 * s),
          for (var i = 0; i < tilbud.length; i++) ...[if (i > 0) SizedBox(height: 8 * s), tilbud[i]],
          SizedBox(height: 12 * s),
        ],
      ],
    );
  }
}

/// The empty cart (design L5112–5117), 112×86.
class _CartPainter extends CustomPainter {
  const _CartPainter(this.s);

  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(s);
    final grey = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF9FB6C2);
    canvas.drawPath(
      Path()
        ..moveTo(2, 34)
        ..lineTo(15, 34)
        ..lineTo(24, 26),
      grey..strokeWidth = 4.5,
    );
    final basket = Path()
      ..moveTo(23, 25)
      ..lineTo(96, 25)
      ..lineTo(85, 58)
      ..lineTo(34, 58)
      ..close();
    canvas.drawPath(basket, Paint()..color = rgba(220, 233, 236, .5));
    canvas.drawPath(basket, grey..strokeWidth = 4);
    final bars = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4
      ..color = rgba(159, 182, 194, .7);
    canvas.drawLine(const Offset(42, 28), const Offset(47, 55), bars);
    canvas.drawLine(const Offset(58, 28), const Offset(60, 55), bars);
    canvas.drawLine(const Offset(74, 28), const Offset(73, 55), bars);
    canvas.drawLine(const Offset(28, 39), const Offset(92, 39), bars..color = rgba(159, 182, 194, .6));
    for (final cx in [44.0, 78.0]) {
      canvas.drawCircle(Offset(cx, 70), 7.5, Paint()..color = const Color(0xFFEAF1F3));
      canvas.drawCircle(Offset(cx, 70), 7.5, grey..strokeWidth = 3.5);
    }
  }

  @override
  bool shouldRepaint(_CartPainter old) => old.s != s;
}

// ── Endre rows ──────────────────────────────────────────────────────────────

/// The mint glass behind «Endre ›» and the Flere-valg key: `180deg
/// rgba(130,242,210,.3) → rgba(92,224,184,.1)`, inset top .32, inset bottom
/// `rgba(4,30,26,.32)`, the `rgba(92,224,184,.38)` ring and the drop.
///
/// Lys plan ([lys]): `--lys-mint-dis` and no shadow (`.mk7b`, `.mk7c`); the
/// ring turns transparent so the size stays.
BoxDecoration kurvMintGlass(double s, {BoxShape shape = BoxShape.rectangle, bool lys = false}) => CssDecoration(
  shape: shape,
  borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(999),
  color: lys ? LysPalett.mintDis : null,
  gradient: lys ? null : cssLinear(180, [rgba(130, 242, 210, .3), rgba(92, 224, 184, .1)]),
  border: Border.all(color: lys ? const Color(0x00000000) : rgba(92, 224, 184, .38)),
  boxShadow: lys
      ? null
      : [
          BoxShadow(color: rgba(3, 16, 24, .85), offset: Offset(0, 9 * s), blurRadius: onbBlur(12 * s), spreadRadius: -7 * s),
        ],
);

/// «Endre ›» (L6230): `min-height 34; 0 12`, mint 11.5px 800 −.01em with the
/// `11/3.2` chevron; «Se fullt kart» carries the map icon instead.
class KurvEndrePill extends StatelessWidget {
  const KurvEndrePill({super.key, required this.label, required this.onTap, this.icon, this.ned = false, this.aapen = false});

  final String label;
  final VoidCallback onTap;
  final KurvDraw? icon;

  /// Design 21 Nov (A2): a down chevron that turns up while the row is open (the door row's «Legg til» / «Ferdig»).
  final bool ned;
  final bool aapen;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // Lys plan (`.mk7b` text / `.mk1i` icons): mint-tekst on mint-dis.
    final lys = context.lys;
    final mint = lys ? LysPalett.mintTekst : const Color(0xFF5CE0B8);
    final ikon = lys ? kurvLysIkon : const Color(0xFF5CE0B8);
    return OnbPressable(
      onTap: onTap,
      pressDy: 2,
      child: Stack(
        children: [
          Container(
        constraints: BoxConstraints(minHeight: 34 * s),
        padding: EdgeInsets.symmetric(horizontal: (icon == null ? 12 : 13) * s),
        alignment: Alignment.center,
        decoration: kurvMintGlass(s, lys: lys),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [rgba(4, 30, 26, 0), rgba(4, 30, 26, 0), rgba(4, 30, 26, lys ? 0 : .32)],
            stops: const [0, .8, 1],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[KurvIcon(13 * s, icon!, color: ikon), SizedBox(width: 5 * s)],
                Text(
                  label,
                  style: bText(context, 11.5, weight: FontWeight.w800, letterSpacingEm: -.01, color: mint),
                ),
                if (icon == null) ...[
                  SizedBox(width: 4 * s),
                  if (ned)
                    AnimatedRotation(
                      turns: aapen ? .5 : 0,
                      duration: BergenTokens.motion(context, const Duration(milliseconds: 280)),
                      curve: const Cubic(.3, 1.2, .5, 1),
                      child: KurvIcon(11 * s, KurvIcons.chevronDown, color: ikon, width: 3.2),
                    )
                  else
                    KurvIcon(11 * s, KurvIcons.chevron, color: ikon, width: 3.2),
                ],
              ],
            ),
          ],
        ),
      ),
          // On the pill's own edge (the content above is only as tall as its text).
          bergenInsetTop(radius: 999, height: 1.5 * s, alpha: lys ? 0 : .32),
        ],
      ),
    );
  }
}

/// The raised teal icon tile of the rows (`36 r13 160deg #3F8798 → #27606F
/// 52% → #1A4654`, inset top .32 and bottom `rgba(4,20,28,.42)`, the faint
/// ring and the drop) with its mint 17px icon — or orange for the door row.
class KurvRadFlis extends StatelessWidget {
  const KurvRadFlis({super.key, required this.icon, this.orange = false});

  final KurvDraw icon;
  final bool orange;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    // Lys plan (`.mk7a`): `--lys-dis`, no shadow, the `.mk1i` icon; the
    // orange door tile (`.mk4`) stays.
    final lys = context.lys && !orange;
    return Container(
      width: 36 * s,
      height: 36 * s,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13 * s),
        color: lys ? LysPalett.dis : null,
        gradient: orange
            ? cssLinear(160, const [Color(0xFFF68450), Color(0xFFE65A28)])
            : lys
            ? null
            : cssLinear(160, const [Color(0xFF3F8798), Color(0xFF27606F), Color(0xFF1A4654)], const [0, .52, 1]),
        border: orange ? null : Border.all(color: lys ? const Color(0x00000000) : rgba(255, 255, 255, .07)),
        boxShadow: lys ? null : [
          BoxShadow(
            color: rgba(3, 16, 24, .8),
            offset: Offset(0, 9 * s),
            blurRadius: onbBlur(12 * s),
            spreadRadius: -6 * s,
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13 * s),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: orange
              ? [rgba(150, 40, 10, 0), rgba(150, 40, 10, 0), rgba(150, 40, 10, .35)]
              : [rgba(4, 20, 28, 0), rgba(4, 20, 28, 0), rgba(4, 20, 28, lys ? 0 : .42)],
          stops: const [0, .78, 1],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const SizedBox.expand(),
          bergenInsetTop(radius: 13 * s, height: 1.5 * s, alpha: orange ? .4 : lys ? 0 : .32),
          KurvIcon(
            orange ? 15 * s : 17 * s,
            icon,
            color: orange ? Colors.white : lys ? kurvLysIkon : const Color(0xFF5CE0B8),
            width: orange ? 1.9 : 2,
          ),
        ],
      ),
    );
  }
}

/// A row of the choices card (L6226–6262): the tile, title 13px 800 −.01em
/// (line-height 1.3), line 11px white .62, and the pill; rows after the first
/// carry a `rgba(255,255,255,.1)` hairline on top.
class KurvEndreRad extends StatelessWidget {
  const KurvEndreRad({
    super.key,
    required this.keyName,
    required this.icon,
    required this.title,
    required this.line,
    required this.action,
    required this.onTap,
    this.actionIcon,
    this.orange = false,
    this.first = false,
    this.lineMaxLines = 1,
    this.merknad,
    this.merknadKey,
  });

  final String keyName;
  final KurvDraw icon;
  final String title;
  final String line;
  final String action;
  final VoidCallback onTap;
  final KurvDraw? actionIcon;
  final bool orange;
  /// Dispatch v1.1: the payment row's «Reserveres nå · trekkes når maten hentes» wraps (the design's line is not cut).
  final int lineMaxLines;
  /// V1-KAS-05: a note in the text column under [line], 3 px down, in the line's own secondary style — the design's
  /// «Mange bestiller nå …» under the time (`bfkSenereVis`, class `mk33`).
  final String? merknad;
  final Key? merknadKey;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      key: Key(keyName),
      padding: EdgeInsets.symmetric(vertical: 12 * s),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: context.aeM(rgba(255, 255, 255, .1), LysPalett.skille))),
      ),
      child: Row(
        children: [
          KurvRadFlis(icon: icon, orange: orange),
          SizedBox(width: 11 * s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: bText(context, 13, weight: FontWeight.w800, letterSpacingEm: -.01, height: 1.3, color: context.aeM(Colors.white, LysPalett.tittel)),
                ),
                if (line.isNotEmpty)
                  Text(
                    line,
                    maxLines: lineMaxLines,
                    overflow: TextOverflow.ellipsis,
                    style: bText(context, 11, weight: FontWeight.w600, color: context.aeM(rgba(255, 255, 255, .62), LysPalett.sekundar)),
                  ),
                if (merknad case final m?)
                  Padding(
                    padding: EdgeInsets.only(top: 3 * s),
                    child: Text(
                      m,
                      key: merknadKey,
                      style: bText(context, 11, weight: FontWeight.w600, height: 1.4, color: context.aeM(rgba(255, 255, 255, .62), LysPalett.sekundar)),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: 8 * s),
          KurvEndrePill(label: action, onTap: onTap, icon: actionIcon),
        ],
      ),
    );
  }
}

/// «Gi litt ekstra til budet?» (L6301): the glass card with the heart tile
/// and the dark track whose white thumb springs between 0 / 15 / 25 / 40 kr
/// (`.45s cubic-bezier(.34,1.56,.64,1)`); it rises in on `stigOpp`.
class KurvTips extends StatelessWidget {
  const KurvTips({super.key, required this.tip, required this.onTip, this.egetController, this.onEget, this.butikk});

  /// Partner Self-Delivery v2.1: the store that delivers, and gets the tip; null = an Ærend courier.
  final String? butikk;

  final int tip;
  final ValueChanged<int> onTip;

  /// Onboarding Step 7 (#19): «Eget beløp» — the chip thumb fades while a
  /// custom amount is set (`tipsTommelOp`).
  final TextEditingController? egetController;
  final ValueChanged<String>? onEget;

  static const verdier = [0, 15, 25, 40];

  static void hjerte(Canvas c, Paint p) {
    c.drawPath(svgSti('M12 20s-7-4.4-7-9.6A3.9 3.9 0 0 1 12 8a3.9 3.9 0 0 1 7 2.4C19 15.6 12 20 12 20z'), p);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    final i = math.max(0, verdier.indexOf(tip));
    final egetPaa = (egetController?.text ?? '').isNotEmpty;
    // Lys plan (`(kFlere)`): `.mk7g` track, `.mk7h` thumb, `tf` labels.
    final lys = context.lys;
    return BergenOnce(
      durationMs: 300,
      builder: (context, p, child) {
        final q = const Cubic(.2, .9, .3, 1).transform(p);
        return Opacity(
          opacity: q,
          child: Transform.translate(offset: Offset(0, 26 * (1 - q) * s), child: child),
        );
      },
      child: KurvGlass(
        key: const Key('a1_kasse_tips'),
        radius: 22 * s,
        padding: EdgeInsets.all(14 * s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const KurvRadFlis(icon: hjerte),
                SizedBox(width: 11 * s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        KasseCopy.tips_title(butikk),
                        style: bText(context, 13, weight: FontWeight.w800, letterSpacingEm: -.01, color: context.aeM(Colors.white, LysPalett.tittel)),
                      ),
                      Text(
                        KasseCopy.tips_line(butikk),
                        style: bText(context, 11, weight: FontWeight.w600, color: context.aeM(rgba(255, 255, 255, .62), LysPalett.sekundar)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 12 * s),
            Container(
              padding: EdgeInsets.all(4 * s),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: lys ? LysPalett.dis : null,
                gradient: lys
                    ? null
                    : LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [rgba(0, 0, 0, .36), rgba(0, 0, 0, .22), rgba(0, 0, 0, .22), rgba(255, 255, 255, .1)],
                        stops: const [0, .14, .96, 1],
                      ),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final w = box.maxWidth / 4;
                  return SizedBox(
                    height: 38 * s,
                    child: Stack(
                      children: [
                        AnimatedPositioned(
                          duration: BergenTokens.motion(context, const Duration(milliseconds: 450)),
                          curve: const Cubic(.34, 1.56, .64, 1),
                          left: w * i,
                          top: 0,
                          bottom: 0,
                          width: w,
                          child: AnimatedOpacity(
                            opacity: egetPaa ? 0 : 1,
                            duration: const Duration(milliseconds: 250),
                            child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: lys ? kurvLysFjordFyll : cssLinear(180, const [Color(0xFFFFFFFF), Color(0xFFE9EEED)]),
                              boxShadow: lys
                                  ? kurvLysTommelSkygge(s)
                                  : [
                                      BoxShadow(
                                        color: rgba(0, 10, 14, .7),
                                        offset: Offset(0, 6 * s),
                                        blurRadius: onbBlur(10 * s),
                                        spreadRadius: -6 * s,
                                      ),
                                    ],
                            ),
                            foregroundDecoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [rgba(30, 79, 92, 0), rgba(30, 79, 92, lys ? 0 : .14)],
                                stops: const [.6, 1],
                              ),
                            ),
                          ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final v in verdier)
                              Expanded(
                                child: GestureDetector(
                                  key: Key('a1_kasse_tips_$v'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => onTip(v),
                                  child: Center(
                                    child: AnimatedDefaultTextStyle(
                                      duration: const Duration(milliseconds: 300),
                                      style: bText(
                                        context,
                                        12.5,
                                        weight: FontWeight.w800,
                                        color: !egetPaa && tip == v
                                            ? context.aeM(const Color(0xFF1E4F5C), Colors.white)
                                            : context.aeM(rgba(255, 255, 255, .8), LysPalett.sekundar),
                                      ),
                                      child: Text('$v kr'),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (egetController != null && onEget != null) KurvTipsEget(controller: egetController!, onEndret: onEget!),
          ],
        ),
      ),
    );
  }
}

/// One of «Tilbud i kveld» (L6219): the 46 photo tile, name, price, the
/// struck old price and the orange −N % tag, and the round orange «+».
class KurvTilbudRad extends StatelessWidget {
  const KurvTilbudRad({
    super.key,
    required this.navn,
    required this.pris,
    required this.foer,
    required this.rabatt,
    required this.onOpen,
    required this.onAdd,
    this.imageUrl,
  });

  final String navn;
  final String pris;
  final String foer;
  final String rabatt;
  final String? imageUrl;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return OnbPressable(
      onTap: onOpen,
      pressDy: 2,
      child: KurvGlass(
        radius: 18 * s,
        deep: false,
        padding: EdgeInsets.symmetric(horizontal: 11 * s, vertical: 10 * s),
        child: Row(
          children: [
            KurvFlis(imageUrl: imageUrl, size: 46, radius: 14),
            SizedBox(width: 11 * s),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    navn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: bText(context, 12.5, weight: FontWeight.w800, letterSpacingEm: -.015, color: context.aeM(Colors.white, LysPalett.tittel)),
                  ),
                  SizedBox(height: 2 * s),
                  Row(
                    children: [
                      Text(pris, style: bText(context, 12.5, weight: FontWeight.w800, color: context.aeM(Colors.white, LysPalett.tittel))),
                      SizedBox(width: 6 * s),
                      Text(
                        foer,
                        style: bText(
                          context,
                          10,
                          color: context.aeM(rgba(255, 255, 255, .45), LysPalett.dempet),
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      SizedBox(width: 6 * s),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6 * s, vertical: 2 * s),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6 * s),
                          gradient: cssLinear(180, const [Color(0xFFF58A55), Color(0xFFE95C2C)]),
                        ),
                        child: Text(rabatt, style: bText(context, 9, weight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(width: 8 * s),
            OnbPressable(
              onTap: onAdd,
              pressDy: 2.5,
              pressScale: .94,
              child: Container(
                width: 34 * s,
                height: 34 * s,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: cssLinear(160, const [Color(0xFFF58A55), Color(0xFFE95C2C)]),
                  boxShadow: [
                    BoxShadow(
                      color: rgba(180, 70, 30, .85),
                      offset: Offset(0, 7 * s),
                      blurRadius: onbBlur(11 * s),
                      spreadRadius: -6 * s,
                    ),
                    BoxShadow(color: rgba(150, 55, 20, .9), offset: Offset(0, 2 * s)),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const SizedBox.expand(),
                    bergenInsetTop(radius: 17 * s, height: 1.5 * s, alpha: .4),
                    KurvIcon(15 * s, KurvIcons.plus, width: 3),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A paper chip of the pickup card (`pv/pf/ps`): teal when on, white when off.
class KurvChip extends StatelessWidget {
  const KurvChip({super.key, required this.label, required this.on, required this.onTap, this.padding = 12});

  final String label;
  final bool on;
  final VoidCallback onTap;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return OnbPressable(
      onTap: onTap,
      pressDy: 1.5,
      child: AnimatedContainer(
        duration: BergenTokens.motion(context, const Duration(milliseconds: 200)),
        padding: EdgeInsets.symmetric(horizontal: padding * s, vertical: 8 * s),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: on
              ? cssLinear(165, const [Color(0xFF2A6272), Color(0xFF1E4F5C)])
              : cssLinear(180, const [Color(0xFFFFFFFF), Color(0xFFF1ECE1)]),
          boxShadow: on
              ? [
                  BoxShadow(color: rgba(11, 38, 45, .9), offset: Offset(0, 2 * s)),
                  BoxShadow(
                    color: rgba(15, 45, 55, .8),
                    offset: Offset(0, 7 * s),
                    blurRadius: onbBlur(11 * s),
                    spreadRadius: -6 * s,
                  ),
                ]
              : [
                  BoxShadow(color: rgba(255, 255, 255, .95), spreadRadius: 1),
                  BoxShadow(color: const Color(0xFFD9D2C4), offset: Offset(0, 1.5 * s)),
                  BoxShadow(color: rgba(90, 74, 48, .26), offset: Offset(0, 3 * s)),
                  BoxShadow(
                    color: rgba(35, 32, 29, .45),
                    offset: Offset(0, 7 * s),
                    blurRadius: onbBlur(11 * s),
                    spreadRadius: -7 * s,
                  ),
                ],
        ),
        child: Text(
          label,
          style: bText(context, 11.5, weight: FontWeight.w800, color: on ? Colors.white : const Color(0xFF1B4A57)),
        ),
      ),
    );
  }
}

/// A `40×24` toggle (`#2E7E4F` on / `rgba(35,32,29,.22)` off, 18 thumb at
/// left 3 / 21, `.2s`).
class KurvToggle extends StatelessWidget {
  const KurvToggle({super.key, required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: BergenTokens.motion(context, const Duration(milliseconds: 200)),
        width: 40 * s,
        height: 24 * s,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: on ? const Color(0xFF2E7E4F) : rgba(35, 32, 29, .22),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: BergenTokens.motion(context, const Duration(milliseconds: 200)),
              left: (on ? 21 : 3) * s,
              top: 3 * s,
              child: Container(
                width: 18 * s,
                height: 18 * s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(color: rgba(35, 32, 29, .35), offset: Offset(0, 1 * s), blurRadius: onbBlur(3 * s)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── the receipt ─────────────────────────────────────────────────────────────

/// One dotted row of SAMMENDRAG: label 12.5px 600 `#57534B`, the dotted
/// leader, value 13px 800 `#23201D` (or a custom trailing widget).
class KurvRad extends StatelessWidget {
  const KurvRad({super.key, required this.label, this.value, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5 * s),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Label and value never take more than their share, so the dotted
            // leader keeps at least a few dots and nothing overflows.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .5),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bText(context, 12.5, weight: FontWeight.w600, height: 1.2, color: const Color(0xFF57534B)),
              ),
            ),
            SizedBox(width: 6 * s),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: 4 * s),
                child: CustomPaint(size: Size(double.infinity, 1.5 * s), painter: _DotsPainter(s)),
              ),
            ),
            SizedBox(width: 6 * s),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * .45),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child:
                    trailing ??
                    Text(
                      value ?? '',
                      style: bText(context, 13, weight: FontWeight.w800, height: 1.2, color: const Color(0xFF23201D)),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.s);

  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = rgba(35, 32, 29, .2);
    for (var x = 0.0; x < size.width; x += 3 * s) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1.5 * s, 1.5 * s), p);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.s != s;
}

/// The perforation between the receipt and Å BETALE NÅ (design L5205–5209).
class KurvPerforering extends StatelessWidget {
  const KurvPerforering({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return SizedBox(
      height: 13 * s,
      child: CustomPaint(painter: _PerfPainter(s)),
    );
  }
}

class _PerfPainter extends CustomPainter {
  const _PerfPainter(this.s);

  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s
      ..color = rgba(35, 32, 29, .16);
    for (var x = 14.0 * s; x < size.width - 14 * s; x += 8 * s) {
      canvas.drawLine(Offset(x, 6 * s), Offset(math.min(x + 4 * s, size.width - 14 * s), 6 * s), dash);
    }
    final hole = Paint()..color = const Color(0xFFEFE8DB);
    canvas.drawCircle(Offset(-8 * s + 8 * s, 7 * s), 8 * s, hole);
    canvas.drawCircle(Offset(size.width, 7 * s), 8 * s, hole);
  }

  @override
  bool shouldRepaint(_PerfPainter old) => old.s != s;
}

/// The teal «Å BETALE NÅ» box (design L5210–5225).
class KurvAaBetale extends StatelessWidget {
  const KurvAaBetale({super.key, required this.total, required this.points});

  final double total;
  final int points;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return Container(
      padding: EdgeInsets.fromLTRB(14 * s, 13 * s, 14 * s, 13 * s),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18 * s),
        gradient: cssLinear(165, const [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)], const [0, .58, 1]),
        boxShadow: [
          BoxShadow(
            color: rgba(15, 45, 55, .75),
            offset: Offset(0, 12 * s),
            blurRadius: onbBlur(20 * s),
            spreadRadius: -12 * s,
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          KasseCopy.a1_kasse_a_betale,
                          style: bText(
                            context,
                            9.5,
                            weight: FontWeight.w800,
                            letterSpacingEm: .14,
                            color: const Color(0xFF8FB4C0),
                          ),
                        ),
                        SizedBox(height: 2 * s),
                        Text(
                          KasseCopy.a1_kasse_totalt,
                          style: bDisplay(context, 15, letterSpacingEm: -.02, color: const Color(0xFFF5F3EF)),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      // V3-P8: the design's prisTikk when the total changes.
                      BergenPrisTikk(
                        verdi: total,
                        child: Text(
                          KasseCopy.tall(total),
                          key: const Key('a1_kasse_total'),
                          style: bDisplay(
                            context,
                            32,
                            letterSpacingEm: -.04,
                            height: .9,
                            shadows: [Shadow(color: rgba(4, 20, 28, .45), offset: Offset(0, 2 * s), blurRadius: 6 * s)],
                          ),
                        ),
                      ),
                      SizedBox(width: 3 * s),
                      Text(
                        'kr',
                        style: bText(
                          context,
                          13,
                          weight: FontWeight.w800,
                          letterSpacingEm: -.01,
                          color: const Color(0xFF9FC2CC),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                margin: EdgeInsets.only(top: 11 * s),
                padding: EdgeInsets.only(top: 10 * s),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: rgba(255, 255, 255, .14))),
                ),
                child: Row(
                  children: [
                    KurvIcon(13 * s, KurvIcons.check, color: const Color(0xFF6FE0AE), width: 2.8),
                    SizedBox(width: 7 * s),
                    Expanded(
                      child: Text(KasseCopy.a1_kasse_inkl, style: bText(context, 11, color: const Color(0xFFCFE3E9))),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 7 * s),
              Row(
                children: [
                  KurvIcon(13 * s, KurvIcons.kroner, color: const Color(0xFFF2C14E), width: 2.4),
                  SizedBox(width: 7 * s),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: bText(context, 11, color: const Color(0xFFCFE3E9)),
                        children: _bold(
                          KasseCopy.a1_kasse_poeng_linje(points),
                          '$points',
                          bText(context, 11, weight: FontWeight.w800, color: const Color(0xFFF2C14E)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          bergenInsetTop(radius: 18 * s, height: 1.5 * s, alpha: .22, pad: EdgeInsets.fromLTRB(14 * s, 13 * s, 14 * s, 13 * s)),
        ],
      ),
    );
  }

  static List<InlineSpan> _bold(String text, String needle, TextStyle style) {
    final i = text.indexOf(needle);
    if (i < 0) return [TextSpan(text: text)];
    return [
      TextSpan(text: text.substring(0, i)),
      TextSpan(text: needle, style: style),
      TextSpan(text: text.substring(i + needle.length)),
    ];
  }
}

/// The footer note (design L5226–5228): `rgba(220,233,236,.5)` blur 20,
/// the lantern dot on `lyktPuls 3s`, 11.5px 600 `#173E48`.
class KurvFot extends StatelessWidget {
  const KurvFot({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final s = context.bs;
    return BergenCssShadow(
      radius: 20 * s,
      shadows: [
        BoxShadow(
          color: rgba(30, 79, 92, .4),
          offset: Offset(0, 14 * s),
          blurRadius: onbBlur(26 * s),
          spreadRadius: -16 * s,
        ),
      ],
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20 * s),
        child: BackdropFilter(
          enabled: BergenPerf.blurOn(context, secondary: true),
          filter: BergenPerf.blur(context, 20 * s, 20 * s),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 11 * s),
            decoration: BoxDecoration(
              color: rgba(220, 233, 236, .5),
              borderRadius: BorderRadius.circular(20 * s),
              border: Border.all(color: rgba(255, 255, 255, .85)),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    BergenLoop(
                      durationMs: 3000,
                      builder: (context, p, _) {
                        final q = kf(p ?? 0, const [0, .5, 1], const [0, 1, 0], Curves.easeInOut);
                        return Container(
                          width: 9 * s,
                          height: 9 * s,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF2C14E),
                            boxShadow: [
                              BoxShadow(color: rgba(242, 193, 78, .9 + .1 * q), blurRadius: onbBlur((8 + 7 * q) * s)),
                            ],
                          ),
                        );
                      },
                    ),
                    SizedBox(width: 10 * s),
                    Expanded(
                      child: Text(
                        text,
                        style: bText(
                          context,
                          11.5,
                          weight: FontWeight.w600,
                          height: 1.45,
                          color: const Color(0xFF173E48),
                        ),
                      ),
                    ),
                  ],
                ),
                bergenInsetTop(radius: 20 * s, height: 1.5 * s, alpha: .9, pad: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 11 * s)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The design's arm on the empty-basket Ægil (`aegArmO/U/H`, 3.4 s ease-in-out): upper arm 24.5 × 8 with its sleeve,
/// forearm 25.7 × 7.2, hand 11 × 10, each pivoting at its keyframe's point in the 244 × 150 hero (× [s]), outlined
/// 1.1 px #303536.
class _AegilArm extends CustomPainter {
  _AegilArm(this.p, this.s);

  final double p;
  final double s;

  // (x, y, degrees) at 0/100 % and at 50 %.
  static const _o = [67.13, 69.37, 51.25, 70.30, 67.16, 72.77];
  static const _u = [77.53, 82.33, 51.25, 75.19, 82.92, 14.19];
  static const _h = [89.18, 96.85, 51.25, 93.12, 87.46, 14.19];
  static const _hud = [Color(0xFFF2BD82), Color(0xFFE5A667), Color(0xFFC98A4E)];
  static const _linje = Color(0xFF303536);

  @override
  void paint(Canvas canvas, Size size) {
    // ease-in-out per half, as the CSS keyframes.
    final half = p < .5 ? p / .5 : (1 - p) / .5;
    final e = Curves.easeInOut.transform(half.clamp(0.0, 1.0));
    void ledd(List<double> k, double ox, double oy, void Function(Canvas c) tegn) {
      final x = k[0] + (k[3] - k[0]) * e, y = k[1] + (k[4] - k[1]) * e, a = (k[2] + (k[5] - k[2]) * e) * math.pi / 180;
      canvas.save();
      canvas.scale(s, s);
      canvas.translate(x, y);
      canvas.rotate(a);
      canvas.translate(-ox, -oy);
      tegn(canvas);
      canvas.restore();
    }

    final strek = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = _linje;
    void rr(Canvas c, Rect r, Radius rad, Paint fyll) {
      final rrect = RRect.fromRectAndRadius(r, rad);
      c.drawRRect(rrect.inflate(.55), strek);
      c.drawRRect(rrect, fyll);
    }

    Paint hud(Rect r) => Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _hud, stops: [0, .5, 1]).createShader(r);
    ledd(_o, 4, 4, (c) {
      const r = Rect.fromLTWH(0, 0, 24.5, 8);
      rr(c, r, const Radius.circular(4), hud(r));
      // the sleeve
      const e = Rect.fromLTWH(-1.5, -2, 12, 12);
      rr(c, e, const Radius.circular(5.5), Paint()..shader = const LinearGradient(begin: Alignment(-.34, -1), end: Alignment(.34, 1), colors: [Color(0xFFF4FBFD), Color(0xFFDAEEF3), Color(0xFFB9D3DA)], stops: [0, .55, 1]).createShader(e));
    });
    ledd(_u, 3.6, 3.6, (c) {
      const r = Rect.fromLTWH(0, 0, 25.7, 7.2);
      rr(c, r, const Radius.circular(3.6), hud(r));
    });
    ledd(_h, 5.5, 5, (c) {
      const r = Rect.fromLTWH(0, 0, 11, 10);
      c.drawOval(r.shift(const Offset(0, 2)).inflate(.6), Paint()
        ..color = const Color.fromRGBO(10, 20, 26, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
      c.drawOval(r.inflate(.55), strek);
      c.drawOval(r, Paint()..shader = const RadialGradient(center: Alignment(-.24, -.4), radius: .98, /* CSS farthest-corner */ colors: [Color(0xFFCB8862), Color(0xFFAF6C4B), Color(0xFF8A4F33)], stops: [0, .58, 1]).createShader(r));
      // the knuckle line
      c.drawArc(const Rect.fromLTWH(3, -1.4, 5, 6), .3, 2.5, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(48, 53, 54, .75));
    });
  }

  @override
  bool shouldRepaint(_AegilArm old) => old.p != p || old.s != s;
}
