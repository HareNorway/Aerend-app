import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../kit/bergen_perf.dart';

/// Heat review 2026-12-01 (fix C): the pace of a ticker that works every `steg` (the live map 33 ms, the globe
/// 50 ms) on a screen that refreshes more often. A ticker asks for a frame on every vsync — 120 a second on a 120 Hz
/// phone — though its host only does something on every second, fourth or sixth of them. After each tick the host
/// calls [etter]: the ticker is muted (its elapsed time runs on, exactly as under `TickerMode`) and one timer unmutes
/// it in the middle of the vsync gap before its next frame, so that vsync is the only one it is called on.
///
/// The same idea as [PerfTakt] (which this joins while the phone is hot or idle, so every decorative ticker on the
/// screen shares one 30 fps frame) and [PerfStegRammer] (which wakes 10 ms early and then ticks every vsync again —
/// two callbacks per frame at 120 Hz — to hit the very same vsync as before; these hosts do not need that).
class SpTakt {
  SpTakt(this.ticker, {required this.modus});

  final Ticker ticker;

  /// The host's `TickerMode` (`() => TickerMode.getNotifier(context)`): a host hidden meanwhile stays muted.
  final ValueListenable<bool> Function() modus;

  static final Stopwatch _sw = Stopwatch()..start();
  Timer? _timer;
  int? _off;

  /// The ticker waits, muted, for its next frame.
  bool get venter => _timer != null;

  /// First thing in the host's tick.
  void tikk() {
    _timer?.cancel();
    _timer = null;
  }

  /// Last thing in a tick after which the host goes on: [e] the tick's elapsed time, [sist] the host's last frame,
  /// [steg] its step — the next frame is due at `sist + steg`.
  void etter(Duration e, Duration sist, Duration steg) {
    if (PerfTakt.paa) {
      PerfTakt.etter(ticker, modus());
      return;
    }
    if (_timer != null || !ticker.isActive || ticker.muted || timeDilation != 1.0) return;
    final b = SchedulerBinding.instance;
    final views = b.platformDispatcher.views;
    final hz = views.isEmpty ? 60.0 : views.first.display.refreshRate.clamp(30.0, 120.0);
    final vsyncUs = 1e6 / hz;
    // How late this tick runs behind its vsync (a long lag is a busy frame, not a reason to wake early).
    var sen = 0;
    if (b.schedulerPhase != SchedulerPhase.idle) {
      final o = _sw.elapsedMicroseconds - b.currentSystemFrameTimeStamp.inMicroseconds;
      final off = _off = _off == null ? o : math.min(_off!, o);
      sen = math.min(o - off, (vsyncUs * .4).round());
    }
    final vent = (sist + steg - e).inMicroseconds - (vsyncUs / 2).round() - 1000 - sen;
    // The next vsync is the one: stay awake.
    if (vent < vsyncUs / 2) return;
    ticker.muted = true;
    final m = modus();
    _timer = Timer(Duration(microseconds: vent), () {
      _timer = null;
      if (ticker.isActive) ticker.muted = !m.value;
    });
  }

  /// The host rests, stops or goes away: no pending wake.
  void stopp() {
    _timer?.cancel();
    _timer = null;
  }
}
