import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/game/fjordlopet/render/lopet_loop.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_quality.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_ytelse.dart';
import 'package:aerend_customer/game/fjordlopet/sim/engine.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_data.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_screen.dart';

import '../a3/a3_fakes.dart';

/// Gamification plan Step 2: the 60 Hz pacing (GD1, GT2), the design's quality ladder (GD2, GT4) and the pause in a
/// lane change (GT5).

Map<String, dynamic> _course() => {
      'id': 9,
      'week': '2026-W48',
      'engine_version': 2,
      'params': {
        'speed_start_mms': 9000, 'speed_step_mms': 120, 'speed_max_mms': 24000, 'lane_change_ticks': 7,
        'milestones_m': [200, 500, 1000], 'length_m': 5000, 'wake_from_m': 700, 'wake_counter_ticks': 30,
        'vest_grace_ticks': 60, 'vest_crates': 8, 'near_miss_ticks': 18, 'kajakk_ahead_mm': 60000,
      },
      'rows': [
        {'d': 60000, 't': 'open', 'l': []},
        {'d': 900000, 't': 'stokk', 'l': [0, 1]},
      ],
      'squalls': [],
    };

Map<String, dynamic> _state() => {
      'status': 1,
      'session': {'id': 1, 'order_id': 42, 'state': 'open', 'runs_allowed': 3, 'runs_left': 3, 'bonus_granted': false, 'perk': 'none', 'tokens': ['rt_a', 'rt_b', 'rt_c']},
      'course': _course(),
      'personal_best_m': null,
      'week_best_m': null,
      'losgrad': {'name': 'Lettmatros', 'lifetime_m': 0},
      'level': {'index': 0, 'name': 'Bronse', 'boat': 'robaat'},
      'rewards': {'buoy1': 3, 'buoy2': 6, 'quay': 12, 'personal_best': 3, 'cap': 15, 'milestones_m': [200, 500, 1000]},
      'delivery': {'state': 'seen', 'stage': 1, 'stage_label': 'Tilberedes', 'promised_end': null, 'courier_eta_minutes': null, 'no_new_run': false},
      'vilkaar': ['Linje 1'],
      'profile': {'sound_on': false},
    };

class _Api extends LopetApi {
  @override
  Future<LopetState?> state(int orderId) async => LopetState.fromJson(_state());

  @override
  Future<void> sound(bool on) async {}
}

/// Frames of [ms] each for [s] seconds of play; returns the frames the field drew.
Future<int> _spill(WidgetTester tester, double ms, double s) async {
  final f0 = FjordLoop.rammerTotalt;
  final n = (s * 1000 / ms).round();
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(microseconds: (ms * 1000).round()));
  }
  return FjordLoop.rammerTotalt - f0;
}

Future<void> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: LopetScreen(orderId: 42, api: _Api(), pollEvery: const Duration(hours: 1))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(find.byKey(const Key('lopet-sett-seil')));
  await tester.pump();
}

/// [n] frame intervals of [ms], starting [t] ms into the run; returns true if the level dropped.
bool _mat(LopetQuality q, double ms, int n, List<double> t) {
  var dropped = false;
  for (var i = 0; i < n; i++) {
    t[0] += ms;
    if (q.maal(ms, t[0], t[0])) dropped = true;
  }
  return dropped;
}

void main() {
  setUp(() async => a3Bootstrap());

  group('GT2 / GD1: the field draws at 60 Hz on every screen', () {
    testWidgets('120 Hz vsyncs → a frame every second vsync (16.7 ms, not 8.3)', (tester) async {
      await _start(tester);
      await _spill(tester, 8.333, .5); // the display's rate is learned
      final n = await _spill(tester, 8.333, 2);
      expect(n, inInclusiveRange(118, 122), reason: '2 s at 120 Hz → 120 frames drawn, not 240');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('60 Hz and 90 Hz vsyncs → every vsync (90 has no even divisor: no judder)', (tester) async {
      await _start(tester);
      await _spill(tester, 16.667, .5);
      expect(await _spill(tester, 16.667, 2), inInclusiveRange(118, 122));
      await _spill(tester, 11.111, .5);
      expect(await _spill(tester, 11.111, 2), inInclusiveRange(178, 182));
      await tester.pumpWidget(const SizedBox());
    });

    test('a lane input that comes between ticks is stepped in that frame (design `loop`)', () {
      final loop = FjordLoop(FjordSim(_course(), 'none'));
      loop.frame(Duration.zero);
      loop.frame(const Duration(microseconds: 16667));
      final t0 = loop.sim.tick;
      loop.input(1);
      expect(loop.frame(const Duration(microseconds: 16667 + 4000)), 1, reason: 'no whole tick of time, but the input moves the boat now');
      expect(loop.sim.tick, t0 + 1);
      expect(loop.frame(const Duration(microseconds: 16667 * 2 + 4000)), 0, reason: 'the next frame pays the tick back');
    });
  });

  group('the meter (review 2026-11-29)', () {
    test('a run that ended inside its first 2 s sends no interval, not 0', () {
      final y = LopetYtelse()..startRun('high');
      y.ramme(16.7, 1, 100, telles: false);
      final j = y.toJson();
      expect(j.containsKey('interval_avg_ms'), isFalse);
      expect(j.containsKey('interval_p99_ms'), isFalse);
      expect(j['level_start'], 'high');
      y.ramme(16.7, 1, 2200, telles: true);
      expect(y.toJson()['interval_avg_ms'], 16.7);
    });

    test('the vsync period is the median of the last gaps (120 Hz → 8.3 ms, one odd gap changes nothing)', () {
      final y = LopetYtelse();
      expect(y.vsyncMs, closeTo(16.67, .01), reason: 'before any gap');
      for (var k = 0; k < 80; k++) {
        y.vsync(k == 40 ? 30 : 8.33);
      }
      expect(y.vsyncMs, closeTo(8.33, .01));
      expect(y.hz, 120);
    });
  });

  group('GT4 / GD2: the design\'s quality ladder', () {
    test('slow frames (6 ms over) drop Høy → Middels within 2.5 s after the first 2 s', () {
      final q = LopetQuality();
      final t = [0.0];
      expect(_mat(q, 22.7, 88, t), isFalse, reason: 'the first 2 s never count');
      var dropAt = -1.0;
      while (t[0] < 6000) {
        t[0] += 22.7;
        if (q.maal(22.7, t[0], t[0])) {
          dropAt = t[0];
          break;
        }
      }
      expect(q.level, LopetNivaa.medium);
      expect(dropAt - 2000, lessThanOrEqualTo(2500));
    });

    test('ten smooth seconds raise one level at the next run, not during the run', () {
      final q = LopetQuality(stored: LopetNivaa.medium);
      final t = [0.0];
      _mat(q, 16.7, 120, t); // past 2 s
      _mat(q, 16.7, 600, t); // 10 s smooth
      expect([q.level, q.oppNeste], [LopetNivaa.medium, true]);
      q.runStarted();
      expect(q.level, LopetNivaa.high);
      expect(LopetQuality.load(), LopetNivaa.high, reason: 'kept on the device');
    });

    test('a window with a frame over 20 ms is not smooth', () {
      final q = LopetQuality(stored: LopetNivaa.medium);
      final t = [0.0];
      _mat(q, 16.7, 120, t);
      for (var w = 0; w < 25; w++) {
        _mat(q, 16.0, 29, t);
        _mat(q, 21, 1, t); // one long frame per window, average still under 17.2
      }
      expect(q.oppNeste, isFalse);
    });

    test('a level that failed twice is not tried again; failures survive a restart', () {
      final q = LopetQuality();
      for (var run = 0; run < 2; run++) {
        q.runStarted();
        final t = [0.0];
        _mat(q, 16.7, 120, t);
        expect(q.level, LopetNivaa.high, reason: 'run $run starts at Høy');
        _mat(q, 25, 120, t); // drops
        expect(q.level, LopetNivaa.medium);
        _mat(q, 16.7, 700, t); // smooth at Middels → wants up
        expect(q.oppNeste, isTrue);
      }
      q.runStarted();
      expect(q.level, LopetNivaa.medium, reason: 'Høy failed twice');
      // A restart: the phone remembers the level and the failures.
      final q2 = LopetQuality.fromState({'max': 'high'});
      expect([q2.level, q2.feil(LopetNivaa.high)], [LopetNivaa.medium, 2]);
    });

    test('a forced level never moves and is never stored', () {
      final q = LopetQuality(tvungen: LopetNivaa.low);
      expect(_mat(q, 40, 400, [0.0]), isFalse);
      q.runStarted();
      expect([q.level, q.auto, LopetQuality.load()], [LopetNivaa.low, false, LopetNivaa.high]);
    });

    test('a raise earned in one game screen is kept for the next (one run per order)', () {
      final q = LopetQuality(stored: LopetNivaa.medium);
      final t = [0.0];
      _mat(q, 16.7, 120, t);
      _mat(q, 16.7, 600, t);
      expect(q.oppNeste, isTrue);
      final q2 = LopetQuality.fromState({'max': 'high'}); // the screen closed and opened again
      expect([q2.level, q2.oppNeste], [LopetNivaa.medium, true]);
      q2.runStarted();
      expect(q2.level, LopetNivaa.high);
      expect(LopetQuality.fromState({'max': 'high'}).oppNeste, isFalse, reason: 'used once');
    });

    test('the policy cap stays on top of the ladder', () {
      final q = LopetQuality.fromState({'max': 'medium'}, stored: LopetNivaa.high);
      expect(q.level, LopetNivaa.medium);
      final t = [0.0];
      _mat(q, 16.7, 800, t);
      q.runStarted();
      expect(q.level, LopetNivaa.medium);
    });
  });

  testWidgets('GT5: a pause in the middle of a lane change, 10 s, resume — 3·2·1 at 800 ms, no jump, the change goes on', (tester) async {
    await _start(tester);
    await _spill(tester, 16.667, 1);
    // A lane change, then pause two ticks into it.
    await tester.tapAt(const Offset(350, 600));
    await _spill(tester, 16.667, .034);
    await tester.tap(find.byKey(const Key('lopet-pause-knapp')));
    await tester.pump();
    expect(find.byKey(const Key('lopet-pause')), findsOneWidget);
    final metres = (tester.widget<Text>(find.byKey(const Key('lopet-meter'))).data ?? '').trim();
    await tester.pump(const Duration(seconds: 10));
    expect((tester.widget<Text>(find.byKey(const Key('lopet-meter'))).data ?? '').trim(), metres, reason: 'nothing moves while paused');
    await tester.tap(find.byKey(const Key('lopet-fortsett')));
    await tester.pump();
    for (final n in [2, 1]) {
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.textContaining('$n'), findsWidgets, reason: 'counting down $n');
    }
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(const Key('lopet-pause')), findsNothing, reason: 'on again after 3 × 800 ms');
    final f0 = FjordLoop.rammerTotalt;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 17));
    expect(FjordLoop.rammerTotalt - f0, greaterThan(0));
    final after = int.parse(((tester.widget<Text>(find.byKey(const Key('lopet-meter'))).data ?? '0').split(' ').first).replaceAll(RegExp(r'\D'), ''));
    expect(after - int.parse(metres.split(' ').first.replaceAll(RegExp(r'\D'), '')), lessThanOrEqualTo(1), reason: 'no catch-up jump after the pause');
    await tester.pumpWidget(const SizedBox());
  });
}
