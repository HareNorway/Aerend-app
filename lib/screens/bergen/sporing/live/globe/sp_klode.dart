import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../kit/bergen_perf.dart';
import '../../sporing_bits.dart';
import '../../sporing_gl.dart';
import '../../sporing_live.dart' show kSpGull;
import '../sp_live_tokens.dart';
import '../sp_takt.dart';
import '../tracking_motion.dart' show Kjoretoy;
import 'klode_geo.dart';

/// **The globe** (Live Tracking step plan Step 22, MSA §11, v1.1 §8.8): the design's WebGL scene
/// (`shaders/sp_klode.frag`, ported from `gmKlodeInit`) with Ægil standing on top (110 dp, 42° up the rim, over 74° N
/// 16° E), the globe rolling under him 3°/s at cruise (up to 1.4×) and his wheels turning 400°/s only while he moves;
/// foot down when standing; 50 % when old; the home pin on the rim at 27° + 63° × left/3000 m (rate 3); the bell on a
/// tap on him. Northern lights in Kveld, the rain cloud over Bergen in Regn.
///
/// Heat review 2026-12-01 (fix H): nothing at all while Ægil stands — no ticks, no rebuilds, the shader's clock paused (the clouds wait with him) — until he
/// moves, the pin has somewhere to go, the bell rings or a finger comes down.
class SpKlode extends StatefulWidget {
  const SpKlode({
    super.key,
    required this.bredde,
    required this.hoyde,
    required this.kjoretoy,
    this.fart = 0,
    this.gammel = false,
    this.venstre = true,
    this.igjenM = 3000,
    this.natt = 0,
    this.nordlys = false,
    this.regn = false,
    this.reduserBevegelse = false,
    this.onTrykk,
  });

  final double bredde, hoyde;
  final Kjoretoy kjoretoy;

  /// His speed against cruise (0–1.4).
  final double fart;
  final bool gammel, venstre;
  final double igjenM;

  /// The evening's darkness (0–1); northern lights when it is evening; the rain cloud when it rains.
  final double natt;
  final bool nordlys, regn;
  final bool reduserBevegelse;

  /// A tap (< 10 dp, < 600 ms): on Ægil or not.
  final void Function(bool paaAegil)? onTrykk;

  /// The land mask baked from the design's Natural Earth file (`tool/bake_globe_land.py`).
  static const String landmaske = 'assets/images/sporing/klode_land.png';
  /// Sampled bilinear (the design's LINEAR): nearest showed every texel of the coast as a step.
  static final List<SpGlTex> _tex = [const SpGlTex(AssetImage(landmaske), filter: FilterQuality.low)];

  @override
  State<SpKlode> createState() => SpKlodeState();
}

@visibleForTesting
class SpKlodeState extends State<SpKlode> with SingleTickerProviderStateMixin {
  /// 30 frames a second while he rides (the shader takes the same step); 20 in `lite` or on a warm phone. Fix H made
  /// it 20 everywhere — next to the 60/120 Hz screen the roll and his wheels read as stutter (device report
  /// 2026-12-07); the globe is short-lived (it closes after `globe_idle_s` untouched) and rests while he stands, so
  /// the cool phone gets the design's pace back. Standing stays still: the clouds drift 0.01 a second in the shader,
  /// too slow to see, so drawing them would be heat for nothing.
  static const double steg = 1 / 30, stegSparsom = 1 / 20;

  /// The shader's pixel budget in the `full` tier: 2 px a dp in the card (362 × 420 × 4 ≈ 608 000; fullscreen gets
  /// ≈ 1.3). 150 000 (heat review fix H) was 1 px a dp, stretched three times on a 3× screen — the blur of the device
  /// report 2026-12-07. The globe is short-lived (it closes after `globe_idle_s` untouched, and draws nothing while
  /// Ægil stands), so its pixels are not the map's standing heat; `lite` still takes 55 % ([BergenPerf.shaderBudget]).
  static const double budsjett = 620000;

  late final Ticker _ticker;
  late final SpTakt _takt;
  double _psi = -12, _hjul = 0, _sist = 0;
  Duration _sistE = Duration.zero;
  double? _th;
  double _bjelleT = -9;
  Offset? _ned;
  double _nedT = 0;

  // The ticker rests (muted) while nothing moves; a bell or a finger that came meanwhile takes its time from the
  // first tick after.
  bool _hviler = false, _bjelleVenter = false, _nedVenter = false;

  double get psi => _psi;

  /// Ticks and frames (rebuilds) since it appeared, and whether it rests (tests).
  @visibleForTesting
  int tikk = 0, rammer = 0;
  @visibleForTesting
  bool get hviler => _hviler;

  bool get _iFart => !widget.gammel && widget.fart > .12;

  /// `lite`, or a warm phone (the live map's rule): the slower pace. Read in build, used by the ticker.
  bool _sparsom = false;
  Duration get _stegD => Duration(microseconds: (1e6 * (_sparsom ? stegSparsom : steg)).round());

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    _takt = SpTakt(_ticker, modus: () => TickerMode.getNotifier(context));
  }

  @override
  void didUpdateWidget(covariant SpKlode old) {
    super.didUpdateWidget(old);
    // A new speed, distance or side: a frame (it rests again if nothing moves).
    if (old.fart != widget.fart || old.igjenM != widget.igjenM || old.gammel != widget.gammel || old.venstre != widget.venstre || old.reduserBevegelse != widget.reduserBevegelse) _vekk();
  }

  @override
  void dispose() {
    _takt.stopp();
    PerfTakt.slipp(_ticker);
    _ticker.dispose();
    super.dispose();
  }

  void _vekk() {
    if (!_hviler) return;
    _hviler = false;
    if (_ticker.isActive) _ticker.muted = !TickerMode.getNotifier(context).value;
  }

  void _tick(Duration e) {
    tikk++;
    _hviler = false;
    final t = e.inMicroseconds / 1e6;
    final stegD = _stegD;
    const slakk = Duration(milliseconds: 2);
    // The pace first: nothing on a vsync between two frames, and the ticker muted until the next one (the tracking
    // screen's shared pace, [SpPulje]).
    if (e - _sistE < stegD - slakk) {
      _takt.etter(e, _sistE, stegD);
      return;
    }
    final dt = (t - _sist).clamp(0.0, .1);
    _sist = t;
    _sistE = e;
    if (_bjelleVenter) {
      _bjelleVenter = false;
      _bjelleT = t;
    }
    if (_nedVenter) {
      _nedVenter = false;
      _nedT = t;
    }
    final fart = widget.gammel ? 0.0 : widget.fart.clamp(0.0, 1.4);
    final ruller = !widget.reduserBevegelse && fart > .12;
    if (ruller) {
      _psi += 3 * fart * dt;
      _hjul -= 400 * fart * dt;
    }
    final maal = KlodeGeo.pinVinkel(widget.igjenM);
    var th = _th == null ? maal : _th! + (maal - _th!) * math.min(1.0, dt * 3);
    // The pin has arrived (a twentieth of a degree is a tenth of a dp on the rim).
    final framme = (maal - th).abs() < .05;
    if (framme) th = maal;
    _th = th;
    rammer++;
    setState(() {});
    // Something moves: he rides (the globe rolls, he bobs), the pin is on its way, the bell rocks him, a finger is
    // down (its 600 ms are counted on this clock). Else: rest.
    if (ruller || !framme || t - _bjelleT < .8 || _ned != null) {
      _takt.etter(e, _sistE, stegD);
    } else {
      _hviler = true;
      _ticker.muted = true;
    }
  }

  /// The bell (MSA §11.3): the sound is the screen's; here Ægil rocks and the mark rings out.
  void ring() {
    setState(() {
      _bjelleT = _sist;
      _bjelleVenter = _hviler;
    });
    _vekk();
  }

  @override
  Widget build(BuildContext context) {
    _sparsom = BergenPerf.of(context) == BergenTier.lite || BergenPerf.varme.value >= 1;
    final w = widget.bredde, h = widget.hoyde;
    final g = KlodeGeo.for_(bredde: w, hoyde: h, psi: _psi, snu: widget.venstre ? 1 : -1, th: _th ?? 90);
    final (px, py, prot) = g.pinSkjerm();
    final iFart = _iFart;
    final rock = _bjelleVenter ? 0.0 : _sist - _bjelleT;
    final vink = rock >= 0 && rock < .7 && !widget.reduserBevegelse ? _vink(rock / .7) : 0.0;
    return Listener(
      onPointerDown: (e) {
        _ned = e.localPosition;
        _nedT = _sist;
        _nedVenter = _hviler;
        _vekk();
      },
      onPointerCancel: (_) {
        _ned = null;
        _nedVenter = false;
      },
      onPointerUp: (e) {
        final ned = _ned;
        _ned = null;
        // Up before the first tick after a rest: shorter than a frame.
        final lenge = !_nedVenter && _sist - _nedT > .6;
        _nedVenter = false;
        if (ned == null || (e.localPosition - ned).distance >= 10 || lenge) return;
        final aegil = Rect.fromLTWH(g.ax - 55, g.ay - 97, 110, 110);
        widget.onTrykk?.call(aegil.contains(e.localPosition));
      },
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: SpGl(
                key: const Key('sp-klode-gl'),
                asset: 'shaders/sp_klode.frag',
                w: w,
                h: h,
                tex: SpKlode._tex,
                fullMs: 1000 * (_sparsom ? stegSparsom : steg),
                liteMs: 1000 * stegSparsom,
                budsjett: budsjett,
                // While he stands the clouds wait with him: no shader frames (one is drawn when the picture changes).
                pause: !iFart,
                uniforms: (f, _, _, _) {
                  f(g.cx);
                  f(g.cy);
                  f(g.ax);
                  f(g.ay);
                  f(g.r);
                  f(widget.nordlys ? 1 : 0);
                  f(widget.regn ? 1 : 0);
                  f(widget.natt);
                  for (final row in g.m) {
                    f(row[0]);
                    f(row[1]);
                    f(row[2]);
                  }
                  f(g.bergen[0]);
                  f(g.bergen[1]);
                  f(g.bergen[2]);
                },
              ),
            ),
            // The home pin on the rim: a 16 dp ull teardrop with the 1.5 dp fjord edge and the house mark.
            Positioned(
              left: px,
              top: py,
              child: Transform.rotate(
                angle: prot,
                alignment: Alignment.topLeft,
                child: const _KlodePin(),
              ),
            ),
            // Ægil: 110 dp, his feet on the rim (the design's ax − 55, ay − 97).
            Positioned(
              left: g.ax - 55,
              top: g.ay - 97,
              width: 110,
              height: 110,
              child: Semantics(
                button: true,
                label: 'Ægil',
                child: Opacity(
                  opacity: widget.gammel ? .5 : 1,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(widget.venstre ? 1 : -1, 1, 1),
                    child: Transform.rotate(
                      angle: (iFart ? 0 : -3.5) * math.pi / 180 + vink * math.pi / 180,
                      alignment: const Alignment(0, .76),
                      child: _gange(
                        iFart && !widget.reduserBevegelse,
                        _KlodeAegil(kjoretoy: widget.kjoretoy, hjul: _hjul, linjer: iFart ? ((widget.fart - .25) * 1.8).clamp(0.0, 1.0) : 0, bjelle: rock >= 0 && rock < .8 ? rock / .8 : null),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The rock on the bell (0, −9°, 6°, −4°, 0 at 0, 20, 45, 70, 100 %).
  /// The ride's bob while he moves (design `gmKlodeTegn` → the inner layer's animation): on the bike `hopp .55s`, in
  /// the car `hopp 1.1s` (translateY 0 → −6 → 0, ease-in-out), on foot `aegGang .5s` (−5 dp twice a step, ±2.5°).
  /// Still when standing, with a stale position, or with reduced motion. Device report 2026-11-30: it was missing.
  Widget _gange(bool paa, Widget child) {
    if (!paa) return child;
    final t = _sist;
    if (widget.kjoretoy == Kjoretoy.fots) {
      final u = (t / .5) % 1;
      // Keyframes 0/25/50/75/100 %: (0, −2.5°) → (−5, 0°) → (0, 2.5°) → (−5, 0°) → (0, −2.5°), linear.
      final q = (u * 4) % 1, k = (u * 4).floor();
      final dy = -5 * (k.isEven ? q : 1 - q);
      final grad = switch (k) { 0 => -2.5 + 2.5 * q, 1 => 2.5 * q, 2 => 2.5 - 2.5 * q, _ => -2.5 * q };
      return Transform.translate(offset: Offset(0, dy), child: Transform.rotate(angle: grad * math.pi / 180, child: child));
    }
    final periode = widget.kjoretoy == Kjoretoy.bil ? 1.1 : .55;
    final u = (t / periode) % 1;
    final dy = -6 * Curves.easeInOut.transform(u < .5 ? u * 2 : 2 - u * 2);
    return Transform.translate(offset: Offset(0, dy), child: child);
  }

  static double _vink(double u) {
    const k = [(0.0, 0.0), (.2, -9.0), (.45, 6.0), (.7, -4.0), (1.0, 0.0)];
    for (var i = 1; i < k.length; i++) {
      if (u <= k[i].$1) return k[i - 1].$2 + (k[i].$2 - k[i - 1].$2) * Curves.easeInOut.transform((u - k[i - 1].$1) / (k[i].$1 - k[i - 1].$1));
    }
    return 0;
  }
}

class _KlodePin extends StatelessWidget {
  const _KlodePin();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 0,
    height: 0,
    child: OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      minHeight: 0,
      maxWidth: 16,
      maxHeight: 24,
      child: Transform.translate(
        offset: const Offset(-8, -19.5),
        child: SizedBox(
          width: 16,
          height: 20,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Transform.rotate(
                angle: -math.pi / 4,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: SpLiveTokens.ull,
                    border: Border.all(color: SpLiveTokens.fjord2, width: 1.5),
                    borderRadius: const BorderRadius.only(topLeft: Radius.circular(8), topRight: Radius.circular(8), bottomRight: Radius.circular(8), bottomLeft: Radius.circular(2)),
                    boxShadow: const [BoxShadow(color: Color(0xD904141C), offset: Offset(-2, 3), blurRadius: 6, spreadRadius: -3)],
                  ),
                ),
              ),
              Positioned(left: 4, top: 4, child: spIkon('M4 11l8-7 8 7M6 9.5V20h12V9.5', size: 8, color: SpLiveTokens.fjord2, width: 3.4)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _KlodeAegil extends StatelessWidget {
  const _KlodeAegil({required this.kjoretoy, required this.hjul, required this.linjer, this.bjelle});

  final Kjoretoy kjoretoy;
  final double hjul, linjer;
  final double? bjelle;

  static const String _sykkel = 'assets/images/aegil/bike.png', _bil = 'assets/images/dashboard/van.png', _fots = 'assets/images/aegil/find.png';

  Widget _hjulet(double l, double t, double s, double vinkel) => Positioned(
    left: l,
    top: t,
    width: s,
    height: s,
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.rotationZ(vinkel * math.pi / 180)..multiply(Matrix4.diagonal3Values(.7, 1, 1)),
      child: Transform.rotate(
        angle: hjul * math.pi / 180,
        child: CustomPaint(painter: _Eiker()),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final b = bjelle;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (kjoretoy == Kjoretoy.sykkel) ...[
          _hjulet(10.6, 72.6, 32, -10),
          _hjulet(58, 66.8, 26, -8),
          ClipPath(clipper: const _Klipp(false), child: Image.asset(_sykkel, width: 110, fit: BoxFit.fitWidth)),
          Opacity(opacity: linjer, child: ClipPath(clipper: const _Klipp(true), child: Image.asset(_sykkel, width: 110, fit: BoxFit.fitWidth))),
        ] else if (kjoretoy == Kjoretoy.bil)
          Positioned(left: -7, top: 22, width: 124, height: 81, child: Image.asset(_bil, fit: BoxFit.contain))
        else
          Positioned(left: 10, top: 9, width: 90, height: 90, child: Image.asset(_fots, fit: BoxFit.contain)),
        if (b != null)
          Positioned(
            left: 1 - 8 * b,
            top: 40,
            child: Opacity(
              opacity: b < .2 ? b / .2 : (b < .6 ? 1 : 1 - (b - .6) / .4),
              child: Transform.scale(scale: .7 + .5 * b, child: spIkon('M10 5a8 8 0 0 0 0 12M5 2a13 13 0 0 0 0 18', size: 22, color: kSpGull, width: 2.2)),
            ),
          ),
      ],
    );
  }
}

/// The spokes (`M−9.4 0H9.4 M0 −9.4V9.4 M−6.6 −6.6L6.6 6.6 M−6.6 6.6L6.6 −6.6`, 0.6 stroke `#BFD8DF`, viewBox −10…10).
class _Eiker extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height / 2);
    c.scale(s.width / 20);
    final p = Paint()
      ..color = const Color(0xFFBFD8DF)
      ..strokeWidth = .6
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(-9.4, 0), const Offset(9.4, 0), p);
    c.drawLine(const Offset(0, -9.4), const Offset(0, 9.4), p);
    c.drawLine(const Offset(-6.6, -6.6), const Offset(6.6, 6.6), p);
    c.drawLine(const Offset(-6.6, 6.6), const Offset(6.6, -6.6), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// The bicycle image's figure (`polygon(0 0, 69.5% 0, 69.5% 52%, 76% 52%, 76% 100%, 0 100%)`) or its motion lines.
class _Klipp extends CustomClipper<Path> {
  const _Klipp(this.linjer);

  final bool linjer;

  @override
  Path getClip(Size s) {
    final w = s.width, h = s.height;
    final p = Path();
    if (linjer) {
      p
        ..moveTo(.695 * w, 0)
        ..lineTo(w, 0)
        ..lineTo(w, h)
        ..lineTo(.76 * w, h)
        ..lineTo(.76 * w, .52 * h)
        ..lineTo(.695 * w, .52 * h);
    } else {
      p
        ..moveTo(0, 0)
        ..lineTo(.695 * w, 0)
        ..lineTo(.695 * w, .52 * h)
        ..lineTo(.76 * w, .52 * h)
        ..lineTo(.76 * w, h)
        ..lineTo(0, h);
    }
    return p..close();
  }

  @override
  bool shouldReclip(covariant _Klipp old) => old.linjer != linjer;
}
