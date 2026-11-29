import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Gamification perf tooling: the host side of integration_test/lopet_perf_test.dart under `flutter drive`.
///
/// Writes `build/perf/<variant>.json` (the test's `lopet_perf` summary plus a small `timeline_summary`: event and GC
/// counts, the longest raster and build events) and the raw trace `build/perf/<variant>.timeline.json` (Chrome trace
/// format — open it in Perfetto / chrome://tracing). `FLUTTER_TEST_OUTPUTS_DIR` moves `build`. Also written when the
/// test failed (a crash before 60 s), with the test's `run_ended_early` telling why.
///
/// Only integration_test (already a dev dependency) is imported — no flutter_driver dependency is needed.
Future<void> main() => integrationDriver(
      timeout: const Duration(minutes: 10),
      writeResponseOnFailure: true,
      responseDataCallback: (data) async {
        if (data == null || data['lopet_perf'] is! Map) {
          stderr.writeln('perf_driver: no lopet_perf in the response');
          return;
        }
        final perf = Map<String, dynamic>.from(data['lopet_perf'] as Map);
        final variant = '${perf['variant'] ?? 'base'}';
        final dir = Directory('${Platform.environment['FLUTTER_TEST_OUTPUTS_DIR'] ?? 'build'}/perf')..createSync(recursive: true);
        final tl = data['lopet_timeline'];
        if (tl is Map) {
          File('${dir.path}/$variant.timeline.json').writeAsStringSync(jsonEncode(tl));
          perf['timeline_summary'] = _summary(tl);
        }
        final out = File('${dir.path}/$variant.json');
        out.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(perf));
        stdout.writeln('perf_driver: wrote ${out.path}');
      },
    );

/// Counts from the raw trace: complete/begin-end durations of the frame events, and garbage collections.
Map<String, dynamic> _summary(Map tl) {
  final events = (tl['traceEvents'] as List?) ?? const [];
  final open = <String, List<int>>{};
  final durs = <String, List<double>>{};
  var gcNew = 0, gcOld = 0;
  for (final e in events) {
    if (e is! Map) continue;
    final name = '${e['name']}';
    if (name == 'CollectNewGeneration') gcNew++;
    if (name == 'CollectOldGeneration') gcOld++;
    if (name != 'GPURasterizer::Draw' && name != 'Frame' && name != 'Animator::BeginFrame') continue;
    final ts = (e['ts'] as num?)?.toInt();
    if (ts == null) continue;
    final key = '$name/${e['tid']}';
    switch (e['ph']) {
      case 'X':
        durs.putIfAbsent(name, () => []).add(((e['dur'] as num?) ?? 0) / 1000.0);
      case 'B':
        open.putIfAbsent(key, () => []).add(ts);
      case 'E':
        final st = open[key];
        if (st != null && st.isNotEmpty) durs.putIfAbsent(name, () => []).add((ts - st.removeLast()) / 1000.0);
    }
  }
  Map<String, num> stat(List<double> v) {
    final s = [...v]..sort();
    num p(double q) => s.isEmpty ? 0 : double.parse(s[((q * s.length).ceil() - 1).clamp(0, s.length - 1)].toStringAsFixed(3));
    return {'count': s.length, 'p50': p(.5), 'p90': p(.9), 'p99': p(.99), 'max': s.isEmpty ? 0 : double.parse(s.last.toStringAsFixed(3))};
  }

  return {
    'events': events.length,
    'gc_new_generation': gcNew,
    'gc_old_generation': gcOld,
    for (final e in durs.entries) '${e.key}_ms': stat(e.value),
  };
}
