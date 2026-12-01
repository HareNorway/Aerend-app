import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_poll.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_data.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

/// Perf plan Step 7 (C9): the polls rest while the app is in the background and ask once, at once, on return.

void _bakgrunn(WidgetTester t, AppLifecycleState s) => t.binding.handleAppLifecycleStateChanged(s);

class _SupportApi extends OpsCustomerApi {
  int kall = 0;

  @override
  Future<Map<String, dynamic>?> supportPoll(int id, int after, {String? guestToken}) async {
    kall++;
    return {
      'conversation': {'id': id, 'topic': 'support', 'state': 'assistant', 'messages': const <Map<String, dynamic>>[]},
    };
  }
}

class _LopetApi extends LopetApi {
  int kall = 0;

  @override
  Future<LopetState?> state(int orderId) async {
    kall++;
    return LopetState.fromJson({
      'status': 1,
      'session': {'id': 1, 'order_id': 42, 'state': 'open', 'runs_allowed': 3, 'runs_left': 3, 'bonus_granted': false, 'perk': 'none', 'tokens': ['rt_a', 'rt_b', 'rt_c']},
      'course': {
        'id': 9,
        'week': '2026-W47',
        'engine_version': 2,
        'params': {
          'speed_start_mms': 9000, 'speed_step_mms': 120, 'speed_max_mms': 24000, 'lane_change_ticks': 7,
          'milestones_m': [200, 500, 1000], 'length_m': 5000, 'wake_from_m': 700, 'wake_counter_ticks': 30,
          'vest_grace_ticks': 60, 'vest_crates': 8, 'near_miss_ticks': 18, 'kajakk_ahead_mm': 60000,
        },
        'rows': [
          {'d': 60000, 't': 'open', 'l': []},
        ],
        'squalls': [],
      },
      'personal_best_m': null,
      'week_best_m': null,
      'losgrad': {'name': 'Lettmatros', 'lifetime_m': 0},
      'level': {'index': 0, 'name': 'Bronse', 'boat': 'robaat'},
      'rewards': {'buoy1': 3, 'buoy2': 6, 'quay': 12, 'personal_best': 3, 'cap': 15, 'milestones_m': [200, 500, 1000]},
      'delivery': {'state': 'seen', 'stage': 1, 'stage_label': 'Tilberedes', 'promised_end': null, 'courier_eta_minutes': null, 'no_new_run': false},
      'vilkaar': ['Linje 1'],
      'profile': {'sound_on': false},
    });
  }

  @override
  Future<void> sound(bool on) async {}
}

void main() {
  setUp(() async => a3Bootstrap());

  group('BergenPoll', () {
    testWidgets('in the foreground it is a plain periodic timer', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      var n = 0;
      final p = BergenPoll(const Duration(seconds: 5), () => n++);
      expect(n, 0, reason: 'the first call comes after one interval, as Timer.periodic');
      await t.pump(const Duration(seconds: 5));
      expect(n, 1);
      await t.pump(const Duration(seconds: 10));
      expect(n, 3);
      expect(p.isActive, isTrue);
      expect(p.hviler, isFalse);
      p.cancel();
      await t.pump(const Duration(seconds: 30));
      expect(n, 3);
      expect(p.isActive, isFalse);
    });

    testWidgets('rests in the background; back in front it asks once at once and keeps its pace', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      var n = 0;
      final p = BergenPoll(const Duration(seconds: 5), () => n++);
      addTearDown(p.cancel);
      await t.pump(const Duration(seconds: 5));
      expect(n, 1);

      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        _bakgrunn(t, s);
      }
      expect(p.hviler, isTrue);
      await t.pump(const Duration(minutes: 10));
      expect(n, 1, reason: 'nothing is fetched in the background');

      _bakgrunn(t, AppLifecycleState.resumed);
      expect(n, 2, reason: 'one refresh at once');
      expect(p.hviler, isFalse);
      await t.pump(const Duration(seconds: 4));
      expect(n, 2, reason: 'not a burst: the next one is a whole interval later');
      await t.pump(const Duration(seconds: 1));
      expect(n, 3);
      await t.pump(const Duration(seconds: 5));
      expect(n, 4);
      p.cancel();
    });

    testWidgets('a second «resumed» in the foreground does nothing; a cancelled poll stays silent', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      var n = 0;
      final p = BergenPoll(const Duration(seconds: 5), () => n++);
      _bakgrunn(t, AppLifecycleState.resumed);
      expect(n, 0);
      _bakgrunn(t, AppLifecycleState.paused);
      p.cancel();
      _bakgrunn(t, AppLifecycleState.resumed);
      await t.pump(const Duration(minutes: 1));
      expect(n, 0);
    });

    testWidgets('started in the background it waits for the foreground', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      _bakgrunn(t, AppLifecycleState.paused);
      var n = 0;
      final p = BergenPoll(const Duration(seconds: 5), () => n++);
      addTearDown(p.cancel);
      await t.pump(const Duration(minutes: 1));
      expect(n, 0);
      _bakgrunn(t, AppLifecycleState.resumed);
      expect(n, 1);
      p.cancel();
    });

    testWidgets('the callback may cancel the poll (a closed conversation)', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      var n = 0;
      late BergenPoll p;
      p = BergenPoll(const Duration(seconds: 5), () {
        n++;
        p.cancel();
      });
      _bakgrunn(t, AppLifecycleState.paused);
      _bakgrunn(t, AppLifecycleState.resumed);
      expect(n, 1);
      await t.pump(const Duration(minutes: 1));
      expect(n, 1);
    });
  });

  group('the support chat (5 s)', () {
    testWidgets('no polls in the background, one at once on return', (t) async {
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      final api = _SupportApi();
      final store = SupportStore.instance..reset(api: api);
      addTearDown(() => store.reset());
      final s = SupportSamtale(id: 1, tema: SupportTema.values.first, emne: 'Hjelp', serverId: 7);
      store.startPolling(s);

      await t.pump(const Duration(seconds: 10));
      expect(api.kall, 2, reason: 'every 5 s, as before');

      _bakgrunn(t, AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 5));
      expect(api.kall, 2);

      _bakgrunn(t, AppLifecycleState.resumed);
      await t.pump();
      expect(api.kall, 3);
      await t.pump(const Duration(seconds: 5));
      expect(api.kall, 4);

      store.stoppPolling();
      await t.pump(const Duration(minutes: 1));
      expect(api.kall, 4);
    });
  });

  group('Fjordløpet (the screen, 6 s)', () {
    testWidgets('the state is not asked for in the background, and once at once on return', (t) async {
      t.view.physicalSize = const Size(1170, 2532);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      addTearDown(() => _bakgrunn(t, AppLifecycleState.resumed));
      final api = _LopetApi();
      await t.pumpWidget(MaterialApp(home: LopetScreen(orderId: 42, api: api, pollEvery: const Duration(seconds: 6))));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('lopet-start')), findsOneWidget);
      final start = api.kall;
      expect(start, 1, reason: 'the first read');

      await t.pump(const Duration(seconds: 6));
      expect(api.kall, start + 1, reason: 'every 6 s, as before');

      _bakgrunn(t, AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 2));
      expect(api.kall, start + 1, reason: 'no reads while the app is away');

      _bakgrunn(t, AppLifecycleState.resumed);
      await t.pump();
      expect(api.kall, start + 2, reason: 'one read at once');
      await t.pump(const Duration(seconds: 6));
      expect(api.kall, start + 3);
      expect(find.byKey(const Key('lopet-start')), findsOneWidget, reason: 'the quay is as it was');

      // The screen goes: the poll goes with it.
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 1));
      expect(api.kall, start + 3);
    });
  });
}
