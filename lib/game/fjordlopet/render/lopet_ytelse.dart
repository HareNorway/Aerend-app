import 'dart:typed_data';

import '../../../utils/shared_pref_utill.dart';

/// Gamification plan Step 1 (GD3, GD9, design `ytelseRamme` / `ytelseVis`): the game's own frame meter.
///
/// Every frame the screen draws during a run adds its interval (the vsync-to-vsync time since the frame drawn before
/// it, the design's `el`), its script time (the UI thread's work in the tick) and its time into a ring of 1,500 frames.
/// The meter shows the last 5 s, as the design; the run's summary (`perf`) uses every interval after the first 2 s.
class LopetYtelse {
  static const int cap = 1500;
  final Float32List _iv = Float32List(cap), _sk = Float32List(cap);
  final Float64List _ts = Float64List(cap);
  int _i = 0, _n = 0;

  /// Frames over 20 ms in the run, after its first 2 s (the design's `Y.over`).
  int over = 0;

  // The run's intervals after its first 2 s, for the submission (two minutes at 60 Hz; older ones roll off).
  static const int runCap = 7200;
  final Float32List _run = Float32List(runCap);
  int _rn = 0, _rAt = 0;
  double _rSum = 0;
  int _rAll = 0;

  // Vsync gaps (ticker to ticker, painted or not): the display's rate.
  final Float32List _gap = Float32List(64), _gapSort = Float32List(64);
  int _gn = 0, _gAt = 0, _gNy = 0;
  double _vsyncMs = 1000 / 60;

  /// Draw calls and sprites in the last frame (the design's `_dc`, `_sN`).
  int drawCalls = 0, sprites = 0;

  /// The level the run started at, the level now, and how often it dropped in the run.
  String levelStart = '', levelEnd = '';
  int levelDrops = 0;

  void startRun(String level) {
    over = 0;
    _rn = 0;
    _rAt = 0;
    _rSum = 0;
    _rAll = 0;
    levelStart = levelEnd = level;
    levelDrops = 0;
  }

  /// A vsync the game's ticker saw ([gapMs] since the one before; painted or not).
  void vsync(double gapMs) {
    if (gapMs <= 0 || gapMs > 50) return;
    _gap[_gAt] = gapMs;
    _gAt = (_gAt + 1) % _gap.length;
    if (_gn < _gap.length) _gn++;
    // The median again every 8 gaps (and while the ring fills), into a buffer kept for it: nothing is allocated per
    // frame (review 2026-11-29).
    if (++_gNy >= 8 || _gn < _gap.length) {
      _gNy = 0;
      for (var k = 0; k < _gn; k++) {
        _gapSort[k] = _gap[k];
      }
      final c = Float32List.sublistView(_gapSort, 0, _gn)..sort();
      _vsyncMs = c[_gn ~/ 2];
    }
  }

  /// One drawn frame: [elMs] since the last drawn frame, [skriptMs] of UI-thread work, at [nowMs]; [telles] when the
  /// run is past its first 2 s.
  void ramme(double elMs, double skriptMs, double nowMs, {required bool telles}) {
    final i = _i;
    _iv[i] = elMs;
    _sk[i] = skriptMs;
    _ts[i] = nowMs;
    _i = (i + 1) % cap;
    if (_n < cap) _n++;
    if (!telles) return;
    if (elMs > 20) over++;
    _run[_rAt] = elMs;
    _rAt = (_rAt + 1) % runCap;
    if (_rn < runCap) _rn++;
    _rSum += elMs;
    _rAll++;
  }

  /// The display's vsync period now (ms): the median of the last gaps; 16.67 until there are some.
  double get vsyncMs => _vsyncMs;

  int get hz => (1000 / vsyncMs).round();

  double get runAvgMs => _rAll == 0 ? 0 : _rSum / _rAll;

  double get runP99Ms {
    if (_rn == 0) return 0;
    final c = Float32List.fromList(_run.sublist(0, _rn))..sort();
    return c[((_rn - 1) * 99) ~/ 100];
  }

  /// For the run's submission (GD9): the frame interval, the display's rate and the levels.
  /// A run that ended inside its first 2 s has no measured interval: the two keys are left out, not sent as 0
  /// (review 2026-11-29: zeros pulled the panel's per-device average down).
  Map<String, Object> toJson() => {
        if (_rAll > 0) 'interval_avg_ms': double.parse(runAvgMs.toStringAsFixed(2)),
        if (_rAll > 0) 'interval_p99_ms': double.parse(runP99Ms.toStringAsFixed(2)),
        'hz': hz,
        'level_start': levelStart,
        'level_end': levelEnd,
        'level_drops': levelDrops,
      };

  static String _f(double x, int d) => x.toStringAsFixed(d).replaceAll('.', ',');

  /// The design's four lines (`ytelseVis`) over the last 5 s at [nowMs]. [kvalitet] is the level's name, [auto] when
  /// the ladder chooses it, [vs] the water's share of the field, [dpr] the field's pixels per point, [w]×[h] its size.
  String tekst(double nowMs, {required String kvalitet, required bool auto, required bool lav, required double vs, required double dpr, required double w, required double h}) {
    var n = 0;
    var s = 0.0, v = 0.0, ss = 0.0, sv = 0.0;
    for (var k = 0; k < _n; k++) {
      if (nowMs - _ts[k] > 5000) continue;
      final a = _iv[k], b = _sk[k];
      n++;
      s += a;
      if (a > v) v = a;
      ss += b;
      if (b > sv) sv = b;
    }
    if (n == 0) return 'Måler …';
    final sn = s / n;
    final r = dpr;
    final vsR = vs * r;
    return '${(1000 / sn).round()} bilder/s · snitt ${_f(sn, 1)} ms · verst ${_f(v, 1)} ms\n'
        'over 20 ms i seilasen: $over · skript ${_f(ss / n, 2)} ms (verst ${_f(sv, 1)})\n'
        'tegnekall $drawCalls · figurer $sprites · kvalitet $kvalitet${auto ? ' (auto)' : ''}\n'
        'vann ${lav ? 'tekstur · ' : ''}${_f(vsR / r, 2)}× (${(w * vsR).round()}×${(h * vsR).round()}) · ${_f(r, r == r.roundToDouble() ? 0 : 2)} px per punkt';
  }

  // ── the switch (GD3): long-press the title on Vilkår for 2 s ─────────────

  static const String prefKey = 'lopetYtelse';

  /// `--dart-define=LOPET_PERF=true` forces the meter on (developer builds).
  static const bool tvunget = bool.fromEnvironment('LOPET_PERF');

  static bool get paa {
    if (tvunget) return true;
    try {
      return prefGetBool(prefKey);
    } catch (_) {
      return false;
    }
  }

  /// Flips the stored switch; with [tvunget] the meter stays on and nothing changes.
  static Future<bool> bytt() async {
    if (tvunget) return true;
    final ny = !paa;
    try {
      await prefSetBool(prefKey, ny);
    } catch (_) {}
    return ny;
  }
}

/// Gamification plan Step 1 (§4 `perf_run.sh`): A/B switches for the perf matrix, one per build. All off in a normal
/// build; nothing reads them in a release unless the dart-define is given.
class LopetAB {
  /// No 60 Hz pacing: the scene paints on every vsync.
  static const bool a120 = bool.fromEnvironment('LOPET_A_120');

  /// No foam map pass.
  static const bool noFoam = bool.fromEnvironment('LOPET_A_NOFOAM');

  /// The water shader straight to the canvas (no offscreen pass).
  static const bool noWaterOff = bool.fromEnvironment('LOPET_A_NOWATER_OFF');

  /// The water at the device's full pixel ratio (no cap at 2).
  static const bool dpr3 = bool.fromEnvironment('LOPET_A_DPR3');

  /// The water at the design's resolution, min(2, DPR) pixels per point (the look the design has).
  static const bool dpr2 = bool.fromEnvironment('LOPET_A_DPR2');

  /// No haptics calls.
  static const bool noHap = bool.fromEnvironment('LOPET_A_NOHAP');

  /// No sound calls.
  static const bool noLyd = bool.fromEnvironment('LOPET_A_NOLYD');

  /// No HUD over the field.
  static const bool noHud = bool.fromEnvironment('LOPET_A_NOHUD');

  /// 6 ms of busy work in every tick (the quality ladder's test, GT4).
  static const bool slow6 = bool.fromEnvironment('LOPET_A_SLOW6');

  static String get variant {
    if (a120) return 'A_120';
    if (noFoam) return 'A_NOFOAM';
    if (noWaterOff) return 'A_NOWATER_OFF';
    if (dpr3) return 'A_DPR3';
    if (dpr2) return 'A_DPR2';
    if (noHap) return 'A_NOHAP';
    if (noLyd) return 'A_NOLYD';
    if (noHud) return 'A_NOHUD';
    if (slow6) return 'A_SLOW6';
    return 'base';
  }
}
