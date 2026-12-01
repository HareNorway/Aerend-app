import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/launch/lf_css.dart';
import '../auth/launch/lf_splash.dart';
import 'package:aerend_customer/utils/route_names.dart';
import '../consent/reen_flip_mark.dart';
import '../../bergen/hjem/hjem_lager.dart' show HjemForhent;
import 'splash_bloc.dart';

// ── Ærend Kunde Launch splash ───────────────────────────────────────────────
// `Design-New/Ærend Kunde Launch.dc.html`, `data-screen-label="Splash ·
// klistremerke"` (default `splashStil` "Klistremerke 3D"): the Æ drawn in
// strokes, kicked, "rend" sliding out from behind it, the sheen, the
// tagline. At 86% of the 3.4s clock (`spxUt`) the next screen cross-fades
// in over 476ms ([lfSplashFadeRoute]); the splash keeps playing underneath
// until it is gone, as in the prototype. No tap-to-skip (the prototype's
// splash is `pointer-events:none`).
//
// Perf plan Step 2 (review 2026-12-01, C2). The scene is the same drawing in
// the same order, but its clock no longer runs in real time:
//   • 0 → 86% (everything up to the exit) plays in [kSplashMinHoldMs] instead
//     of 2.9 s — one even, faster pace, so nothing is cut;
//   • there it rests on its settled frame until the next screen is known (it
//     nearly always is: only a slow version check makes it wait), instead of
//     playing the logo out over an empty screen;
//   • the last 14% (the logo leaving) plays in real time under the route
//     cross-fade, in step with it as designed.
// And Hjem's requests start with the splash's first frame ([HjemForhent]),
// not after its last.

/// The splash's minimum hold: the next screen may open once the splash has
/// been up this long (it was 2.9 s). The one number to change.
const int kSplashMinHoldMs = 1200;

/// The route cross-fade and the scene's last 14% under it (`spxUt`).
const int kSplashExitMs = 476;

/// The scene clock's exit point as a fraction of the timeline (86%).
const double _kExit = kLfSplashFadeAt / kLfSplashMs;

/// Reduced motion: the still frame holds this long (unchanged).
const int _kReducedHoldMs = 700;

/// Reduced motion: the settled frame (every stroke, letter and the tagline
/// in place, the logo not yet leaving).
const double _kSettledMs = 2700;

class Splash extends StatefulWidget {
  const Splash({super.key, this.onExit});

  /// Tests only: called when the splash has held long enough, in place of the
  /// bloc (which is then not created — no version check, no navigation).
  @visibleForTesting
  final VoidCallback? onExit;

  @override
  SplashState createState() => SplashState();
}

class SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  SplashBloc? _bloc;

  late final AnimationController _timeline;

  Timer? _reducedDone;

  final GlobalKey _logoKey = GlobalKey();

  bool _reduceMotion = false;
  bool _started = false;
  bool _requested = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    // Hjem's requests start now, so their answers are in (or under way) when
    // Hjem builds. A no-op unless a user is logged in.
    HjemForhent.start();
    _timeline = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: kSplashMinHoldMs + kSplashExitMs),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (mounted && widget.onExit == null) {
      _bloc ??= SplashBloc(context, this);
    }
    if (!_started) {
      _started = true;
      if (_reduceMotion) {
        _reducedDone = Timer(
          const Duration(milliseconds: _kReducedHoldMs),
          _requestNavigation,
        );
      } else {
        // Up to the exit point in the minimum hold; the timeline then rests
        // there until [leaving].
        _timeline
            .animateTo(_kExit, duration: const Duration(milliseconds: kSplashMinHoldMs))
            .whenComplete(_requestNavigation);
      }
    }
  }

  @override
  void dispose() {
    _reducedDone?.cancel();
    _timeline.dispose();
    _bloc?.dispose();
    super.dispose();
  }

  void _requestNavigation() {
    if (!mounted || _requested) return;
    _requested = true;
    ReenMarkHandoff.splashMark = ReenMarkHandoff.measure(_logoKey);
    final onExit = widget.onExit;
    if (onExit != null) {
      onExit();
    } else {
      _bloc?.skipSplashDelay();
    }
  }

  /// The bloc is opening the next screen: the scene plays its last 14% (the
  /// logo leaving) under the route's cross-fade. Reduced motion keeps its
  /// still frame.
  void leaving() {
    if (!mounted || _leaving) return;
    _leaving = true;
    if (_reduceMotion) return;
    _timeline.animateTo(1, duration: const Duration(milliseconds: kSplashExitMs));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D232B),
        body: LfFrame(
          child: AnimatedBuilder(
            animation: _timeline,
            builder: (BuildContext context, Widget? child) => LfSplashScene(
              t: _reduceMotion ? _kSettledMs : _timeline.value * kLfSplashMs,
              logoKey: _logoKey,
            ),
          ),
        ),
      ),
    );
  }
}

/// The splash's exit: the next screen fades in linearly over the last 14%
/// of the 3.4s clock (`spxUt 3.4s linear`, 86% → 100%).
PageRoute<T> lfSplashFadeRoute<T extends Object?>(Widget screen) {
  return PageRouteBuilder<T>(
    settings: RouteSettings(name: routeNameFor(screen)),
    pageBuilder: (context, animation, secondaryAnimation) => screen,
    transitionDuration: const Duration(milliseconds: kSplashExitMs),
    reverseTransitionDuration: Duration.zero,
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}
