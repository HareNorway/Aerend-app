import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/game/fjordlopet/render/lopet_loop.dart';
import 'package:aerend_customer/game/fjordlopet/sim/engine.dart';

import '../../integration_test/fixtures/lopet_autopilot_data.dart';

/// Gamification perf tooling: the autopilot inputs (tool/lopet_autopilot.dart) that the perf integration test plays
/// keep the boat alive for at least 65 s (3,900 ticks), straight through the core and through FjordLoop's
/// `autopilot` hook.
void main() {
  final f = (jsonDecode(File('integration_test/fixtures/lopet_autopilot.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final course = (f['course'] as Map).cast<String, dynamic>();
  final perk = f['perk'] as String;
  final inputs = [for (final i in (f['inputs'] as List)) [(i as List)[0] as int, i[1] as int]];
  const need = 3900;

  test('the fixture is for this engine version and claims at least 65 s', () {
    expect(f['engine_version'], FjordEngine.version);
    expect(f['survives_ticks'] as int, greaterThanOrEqualTo(need));
  });

  test('the Dart copy the phone test imports is the same JSON (re-run tool/lopet_autopilot.dart after a change)', () {
    expect(jsonDecode(lopetAutopilotJson), f);
  });

  test('replayed tick by tick through FjordSim, the boat survives ≥ 3,900 ticks', () {
    final sim = FjordSim(course, perk);
    var at = 0;
    final dirs = <int>[];
    while (!sim.done && sim.tick < (f['survives_ticks'] as int)) {
      dirs.clear();
      while (at < inputs.length && inputs[at][0] == sim.tick) {
        dirs.add(inputs[at][1]);
        at++;
      }
      sim.stepTick(dirs);
    }
    expect(sim.ended, isNull, reason: 'no collision before ${sim.tick}');
    expect(sim.tick, greaterThanOrEqualTo(need));
    expect(sim.tick, f['survives_ticks']);
  });

  test('FjordLoop.autopilot plays the same inputs on the same ticks', () {
    FjordLoop.autopilot = [for (final i in inputs) ...i];
    addTearDown(() => FjordLoop.autopilot = null);
    final loop = FjordLoop(FjordSim(course, perk));
    addTearDown(loop.dispose);
    for (var i = 0; i < need && !loop.done; i++) {
      loop.step();
    }
    expect(loop.done, isFalse);
    expect(loop.sim.tick, need);
    expect(loop.inputsJson(), [for (final i in inputs) if (i[0] < need) i], reason: 'recorded as if tapped');
  });
}
