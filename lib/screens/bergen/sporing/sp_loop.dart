import 'package:flutter/foundation.dart' show ValueListenable, kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../kit/bergen_bakt.dart' show BergenBakt;
import '../kit/bergen_perf.dart';
import 'live/sp_takt.dart';

/// Heat review 2026-12-01: the tracking screen's slow little loops — the «LIVE» dot, the dots and the sheen of the
/// time block, Ægil's glow in the sheet, the floating keys, the delivery code's shimmer, the tile's sweep. An
/// `LfLoop` in everything it shows and in when it rests (see below), but it does not ask for a frame on every vsync:
/// between two frames its ticker waits on the screen's shared pace ([SpPulje]) — 20 frames a second, 10 in the `lite`
/// tier or on a hot phone, and the map's own frames while Ægil rides. Five such dots kept «På vei» drawing 60–120
/// frames a second around a map that stood still.
///
/// [builder] gets the elapsed ms on the same clock as before (the ticker's, carried over rests), so every animation
/// keeps its duration, curve, colours and size; only how often its pose is sampled changes.
///
/// As `LfLoop`: frozen at [frozenMs] under reduced motion and — unless [essential] — in the `lite` tier; resting
/// while wholly off the screen (its clock keeps wall time); asleep inside a keyframe hold ([stille]); the frozen test
/// clock ([BergenPerf.frysMs]) shows that pose on every frame.
class SpLoop extends StatefulWidget {
  const SpLoop({super.key, required this.builder, this.child, this.frozenMs = 0, this.essential = false, this.stille});

  final Widget Function(BuildContext context, double t, Widget? child) builder;
  final Widget? child;
  final double frozenMs;

  /// Keeps running in the `lite` tier (see [BergenEssential]).
  final bool essential;

  /// Where [builder]'s output holds still — the loop sleeps there ([PerfSov]).
  final LfStille? stille;

  @override
  State<SpLoop> createState() => _SpLoopState();
}

class _SpLoopState extends State<SpLoop> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _t = ValueNotifier<double>(0);
  Duration _base = Duration.zero;
  Duration _last = Duration.zero;
  bool _reduce = false;

  // Off the screen: no ticks; the clock keeps wall time ([_hvil]) and a 120 ms check (and the nearest scroll
  // position) wakes it.
  int _tikk = 0;
  Stopwatch? _hvil;
  late final PerfVekker _vekk = PerfVekker(_sjekk);
  ScrollPosition? _rull;

  // Asleep in a keyframe hold: [_sovFra] is the frame time of the last tick before it.
  late final PerfSov _sov = PerfSov(_ticker, onVaakn: _sovVaakn);
  Duration? _sovFra;

  ValueListenable<bool> get _modus => TickerMode.getNotifier(context);

  void _frys() {
    final f = BergenPerf.frysMs;
    if (_ticker.isActive && !_ticker.muted) return;
    if (f != null && !_reduce && mounted) _t.value = f;
    // Waiting for a pooled frame under a clock that has just been frozen: every frame from now.
    if (f != null && mounted && _ticker.isActive && _ticker.muted && _modus.value) {
      SpPulje.slipp(_ticker);
      _ticker.muted = false;
    }
  }

  @override
  void initState() {
    super.initState();
    BergenPerf.lfLoopsMounted++;
    if (BergenPerf.frysMs case final f?) _t.value = f;
    BergenPerf.frysVarsel.addListener(_frys);
    if (kDebugMode) BergenPerf.debugLoops[context] = () => _ticker.isActive && !_ticker.muted;
    _ticker = createTicker(_onTick);
  }

  void _onTick(Duration e) {
    final fra = _sovFra;
    if (fra != null) {
      _sovFra = null;
      _base += SchedulerBinding.instance.currentFrameTimeStamp - fra - e;
    }
    _last = e;
    _t.value = BergenPerf.frysMs ?? (_base + e).inMicroseconds / 1000.0;
    if (_sov.tikk(widget.stille, _t.value, tidsfaktor: timeDilation)) {
      SpPulje.slipp(_ticker);
      _base += _last;
      _last = Duration.zero;
      _sovFra = SchedulerBinding.instance.currentFrameTimeStamp;
      return;
    }
    // (Every 4th tick: at 20 a second about as often as an `LfLoop`'s every 12th vsync.)
    if (BergenPerf.hvilePaa && ++_tikk % 4 == 0 && BergenPerf.utenforSkjerm(context)) {
      _hvile();
      return;
    }
    // The pace: no frame of its own until the screen's next pooled one.
    if (!BergenPerf.frosset) SpPulje.etter(_ticker, _modus, SpPulje.loopSteg);
  }

  void _start() => SpPulje.start(_ticker, _modus);

  void _hvile() {
    if (!_ticker.isActive) return;
    SpPulje.slipp(_ticker);
    _base += _last;
    _last = Duration.zero;
    _ticker.stop();
    _hvil = Stopwatch()..start();
    _vekk.start(context);
    _rull = Scrollable.maybeOf(context)?.position;
    _rull?.addListener(_sjekk);
  }

  void _sjekk() {
    if (!mounted || _reduce || _ticker.muted) return;
    if (BergenPerf.utenforSkjerm(context)) return;
    _vaakn();
  }

  void _vaakn() {
    _vekk.stopp();
    _rull?.removeListener(_sjekk);
    _rull = null;
    final h = _hvil;
    _hvil = null;
    if (h != null) _base += h.elapsed;
    if (!_reduce && !_ticker.isActive) _start();
  }

  void _sovVaakn() {
    if (mounted && !_reduce && _hvil == null && !_ticker.isActive) _start();
  }

  @override
  void didUpdateWidget(SpLoop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stille != oldWidget.stille) _sov.vaakn();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion, or a decorative loop in the `lite` tier, rests at [SpLoop.frozenMs] (as `LfLoop`).
    _reduce = MediaQuery.disableAnimationsOf(context) || !BergenPerf.loopsRun(context, essential: widget.essential);
    if (_reduce) {
      if (_ticker.isActive) {
        SpPulje.slipp(_ticker);
        _base += _last;
        _last = Duration.zero;
        _ticker.stop();
      }
      _vekk.stopp();
      _rull?.removeListener(_sjekk);
      _rull = null;
      _hvil = null;
      if (_sov.sover) _sov.avbryt();
      final fra = _sovFra;
      if (fra != null) {
        _sovFra = null;
        _base += SchedulerBinding.instance.currentFrameTimeStamp - fra;
      }
      _t.value = widget.frozenMs;
    } else if (!_ticker.isActive && _hvil == null && !_sov.sover) {
      // A ticker stopped while it waited for a pooled frame is still muted: as its TickerMode says.
      _ticker.muted = !_modus.value;
      _ticker.start();
    }
  }

  @override
  void activate() {
    super.activate();
    _vekk.folg(context);
  }

  @override
  void dispose() {
    BergenPerf.lfLoopsMounted--;
    BergenPerf.frysVarsel.removeListener(_frys);
    if (kDebugMode) BergenPerf.debugLoops.remove(context);
    _sov.avbryt();
    _vekk.stopp();
    _rull?.removeListener(_sjekk);
    SpPulje.slipp(_ticker);
    PerfTakt.slipp(_ticker);
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget ut = ValueListenableBuilder<double>(
      valueListenable: _t,
      child: widget.child,
      builder: (context, t, child) => widget.builder(context, t, child),
    );
    return BergenPerf.loopGrensePaa && !BergenBakt.inni(context) ? RepaintBoundary(child: ut) : ut;
  }
}
