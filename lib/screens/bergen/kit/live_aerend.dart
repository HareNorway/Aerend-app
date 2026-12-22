import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../data/ops/bud_for_kjokken.dart';
import '../../../data/ops/tracking_models.dart' show OpsTracking;
import '../../../utils/utils.dart' show languages, resolveSelectedLanguage;
import '../../common/auth/launch/lf_css.dart';
import '../../common/auth/launch/lf_motion.dart';
import '../hjem/hjem_harness.dart';
import 'bergen_bakt.dart';
import 'bergen_perf.dart';
import 'sveip_tilbake.dart';
import 'package:aerend_customer/screens/bergen/kit/css_decoration.dart';

// ── Live-ærend (prototype L9598, `liveVals`/`liveData`) ────────────────────
// The floating pill while an order is under way: Ægil in a progress ring,
// the stage, the countdown to the door, four stage segments and an arrow
// into the tracking. It floats (`liveSvev`), glows, and a sheen passes now
// and then. Wired to the order flow in Step 8; here it shows the order the
// home-track-order API reports.

class HjemLiveData {
  const HjemLiveData({required this.stadie, required this.restSek, this.henting = false, this.klar = false, this.fase, this.sporing});

  /// `spStadie` 0–3: Bekreftet, Tilberedes, På vei / Klar for henting, Levert.
  final int stadie;
  final int restSek;
  final bool henting;

  /// A delivery order the store has made ready: the stage stays 1, but the label reads «Klar», not «Tilberedes».
  final bool klar;

  /// Dispatch v1.1 (customer guide §7, [BudForKjokken]): finding — «Finner bud» with «0/4» and no step reached;
  /// holding — «Bekreftet» «1/4» (stage 0, as today). The call-off never gets here (the pill goes).
  final BudFase? fase;

  /// The order's tracking as Hjem last read it (up to a minute old): Meg's «Hjelp og kontakt» opens on it, so the
  /// sheet shows the order and its contact at once instead of the hub first.
  final OpsTracking? sporing;
}

/// V1 Step 9 (English sweep): the pill's words followed Norwegian only («TILBEREDES», «snart!»); English now too.
abstract final class _LiveCopy {
  static bool get _en {
    try {
      return resolveSelectedLanguage() == 'en';
    } catch (_) {
      return false;
    }
  }

  static String _t(String no, String en) => _en ? en : no;

  /// `spStadie` 0–3, as Sporing's stepper names them (`SporingCopy.stages`).
  static List<String> stadier(bool hent) => hent
      ? (_en ? const ['Confirmed', 'Preparing', 'Ready for pickup', 'Picked up'] : const ['Bekreftet', 'Tilberedes', 'Klar for henting', 'Hentet'])
      : (_en ? const ['Confirmed', 'Preparing', 'On its way', 'Delivered'] : const ['Bekreftet', 'Tilberedes', 'På vei', 'Levert']);
  static String get klar => _t('Klar', 'Ready');
  static String get hentetUtrop => _t('Hentet!', 'Picked up!');
  static String get levertUtrop => _t('Levert!', 'Delivered!');
  static String get klarNaa => _t('Klar nå!', 'Ready now!');
  static String get aapne => _t('åpne', 'open');
  static String get iDisken => _t('i disken', 'at the counter');
  static String get snart => _t('snart!', 'soon!');
  static String get tilKlar => _t('til klar', 'until ready');
  static String get tilDora => _t('til døra', 'to your door');
  static String semantikk(String navn, String? tid) => _t(
    'Bestillingen din: $navn${tid == null ? '' : ', $tid igjen'}. Trykk for å åpne sporingen.',
    'Your order: $navn${tid == null ? '' : ', $tid left'}. Tap to open tracking.',
  );
}

/// The order under way, as Hjem last heard it from `home-track-order`
/// (null when there is none); the shell shows the pill from it.
final ValueNotifier<({int orderId, HjemLiveData data})?> hjemLiveOrdre = ValueNotifier(null);

/// Orders whose finished pill the customer closed with its ✕ (design `liveLukkFn` → `liveAvsluttet`): never shown
/// again in this session.
final Set<int> liveLukket = <int>{};

/// The pill follows the order's own tracking (Sporing's refresh, Hjem's poll): the stage, and at delivered the
/// finished pill — «Levert!» / «Hentet!», full ring, the ✕ — which stays until the customer closes it (design
/// `liveFerdig`). A cancelled order ends the pill. Only the order the pill shows is touched.
void liveFraSporing(int orderId, OpsTracking t) {
  final cur = hjemLiveOrdre.value;
  if (cur == null || cur.orderId != orderId) return;
  if (t.isCancelled || liveLukket.contains(orderId)) {
    hjemLiveOrdre.value = null;
    return;
  }
  final ferdig = t.isDelivered || t.stage >= 3;
  hjemLiveOrdre.value = (
    orderId: orderId,
    data: HjemLiveData(
      stadie: ferdig ? 3 : t.stage,
      restSek: ferdig ? 0 : cur.data.restSek,
      henting: t.isPickup,
      klar: !ferdig && !t.isPickup && t.state == 'ready',
      fase: ferdig ? null : cur.data.fase,
      sporing: t,
    ),
  );
}

/// How far up from the screen's bottom a tab's scroll must end so its last
/// row clears the live pill (V1-U-02): the pill's top in the shell
/// (`home_main_v1`: the nav floor + 76 + its 64) and 14 of air. The design
/// keeps room for the nav only (Utforsk `padding-bottom: 130px`).
double liveLuftBunn(BuildContext context) {
  final s = MediaQuery.sizeOf(context).width / 390;
  return math.max(MediaQuery.paddingOf(context).bottom, 16 * s) + (76 + 64 + 14) * s;
}

/// True while Sporing grows out of the pill (`liveApne`) and until it
/// collapses back (`liveKollaps`): the pill body hides meanwhile.
final ValueNotifier<bool> liveApner = ValueNotifier(false);

/// Motion durations that honour reduced motion.
abstract final class BergenMotion {
  static Duration of(BuildContext context, int ms) => MediaQuery.maybeDisableAnimationsOf(context) == true ? Duration.zero : Duration(milliseconds: ms);
}

class HjemLiveAerend extends StatefulWidget {
  const HjemLiveAerend({super.key, required this.data, required this.onTap, this.onLukk});

  final HjemLiveData data;

  /// Opens Sporing; gets the pill's pieces to fly in ([LiveFlukt]).
  final void Function(List<LiveDel> deler) onTap;

  /// The finished pill's ✕ (design `liveLukkFn`): closes the pill; the rest of the pill still opens Sporing.
  final VoidCallback? onLukk;

  @override
  State<HjemLiveAerend> createState() => _HjemLiveAerendState();
}

class _HjemLiveAerendState extends State<HjemLiveAerend> {
  late final DateTime _t0 = DateTime.now();

  // `liveDeler`: the pieces that fly into Sporing when the pill opens.
  final _kAv = GlobalKey(), _kNavn = GlobalKey(), _kTid = GlobalKey(), _kSeg = GlobalKey(), _kPil = GlobalKey();

  /// Snapshots of the pill's avatar, stage name, time row, segments and arrow
  /// with their place on screen (empty in reduced motion / `still`).
  List<LiveDel> _deler() {
    if (MediaQuery.disableAnimationsOf(context) || BergenPerf.of(context) == BergenTier.still) return const [];
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final ut = <LiveDel>[];
    for (final (k, del) in [(_kTid, LiveDelType.tid), (_kNavn, LiveDelType.navn), (_kSeg, LiveDelType.seg), (_kAv, LiveDelType.av), (_kPil, LiveDelType.pil)]) {
      final ro = k.currentContext?.findRenderObject();
      // `debugNeedsPaint` exists only with asserts on: in release it reads an unset `late` local and throws
      // (Sentry AEREND-KUNDE-1, 2026-12-08 — the card's tap threw, so it never opened Sporing). Release takes the
      // picture and skips a piece that has no layer yet.
      if (ro is! RenderRepaintBoundary || !ro.hasSize || (kDebugMode && ro.debugNeedsPaint)) continue;
      final rect = MatrixUtils.transformRect(ro.getTransformTo(null), Offset.zero & ro.size);
      try {
        ut.add(LiveDel(del, ro.toImageSync(pixelRatio: dpr * rect.width / ro.size.width), rect));
      } catch (_) {
        // Not painted yet: Sporing opens without this piece flying in.
      }
    }
    return ut;
  }
  Timer? _tikk;
  Timer? _apne;

  @override
  void initState() {
    super.initState();
    _tikk = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && TickerMode.of(context) && !BergenPerf.frosset) setState(() {});
    });
    // The flag is read when the tap is due: the pill often mounts (its order from the API) before the harness
    // file has loaded, and then never saw `liveApne` (V1 Step 6).
    if (kDebugMode) {
      _apne = Timer(const Duration(seconds: 3), () {
        if (!mounted || !HjemHarness.liveApne) return;
        HjemHarness.liveApne = false;
        widget.onTap(_deler());
      });
    }
  }

  @override
  void dispose() {
    _tikk?.cancel();
    _apne?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BergenEssential(child: _essentialBuild(context));

  Widget _essentialBuild(BuildContext context) {
    final d = widget.data;
    final finner = d.fase == BudFase.finner && !d.henting;
    final s = math.min(3, d.stadie);
    final hent = d.henting;
    final start = hent ? const [960, 600, 0, 0] : const [1080, 780, 540, 0];
    final gaatt = DateTime.now().difference(_t0).inSeconds;
    // V1-HJ-07: as the prototype's `liveData`, the count stops at 00:45 «snart!» — a late order read «00:00 snart!».
    final rest = math.max(45, d.restSek - gaatt);
    final ferdig = s >= 3, klar = hent && s == 2, snart = !ferdig && !klar && rest <= 120;
    final navn = finner
        ? languages.ops_dispatch_finding_title
        : !hent && d.klar && s == 1
        ? _LiveCopy.klar
        : _LiveCopy.stadier(hent)[s];
    String mmss(int v) => '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';
    final ring = finner
        ? 0.0
        : ferdig
        ? 1.0
        : klar
        ? .82
        : math.max(const [.08, .32, .58][s], 1 - rest / start[0]).clamp(0.0, 1.0);
    final aeg = ferdig
        ? 'popup'
        : s == 0
        ? 'front'
        : (s == 1 || hent)
        ? 'store'
        : 'bike';
    final tid = ferdig
        ? (hent ? _LiveCopy.hentetUtrop : _LiveCopy.levertUtrop)
        : klar
        ? _LiveCopy.klarNaa
        : mmss(rest);
    final sub = ferdig
        ? _LiveCopy.aapne
        : klar
        ? _LiveCopy.iDisken
        : snart
        ? _LiveCopy.snart
        : (hent ? _LiveCopy.tilKlar : _LiveCopy.tilDora);
    final gront = ferdig || klar;

    return Semantics(
      button: true,
      label: _LiveCopy.semantikk(navn, gront ? null : tid),
      child: GestureDetector(
        onTap: () => widget.onTap(_deler()),
        child: ValueListenableBuilder<bool>(
          valueListenable: liveApner,
          builder: (context, apner, child) => AnimatedOpacity(
            // The pill body fades (260 ms) while the screen grows out of it.
            duration: BergenMotion.of(context, 260),
            curve: Curves.easeOut,
            opacity: apner ? 0 : 1,
            child: AnimatedScale(duration: BergenMotion.of(context, 260), curve: Curves.easeOut, scale: apner ? 1.08 : 1, child: child),
          ),
          child: SizedBox(
            width: 234,
            height: 64,
            child: LfLoop(
              // liveSvev / liveSkygge 4.4s
              builder: (context, t, child) {
                final p = (t / 4400) % 1.0;
                final y = kf(p, const [0, .5, 1], const [0, -3, 0], cssEaseInOut);
                final sk = kf(p, const [0, .5, 1], const [1, .86, 1], cssEaseInOut);
                final so = kf(p, const [0, .5, 1], const [.9, .6, .9], cssEaseInOut);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: -17,
                      height: 14,
                      // Perf plan: a static soft shadow faded per frame — one
                      // raster, drawn with the opacity (no offscreen pass).
                      child: Transform.scale(
                        scale: sk,
                        child: BergenBakt(
                          opacity: so,
                          skalaToleranse: .15,
                          child: const CssBox(
                            bg: [
                              CssRadial.closestSide([Color.fromRGBO(2, 10, 16, .6), Color.fromRGBO(2, 10, 16, 0)]),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Transform.translate(offset: Offset(0, y), child: child),
                    ),
                  ],
                );
              },
              child: _Bump(
                nokkel: finner ? -1 : s,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Glow behind (liveGlod 2.8s).
                    Positioned(
                      left: -12,
                      right: -12,
                      top: -10,
                      bottom: -14,
                      child: LfLoop(
                        builder: (context, t, child) => BergenBakt(opacity: kf((t / 2800) % 1.0, const [0, .5, 1], const [.35, .95, .35], cssEaseInOut), child: child),
                        child: CssBox(
                          radius: BorderRadius.circular(34),
                          bg: [
                            CssRadial(
                              [snart ? const Color.fromRGBO(255, 148, 102, .5) : const Color.fromRGBO(92, 224, 184, .42), const Color.fromRGBO(92, 224, 184, 0)],
                              stops: const [0, .72],
                              rx: .55,
                              ry: .7,
                              cx: .22,
                              cy: .5,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (snart)
                      Positioned(
                        left: -3,
                        right: -3,
                        top: -3,
                        bottom: -8,
                        child: LfLoop(
                          builder: (context, t, child) {
                            final p = (t / 1300) % 1.0;
                            return Transform.scale(
                              scale: kf(p, const [0, .5, 1], const [1, 1.025, 1], cssEaseInOut),
                              child: BergenBakt(
                                opacity: kf(p, const [0, .5, 1], const [.25, 1, .25], cssEaseInOut),
                                margin: const EdgeInsets.all(24),
                                skalaToleranse: .05,
                                child: child,
                              ),
                            );
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(27),
                              border: Border.all(color: const Color(0xFFFF9466), width: 2),
                              boxShadow: const [BoxShadow(color: Color.fromRGBO(255, 148, 102, .75), blurRadius: 8)],
                            ),
                          ),
                        ),
                      ),
                    // The pill's edge under it.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 6,
                      bottom: -5,
                      child: CssBox(
                        radius: BorderRadius.circular(24),
                        bg: [
                          gront ? const CssLinear(180, [Color(0xFF147A5C), Color(0xFF0C5340)]) : const CssLinear(180, [Color(0xFF103C47), Color(0xFF082730)]),
                        ],
                        shadows: const [
                          CssShadow.inset(0, -1.5, 0, 0, Color.fromRGBO(255, 255, 255, .08)),
                          CssShadow(0, 18, 26, -10, Color.fromRGBO(3, 14, 20, .9)),
                          CssShadow(0, 5, 9, -3, Color.fromRGBO(3, 14, 20, .55)),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: CssBox(
                        radius: BorderRadius.circular(24),
                        clip: true,
                        bg: gront
                            ? const [
                                CssRadial([Color(0xFF9AF5D8), Color(0x009AF5D8)], stops: [0, .55], rx: 1.2, ry: .9, cx: .18, cy: 0),
                                CssLinear(165, [Color(0xFF3FCDA1), Color(0xFF22A47F), Color(0xFF198466)], [0, .55, 1]),
                              ]
                            : const [
                                CssRadial([Color(0xFF4A97A9), Color(0x004A97A9)], stops: [0, .55], rx: 1.2, ry: .9, cx: .18, cy: 0),
                                CssLinear(165, [Color(0xFF33788A), Color(0xFF1F5363), Color(0xFF173F4B)], [0, .55, 1]),
                              ],
                        shadows: const [
                          CssShadow.inset(0, 2, 0, 0, Color.fromRGBO(255, 255, 255, .44)),
                          CssShadow.inset(0, -2, 0, 0, Color.fromRGBO(0, 0, 0, .2)),
                          CssShadow.inset(0, 0, 0, 1, Color.fromRGBO(255, 255, 255, .15)),
                          CssShadow.inset(0, -12, 18, -12, Color.fromRGBO(2, 12, 18, .6)),
                        ],
                        child: Stack(
                          children: [
                            const Positioned(
                              left: 14,
                              right: 58,
                              top: 3,
                              height: 19,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.elliptical(16, 16),
                                    topRight: Radius.elliptical(16, 16),
                                    bottomLeft: Radius.elliptical(40, 12),
                                    bottomRight: Radius.elliptical(40, 12),
                                  ),
                                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(255, 255, 255, .26), Color.fromRGBO(255, 255, 255, 0)]),
                                ),
                              ),
                            ),
                            // liveSveip 6.5s (1.6s delay)
                            Positioned.fill(
                              child: LayoutBuilder(
                                builder: (context, box) => LfLoop(
                                  // Heat Step 3: nothing before the delay, then x
                                  // holds at −1.3 over 0–70 % of each cycle.
                                  stille: const LfStille(periodeMs: 6500, forsinkelseMs: 1600, fra: 0, til: .7, foer: true),
                                  builder: (context, t, child) {
                                    final e = t - 1600;
                                    if (e < 0) return const SizedBox.shrink();
                                    final x = kf((e / 6500) % 1.0, const [0, .7, 1], const [-1.3, -1.3, 2.6], cssEaseInOut);
                                    return Transform.translate(offset: Offset(x * box.maxWidth * .4, 0), child: child);
                                  },
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: SizedBox(
                                      width: box.maxWidth * .4,
                                      child: const CssBox(
                                        bg: [
                                          CssLinear(100, [Color.fromRGBO(255, 255, 255, 0), Color.fromRGBO(255, 255, 255, .18), Color.fromRGBO(255, 255, 255, 0)]),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 0, 9, 0),
                              child: Row(
                                children: [
                                  RepaintBoundary(key: _kAv, child: _Avatar(ring: ring, aeg: aeg, merke: ferdig ? '✓' : (finner ? '0/4' : '${s + 1}/4'), gront: gront)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _Puls(farge: gront ? Colors.white : const Color(0xFFFF8A57)),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: _Flipp(
                                                nokkel: finner ? -1 : (d.klar ? 10 + s : s),
                                                child: RepaintBoundary(key: _kNavn, child: Text(
                                                  navn.toUpperCase(),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: inter(9, weight: FontWeight.w800, em: .12, color: gront ? const Color(0xFFF2FFFA) : const Color(0xFF9FF0D4)).copyWith(
                                                    shadows: const [Shadow(color: Color.fromRGBO(3, 14, 20, .45), offset: Offset(0, 1))],
                                                  ),
                                                )),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        RepaintBoundary(key: _kTid, child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.baseline,
                                          textBaseline: TextBaseline.alphabetic,
                                          children: [
                                            Text(
                                              tid,
                                              style: jakarta(
                                                23,
                                                em: -.035,
                                                height: 1,
                                                shadows: const [
                                                  Shadow(color: Color.fromRGBO(4, 22, 30, .6), offset: Offset(0, 2)),
                                                  Shadow(color: Color.fromRGBO(3, 14, 20, .45), offset: Offset(0, 7), blurRadius: 12),
                                                ],
                                              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                sub,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: inter(9.5, weight: FontWeight.w700, color: gront ? const Color(0xFFEFFFF9) : const Color(0xFFBFD8DF)),
                                              ),
                                            ),
                                          ],
                                        )),
                                        const SizedBox(height: 3),
                                        RepaintBoundary(key: _kSeg, child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: CssDecoration(
                                            color: const Color.fromRGBO(2, 12, 18, .4),
                                            borderRadius: BorderRadius.circular(5),
                                            boxShadow: const [BoxShadow(color: Color.fromRGBO(255, 255, 255, .14), offset: Offset(0, 1))],
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (var k = 0; k < 4; k++) ...[if (k > 0) const SizedBox(width: 3), _Segment(ferdig: !finner && (k < s || ferdig), naa: !finner && k == s && !ferdig, gront: gront)],
                                            ],
                                          ),
                                        )),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  // The finished pill's ✕ closes it (design `liveLukkFn`, its own tap over the pill's).
                                  GestureDetector(
                                    key: const Key('live-lukk'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: ferdig ? widget.onLukk : null,
                                    child: RepaintBoundary(key: _kPil, child: SizedBox(
                                    width: 36,
                                    height: 39,
                                    child: Stack(
                                      children: [
                                        const Positioned(
                                          left: 0,
                                          top: 3,
                                          width: 36,
                                          height: 36,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA3B8BE), Color(0xFF6F878E)]),
                                              boxShadow: [BoxShadow(color: Color.fromRGBO(3, 16, 24, .65), offset: Offset(0, 6), blurRadius: 5, spreadRadius: -3)],
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          left: 0,
                                          top: 0,
                                          width: 36,
                                          height: 36,
                                          child: CssBox(
                                            radius: BorderRadius.circular(18),
                                            bg: const [
                                              CssRadial([Color(0xFFFFFFFF), Color(0xFFEEF4F5), Color(0xFFD5E1E4)], stops: [0, .55, 1], rx: .7, ry: .6, cx: .4, cy: .25),
                                            ],
                                            shadows: const [CssShadow.inset(0, 1.5, 0, 0, Color(0xFFFFFFFF)), CssShadow.inset(0, -2, 3, 0, Color.fromRGBO(30, 79, 92, .2))],
                                            child: Center(
                                              child: SvgPicture.string(
                                                ferdig
                                                    ? '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1A7E62" stroke-width="3.4" stroke-linecap="round"><path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/></svg>'
                                                    : '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E4F5C" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17L17 7M9 7h8v8"/></svg>',
                                                width: 13,
                                                height: 13,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ægil in the progress ring with the bead and the "2/4" badge.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.ring, required this.aeg, required this.merke, required this.gront});

  final double ring;
  final String aeg, merke;
  final bool gront;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(
            child: CssBox(
              radius: BorderRadius.all(Radius.circular(26)),
              bg: [
                CssRadial([Color(0xFF123C47), Color(0xFF0A2530)], stops: [0, .72], circle: true, cx: .5, cy: .3, farthestCorner: true),
              ],
              shadows: [
                CssShadow.inset(0, 2.5, 4, 0, Color.fromRGBO(0, 0, 0, .6)),
                CssShadow.inset(0, -1, 0, 0, Color.fromRGBO(255, 255, 255, .16)),
                CssShadow(0, 1, 0, 0, Color.fromRGBO(255, 255, 255, .22)),
              ],
            ),
          ),
          // The ring (and its bead) eases to each new value over 1.2s.
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: ring),
              duration: const Duration(milliseconds: 1200),
              curve: const Cubic(.3, 1.2, .4, 1),
              builder: (context, v, _) => CustomPaint(painter: _Ring(v)),
            ),
          ),
          Positioned(
            left: 9,
            top: 9,
            width: 34,
            height: 34,
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Color.fromRGBO(255, 255, 255, .92), spreadRadius: 1.5),
                  BoxShadow(color: Color.fromRGBO(0, 0, 0, .45), offset: Offset(0, 2), blurRadius: 2, spreadRadius: 1.5),
                ],
              ),
              child: CssBox(
                radius: BorderRadius.circular(17),
                clip: true,
                bg: const [
                  CssRadial([Color(0xFFCFE3EC), Color(0xFF7FA3B2), Color(0xFF4E7383)], stops: [0, .62, 1], circle: true, cx: .4, cy: .28, farthestCorner: true),
                ],
                shadows: const [CssShadow.inset(0, 2, 3, 0, Color.fromRGBO(0, 0, 0, .35)), CssShadow.inset(0, -3, 5, 0, Color.fromRGBO(4, 20, 28, .3))],
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 17 - 21,
                      bottom: -5,
                      width: 42,
                      height: 42,
                      child: LfLoop(
                        builder: (context, t, child) => Transform(alignment: Alignment.bottomCenter, transform: aegStaa(t, 3200), child: child),
                        child: Image.asset('assets/images/dashboard/$aeg.png', fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                      ),
                    ),
                    const Positioned.fill(
                      child: CssBox(
                        bg: [
                          CssRadial([Color.fromRGBO(255, 255, 255, .6), Color.fromRGBO(255, 255, 255, 0)], stops: [0, .7], rx: .6, ry: .45, cx: .3, cy: .2),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: -8,
            bottom: -5,
            child: CssBox(
              height: 20,
              radius: BorderRadius.circular(10),
              bg: [
                gront ? const CssLinear(180, [Color(0xFF6BEBC4), Color(0xFF1F9C77)]) : const CssLinear(180, [Color(0xFFFFA77C), Color(0xFFE95C2C)]),
              ],
              shadows: [
                const CssShadow.inset(0, 1.5, 0, 0, Color.fromRGBO(255, 255, 255, .55)),
                const CssShadow.inset(0, -1.5, 0, 0, Color.fromRGBO(0, 0, 0, .14)),
                const CssShadow(0, 0, 0, 2, Color(0xFF10343E)),
                CssShadow(0, 3, 0, 2, gront ? const Color(0xFF0F5C46) : const Color(0xFFA63A12)),
                const CssShadow(0, 7, 9, 1, Color.fromRGBO(3, 14, 20, .5)),
              ],
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 15),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    merke,
                    style: jakarta(
                      10,
                      shadows: const [Shadow(color: Color.fromRGBO(80, 25, 6, .5), offset: Offset(0, 1))],
                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.v);

  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(26, 26);
    const r = 22.0;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..color = const Color.fromRGBO(255, 255, 255, .1),
    );
    // liveRingG runs along the diagonal of the ring's box, which the SVG
    // turns −90°: bottom-left → top-right on screen.
    final shader = const LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: [Color(0xFFFFB089), Color(0xFFFF8A57), Color(0xFF5CE0B8)],
      stops: [0, .5, 1],
    ).createShader(Offset.zero & size);
    final sweep = 2 * math.pi * v;
    if (v > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..shader = shader
          ..color = const Color.fromRGBO(0, 0, 0, .26),
      );
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..shader = shader,
      );
    }
    // The bead rides the end of the ring.
    final a = -math.pi / 2 + sweep;
    final b = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(b, 6.5, Paint()..color = const Color.fromRGBO(255, 255, 255, .22));
    canvas.drawCircle(b + const Offset(0, .8), 3.9, Paint()..color = const Color.fromRGBO(90, 30, 8, .45));
    canvas.drawCircle(
      b,
      3.9,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.24, -.36),
          radius: .7,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFF1E8), Color(0xFFF2B694)],
          stops: [0, .6, 1],
        ).createShader(Rect.fromCircle(center: b, radius: 3.9)),
    );
  }

  @override
  bool shouldRepaint(covariant _Ring old) => old.v != v;
}

class _Segment extends StatelessWidget {
  const _Segment({required this.ferdig, required this.naa, required this.gront});

  final bool ferdig, naa, gront;

  @override
  Widget build(BuildContext context) {
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      width: 14,
      height: 4,
      decoration: CssDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: ferdig
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFA6F8DD), Color(0xFF3CC79F)])
            : naa
            ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gront ? const [Color(0xFFFFFFFF), Color(0xFFDDF7EE)] : const [Color(0xFFFFC6A8), Color(0xFFF26D3D)])
            : null,
        color: ferdig || naa ? null : const Color.fromRGBO(255, 255, 255, .12),
        boxShadow: ferdig
            ? const [BoxShadow(color: Color.fromRGBO(92, 224, 184, .5), blurRadius: 2.5)]
            : naa
            ? [BoxShadow(color: gront ? const Color.fromRGBO(255, 255, 255, .8) : const Color.fromRGBO(255, 148, 102, .85), blurRadius: 3.5)]
            : null,
      ),
    );
    if (!naa) return box;
    // liveSegPuls 1.4s
    return LfLoop(
      builder: (context, t, child) => BergenBakt(opacity: kf((t / 1400) % 1.0, const [0, .5, 1], const [.7, 1, .7], cssEaseInOut), margin: const EdgeInsets.all(12), child: child),
      child: box,
    );
  }
}

/// The status dot with its `livePuls` ring.
class _Puls extends StatelessWidget {
  const _Puls({required this.farge});

  final Color farge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 7,
      height: 7,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: CssDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(center: const Alignment(-.3, -.4), colors: [const Color(0xFFFFE0D0), farge, const Color(0xFFB9441A)], stops: const [0, .55, 1]),
                boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, .4), offset: Offset(0, 1), blurRadius: 1)],
              ),
            ),
          ),
          Positioned.fill(
            child: LfLoop(
              builder: (context, t, child) {
                final p = cssEaseOut.transform((t / 1800) % 1.0);
                // Perf plan: one solid circle — the opacity on its colour
                // is the same pixels as an Opacity layer, without the pass.
                return Transform.scale(
                  scale: .6 + 1.3 * p,
                  child: DecoratedBox(
                    decoration: BoxDecoration(shape: BoxShape.circle, color: farge.withValues(alpha: farge.a * .9 * (1 - p))),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// `liveBumpA/B` (.7s) when the stage changes.
class _Bump extends StatelessWidget {
  const _Bump({required this.nokkel, required this.child});

  final int nokkel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LfOnce(
      key: ValueKey('bump$nokkel'),
      ms: 700,
      builder: (context, t, child) {
        final p = const Cubic(.3, 1.4, .5, 1).transform((t / 700).clamp(0.0, 1.0));
        final sign = nokkel.isOdd ? -1.0 : 1.0;
        final sc = kf(p, const [0, .3, .6, 1], const [1, 1.12, .96, 1]);
        final r = kf(p, const [0, .3, .6, 1], [0, 2.5 * sign, -1.2 * sign, 0]);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..scaleByDouble(sc, sc, 1, 1)
            ..rotateZ(rad(r)),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// `liveFlipA/B` (.5s) on the stage label.
class _Flipp extends StatelessWidget {
  const _Flipp({required this.nokkel, required this.child});

  final int nokkel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LfOnce(
      key: ValueKey('flipp$nokkel'),
      ms: 500,
      builder: (context, t, child) {
        final e = cssEaseOut.transform((t / 500).clamp(0.0, 1.0));
        final rx = (nokkel.isOdd ? 90 : -90) * (1 - e);
        return Opacity(
          opacity: e,
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.identity()
              ..setEntry(3, 2, -1 / 200)
              ..rotateX(rad(rx)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

// ── liveApne / liveKollaps (prototype L19239–19320) ─────────────────────────

/// Sporing growing out of the Live pill and collapsing back into it.
///
/// Open (720 ms, `cubic-bezier(.55,0,.18,1)`): the screen is clipped to the
/// pill's rounded rect, swells to an inset card (8 % / 12 % of the height,
/// 20 px sides, radius 42) tilted `rotateX(-6deg)` at 62 %, then fills the
/// window; it fades in over the first 28 %. Collapse (860 ms,
/// `cubic-bezier(.66,0,.22,1)`): the reverse through an inset of 10 % /
/// 15 % and `rotateX(7deg)`, fading out after 72 %. Sparks burst from the
/// pill as it opens. Reduced motion: no animation.
class LiveApneRoute<T> extends PageRouteBuilder<T> with SveipTilbakeRute<T> {
  LiveApneRoute({required Rect pill, required Size screen, required RoutePageBuilder page, super.settings})
    : super(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 720),
        reverseTransitionDuration: const Duration(milliseconds: 860),
        pageBuilder: page,
        transitionsBuilder: (context, a, _, child) {
          if (MediaQuery.disableAnimationsOf(context) || a.status == AnimationStatus.completed) return child;
          final W = screen.width, H = screen.height;
          final reverse = a.status == AnimationStatus.reverse || a.status == AnimationStatus.dismissed;
          RRect ins(double t, double r, double b, double l, double rad) => RRect.fromRectAndRadius(Rect.fromLTRB(l, t, W - r, H - b), Radius.circular(rad));
          final pillClip = ins(pill.top, W - pill.right, H - pill.bottom, pill.left, 24);
          double opacity;
          RRect clip;
          double rotX, scale;
          if (!reverse) {
            final p = const Cubic(.55, 0, .18, 1).transform(a.value);
            opacity = kf(a.value, const [0, .28, 1], const [0, 1, 1]);
            final mid = ins(H * .08, 20, H * .12, 20, 42);
            final full = ins(0, 0, 0, 0, 36);
            clip = p < .62 ? RRect.lerp(pillClip, mid, p / .62)! : RRect.lerp(mid, full, (p - .62) / .38)!;
            rotX = kf(p, const [0, .62, 1], const [0, -6, 0]);
            scale = kf(p, const [0, .62, 1], const [1, .975, 1]);
          } else {
            final q = 1 - a.value;
            final p = const Cubic(.66, 0, .22, 1).transform(q);
            opacity = kf(q, const [0, .72, 1], const [1, 1, 0]);
            final mid = ins(H * .1, 24, H * .15, 24, 42);
            final full = ins(0, 0, 0, 0, 36);
            clip = p < .4 ? RRect.lerp(full, mid, p / .4)! : RRect.lerp(mid, pillClip, (p - .4) / .6)!;
            rotX = kf(p, const [0, .4, 1], const [0, 7, 0]);
            scale = kf(p, const [0, .4, 1], const [1, .965, 1]);
          }
          return Stack(
            children: [
              Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, -1 / 1100)
                    ..rotateX(rotX * math.pi / 180)
                    ..scaleByDouble(scale, scale, 1, 1),
                  child: ClipRRect(clipper: _RRectClipper(clip), child: child),
                ),
              ),
              if (!reverse)
                Positioned.fill(
                  child: IgnorePointer(
                    child: _Gnister(pill: pill, p: a.value),
                  ),
                ),
            ],
          );
        },
      ) {
    liveApner.value = true;
    popped.then((_) => liveApner.value = false);
  }
}

class _RRectClipper extends CustomClipper<RRect> {
  const _RRectClipper(this.r);

  final RRect r;

  @override
  RRect getClip(Size size) => r;

  @override
  bool shouldReclip(covariant _RRectClipper old) => old.r != r;
}

/// `liveGnister`: eighteen bits flung out of the pill's centre as it opens.
class _Gnister extends StatelessWidget {
  const _Gnister({required this.pill, required this.p});

  final Rect pill;
  final double p;

  static const _farger = [Color(0xFF5CE0B8), Color(0xFFFF9466), Color(0xFFFFFFFF), Color(0xFFF2C14E)];

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GnistPainter(c: pill.center, p: p, n: BergenPerf.count(context, 18)),
  );
}

class _GnistPainter extends CustomPainter {
  const _GnistPainter({required this.c, required this.p, this.n = 18});

  /// The prototype's 18 sparks, fewer in the `lite` tier.
  final int n;

  final Offset c;
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    final e = Curves.easeOut.transform((p / .7).clamp(0.0, 1.0));
    final o = (1 - (p - .3) / .4).clamp(0.0, 1.0);
    for (var i = 0; i < n; i++) {
      final a = (i / 18) * math.pi * 2 + (i % 3) * .1;
      final dist = (60 + (i * 37 % 70)).toDouble();
      final sz = 5 + (i * 13 % 5);
      final pos = c + Offset(math.cos(a), math.sin(a)) * dist * e;
      final paint = Paint()..color = _Gnister._farger[i % 4].withValues(alpha: o);
      if (i % 3 == 0) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: pos, width: sz.toDouble(), height: sz * .5), const Radius.circular(2)), paint);
      } else {
        canvas.drawCircle(pos, sz / 2 * (1 - .4 * e), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GnistPainter old) => old.p != p || old.n != n;
}

// ── liveDeler (prototype L19215, L19283–19320) ───────────────────────────────

enum LiveDelType { tid, navn, seg, av, pil }

/// One piece of the pill, snapshotted where it sits on screen.
class LiveDel {
  const LiveDel(this.type, this.bilde, this.rect);

  final LiveDelType type;
  final ui.Image bilde;
  final Rect rect;
}

/// The pill's pieces flying into Sporing as it grows out of the pill
/// (`liveApne`): the time row to the ETA block (scaled to 62 % of its height,
/// at most 3.2×), the stage name to the block's top (1.6×, 20 ms later), the
/// segments to the stage bar (70 % of its width, at most 6×, 50 ms), the
/// avatar to the screen's middle (3×, 30 ms) — each 720 ms minus its delay,
/// `cubic-bezier(.55,0,.18,1)`, passing 60 % / 42 % of the way at half time
/// — while the arrow swells and spins away (300 ms). Then everything fades
/// out over 260 ms. Targets are the prototype's defaults (`liveSpPos`): the
/// ETA block 160 × 76 at y 52, the stage bar 58 tall at 64 % of the height.
class LiveFlukt extends StatefulWidget {
  const LiveFlukt._({required this.deler, required this.ferdig});

  final List<LiveDel> deler;
  final VoidCallback ferdig;

  static void vis(BuildContext context, List<LiveDel> deler) {
    if (deler.isEmpty) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry e;
    e = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: LiveFlukt._(
          deler: deler,
          ferdig: () {
            e.remove();
            for (final d in deler) {
              d.bilde.dispose();
            }
          },
        ),
      ),
    );
    overlay.insert(e);
  }

  @override
  State<LiveFlukt> createState() => _LiveFluktState();
}

class _LiveFluktState extends State<LiveFlukt> with SingleTickerProviderStateMixin {
  static const double _d = 720, _fade = 260, _tot = _d + 10 + _fade;
  static const Cubic _e = Cubic(.55, 0, .18, 1);
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 990))
    ..forward().whenComplete(widget.ferdig);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final W = mq.size.width, H = mq.size.height, s = W / 390;
    final eta = Rect.fromLTWH(W / 2 - 80 * s, mq.padding.top + 40 * s, 160 * s, 76 * s);
    final stg = Rect.fromLTWH(22 * s, H * .64, W - 44 * s, 58 * s);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final ms = _c.value * _tot;
        final ut = ms <= _d + 10 ? 1.0 : 1 - Curves.easeOut.transform(((ms - _d - 10) / _fade).clamp(0.0, 1.0));
        return Stack(
          children: [
            for (final d in widget.deler) _del(d, ms, ut, eta, stg, W, H),
          ],
        );
      },
    );
  }

  Widget _del(LiveDel d, double ms, double ut, Rect eta, Rect stg, double W, double H) {
    final r = d.rect;
    Matrix4 m;
    double o = ut;
    if (d.type == LiveDelType.pil) {
      final p = Curves.easeIn.transform((ms / 300).clamp(0.0, 1.0));
      final k = kf(p, const [0, .35, 1], const [1, 1.2, 0]);
      final rot = kf(p, const [0, .35, 1], const [0, 10, -60]);
      o = kf(p, const [0, .35, 1], const [1, 1, 0]);
      m = Matrix4.identity()
        ..translateByDouble(r.center.dx, r.center.dy, 0, 1)
        ..rotateZ(rot * math.pi / 180)
        ..scaleByDouble(k, k, 1, 1)
        ..translateByDouble(-r.center.dx, -r.center.dy, 0, 1);
    } else {
      final (mal, k1, dl) = switch (d.type) {
        LiveDelType.tid => (eta.center, math.min(3.2, eta.height * .62 / r.height), 0.0),
        LiveDelType.navn => (Offset(eta.center.dx, eta.top + 12), 1.6, 20.0),
        LiveDelType.seg => (stg.center, math.min(6.0, stg.width * .7 / r.width), 50.0),
        _ => (Offset(W / 2, H * .42), 3.0, 30.0),
      };
      final p = _e.transform(((ms - dl) / (_d - dl)).clamp(0.0, 1.0));
      final dx = mal.dx - r.center.dx, dy = mal.dy - r.center.dy;
      final x = kf(p, const [0, .5, 1], [0, dx * .6, dx]);
      final y = kf(p, const [0, .5, 1], [0, dy * .42, dy]);
      final k = kf(p, const [0, .5, 1], [1, 1 + (k1 - 1) * .62, k1]);
      m = Matrix4.identity()
        ..translateByDouble(r.center.dx + x, r.center.dy + y, 0, 1)
        ..scaleByDouble(k, k, 1, 1)
        ..translateByDouble(-r.center.dx, -r.center.dy, 0, 1);
    }
    return Positioned.fill(
      child: Transform(
        transform: m,
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: r,
              child: RawImage(image: d.bilde, width: r.width, height: r.height, fit: BoxFit.fill, opacity: AlwaysStoppedAnimation(o.clamp(0.0, 1.0)), filterQuality: FilterQuality.medium),
            ),
          ],
        ),
      ),
    );
  }
}
