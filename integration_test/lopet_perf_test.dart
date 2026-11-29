import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/game/fjordlopet/render/lopet_look.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_loop.dart';
import 'package:aerend_customer/game/fjordlopet/render/lopet_quality.dart';
import 'package:aerend_customer/l10n/app_localizations.dart';
import 'package:aerend_customer/main.dart' as app;
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_hero.dart' show HjemVaer;
import 'package:aerend_customer/screens/bergen/lopet/lopet_data.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_screen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import 'fixtures/lopet_autopilot_data.dart';

/// Gamification perf tooling: 60 s of Fjordløpet played by the autopilot (tool/lopet_autopilot.dart, through
/// `FjordLoop.autopilot`) on a phone, with a timeline trace and the frame timings of every frame.
///
/// No login and no backend: the screen is pumped directly with a fake session (open, three tokens) on the autopilot's
/// golden course. Run it in profile mode with the driver, one variant per run:
///
///   flutter drive --profile --driver=test_driver/perf_driver.dart --target=integration_test/lopet_perf_test.dart \
///     -d <device> --dart-define=LOPET_VARIANT=base [--dart-define=LOPET_A_120=true …]
///
/// (or ui-tools/game/perf_run.sh). The summary goes to `binding.reportData['lopet_perf']` (the driver writes it to
/// build/perf/<variant>.json) and to `perf_lopet_<variant>.json` in the app's documents directory.
///
/// Optional defines: LOPET_QUALITY=low|medium|high (the stored level; a fresh install is Medium), LOPET_MODE=dag|kveld|
/// regn (forces the sea mode through HjemHarness.vaer — profile/debug only; unset = the time of day), LOPET_SOUND=false
/// (the profile's sound off; on by default so A_NOLYD has something to take away), LOPET_PLAY_S (default 60),
/// LOPET_TRACE=false (no timeline trace: the frame timings alone, without the tracing's own cost).
const _variant = String.fromEnvironment('LOPET_VARIANT', defaultValue: 'base');
const _quality = String.fromEnvironment('LOPET_QUALITY');
const _modeArg = String.fromEnvironment('LOPET_MODE');
const _sound = bool.fromEnvironment('LOPET_SOUND', defaultValue: true);
const _playS = int.fromEnvironment('LOPET_PLAY_S', defaultValue: 60);
/// Gamification plan Step 11 (GT17): a soak of this many seconds — run after run (40 tokens), «Seil igjen» after each
/// end; the summary counts only the frames inside runs (each run's first 2 s left out).
const _soakS = int.fromEnvironment('LOPET_SOAK_S');
const _trace = bool.fromEnvironment('LOPET_TRACE', defaultValue: true);

/// Frames in the first two seconds of play are left out of every statistic (shader warm-up, the first atlas upload).
const _warmUpUs = 2000000;

class _FakeApi extends LopetApi {
  _FakeApi(this.json);

  final Map<String, dynamic> json;

  @override
  Future<LopetState?> state(int orderId) async => LopetState.fromJson(json);

  @override
  Future<void> sound(bool on) async {}

  @override
  Future<bool> equip(Map<String, String?> equipped) async => true;
}

Map<String, dynamic> _stateJson(Map<String, dynamic> course) {
  // Unique tokens per launch, so a token is never «already played on this phone».
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final tokens = [for (var i = 0; i < (_soakS > 0 ? 40 : 3); i++) 'perf_${stamp}_$i'];
  return {
    'status': 1,
    'session': {'id': 1, 'order_id': 42, 'state': 'open', 'runs_allowed': tokens.length, 'runs_left': tokens.length, 'bonus_granted': false, 'perk': 'none', 'tokens': tokens},
    'course': {...course, 'id': 9001, 'week': '2026-W48'},
    'personal_best_m': null,
    'week_best_m': null,
    'losgrad': {'name': 'Lettmatros', 'lifetime_m': 0},
    'level': {'index': 0, 'name': 'Bronse', 'boat': 'robaat'},
    'rewards': {'buoy1': 3, 'buoy2': 6, 'quay': 12, 'personal_best': 3, 'cap': 15, 'milestones_m': [200, 500, 1000]},
    'delivery': {'state': 'seen', 'stage': 1, 'stage_label': 'Tilberedes', 'promised_end': null, 'courier_eta_minutes': null, 'no_new_run': false},
    'vilkaar': ['Linje 1', 'Linje 2', 'Linje 3', 'Linje 4', 'Linje 5', 'Linje 6', 'Linje 7'],
    'profile': {'sound_on': _sound},
  };
}

/// Nearest-rank percentile of a sorted list.
double _pct(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final i = ((p / 100) * sorted.length).ceil() - 1;
  return sorted[i.clamp(0, sorted.length - 1)];
}

double _r(double v) => double.parse(v.toStringAsFixed(3));

Map<String, double> _stats(List<double> v) {
  final s = [...v]..sort();
  return {'p50': _r(_pct(s, 50)), 'p90': _r(_pct(s, 90)), 'p99': _r(_pct(s, 99)), 'max': _r(s.isEmpty ? 0 : s.last)};
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('Fjordløpet perf: 60 s of autopilot play ($_variant)', (tester) async {
    final f = (jsonDecode(lopetAutopilotJson) as Map).cast<String, dynamic>();
    final course = (f['course'] as Map).cast<String, dynamic>();
    final inputs = [for (final i in (f['inputs'] as List)) ...(i as List).cast<int>()];

    SharedPreferences.setMockInitialValues(<String, Object>{
      'userName': 'Perf',
      if (_quality.isNotEmpty) LopetQuality.prefKey: _quality,
    });
    await initSharedPreferences();
    app.languages = await AppLocalizations.delegate.load(const Locale('no'));
    // TODO(perf): Dag/Kveld are forced only through HjemHarness.vaer (LOPET_MODE, profile/debug builds); add a real
    // LopetLook override when the main tree has one, and run each variant in both modes.
    if (_modeArg.isNotEmpty) {
      HjemHarness.vaer = switch (_modeArg) { 'dag' => HjemVaer.sol, 'regn' => HjemVaer.regn, _ => HjemVaer.natt };
    }
    FjordLoop.autopilot = inputs;
    addTearDown(() => FjordLoop.autopilot = null);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: LopetScreen(orderId: 42, api: _FakeApi(_stateJson(course)), pollEvery: const Duration(hours: 1)),
    ));
    // The session, the atlas and the shaders load; Home's scene behind the quay settles.
    for (var i = 0; i < 40 && find.byKey(const Key('lopet-sett-seil')).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('lopet-sett-seil')), findsOneWidget, reason: 'the quay with «Sett seil»');
    await tester.pump(const Duration(seconds: 3));

    final qualityStart = LopetQuality.load().key;
    final mode = LopetLook.now().name;
    final display = tester.view.display;

    // Frame timings of every frame from the tap on: vsync start, build and raster time.
    final vsync = <int>[];
    final build = <double>[];
    final raster = <double>[];
    void onTimings(List<FrameTiming> ts) {
      for (final t in ts) {
        vsync.add(t.timestampInMicroseconds(FramePhase.vsyncStart));
        build.add(t.buildDuration.inMicroseconds / 1000.0);
        raster.add(t.rasterDuration.inMicroseconds / 1000.0);
      }
    }

    SchedulerBinding.instance.addTimingsCallback(onTimings);
    await tester.tap(find.byKey(const Key('lopet-sett-seil')));
    for (var i = 0; i < 30 && find.byKey(const Key('lopet-spill')).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('lopet-spill')), findsOneWidget, reason: 'the run started');
    final playStartUs = DateTime.now().microsecondsSinceEpoch;
    final frameStartIndex = vsync.length;

    var ended = false;
    var paused = false;
    // Soak: the runs' windows as frame indices (the frame timings' own clock).
    final vinduer = <List<int>>[];
    var runs = 1;
    Future<void> soak() async {
      final end = DateTime.now().add(const Duration(seconds: _soakS));
      var start = vsync.length;
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 500));
        if (find.byKey(const Key('lopet-pause')).evaluate().isNotEmpty) paused = true;
        if (find.byKey(const Key('lopet-slutt')).evaluate().isNotEmpty) {
          vinduer.add([start, vsync.length]);
          start = -1;
          await tester.pump(const Duration(milliseconds: 1500));
          final igjen = find.byKey(const Key('lopet-seil-igjen'));
          if (igjen.evaluate().isEmpty) break;
          await tester.tap(igjen);
          for (var i = 0; i < 40 && find.byKey(const Key('lopet-spill')).evaluate().isEmpty; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          if (find.byKey(const Key('lopet-spill')).evaluate().isEmpty) break;
          runs++;
          start = vsync.length;
        }
      }
      if (start >= 0) vinduer.add([start, vsync.length]);
    }

    Future<void> play() async {
      if (_soakS > 0) return soak();
      final end = DateTime.now().add(const Duration(seconds: _playS));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 500));
        if (find.byKey(const Key('lopet-slutt')).evaluate().isNotEmpty) {
          ended = true;
          break;
        }
        if (find.byKey(const Key('lopet-pause')).evaluate().isNotEmpty) paused = true;
      }
    }

    if (_trace) {
      await binding.traceAction(play, streams: const ['Dart', 'Embedder', 'GC'], reportKey: 'lopet_timeline');
    } else {
      await play();
    }
    final playedMs = (DateTime.now().microsecondsSinceEpoch - playStartUs) / 1000.0;
    final meterText = find.byKey(const Key('lopet-meter')).evaluate().isEmpty
        ? null
        : tester.widget<Text>(find.byKey(const Key('lopet-meter'))).data;
    // FrameTimings arrive in batches (every 100 ms in profile): let the last ones in.
    await tester.pump(const Duration(milliseconds: 1500));
    SchedulerBinding.instance.removeTimingsCallback(onTimings);
    final qualityEnd = LopetQuality.load().key;

    // From the first frame after «Sett seil» (the run's frames; the 0.6 s move into play is in the warm-up).
    final v0 = frameStartIndex < vsync.length ? frameStartIndex : 0;
    final t0 = vsync.length > v0 ? vsync[v0] : 0;
    final intervals = <double>[];
    final b = <double>[];
    final r = <double>[];
    if (_soakS > 0) {
      for (final w in vinduer) {
        if (w[0] >= vsync.length) continue;
        final w0 = vsync[w[0]];
        for (var i = w[0] + 1; i < math.min(w[1], vsync.length); i++) {
          if (vsync[i] - w0 < _warmUpUs) continue;
          b.add(build[i]);
          r.add(raster[i]);
          intervals.add((vsync[i] - vsync[i - 1]) / 1000.0);
        }
      }
    } else {
      for (var i = v0; i < vsync.length; i++) {
        if (vsync[i] - t0 < _warmUpUs) continue;
        b.add(build[i]);
        r.add(raster[i]);
        if (i > v0) intervals.add((vsync[i] - vsync[i - 1]) / 1000.0);
      }
    }
    // Every long frame from «Sett seil» on, warm-up included (H4: compile/upload at the start?), with its time in the run.
    final lange = <Map<String, double>>[];
    for (var i = v0 + 1; i < vsync.length && lange.length < 60; i++) {
      final el = (vsync[i] - vsync[i - 1]) / 1000.0;
      if (el > 33 || build[i] > 16 || raster[i] > 16) {
        lange.add({'t_ms': _r((vsync[i] - t0) / 1000.0), 'interval': _r(el), 'build': _r(build[i]), 'raster': _r(raster[i])});
      }
    }
    final iv = [...intervals]..sort();
    final hist = List<int>.filled(51, 0); // 1 ms bins: [0,1) … [49,50), and ≥ 50 ms in the last
    for (final x in intervals) {
      hist[x >= 50 ? 50 : x.floor()]++;
    }
    final avg = intervals.isEmpty ? 0.0 : intervals.reduce((a, c) => a + c) / intervals.length;
    final median = _pct(iv, 50);
    final summary = <String, dynamic>{
      'variant': _variant,
      'platform': Platform.operatingSystem,
      'os_version': Platform.operatingSystemVersion,
      'mode': mode,
      'mode_forced': _modeArg.isEmpty ? null : _modeArg,
      'sound_on': _sound,
      'traced': _trace,
      'played_ms': _r(playedMs),
      'frames': vsync.length - v0,
      'frames_after_warmup': b.length,
      'warmup_ms': _warmUpUs ~/ 1000,
      'interval_ms': {'avg': _r(avg), ..._stats(intervals)},
      'pct_intervals_over_20ms': _r(intervals.isEmpty ? 0 : 100 * intervals.where((x) => x > 20).length / intervals.length),
      'intervals_over_50ms': intervals.where((x) => x > 50).length,
      'build_ms': _stats(b),
      'raster_ms': _stats(r),
      'interval_hist_1ms': hist,
      'long_frames': lange,
      if (_soakS > 0) 'soak': {'seconds_asked': _soakS, 'seconds_played': _r(playedMs / 1000), 'runs': runs, 'windows': vinduer.length},
      'refresh_hz_guess': median > 0 ? _r(1000 / median) : null,
      'median_interval_ms': _r(median),
      'display_refresh_hz_reported': _r(display.refreshRate),
      // From the level stored on the phone (LopetQuality saves a drop at once); a shader failure is not visible here.
      'quality_start': qualityStart,
      'quality_end': qualityEnd,
      'run_ended_early': ended,
      'paused_seen': paused,
      'meter_at_end': meterText,
      'autopilot': {'course': f['course_key'], 'inputs': inputs.length ~/ 2, 'survives_ticks': f['survives_ticks']},
    };
    binding.reportData = <String, dynamic>{...?binding.reportData, 'lopet_perf': summary};
    final dir = await getApplicationDocumentsDirectory();
    File('${dir.path}/perf_lopet_$_variant.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(summary));
    // ignore: avoid_print
    print('lopet_perf ${jsonEncode({...summary}..remove('interval_hist_1ms'))}');

    if (_soakS == 0) expect(ended, isFalse, reason: 'the autopilot crashed before $_playS s — the numbers are not a full run');
    expect(paused, isFalse, reason: 'the run paused (screen covered or app in the background)');

    // Leave the screen (the run is kept as «forlatt», as when the app closes it).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));
  });
}
