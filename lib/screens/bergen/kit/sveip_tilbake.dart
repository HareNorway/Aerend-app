import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// V1-NAV-01: the iOS edge swipe back for the Bergen screen routes (Menisk,
/// the live pill's Sporing, Sporing after paying). Those routes draw their
/// own transitions, so they had no back swipe at all. This is the
/// `CupertinoPageRoute` gesture: a 20 pt strip on the left edge (wider on a
/// notched side), the route's own animation follows the finger, and on
/// release it pops past the middle or on a fling. It does nothing when the
/// route cannot pop by gesture ([ModalRoute.popGestureEnabled]: the first
/// route, a `PopScope(canPop: false)`, a route already leaving), and only on
/// iOS.
class SveipTilbake extends StatefulWidget {
  const SveipTilbake({super.key, required this.route, required this.controller, required this.child});

  final ModalRoute<dynamic> route;

  /// The route's own controller (protected on the route: the route passes it).
  final AnimationController Function() controller;
  final Widget child;

  static const double kantBredde = 20;
  static const double _minFling = 1; // screen widths per second
  static const Duration _slipp = Duration(milliseconds: 350);

  @override
  State<SveipTilbake> createState() => _SveipTilbakeState();
}

class _SveipTilbakeState extends State<SveipTilbake> {
  late final HorizontalDragGestureRecognizer _rec;
  NavigatorState? _nav;
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    _rec = HorizontalDragGestureRecognizer(debugOwner: this)
      ..onStart = _start
      ..onUpdate = _flytt
      ..onEnd = (d) {
        _slutt(d.velocity.pixelsPerSecond.dx / _bredde);
      }
      ..onCancel = () {
        _slutt(0);
      };
  }

  @override
  void dispose() {
    _rec.dispose();
    final nav = _nav;
    if (nav != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (nav.mounted) nav.didStopUserGesture();
      });
    }
    super.dispose();
  }

  double get _bredde => math.max(1, context.size?.width ?? 1);

  bool get _paa => Theme.of(context).platform == TargetPlatform.iOS && widget.route.popGestureEnabled;

  void _start(DragStartDetails d) {
    final nav = widget.route.navigator;
    if (nav == null) return;
    _nav = nav..didStartUserGesture();
    _c = widget.controller();
  }

  void _flytt(DragUpdateDetails d) {
    final c = _c;
    if (c == null) return;
    c.value -= d.primaryDelta! / _bredde;
  }

  void _slutt(double fart) {
    final c = _c, nav = _nav;
    _c = null;
    _nav = null;
    if (c == null || nav == null) return;
    const kurve = Curves.fastEaseInToSlowEaseOut;
    final bool frem;
    if (!widget.route.isCurrent) {
      frem = widget.route.isActive;
    } else if (fart.abs() >= SveipTilbake._minFling) {
      frem = fart <= 0;
    } else {
      frem = c.value > .5;
    }
    if (frem) {
      c.animateTo(1, duration: SveipTilbake._slipp, curve: kurve);
    } else {
      if (widget.route.isCurrent) nav.pop();
      if (c.isAnimating) c.animateBack(0, duration: SveipTilbake._slipp, curve: kurve);
    }
    if (c.isAnimating) {
      late AnimationStatusListener l;
      l = (_) {
        nav.didStopUserGesture();
        c.removeStatusListener(l);
      };
      c.addStatusListener(l);
    } else {
      nav.didStopUserGesture();
    }
  }

  @override
  Widget build(BuildContext context) {
    final kant = math.max(MediaQuery.paddingOf(context).left, SveipTilbake.kantBredde);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned(
          left: 0,
          width: kant,
          top: 0,
          bottom: 0,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (_paa) _rec.addPointer(e);
            },
          ),
        ),
      ],
    );
  }
}

/// [SveipTilbake] for a route class that keeps its transitions (a
/// [PageRouteBuilder] subclass): `class R<T> extends PageRouteBuilder<T> with
/// SveipTilbakeRute<T>`. The swipe goes around the transition, not inside
/// it: these transitions return a different tree at rest (the bare page)
/// than while moving (a Stack around it), and a swipe widget inside would be
/// rebuilt — and lose its drag — the moment the swipe moves the animation.
/// (A route whose transition keeps one tree shape, like [MeniskRoute], wraps
/// its child instead, so the strip moves with the page.)
mixin SveipTilbakeRute<T> on PageRoute<T> {
  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      SveipTilbake(route: this, controller: () => controller!, child: super.buildTransitions(context, animation, secondaryAnimation, child));
}

/// V1-NAV-02: the iOS edge swipe for in-screen steps (the onboarding: one
/// route, steps swapped in place). A swipe from the left edge past a third
/// of the width, or a fling, calls [onTilbake] once — the same step back as
/// Android's back. Off when [paa] is false and on other platforms.
class KantSveip extends StatefulWidget {
  const KantSveip({super.key, required this.paa, required this.onTilbake, required this.child});

  final bool paa;
  final VoidCallback onTilbake;
  final Widget child;

  @override
  State<KantSveip> createState() => _KantSveipState();
}

class _KantSveipState extends State<KantSveip> {
  late final HorizontalDragGestureRecognizer _rec;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _rec = HorizontalDragGestureRecognizer(debugOwner: this)
      ..onStart = (_) {
        _dx = 0;
      }
      ..onUpdate = (d) {
        _dx += d.primaryDelta!;
      }
      ..onEnd = (d) {
        final w = math.max(1.0, context.size?.width ?? 1);
        final fart = d.velocity.pixelsPerSecond.dx / w;
        if (widget.paa && (_dx > w / 3 || (fart >= 1 && _dx > 24))) widget.onTilbake();
        _dx = 0;
      };
  }

  @override
  void dispose() {
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kant = math.max(MediaQuery.paddingOf(context).left, SveipTilbake.kantBredde);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned(
          left: 0,
          width: kant,
          top: 0,
          bottom: 0,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (widget.paa && Theme.of(context).platform == TargetPlatform.iOS) _rec.addPointer(e);
            },
          ),
        ),
      ],
    );
  }
}
