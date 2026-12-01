import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../kit/bergen_perf.dart';

/// Heat review 2026-12-01 (fix C): the one pace of everything on the tracking screen that ticks slower than the
/// screen refreshes — the live map (33 ms), the globe (50 ms), and the small loops around them (the «LIVE» dot, the
/// time block's dots and sheen, Ægil's glow in the sheet, the tile's sweep, the door card's glow, bell and rings:
/// 50 ms, [loopSteg]).
///
/// A ticker asks for a frame on every vsync — 120 a second on a 120 Hz phone — though its host only does something
/// now and then. After its tick a host calls [etter] with how long it can wait: its ticker is muted (its elapsed time
/// runs on, exactly as under `TickerMode`) and ONE shared timer unmutes every waiting ticker together, in the middle
/// of the vsync gap before the earliest frame any of them wants. So the screen draws as often as its fastest host
/// needs — 30 a second while Ægil rides, 20 while only the dots pulse — and never once per host: a frame that is
/// drawn anyway serves them all (a loop woken early just draws its pose for that moment).
///
/// The same idea as the app's [PerfTakt] (30 fps for decorative tickers while the phone is hot or idle), with each
/// host's own step. While no live map is on the screen and [PerfTakt] is on, the hosts wait on it instead, as the
/// loops they replace did, so they share its frames with the shader scenes of the other stages.
abstract final class SpPulje {
  static final Map<Ticker, ValueListenable<bool>?> _holdt = {};
  static final List<VoidCallback> _iNeste = [];
  static final Stopwatch _sw = Stopwatch()..start();
  static Timer? _timer;
  static int _forfall = 0;
  static int? _off;

  /// Live maps on the screen (the map counts itself in and out).
  static int kart = 0;

  /// The small loops' step: 20 frames a second; 10 in the `lite` tier or on a hot phone. (Under reduced motion and
  /// in `still` they rest on their still frame, as before.)
  static Duration get loopSteg =>
      BergenPerf.tier.value != BergenTier.full || BergenPerf.varme.value >= 1 ? const Duration(milliseconds: 100) : const Duration(milliseconds: 50);

  /// A pooled frame is on its way.
  static bool get venter => _timer != null;

  /// Tickers waiting for the next pooled frame (tests).
  @visibleForTesting
  static int get debugVenter => _holdt.length;

  /// Last thing in a host's tick: its ticker [t] waits, muted, until the vsync [vent] after this frame's (or an
  /// earlier one that another host wants). [modus] is the host's `TickerMode` notifier, so a host hidden meanwhile
  /// stays muted.
  static void etter(Ticker t, ValueListenable<bool>? modus, Duration vent) {
    if (PerfTakt.paa && kart == 0) {
      PerfTakt.etter(t, modus);
      return;
    }
    if (!t.isActive || t.muted || timeDilation != 1.0) return;
    final b = SchedulerBinding.instance;
    final views = b.platformDispatcher.views;
    final hz = views.isEmpty ? 60.0 : views.first.display.refreshRate.clamp(30.0, 120.0);
    final vsyncUs = 1e6 / hz;
    final ramme = b.currentSystemFrameTimeStamp.inMicroseconds;
    // How late this tick runs behind its vsync (a long lag is a busy frame, not a reason to wake early); a fresh
    // estimate for each spell, as [PerfTakt].
    if (_holdt.isEmpty && _timer == null) _off = null;
    var sen = 0;
    if (b.schedulerPhase != SchedulerPhase.idle) {
      final o = _sw.elapsedMicroseconds - ramme;
      final off = _off = _off == null ? o : math.min(_off!, o);
      sen = math.min(o - off, (vsyncUs * .4).round());
    }
    final om = vent.inMicroseconds - (vsyncUs / 2).round() - 1000 - sen;
    // The next vsync is the one: stay awake.
    if (om < vsyncUs / 2) return;
    t.muted = true;
    _holdt[t] = modus;
    final forfall = ramme + vent.inMicroseconds;
    // The frame already on its way comes first (or at the same vsync).
    if (_timer != null && forfall >= _forfall - 2000) return;
    _timer?.cancel();
    _forfall = forfall;
    _timer = Timer(Duration(microseconds: om), _slipp);
  }

  /// Starts a ticker that rested (a hold, off the screen): while a pooled frame is on its way it waits for that one,
  /// so it does not add a frame of its own.
  static void start(Ticker t, ValueListenable<bool>? modus) {
    if (PerfTakt.paa && kart == 0) {
      PerfTakt.start(t, modus);
      return;
    }
    if (_timer != null && !t.muted) {
      t.muted = true;
      _holdt[t] = modus;
    }
    t.start();
  }

  /// [f] in the next pooled frame when one is on its way (the map's ring pulse, so it shares the dots' frame), else
  /// now.
  static void iNeste(VoidCallback f) {
    if (_timer != null) {
      _iNeste.add(f);
    } else {
      f();
    }
  }

  /// A host rests, stops or goes away: its ticker is no longer woken. With nobody waiting there is no timer.
  static void slipp(Ticker t) {
    _holdt.remove(t);
    if (_holdt.isEmpty) {
      _timer?.cancel();
      _timer = null;
      _iNeste.clear();
    }
  }

  static void _slipp() {
    _timer = null;
    final f = List.of(_iNeste);
    _iNeste.clear();
    for (final g in f) {
      g();
    }
    final h = Map.of(_holdt);
    _holdt.clear();
    for (final e in h.entries) {
      if (e.key.isActive) e.key.muted = !(e.value?.value ?? true);
    }
  }
}

/// One host's side of [SpPulje]: a ticker that works every `steg` (the live map, the globe).
class SpTakt {
  SpTakt(this.ticker, {required this.modus});

  final Ticker ticker;

  /// The host's `TickerMode` (`() => TickerMode.getNotifier(context)`).
  final ValueListenable<bool> Function() modus;

  /// Last thing in a tick after which the host goes on: [e] the tick's elapsed time, [sist] the host's last frame,
  /// [steg] its step — the next frame is due at `sist + steg`.
  void etter(Duration e, Duration sist, Duration steg) => SpPulje.etter(ticker, modus(), sist + steg - e);

  /// The host rests, stops or goes away: no pending wake.
  void stopp() => SpPulje.slipp(ticker);
}

/// The `vsync` of an `AnimationController` that runs a slow loop (the door card's glow and bell, the door's rings):
/// its ticker comes from the State's own provider ([vert], so `TickerMode` and disposal are the State's as before)
/// and waits on [SpPulje] between frames — [SpPulje.loopSteg], 20 frames a second instead of every vsync. The
/// controller's value is a function of the ticker's elapsed time, so the animation keeps its duration and curve.
class SpTaktVsync implements TickerProvider {
  SpTaktVsync(this.vert, this.context);

  final TickerProvider vert;
  final BuildContext context;
  final List<Ticker> _tickere = [];

  @override
  Ticker createTicker(TickerCallback onTick) {
    late final Ticker t;
    t = vert.createTicker((e) {
      onTick(e);
      if (context.mounted && !BergenPerf.frosset) SpPulje.etter(t, TickerMode.getNotifier(context), SpPulje.loopSteg);
    });
    _tickere.add(t);
    return t;
  }

  /// From the State's `dispose`, before its controllers'.
  void dispose() {
    for (final t in _tickere) {
      SpPulje.slipp(t);
      PerfTakt.slipp(t);
    }
    _tickere.clear();
  }
}
