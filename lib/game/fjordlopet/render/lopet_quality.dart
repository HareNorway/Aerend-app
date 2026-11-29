import 'dart:convert';

import '../../../utils/shared_pref_utill.dart';

/// The three quality levels (spec §12.5), lowest first so `index` orders them.
enum LopetNivaa { low, medium, high }

extension LopetNivaaX on LopetNivaa {
  String get key => name;

  /// The water shader's work, as a share of full detail (the design's `QV.vs`: Høy .75, Middels .5; Lav draws a
  /// ready texture instead).
  double get waterScale => switch (this) { LopetNivaa.high => .75, LopetNivaa.medium => .5, LopetNivaa.low => 0 };
  bool get shader => this != LopetNivaa.low;
  bool get foamMap => this != LopetNivaa.low;

  /// Reflections: all objects at High, the boat only at Medium, none at Low.
  bool get reflectAll => this == LopetNivaa.high;
  bool get reflectBoat => this != LopetNivaa.low;
  bool get cloudShadows => this == LopetNivaa.high;
  int get particles => switch (this) { LopetNivaa.high => 256, LopetNivaa.medium => 128, LopetNivaa.low => 48 };

  static LopetNivaa parse(Object? v, [LopetNivaa fallback = LopetNivaa.high]) =>
      LopetNivaa.values.firstWhere((l) => l.name == '$v', orElse: () => fallback);
}

/// Gamification plan Step 2 (GD2): which level the game draws at — the design's `qMaal` / `qStart`, exactly.
///
/// - Measured on the **frame interval** (vsync to vsync of the frames drawn), in half-second windows, during play
///   only, skipping the first 2 s of a run.
/// - A window averaging over 18 ms is slow; 4 slow windows in a row drop one level at once (and count a failure for
///   the level dropped from).
/// - A window averaging ≤ 17.2 ms with no frame over 20 ms is smooth; 20 smooth windows in a row (10 s) raise one
///   level at the **next** run, unless the level above has failed twice.
/// - A new install starts at Høy. The level and the failures are kept on the device, so a phone that needs Middels
///   starts there and doesn't stutter for 2 s every run.
///
/// The app's caps stay on top (spec §12.5, T32): `game.quality_max` for everyone, Lav for a device model in
/// `game.quality_low_models`, and Lav for the session when the water shader fails to load. A forced level (the
/// shooter, a test) never moves and is never stored. The simulation never reads this (T31).
class LopetQuality {
  LopetQuality({LopetNivaa? stored, this.policyMax = LopetNivaa.high, this.lowModel = false, this.tvungen, Map<String, int>? feil, this.lagre = true, bool opp = false})
      : _stored = stored ?? LopetNivaa.high,
        _feil = {...?feil},
        _opp = opp;

  /// From `/game/state`'s `quality` {max, low_model} and what the phone kept.
  factory LopetQuality.fromState(Map<String, dynamic> q, {LopetNivaa? stored}) => LopetQuality(
        stored: stored ?? LopetQuality.load(),
        policyMax: LopetNivaaX.parse(q['max'], LopetNivaa.high),
        lowModel: q['low_model'] == true,
        feil: loadFeil(),
        opp: loadOpp(),
      );

  static const prefKey = 'lopetNivaa';
  static const feilKey = 'lopetNivaaFeil';

  /// «Raise at the next run» is kept too: a player often sails one run per order, so the next run is usually in a new
  /// game screen (review 2026-11-29).
  static const oppKey = 'lopetNivaaOpp';

  // The design's limits (`qMaal`).
  static const double vinduMs = 500, hoppOverMs = 2000, tregMs = 18, jevnMs = 17.2, jevnVerstMs = 20;
  static const int tregeVinduer = 4, jevneVinduer = 20, maksFeil = 2;

  final LopetNivaa policyMax;
  final bool lowModel;

  /// A level forced from outside (the design's `kvalitet` tweak other than Auto).
  final LopetNivaa? tvungen;

  /// False in tests that must not touch the phone's prefs.
  final bool lagre;

  LopetNivaa _stored;
  final Map<String, int> _feil;
  bool _shaderFailed = false;
  bool _opp;

  // The window being measured (the design's `_qm`).
  double _s = 0, _mx = 0, _t0 = -1;
  int _n = 0, _tr = 0, _ok = 0;

  /// The cap from the policy and the device.
  LopetNivaa get cap => _shaderFailed || lowModel ? LopetNivaa.low : policyMax;

  /// The level drawn now.
  LopetNivaa get level {
    final l = tvungen ?? _stored;
    return l.index <= cap.index ? l : cap;
  }

  /// True when the ladder chooses the level (the meter's «(auto)»).
  bool get auto => tvungen == null;

  bool get shaderFailed => _shaderFailed;

  /// Ten smooth seconds were seen: the next run tries one level up.
  bool get oppNeste => _opp;

  /// Failures per level (the design's `_qFeil`).
  int feil(LopetNivaa l) => _feil[l.key] ?? 0;

  /// The water shader did not load: Low for this session, nothing else changes (T32).
  void markShaderFailed() => _shaderFailed = true;

  /// One drawn frame during play: [elMs] since the frame before, [sidenStartMs] since the run started (pauses
  /// included, as the design's `_runT0`), at [naaMs]. True when the level just dropped.
  bool maal(double elMs, double sidenStartMs, double naaMs) {
    if (tvungen != null || sidenStartMs < hoppOverMs) return false;
    if (_t0 < 0) _t0 = naaMs;
    _s += elMs;
    _n++;
    if (elMs > _mx) _mx = elMs;
    if (naaMs - _t0 < vinduMs) return false;
    final sn = _s / _n, mx = _mx;
    _s = 0;
    _n = 0;
    _mx = 0;
    _t0 = naaMs;
    if (sn > tregMs) {
      _tr++;
      _ok = 0;
    } else {
      _tr = 0;
      if (sn <= jevnMs && mx <= jevnVerstMs) {
        _ok++;
      } else {
        _ok = 0;
      }
    }
    final l = level;
    if (_tr >= tregeVinduer && l != LopetNivaa.low) {
      _feil[l.key] = feil(l) + 1;
      _stored = LopetNivaa.values[l.index - 1];
      _tr = 0;
      _ok = 0;
      _opp = false;
      _save();
      return true;
    }
    if (_ok >= jevneVinduer && l != LopetNivaa.high) {
      if (!_opp) {
        _opp = true;
        _save();
      }
      _ok = 0;
    }
    return false;
  }

  /// A new run starts (the design's `qStart`): one level up if the last run earned it and the level above has not
  /// failed twice; the window starts over.
  void runStarted() {
    if (_opp && tvungen == null) {
      final l = level;
      if (l != LopetNivaa.high && l.index < cap.index) {
        final opp = LopetNivaa.values[l.index + 1];
        if (feil(opp) < maksFeil) {
          _stored = opp;
        }
      }
    }
    if (_opp) {
      _opp = false;
      _save();
    }
    _s = 0;
    _n = 0;
    _mx = 0;
    _t0 = -1;
    _tr = 0;
    _ok = 0;
  }

  static LopetNivaa load() {
    try {
      final v = prefGetString(prefKey);
      return v.isEmpty ? LopetNivaa.high : LopetNivaaX.parse(v);
    } catch (_) {
      return LopetNivaa.high;
    }
  }

  static bool loadOpp() {
    try {
      return prefGetBool(oppKey);
    } catch (_) {
      return false;
    }
  }

  static Map<String, int> loadFeil() {
    try {
      final v = prefGetString(feilKey);
      if (v.isEmpty) return {};
      return (jsonDecode(v) as Map).map((k, n) => MapEntry('$k', (n as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  void _save() {
    if (!lagre || tvungen != null) return;
    try {
      prefSetString(prefKey, _stored.key);
      prefSetString(feilKey, jsonEncode(_feil));
      prefSetBool(oppKey, _opp);
    } catch (_) {}
  }
}
