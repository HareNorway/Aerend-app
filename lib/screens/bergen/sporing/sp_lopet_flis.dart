import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../../common/auth/launch/lf_widgets.dart';
import '../kit/bergen_perf.dart';
import '../lopet/lopet_copy.dart';
import 'sp_loop.dart';
import 'sporing_bits.dart' show rgba;
import 'sporing_copy.dart';

/// «Fjordløpet · flis» on Sporing (design «Ærend Kunde Bergen (frittstående) - latest», `data-screen-label`
/// «Fjordløpet · flis»): the game's tile beside the chat and call keys while the order's session is open.
/// The art tile with Ægil from behind and the gold cup, «Fjordløpet» with a buoy per run (a life ring for each run
/// left, a dashed ring for each one used, at least three), «Tjen Ærend-poeng», «Vinn ukens premier», the round arrow,
/// and the light sweep (`lopGlans` 4.6 s). Replaces the plain «Fjordløpet · mens du venter» key (device report
/// 2026-11-30).
class SpLopetFlis extends StatelessWidget {
  const SpLopetFlis({super.key, required this.runsLeft, required this.onTap});

  /// The order's runs left (the snapshot's `game.runs_left`).
  final int runsLeft;
  final VoidCallback onTap;

  static const String _kunst =
      '<svg xmlns="http://www.w3.org/2000/svg" width="54" height="54" viewBox="0 0 54 54">'
      '<path d="M0 0h4c-1.5 9 1.5 18 0 27s1.5 18 0 27H0z" fill="#3B5A48"/>'
      '<path d="M4 0c-1.5 9 1.5 18 0 27s1.5 18 0 27" stroke="#ECDCB2" stroke-width="1.6" fill="none" opacity=".8"/>'
      '<path d="M54 0h-4c1.5 9-1.5 18 0 27s-1.5 18 0 27h4z" fill="#3B5A48"/>'
      '<path d="M50 0c1.5 9-1.5 18 0 27s-1.5 18 0 27" stroke="#ECDCB2" stroke-width="1.6" fill="none" opacity=".8"/>'
      '<path d="M19 0v54M35 0v54" stroke="#FFFFFF" stroke-opacity=".22" stroke-width="1" stroke-dasharray="3 4"/>'
      '<path d="M8 20q2.5-2 5 0M40 14q2.5-2 5 0M39 46q2.5-2 5 0M9 47q2.5-2 5 0" stroke="#FFFFFF" stroke-opacity=".4" stroke-width="1.2" fill="none" stroke-linecap="round"/>'
      '<path d="M5 6q22 5 44 0" stroke="#F5F3EF" stroke-width=".9" fill="none"/>'
      '<path d="M8.8 7.2h4.4L11 11.2z" fill="#5CE0B8"/><path d="M14.8 8h4.4L17 12z" fill="#F2C14E"/>'
      '<path d="M20.8 8.4h4.4L23 12.4z" fill="#F5F3EF"/><path d="M26.8 8.5h4.4L29 12.5z" fill="#5CE0B8"/>'
      '<path d="M32.8 8.2h4.4L35 12.2z" fill="#F2C14E"/><path d="M38.8 7.5h4.4L41 11.5z" fill="#F5F3EF"/>'
      '<path d="M44.8 6.5h4.4L47 10.5z" fill="#5CE0B8"/>'
      '<circle cx="12" cy="31" r="3.7" fill="#F5F3EF"/><path d="M8.3 31a3.7 3.7 0 0 1 7.4 0z" fill="#DF4428"/>'
      '<circle cx="12" cy="31" r="1.1" fill="#23201D"/>'
      '<circle cx="43" cy="28" r="5.6" fill="none" stroke="#7FF0CB" stroke-opacity=".85" stroke-width="1" stroke-dasharray="2 2"/>'
      '<rect x="40.2" y="25.2" width="5.6" height="5.6" rx="1" fill="#D4A766" stroke="#6B4420" stroke-width=".8"/>'
      '<path d="M24 50l-5 6M30 50l5 6" stroke="#FFFFFF" stroke-opacity=".75" stroke-width="1.6" stroke-linecap="round"/>'
      '<path d="M20 38L9 41M34 38L45 41" stroke="#E6C48E" stroke-width="1.3" stroke-linecap="round"/>'
      '<ellipse cx="8" cy="41.3" rx="2.4" ry="1" fill="#EBCB97"/><ellipse cx="46" cy="41.3" rx="2.4" ry="1" fill="#EBCB97"/>'
      '<path d="M27 21C32.5 24.5 34.5 31 34.5 38C34.5 45 31.5 50 27 52C22.5 50 19.5 45 19.5 38C19.5 31 21.5 24.5 27 21Z" fill="#9A6638" stroke="#3A2412" stroke-width="1"/>'
      '<path d="M27 24C31 27 32.3 32 32.3 38C32.3 44 30 48 27 49.6C24 48 21.7 44 21.7 38C21.7 32 23 27 27 24Z" fill="#6E4526" stroke="#DDA66A" stroke-width="1"/>'
      '<rect x="21.5" y="31" width="11" height="2" fill="#DDB27C"/><rect x="21.8" y="42" width="10.4" height="2" fill="#DDB27C"/>'
      '</svg>';

  static const String _pokal =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#5A3E08" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M8 4h8v5a4 4 0 0 1-8 0V4zM8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8.5 20h7"/></svg>';
  static const String _boyePaa =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><circle cx="16" cy="16" r="10" fill="none" stroke="#F5F3EF" stroke-width="7"/><circle cx="16" cy="16" r="10" fill="none" stroke="#5CE0B8" stroke-width="7" stroke-dasharray="7.85 7.85" transform="rotate(22.5 16 16)"/></svg>';
  static const String _boyeAv =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><circle cx="16" cy="16" r="11" fill="none" stroke="#FFFFFF" stroke-opacity=".5" stroke-width="3" stroke-dasharray="4 5"/></svg>';
  static const String _pluss =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#7FF0CB" stroke-width="2.8" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/></svg>';
  static const String _stjerne =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="#F2C14E"><path d="M12 2.5l2.8 6 6.6.7-4.9 4.5 1.4 6.5L12 16.9l-5.9 3.3 1.4-6.5-4.9-4.5 6.6-.7z"/></svg>';
  static const String _pil =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M9 5l7 7-7 7"/></svg>';

  @override
  Widget build(BuildContext context) {
    final igjen = runsLeft < 0 ? 0 : runsLeft;
    final antall = igjen > 3 ? igjen : 3;
    final linje = inter(11, weight: FontWeight.w800, height: 1.25);
    return Semantics(
      button: true,
      label: SporingCopy.a1_sporing_lopet_aria,
      excludeSemantics: true,
      child: LfPress(
        dy: 2.5,
        onTap: onTap,
        child: CssBox(
          radius: BorderRadius.circular(18),
          clip: true,
          padding: const EdgeInsets.fromLTRB(8, 8, 9, 8),
          bg: [
            CssLinear(135, [rgba(92, 224, 184, .3), rgba(42, 98, 114, .38), rgba(242, 193, 78, .2)], [0, .52, 1]),
          ],
          shadows: [
            CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .36)),
            CssShadow(0, 0, 0, 1, rgba(127, 240, 203, .6)),
            CssShadow(0, 3, 0, 0, rgba(6, 30, 38, .6)),
            CssShadow(0, 12, 18, -10, rgba(4, 18, 26, .85)),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 70 - 16),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Positioned.fill(child: _Sveip()),
                Row(
                  children: [
                    CssBox(
                      width: 54,
                      height: 54,
                      radius: BorderRadius.circular(14),
                      clip: true,
                      bg: const [
                        CssLinear(180, [Color(0xFF2F8C9E), Color(0xFF1C6373), Color(0xFF164F5C)], [0, .6, 1]),
                      ],
                      shadows: [
                        CssShadow.inset(0, 1.5, 0, 0, rgba(255, 255, 255, .42)),
                        CssShadow.inset(0, -3, 6, 0, rgba(4, 18, 26, .35)),
                        CssShadow(0, 0, 0, 1, rgba(255, 255, 255, .22)),
                      ],
                      child: Stack(
                        children: [
                          Positioned.fill(child: SvgPicture.string(_kunst, width: 54, height: 54)),
                          Positioned(
                            left: 13,
                            top: 19,
                            width: 28,
                            height: 28,
                            child: Image.asset('assets/images/aegil/rear.png', fit: BoxFit.contain),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // The name is never cut (device report 2026-11-30: «Fjordløpe» on a 392 dp phone): it
                              // shrinks a little to fit beside the buoys; the two lines under it take the «…».
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    LopetCopy.navn,
                                    key: const Key('a1_sporing_lopet_navn'),
                                    maxLines: 1,
                                    softWrap: false,
                                    style: inter(14.5, weight: FontWeight.w800, em: -.01, height: 1.25),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              for (var i = 0; i < antall; i++) ...[
                                if (i > 0) const SizedBox(width: 2),
                                SvgPicture.string(
                                  i < igjen ? _boyePaa : _boyeAv,
                                  key: Key('a1_sporing_lopet_boye_${i < igjen ? 'paa' : 'av'}_$i'),
                                  width: 12,
                                  height: 12,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          _Linje(
                            ikon: _pluss,
                            tekst: SporingCopy.a1_sporing_lopet_poeng,
                            stil: linje.copyWith(color: const Color(0xFF7FF0CB)),
                          ),
                          const SizedBox(height: 2),
                          _Linje(
                            ikon: _stjerne,
                            tekst: SporingCopy.a1_sporing_lopet_premier,
                            stil: linje.copyWith(color: const Color(0xFFFFD98A)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    CssBox(
                      width: 26,
                      height: 26,
                      radius: BorderRadius.circular(13),
                      bg: [CssSolid(rgba(255, 255, 255, .16))],
                      shadows: [CssShadow.inset(0, 1, 0, 0, rgba(255, 255, 255, .3)), CssShadow(0, 0, 0, 1, rgba(255, 255, 255, .16))],
                      child: Center(child: SvgPicture.string(_pil, width: 12, height: 12)),
                    ),
                  ],
                ),
                // The gold cup on the art tile's top-right corner (design: left 47, top 3 in the tile).
                Positioned(
                  left: 47 - 8,
                  top: 3 - 8,
                  child: CssBox(
                    width: 20,
                    height: 20,
                    radius: BorderRadius.circular(10),
                    bg: const [
                      CssLinear(180, [Color(0xFFFFD98A), Color(0xFFF2C14E)]),
                    ],
                    shadows: [const CssShadow(0, 0, 0, 2, Color(0xFF24596A)), CssShadow(0, 2, 4, 0, rgba(4, 18, 26, .5))],
                    child: Center(child: SvgPicture.string(_pokal, width: 11, height: 11)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Linje extends StatelessWidget {
  const _Linje({required this.ikon, required this.tekst, required this.stil});

  final String ikon, tekst;
  final TextStyle stil;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SvgPicture.string(ikon, width: 11, height: 11),
      const SizedBox(width: 4),
      Expanded(
        child: Text(tekst, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: stil),
      ),
    ],
  );
}

/// `lopGlans`: a 42 %-wide light band crossing the tile from −130 % to 330 % of its width in the last 42 % of a 4.6 s
/// loop. Still with reduced motion.
///
/// Heat review 2026-12-01 (fixes C, F): the band is away for the first 58 % of every loop, and the clock used to
/// tick on every vsync through that too. It is an [SpLoop] now with that hold ([LfStille]): asleep until just before
/// the band comes, resting while the tile is off the screen, and while the band crosses on the tracking screen's
/// shared pace (20 frames a second, [SpPulje]). No sweep in the `lite` tier or on a hot phone (the tile is the same
/// without it).
class _Sveip extends StatelessWidget {
  const _Sveip();

  static const double _periode = 4600, _fra = .58;
  static const LfStille _stille = LfStille(periodeMs: _periode, fra: 0, til: _fra);

  @override
  Widget build(BuildContext context) {
    final full = BergenPerf.of(context) == BergenTier.full;
    return IgnorePointer(
      child: ValueListenableBuilder<int>(
        valueListenable: BergenPerf.varme,
        builder: (context, varme, _) => !full || varme >= 1
            ? const SizedBox.shrink()
            : LayoutBuilder(
                builder: (context, box) {
                  // The band runs over the whole tile (its padding included), as the design's `left:0` band does.
                  final w = box.maxWidth + 17;
                  final band = w * .42;
                  return SpLoop(
                    stille: _stille,
                    builder: (context, ms, _) {
                      final p = (ms / _periode) % 1.0;
                      final t = p <= _fra ? 0.0 : Curves.easeInOut.transform((p - _fra) / (1 - _fra));
                      if (t == 0) return const SizedBox.shrink();
                      final x = band * (-1.3 + 4.6 * t);
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: x - 8,
                            top: -8,
                            bottom: -8,
                            width: band,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment(-.94, -.34),
                                  end: Alignment(.94, .34),
                                  colors: [Color(0x00FFFFFF), Color(0x33FFFFFF), Color(0x00FFFFFF)],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
