import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../common/auth/launch/lf_css.dart';
import '../sporing_bits.dart';
import '../sporing_copy.dart';
import 'sp_live_tokens.dart';
import 'sp_takt.dart';

/// The door card's three forms (MSA §9.2, step plan Steps 17–18).
enum SpDoerForm {
  /// «Budet er her!» — Kari stands outside; the rings and the button «Jeg kommer ned».
  her,

  /// «Budet melder at det er framme» — arrival by override further away than `tracking.arrival_far_m`; no rings.
  langtUnna,

  /// «Kari vet at du kommer» — after «Jeg kommer ned»: the tick, no button, no rings.
  svart,
}

/// The door signal (MSA §9.4): once per arrival, only when the screen is visible at that moment, not when the screen
/// was opened from the at_door push or opened in the state; a withdrawn and remade arrival may signal again. Pure.
class SpDoerSignal {
  String? _signalt;
  String? _sett;

  /// Called on every snapshot. [ankomst] names the arrival (its time, or the `:n` of a remade one), null when not at
  /// the door. [synlig]: the screen is in front now. [apnetIStanden]: the first snapshot this screen saw was
  /// already at the door (or it was opened from the push). Returns true when the signal plays now.
  bool vurder({required String? ankomst, required bool synlig, required bool apnetIStanden}) {
    if (ankomst == null) return false;
    final ny = ankomst != _sett;
    _sett = ankomst;
    if (!ny || _signalt == ankomst) return false;
    if (apnetIStanden || !synlig) {
      // Seen without the signal: this arrival never signals later.
      _signalt = ankomst;
      return false;
    }
    _signalt = ankomst;
    return true;
  }
}

/// The card at the door (§3.2): left/right/bottom 12, radius 22, padding 13/13/12, the icon tile 46 with the bell
/// swinging (`lkKlokke` 1.8 s after 0.6 s) or the tick, the title Jakarta 18 w800, the text 12.5 w600 `#DCE9EC`, and
/// (form [SpDoerForm.her] and [SpDoerForm.langtUnna] while [knapp]) the mint button «Jeg kommer ned». It rises 600 ms
/// after 150 ms from 46 dp and 90 % (`lkDoerKort`) and its edge glows from 800 ms (`lkDoerGlod` 2.4 s).
class SpDoerKort extends StatefulWidget {
  const SpDoerKort({
    super.key,
    required this.form,
    required this.navn,
    required this.adresse,
    this.knapp = false,
    this.onKommerNed,
    this.reduserBevegelse = false,
  });

  final SpDoerForm form;
  final String navn, adresse;

  /// The button shows (flag `tracking.coming_down`, Step 18) and the reply is not given.
  final bool knapp;

  /// The tap: true when sent (or the snapshot already carries the reply), false on an error.
  final Future<bool> Function()? onKommerNed;
  final bool reduserBevegelse;

  static const String _klokke = 'M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9 M10.3 21a1.94 1.94 0 0 0 3.4 0';
  static const String _pil = 'M12 5v14 M6 13l6 6 6-6';

  @override
  State<SpDoerKort> createState() => _SpDoerKortState();
}

class _SpDoerKortState extends State<SpDoerKort> with TickerProviderStateMixin {
  late final AnimationController _inn = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  // Heat review 2026-12-01: the two loops (the glow 2.4 s, the bell 1.8 s) are sampled on the tracking screen's
  // shared pace — 20 frames a second ([SpPulje]) — not on every vsync, for as long as the courier stands at the door.
  // The entrance above keeps every frame.
  late final SpTaktVsync _takt = SpTaktVsync(this, context);
  late final AnimationController _glod = AnimationController(vsync: _takt, duration: const Duration(milliseconds: 2400));
  late final AnimationController _klokke = AnimationController(vsync: _takt, duration: const Duration(milliseconds: 1800));
  Timer? _glodStart, _klokkeStart;
  bool _sender = false;
  String? _feil;

  @override
  void initState() {
    super.initState();
    if (widget.reduserBevegelse) {
      _inn.value = 1;
    } else {
      _inn.forward();
      _glodStart = Timer(const Duration(milliseconds: 800), () {
        if (mounted) _glod.repeat();
      });
      _klokkeStart = Timer(const Duration(milliseconds: 600), () {
        if (mounted && widget.form != SpDoerForm.svart) _klokke.repeat();
      });
    }
  }

  @override
  void didUpdateWidget(covariant SpDoerKort old) {
    super.didUpdateWidget(old);
    if (widget.form == SpDoerForm.svart && old.form != SpDoerForm.svart) {
      _klokke.stop();
      _klokke.value = 0;
      _sender = false;
      _feil = null;
    }
  }

  @override
  void dispose() {
    _glodStart?.cancel();
    _klokkeStart?.cancel();
    _takt.dispose();
    _inn.dispose();
    _glod.dispose();
    _klokke.dispose();
    super.dispose();
  }

  Future<void> _trykk() async {
    final f = widget.onKommerNed;
    if (_sender || f == null) return;
    setState(() {
      _sender = true;
      _feil = null;
    });
    final ok = await f();
    if (!mounted) return;
    setState(() {
      _sender = false;
      if (!ok) _feil = SporingCopy.live_coming_down_error;
    });
  }

  /// `lkKlokke`: 0 %, 62 %, 100 % → 0°; 8 % 18°, 18 % −16°, 28 % 11°, 38 % −7°, 48 % 3°.
  static double klokkeVinkel(double t) {
    const k = [(0.0, 0.0), (.08, 18.0), (.18, -16.0), (.28, 11.0), (.38, -7.0), (.48, 3.0), (.62, 0.0), (1.0, 0.0)];
    for (var i = 1; i < k.length; i++) {
      if (t <= k[i].$1) {
        final u = (t - k[i - 1].$1) / (k[i].$1 - k[i - 1].$1);
        final e = u * u * (3 - 2 * u); // ease-in-out per segment
        return (k[i - 1].$2 + (k[i].$2 - k[i - 1].$2) * e) * math.pi / 180;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    final tittel = switch (f) {
      SpDoerForm.her => SporingCopy.live_door_title,
      SpDoerForm.langtUnna => SporingCopy.live_door_title_far,
      SpDoerForm.svart => SporingCopy.live_door_done_title(widget.navn),
    };
    final tekst = switch (f) {
      SpDoerForm.her => SporingCopy.live_door_text(widget.navn, widget.adresse),
      SpDoerForm.langtUnna => SporingCopy.live_door_text_far(widget.navn),
      SpDoerForm.svart => SporingCopy.live_door_done_text(widget.navn, widget.adresse),
    };
    final visKnapp = widget.knapp && f != SpDoerForm.svart;

    final innhold = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SpLiveTokens.mintLys, SpLiveTokens.mint]),
                boxShadow: [
                  const BoxShadow(color: SpLiveTokens.mintMork, offset: Offset(0, 3)),
                  BoxShadow(color: rgba(92, 224, 184, .8), offset: const Offset(0, 10), blurRadius: 16, spreadRadius: -8),
                ],
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border(top: BorderSide(color: rgba(255, 255, 255, .6), width: 1.5)),
              ),
              alignment: Alignment.center,
              child: f == SpDoerForm.svart
                  ? spIkon(kSpIkonHake, key: const Key('sp-doer-hake'), size: 24, color: SpLiveTokens.doerKnappTekst, width: 2.3)
                  : AnimatedBuilder(
                      animation: _klokke,
                      builder: (_, child) => Transform.rotate(angle: klokkeVinkel(_klokke.value), alignment: const Alignment(0, -.76), child: child),
                      child: spIkon(SpDoerKort._klokke, key: const Key('sp-doer-klokke'), size: 24, color: SpLiveTokens.doerKnappTekst, width: 2.3),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tittel, key: const Key('sp-doer-tittel'), style: jakarta(18, em: -.02, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(tekst, key: const Key('sp-doer-tekst'), style: inter(12.5, weight: FontWeight.w600, height: 1.35, color: SpLiveTokens.doerTekst)),
                ],
              ),
            ),
          ],
        ),
        if (visKnapp) ...[
          const SizedBox(height: 12),
          Semantics(
            button: true,
            label: SporingCopy.live_door_button,
            child: GestureDetector(
              key: const Key('sp-doer-knapp'),
              onTap: _sender ? null : _trykk,
              child: Container(
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SpLiveTokens.mintLys, SpLiveTokens.mint]),
                  boxShadow: const [BoxShadow(color: SpLiveTokens.mintMork, offset: Offset(0, 3))],
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border(top: BorderSide(color: rgba(255, 255, 255, .55), width: 1.5)),
                ),
                alignment: Alignment.center,
                child: _sender
                    ? const SizedBox(key: Key('sp-doer-sender'), width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: SpLiveTokens.doerKnappTekst))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          spIkon(SpDoerKort._pil, size: 16, color: SpLiveTokens.doerKnappTekst, width: 2.6),
                          const SizedBox(width: 8),
                          Text(SporingCopy.live_door_button, style: inter(15, weight: FontWeight.w800, color: SpLiveTokens.doerKnappTekst)),
                        ],
                      ),
              ),
            ),
          ),
          if (_feil != null) ...[
            const SizedBox(height: 8),
            Text(_feil!, key: const Key('sp-doer-feil'), textAlign: TextAlign.center, style: inter(12, weight: FontWeight.w700, color: const Color(0xFFFFB4A0))),
          ],
        ],
      ],
    );

    return Semantics(
      liveRegion: true,
      container: true,
      child: AnimatedBuilder(
        animation: Listenable.merge([_inn, _glod]),
        builder: (context, child) {
          // lkDoerKort .6 s after .15 s, (.3,1.35,.5,1): from 46 dp lower and 90 %, fading in.
          final u = ((_inn.value * 750 - 150) / 600).clamp(0.0, 1.0);
          final e = const Cubic(.3, 1.35, .5, 1).transform(u);
          // lkDoerGlod: the mint ring 1.5 → 4 dp and the glow 0 → 26 dp, ease-in-out over 2.4 s.
          final g = _glod.isAnimating ? (1 - math.cos(_glod.value * 2 * math.pi)) / 2 : 0.0;
          return Opacity(
            opacity: u.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, 46 * (1 - e)),
              child: Transform.scale(
                scale: .9 + .1 * e,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [SpLiveTokens.doerTopp, SpLiveTokens.doerBunn]),
                    boxShadow: [
                      BoxShadow(color: rgba(92, 224, 184, .55 - .2 * g), spreadRadius: 1.5 + 2.5 * g),
                      if (g > 0) BoxShadow(color: rgba(92, 224, 184, .35 * g), blurRadius: 26 * g, spreadRadius: 4 * g),
                      BoxShadow(color: rgba(3, 14, 20, .9), offset: const Offset(0, 18), blurRadius: 30, spreadRadius: -14),
                    ],
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border(top: BorderSide(color: rgba(255, 255, 255, .22), width: 1.5)),
                  ),
                  child: child,
                ),
              ),
            ),
          );
        },
        child: innhold,
      ),
    );
  }
}

/// The flash and the three rings at the door (§3.2): the flash radial 60 % × 45 % at 50 % / 56 %,
/// `rgba(92,224,184,.45)`, 1.4 s (`lkDoerBlink`); the rings 64 dp centred on the pin's tip, two of 3 dp `#5CE0B8` and
/// one of 2 dp white, 2.4 s each, 0.8 s apart, (.2,.7,.3,1), scale 0.4 → 3.6, opacity .95 → 0. Drawn over the map
/// (the camera holds the door frame; the spike chose an overlay over map circles).
class SpDoerRinger extends StatefulWidget {
  const SpDoerRinger({super.key, required this.spiss});

  /// The pin's tip in the card (dp).
  final Offset spiss;

  @override
  State<SpDoerRinger> createState() => _SpDoerRingerState();
}

class _SpDoerRingerState extends State<SpDoerRinger> with SingleTickerProviderStateMixin {
  // Heat review 2026-12-01: 20 frames a second on the tracking screen's shared pace ([SpPulje]), not every vsync.
  late final SpTaktVsync _takt = SpTaktVsync(this, context);
  late final AnimationController _c = AnimationController(vsync: _takt, duration: const Duration(seconds: 100))..forward();

  @override
  void dispose() {
    _takt.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(painter: _RingMaler(t: _c.value * 100, spiss: widget.spiss), size: Size.infinite),
    ),
  );
}

class _RingMaler extends CustomPainter {
  _RingMaler({required this.t, required this.spiss});

  final double t;
  final Offset spiss;

  static const _kurve = Cubic(.2, .7, .3, 1);

  @override
  void paint(Canvas c, Size size) {
    // The flash: 0 → 1 by 16 %, back to 0 at 1.4 s (ease-out).
    if (t < 1.4) {
      final u = t / 1.4;
      final a = u < .16 ? u / .16 : 1 - Curves.easeOut.transform((u - .16) / .84);
      final ctr = Offset(size.width * .5, size.height * .56);
      c.save();
      c.translate(ctr.dx, ctr.dy);
      c.scale(size.width * .6, size.height * .45);
      c.drawCircle(
        Offset.zero,
        1,
        Paint()..shader = RadialGradient(colors: [rgba(92, 224, 184, .45 * a), rgba(92, 224, 184, 0)], stops: const [0, .7]).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
      );
      c.restore();
    }
    for (var i = 0; i < 3; i++) {
      final tt = t - i * .8;
      if (tt < 0) continue;
      final u = _kurve.transform((tt % 2.4) / 2.4);
      final s = .4 + 3.2 * u;
      final a = .95 * (1 - u);
      final w = i == 2 ? 2.0 : 3.0;
      // box-sizing: border-box — the border lies inside the 64 dp circle, and scales with it.
      c.drawCircle(
        spiss,
        (32 - w / 2) * s,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * s
          ..color = (i == 2 ? Colors.white : SpLiveTokens.mint).withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingMaler old) => old.t != t || old.spiss != spiss;
}
