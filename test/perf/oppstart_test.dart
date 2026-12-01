import 'dart:async';

import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/services/oppstart.dart';
import 'package:aerend_customer/services/push_deep_link.dart';
import 'package:aerend_customer/services/push_notification_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../layout/reduced_motion_harness.dart';

/// Perf plan Step 7 (C8): what left `main()`'s wait before the first frame, and the guard on each piece.

class _Ops extends OpsCustomerApi {
  final List<String> opened = [];

  @override
  Future<bool> pushOpened(String campaignId) async {
    opened.add(campaignId);
    return true;
  }
}

RemoteMessage _tap(String id) => RemoteMessage(data: {'type': 'aerend_push', 'campaign_id': id, 'target': 'home', 'title': 'T', 'message': 'M'});

void main() {
  group('SenStart (the await-once guard)', () {
    test('runs once; everyone awaits the same run', () async {
      final gate = Completer<void>();
      final s = SenStart('x', () => gate.future);
      var done = 0;
      final a = s.klar().then((_) => done++);
      final b = s.klar().then((_) => done++);
      await Future<void>.delayed(Duration.zero);
      expect(s.antall, 1);
      expect(s.ferdig, isFalse);
      expect(done, 0, reason: 'callers wait for the work');
      gate.complete();
      await Future.wait([a, b]);
      expect(done, 2);
      expect(s.ferdig, isTrue);
      await s.klar();
      expect(s.antall, 1, reason: 'a later caller does not start it again');
    });

    test('an error is caught: the caller never sees it, and once stays once', () async {
      final s = SenStart('x', () async => throw StateError('no'));
      await expectLater(s.klar(), completes);
      expect(s.ferdig, isTrue);
      expect(s.feilet, isTrue);
      await s.klar();
      expect(s.antall, 1);
    });

    test('a work that throws at once (not a failed future) is caught the same way', () async {
      final s = SenStart('x', () => throw StateError('no'), proevIgjen: true);
      await expectLater(s.klar(), completes);
      expect(s.feilet, isTrue);
      await s.klar();
      expect(s.antall, 2, reason: 'and the retry still works');
    });

    test('with retry (Stripe): a failed run is tried again by the next caller, a good one is not', () async {
      var fail = true;
      final s = SenStart('stripe', () async {
        if (fail) throw StateError('no');
      }, proevIgjen: true);
      await s.klar();
      expect(s.feilet, isTrue);
      fail = false;
      await s.klar();
      expect(s.antall, 2);
      expect(s.feilet, isFalse);
      expect(s.ferdig, isTrue);
      await s.klar();
      await s.klar();
      expect(s.antall, 2);
    });
  });

  group('time zones at first use', () {
    test('the table is read once, and tz works after it', () {
      Oppstart.nullstillTidssoner();
      expect(Oppstart.tidssonerLest, isFalse);
      Oppstart.tidssoner();
      expect(Oppstart.tidssonerLest, isTrue);
      expect(tz.getLocation('Europe/Oslo').name, 'Europe/Oslo');
      Oppstart.tidssoner(); // nothing more to do
      expect(tz.getLocation('America/Detroit').name, 'America/Detroit');
    });
  });

  group('after the first frame', () {
    testWidgets('push starts after the first frame; Stripe and Maps are warmed later, once', (t) async {
      var push = 0, kart = 0, stripe = 0;
      Oppstart.nullstillPlan();
      Oppstart.kart.nullstill(() async => kart++);
      Oppstart.stripe.nullstill(() async => stripe++);
      addTearDown(() {
        Oppstart.nullstillPlan();
        Oppstart.kart.nullstill(() async {});
        Oppstart.stripe.nullstill(() async {});
      });

      Oppstart.etterForsteBilde(push: () async => push++);
      Oppstart.etterForsteBilde(push: () async => push++); // a second call plans nothing more
      expect(push, 0, reason: 'nothing before the first frame');

      await t.pumpWidget(const SizedBox());
      expect(push, 1);
      expect((kart, stripe), (0, 0), reason: 'not during the splash');

      await t.pump(Oppstart.varmOpp - const Duration(milliseconds: 1));
      expect((kart, stripe), (0, 0));
      await t.pump(const Duration(milliseconds: 2));
      expect((kart, stripe), (1, 1));

      // A map or a payment after that awaits the same, finished run.
      await Oppstart.kart.klar();
      await Oppstart.stripe.klar();
      expect((kart, stripe), (1, 1));
      expect(Oppstart.kart.ferdig, isTrue);
    });

    testWidgets('a map opened before the warm-up starts the renderer itself, and the warm-up does not repeat it', (t) async {
      var kart = 0;
      Oppstart.nullstillPlan();
      Oppstart.kart.nullstill(() async => kart++);
      Oppstart.stripe.nullstill(() async {});
      addTearDown(() {
        Oppstart.nullstillPlan();
        Oppstart.kart.nullstill(() async {});
      });
      Oppstart.etterForsteBilde(push: () async => throw StateError('push failed')); // caught
      await t.pumpWidget(const SizedBox());
      await Oppstart.kart.klar();
      expect(kart, 1);
      await t.pump(Oppstart.varmOpp + const Duration(milliseconds: 1));
      expect(kart, 1);
      expect(t.takeException(), isNull);
    });
  });

  group('the push set-up', () {
    test('runs once — a second call is the same run — and never throws (no Firebase in this host)', () async {
      await bootstrapGlobals();
      final s = PushNotificationService();
      final a = s.klargjor(), b = s.klargjor();
      expect(identical(a, b), isTrue);
      await expectLater(a, completes);
      expect(identical(s.klargjor(), a), isTrue, reason: 'done is done');
    });
  });

  group('the tap that launched the app', () {
    late _Ops ops;
    setUp(() async {
      await bootstrapGlobals();
      PushDeepLink.takePending();
      ops = _Ops();
      PushNotificationService.opsApi = () => ops;
    });
    tearDown(() => PushNotificationService.opsApi = OpsCustomerApi.new);

    test('is handled before the start goes on (main awaits it)', () async {
      final first = Completer<RemoteMessage?>();
      var gikkVidere = false;
      final f = PushNotificationService().handleInitialMessage(first.future).then((_) => gikkVidere = true);
      await Future<void>.delayed(Duration.zero);
      expect(gikkVidere, isFalse, reason: 'the start waits for the answer');
      first.complete(_tap('42'));
      await f;
      await Future<void>.delayed(Duration.zero);
      expect(ops.opened, ['42'], reason: 'the tap was handled first');
    });

    test('no launching tap: the start goes on at once', () async {
      await PushNotificationService().handleInitialMessage(Future.value(null));
      expect(ops.opened, isEmpty);
    });

    test('a slow answer does not hold the start: it is handled when it arrives', () {
      fakeAsync((a) {
        final first = Completer<RemoteMessage?>();
        var gikkVidere = false;
        PushNotificationService().handleInitialMessage(first.future).then((_) => gikkVidere = true);
        a.elapse(PushNotificationService.initialMessageWait - const Duration(milliseconds: 1));
        expect(gikkVidere, isFalse);
        a.elapse(const Duration(milliseconds: 2));
        expect(gikkVidere, isTrue, reason: 'the start goes on without the answer');
        expect(ops.opened, isEmpty);
        first.complete(_tap('7'));
        a.flushMicrotasks();
        expect(ops.opened, ['7'], reason: 'the late answer is still handled');
      });
    });

    test('a failed read never stops the start', () async {
      await expectLater(PushNotificationService().handleInitialMessage(Future<RemoteMessage?>.error(StateError('no'))), completes);
      fakeAsync((a) {
        final first = Completer<RemoteMessage?>();
        var gikkVidere = false;
        PushNotificationService().handleInitialMessage(first.future).then((_) => gikkVidere = true);
        a.elapse(PushNotificationService.initialMessageWait + const Duration(milliseconds: 1));
        first.completeError(StateError('late and failed'));
        a.flushMicrotasks();
        expect(gikkVidere, isTrue);
      });
    });
  });
}
