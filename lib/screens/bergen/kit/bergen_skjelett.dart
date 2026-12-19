import 'package:flutter/widgets.dart';

import '../../../theme/lys/lys_palett.dart';
import '../../../theme/lys/modus_scope.dart';
import '../../common/auth/launch/lf_motion.dart';
import 'css_decoration.dart';

/// UI Polish V3 · P1 (switch `KFolelse.skjelett`, harness `folP1`): a
/// placeholder card shaped like the content while it loads, in the design's
/// only skeleton look — the AI cart's «Laster» cards (2 Dec export L9947):
/// `.mk90` (dark: white .14 → .05, 1 px white .16, inset top white .22,
/// `0 12px 20px -14px rgba(0,10,16,.85)`; Lys: white, `--lys-kant-farge`,
/// `--lys-kortskygge`) with a `.mk95` sweep (dark white 0 → .1 → 0; Lys
/// rgba(30,79,92) 0 → .07 → 0) running `aiSkim 1.4s linear infinite`
/// (`translate3d(-100%) → (100%)`), staggered by [forsinkelseMs].
///
/// The sweep is an [LfLoop] marked essential: it lives only while the
/// skeleton is on screen (i.e. while loading), rests when scrolled away,
/// follows the 30 fps heat takt like the other loaders, and stands still
/// (no sweep) under Reduce Motion.
class BergenSkjelett extends StatelessWidget {
  const BergenSkjelett({super.key, this.bredde, required this.hoyde, this.radius = 22, this.forsinkelseMs = 0, this.margin});

  final double? bredde;
  final double hoyde;
  final double radius;

  /// The design's stagger: 0, 150, 300 ms.
  final double forsinkelseMs;
  final EdgeInsetsGeometry? margin;

  static const double periodeMs = 1400;

  /// `--lys-kortskygge` as Flutter shadows (the app's blur convention, as `aiKortskygge`).
  static final List<BoxShadow> _lysSkygge = [
    for (final s in LysPalett.kortskygge) BoxShadow(color: s.color, offset: Offset(s.dx, s.dy), blurRadius: s.blur / 2 / .57735, spreadRadius: s.spread),
  ];
  static const List<BoxShadow> _morkSkygge = [
    BoxShadow(color: Color.fromRGBO(0, 10, 16, .85), offset: Offset(0, 12), blurRadius: 20 / 2 / .57735, spreadRadius: -14),
  ];

  /// Where the sweep is at [tMs] (0 = just left of the card, 1 = just right).
  static double fase(double tMs, double forsinkelseMs) {
    final p = ((tMs - forsinkelseMs) / periodeMs) % 1.0;
    return p < 0 ? p + 1 : p;
  }

  @override
  Widget build(BuildContext context) {
    final lys = context.lys;
    final r = BorderRadius.circular(radius);
    final sveip = lys
        ? const [Color.fromRGBO(30, 79, 92, 0), Color.fromRGBO(30, 79, 92, .07), Color.fromRGBO(30, 79, 92, 0)]
        : const [Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(255, 255, 255, .1), Color.fromRGBO(255, 255, 255, 0)];
    return Container(
      key: const ValueKey('bergen-skjelett'),
      width: bredde,
      height: hoyde,
      margin: margin,
      decoration: lys
          ? BoxDecoration(color: LysPalett.hvit, borderRadius: r, border: Border.all(color: LysPalett.kantFarge), boxShadow: _lysSkygge)
          : CssDecoration(
              borderRadius: r,
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(255, 255, 255, .14), Color.fromRGBO(255, 255, 255, .05)]),
              border: Border.all(color: const Color.fromRGBO(255, 255, 255, .16)),
              boxShadow: _morkSkygge,
            ),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(fit: StackFit.expand, children: [
          // The inset top highlight (`inset 0 1px 0 rgba(255,255,255,.22)`), dark only.
          if (!lys) const Positioned(top: 0, left: 0, right: 0, height: 1, child: ColoredBox(color: Color.fromRGBO(255, 255, 255, .22))),
          LfLoop(
            essential: true,
            frozenMs: forsinkelseMs,
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: sveip))),
            builder: (context, t, child) => FractionalTranslation(translation: Offset(-1 + 2 * fase(t, forsinkelseMs), 0), child: child),
          ),
        ]),
      ),
    );
  }
}

/// A column of [BergenSkjelett] cards with the design's stagger (0, 150, 300 ms …).
class BergenSkjelettListe extends StatelessWidget {
  const BergenSkjelettListe({super.key, required this.hoyder, this.mellom = 10, this.radius = 22});

  final List<double> hoyder;
  final double mellom;
  final double radius;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < hoyder.length; i++)
            BergenSkjelett(hoyde: hoyder[i], radius: radius, forsinkelseMs: 150.0 * (i % 3), margin: EdgeInsets.only(bottom: i == hoyder.length - 1 ? 0 : mellom)),
        ],
      );
}
