import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

import 'render/lopet_ytelse.dart' show LopetAB;

/// Fjordløpet v1.3 plan Step 6 (spec v1.3 §7 Sound, §12.1 «heard», plan D9): the game's sounds.
///
/// The nine sounds of the design prototype, rendered once to `assets/game/sounds/` by `tool/fjordlopet_sounds.dart`.
/// Off until the customer turns it on; it follows the phone's silent switch and ducks under nothing — a notification
/// sound always wins (the game never asks for audio focus). Loaded when the session opens, so nothing decodes during a
/// run. Every call is safe without a player (tests, platforms without one): a sound that fails is simply not heard,
/// and every sound has a visual twin.
class LopetLyd {
  LopetLyd({this.on = false});

  bool on;
  final Map<String, AudioPool> _pools = {};
  final Map<String, int> _iBruk = {}; // low-latency players playing now, per sound
  bool _lastet = false;
  int _kasseN = 0;
  DateTime _kasseT = DateTime.fromMillisecondsSinceEpoch(0);

  static const List<String> navn = ['bytte', 'naer', 'full', 'vest', 'port', 'rekord', 'treff', 'blip'];

  /// Each sound's length in ms (assets/game/sounds): a low-latency player goes back to its pool after it.
  static const Map<String, int> _ms = {'bytte': 200, 'naer': 150, 'full': 350, 'vest': 280, 'port': 600, 'rekord': 800, 'treff': 360, 'blip': 150};

  /// Loads every sound (call when the session opens).
  Future<void> last() async {
    if (_lastet) return;
    _lastet = true;
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(respectSilence: true, stayAwake: false, focus: AudioContextConfigFocus.mixWithOthers).build());
      for (final n in [...navn, for (var k = 0; k < 15; k++) 'kasse_$k']) {
        _pools[n] = await AudioPool.createFromAsset(path: 'game/sounds/$n.wav', maxPlayers: n.startsWith('kasse') ? 2 : 3, playerMode: _modus);
      }
    } catch (_) {
      _pools.clear(); // no player here: the game stays silent
    }
  }

  /// Gamification plan Step 11 (GT3): on Android the sounds play through SoundPool (low latency). With MediaPlayer a
  /// sound's start blocked the main thread, where Flutter's vsync arrives (Choreographer): the frames at the gates
  /// came 66–100 ms apart with almost no work in them, and the A/B run without sound had none. iOS keeps AVPlayer.
  static PlayerMode get _modus => defaultTargetPlatform == TargetPlatform.android ? PlayerMode.lowLatency : PlayerMode.mediaPlayer;

  DateTime _stilleTil = DateTime.fromMillisecondsSinceEpoch(0);

  /// A notification sound always wins: the game keeps quiet for [d].
  void stille([Duration d = const Duration(seconds: 2)]) => _stilleTil = DateTime.now().add(d);

  void spill(String n) {
    if (!on || LopetAB.noLyd || DateTime.now().isBefore(_stilleTil)) return;
    try {
      final pool = _pools[n];
      if (pool == null) return;
      final lav = _modus == PlayerMode.lowLatency;
      // A pool with every player busy skips the sound: a new player would be made inside the pool's lock (native calls
      // on the main thread) and leak when it came back to a full pool (review 2026-11-30).
      if (lav && (_iBruk[n] ?? 0) >= pool.maxPlayers) return;
      final f = pool.start(volume: .9);
      // Low latency has no «completed» event: the player goes back to the pool after its own sound.
      if (lav) {
        _iBruk[n] = (_iBruk[n] ?? 0) + 1;
        final ms = (_ms[n] ?? 180) + 60;
        void ferdig() => _iBruk[n] = math.max(0, (_iBruk[n] ?? 1) - 1);
        unawaited(f.then<void>((stop) {
          Timer(Duration(milliseconds: ms), () {
            ferdig();
            unawaited(stop().catchError((_) {}));
          });
        }, onError: (_) => ferdig()));
      }
    } catch (_) {}
  }

  /// The crate note rises one step for each crate in a row; resets after 1.5 s (spec §12.1).
  /// [rad]: the crate's place in the row from GameHaptics (1, 2 …, counted in ticks — haptics plan DH6); without it
  /// the row is counted here by the clock, as before.
  void kasse([int? rad]) {
    final now = DateTime.now();
    _kasseN = rad != null
        ? (rad - 1).clamp(0, 14)
        : now.difference(_kasseT) > const Duration(milliseconds: 1500)
            ? 0
            : (_kasseN + 1).clamp(0, 14);
    _kasseT = now;
    spill('kasse_$_kasseN');
  }

  Future<void> dispose() async {
    for (final p in _pools.values) {
      try {
        await p.dispose();
      } catch (_) {}
    }
    _pools.clear();
  }
}
