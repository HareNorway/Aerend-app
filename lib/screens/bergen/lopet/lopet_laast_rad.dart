import 'package:flutter/material.dart';

import '../../../game/fjordlopet/haptics/game_haptics.dart';
import '../../../game/fjordlopet/haptics/haptikk_moenster.dart';
import 'lopet_copy.dart';
import 'lopet_liste.dart';

/// Fjordløpet v1.3 plan Step 7 (spec §8 «Meg · Poeng, and Premiehylla»): the locked Fjordløpet row — best distance
/// this week, place on the ladder, losgrad and weeks sailed, the nearest goal and «Neste seilas ved neste
/// bestilling». It shows results only and never opens the game (no run starts outside the window). Hidden when the
/// game is not for this customer (the summary does not answer).
class LopetLaastRad extends StatefulWidget {
  const LopetLaastRad({super.key, this.api, this.summary});

  final LopetListeApi? api;

  /// A summary already fetched (tests, or a screen that has it).
  final Map<String, dynamic>? summary;

  @override
  State<LopetLaastRad> createState() => _LopetLaastRadState();
}

class _LopetLaastRadState extends State<LopetLaastRad> {
  Map<String, dynamic>? _s;

  @override
  void initState() {
    super.initState();
    _s = widget.summary;
    if (_s == null) {
      (widget.api ?? LopetListeApi()).summary().then((v) {
        if (mounted && v != null) setState(() => _s = v);
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) return const SizedBox.shrink();
    final best = (s['best_m'] as num?)?.toInt();
    final weeks = (s['weeks_sailed'] as num?)?.toInt() ?? 0;
    final maal = LopetCopy.maalFra(s['nearest_goal']);
    // Haptics plan Step 5: a tap on the locked row says «not now» (U09); it still opens nothing.
    // Gamification plan Step 8 (design «Fjordløpet · låst rad»): the teal card (160° #2A6272 → #1E4F5C → #173E48 with a
    // radial highlight, inset .24, a soft shadow), the life ring left and the lock right, 12.5/800 and 11/600 #B9CDD4 —
    // dark teal in Mørk and Lys alike, as the design's. The content stays the spec's (§8): the result, the weeks, the
    // nearest goal and «Neste seilas ved neste bestilling».
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => GameHaptics.felles.play(HaptikkId.u09),
      child: Container(
        key: const Key('lopet-laast-rad'),
        margin: const EdgeInsets.only(bottom: 14), // the screen gives the 14 above
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(begin: Alignment(-.34, -1), end: Alignment(.34, 1), colors: [Color(0xFF2A6272), Color(0xFF1E4F5C), Color(0xFF173E48)], stops: [0, .6, 1]),
          border: Border.all(color: const Color.fromRGBO(255, 255, 255, .14)),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(4, 18, 26, .8), offset: Offset(0, 14), blurRadius: 22, spreadRadius: -16)],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          // Design radial-gradient(90% 60% at 12% 0%): an ellipse 90 % of the width by 60 % of the height.
          gradient: const RadialGradient(center: Alignment(-.76, -1), radius: .5, colors: [Color.fromRGBO(255, 255, 255, .14), Color.fromRGBO(255, 255, 255, 0)], stops: [0, .6], transform: _Ellipse()),
        ),
        child: Row(
          children: [
            const CustomPaint(size: Size(26, 26), painter: _Livring()),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [LopetCopy.megRad(best, (s['place'] as num?)?.toInt(), '${s['losgrad'] ?? ''}'), if (weeks > 0) LopetCopy.uker(weeks)].join(' · '),
                    style: const TextStyle(color: Color(0xFFF5F3EF), fontSize: 12.5, fontWeight: FontWeight.w800, height: 1.3),
                  ),
                  if (maal != null) Text(maal, style: const TextStyle(color: Color(0xFF7FF0CB), fontSize: 11, fontWeight: FontWeight.w700)),
                  Text(LopetCopy.nesteSeilas, style: const TextStyle(color: Color(0xFFB9CDD4), fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.lock_rounded, color: Color(0xFFB9CDD4), size: 16),
          ],
        ),
      ),
    );
  }
}

/// The design's life ring (32 px box: a white ring, stroke 7, with mint quarters).
class _Livring extends CustomPainter {
  const _Livring();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 32;
    final c = Offset(16 * k, 16 * k), r = 10 * k;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k
      ..color = const Color(0xFFF5F3EF));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k
      ..color = const Color(0xFF5CE0B8);
    const kvart = 7.85 / 10; // the dash as an angle on r = 10
    for (var i = 0; i < 4; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), (22.5 * 3.14159265 / 180) + i * 2 * kvart, kvart, false, p);
    }
  }

  @override
  bool shouldRepaint(_Livring old) => false;
}

/// Stretches a RadialGradient of radius .5 (half the short side) into the design's 90 % × 60 % ellipse.
class _Ellipse extends GradientTransform {
  const _Ellipse();

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final r = bounds.shortestSide * .5;
    final c = Offset(bounds.left + bounds.width * .12, bounds.top);
    return Matrix4.identity()
      ..translate(c.dx, c.dy)
      ..scale(bounds.width * .9 / r, bounds.height * .6 / r)
      ..translate(-c.dx, -c.dy);
  }
}
