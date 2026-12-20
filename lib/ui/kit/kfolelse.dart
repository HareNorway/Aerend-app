import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

/// UI Polish V3 (UI-Polish/V3/AEREND-UI-POLISH-V3-PLAN.md): the switches for
/// the approved polish menu P1–P12 (master plan §6, D5), set from the debug /
/// profile harness file (`kunde_state.json` / `hjem_state.json`, see
/// `HjemHarness.load`):
///
/// * `folelse: false` turns every V3 addition off together (the app looks and
///   moves as it did at the end of V2);
/// * `folP1` … `folP12: false` turns one menu item off.
///
/// Absent keys = on. Release builds always have every item on.
abstract final class KFolelse {
  static final List<bool> _p = List<bool>.filled(13, true);

  /// Menu item [n] (1–12) is on.
  static bool p(int n) => kReleaseMode || _p[n];

  /// P1 skeleton loaders shaped like the content.
  static bool get skjelett => p(1);

  /// P2 network pictures fade in over a tinted placeholder.
  static bool get bildeInn => p(2);

  /// P3 one press feel (scale + tick) on every tappable thing.
  static bool get trykk => p(3);

  /// P4 shared-element transitions.
  static bool get delt => p(4);

  /// P5 sheets: drag to dismiss with a rubber band, keyboard, smooth resize.
  static bool get ark => p(5);

  /// P6 branded pull-to-refresh on lists.
  static bool get dra => p(6);

  /// P7 small success moments (check + soft haptic, cart badge bump).
  static bool get suksess => p(7);

  /// P8 number tickers.
  static bool get tall => p(8);

  /// P9 friendly error + offline states.
  static bool get feil => p(9);

  /// P10 empty states with one clear action.
  static bool get tom => p(10);

  /// P11 tabs: scroll kept per tab, tap the active tab = to the top.
  static bool get faner => p(11);

  /// P12 optimistic UI (cart quantity, favourites, on/off toggles only).
  static bool get optimistisk => p(12);

  /// V3 Step 6: the V1 / V2 hand-overs done in V3 (the status-bar fade, …); only `folelse: false` turns them off.
  static bool get overlevert => p(0);

  /// Reads the switches from a harness map.
  /// [ombygg] false: no app-wide rebuild (a widget test pumps its own tree).
  static void sett(Map<String, dynamic> m, {bool ombygg = true}) {
    final alle = m['folelse'] != false;
    var endret = alle != _p[0];
    _p[0] = alle;
    for (var n = 1; n <= 12; n++) {
      final v = alle && m['folP$n'] != false;
      endret |= v != _p[n];
      _p[n] = v;
    }
    RammeLogg.sett(m['rammeLogg'] == true);
    // Screens built before the harness file was read (Hjem's rails) would keep
    // the old look until their next rebuild: rebuild everything, as a hot
    // reload does (debug / profile only; state is kept).
    if (endret && ombygg) _ombygg();
  }

  static void _ombygg() {
    if (kReleaseMode) return;
    try {
      WidgetsBinding.instance.reassembleApplication();
    } catch (_) {}
  }

  /// No harness file: everything on, as shipped.
  static void nullstill() {
    final endret = _p.any((v) => !v);
    for (var n = 0; n <= 12; n++) {
      _p[n] = true;
    }
    RammeLogg.sett(false);
    if (endret) _ombygg();
  }
}

/// Harness `rammeLogg: true` (debug / profile): every 5 s with at least 10
/// frames, the frame times to the log as one `PERF_V3` line: n frames, `over16`
/// = frames whose build + raster took over 16.7 ms (a debug simulator's total
/// span also holds the wait for vsync, so it is no measure of work), work
/// (build + raster) p50 / p90 / p99, build p90 and raster p90, in ms. V3 measures each
/// touched screen with its switch on and off, interleaved, on the same build.
abstract final class RammeLogg {
  static TimingsCallback? _cb;
  static Timer? _t;
  static final List<int> _tot = [], _build = [], _raster = [];  // _tot = build + raster (µs)

  static void sett(bool paa) {
    if (kReleaseMode) return;
    _t?.cancel();
    _t = null;
    if (_cb != null) SchedulerBinding.instance.removeTimingsCallback(_cb!);
    _cb = null;
    _tot.clear();
    _build.clear();
    _raster.clear();
    if (!paa) return;
    _cb = (List<ui.FrameTiming> ts) {
      for (final f in ts) {
        _tot.add(f.buildDuration.inMicroseconds + f.rasterDuration.inMicroseconds);
        _build.add(f.buildDuration.inMicroseconds);
        _raster.add(f.rasterDuration.inMicroseconds);
      }
    };
    SchedulerBinding.instance.addTimingsCallback(_cb!);
    _t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_tot.length < 10) {
        _tot.clear();
        _build.clear();
        _raster.clear();
        return;
      }
      double pct(List<int> l, double p) => (l..sort())[(l.length * p).floor().clamp(0, l.length - 1)] / 1000;
      final over = _tot.where((u) => u > 16700).length;
      debugPrint('PERF_V3 n=${_tot.length} over16=$over work_p50=${pct(_tot, .5).toStringAsFixed(1)} '
          'p90=${pct(_tot, .9).toStringAsFixed(1)} p99=${pct(_tot, .99).toStringAsFixed(1)} '
          'build_p90=${pct(_build, .9).toStringAsFixed(1)} raster_p90=${pct(_raster, .9).toStringAsFixed(1)}');
      _tot.clear();
      _build.clear();
      _raster.clear();
    });
  }
}
