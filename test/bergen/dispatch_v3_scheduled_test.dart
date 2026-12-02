import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/bud_for_kjokken.dart';
import 'package:aerend_customer/data/ops/dispatch_v1.dart';
import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v3 Step 9 (spec v2.2 D37; customer guide §9): scheduled courier delivery comes back where the server can
/// sell it — the quote's `scheduled_slots` — and a scheduled order starts in «Bekreftet»: no «Finner bud», no
/// «Avbryt bestillingen», no missing-courier card, the two pay-time sheets never open, the lock screen and the live
/// button say «Bekreftet». Everything follows the server field (`dispatch.scheduled`, an order row's `scheduled`).
void main() {
  setUpAll(() async {
    await bootstrapGlobals();
  });

  group('the quote (D37: slots sold against accepted shifts)', () {
    test('scheduled_slots parsed; null = not sold here (UD3), [] = none free now', () {
      final q = DispatchQuote.fromJson(<String, dynamic>{
        'commit_mode': 'courier_first',
        'status': 'open',
        'scheduled_slots': [
          {'from': '2026-12-02T17:30:00Z', 'to': '2026-12-02T18:00:00Z'},
          {'from': '2026-12-02T18:30:00Z', 'to': '2026-12-02T19:00:00Z'},
          {'from': null},
        ],
      })!;
      expect(q.scheduledSlots, hasLength(2), reason: 'a broken item is dropped');
      expect(DispatchTid.klokke(q.scheduledSlots!.first.from), '18:30');
      expect(DispatchTid.vindu(q.scheduledSlots!.first.from, q.scheduledSlots!.first.to), '18:30–19:00');
      expect(q.scheduledSlots!.first.id, 'dsp:2026-12-02T17:30:00.000Z');
      expect(DispatchQuote.fromJson(<String, dynamic>{'commit_mode': 'courier_first', 'status': 'open'})!.scheduledSlots, isNull);
      expect(DispatchQuote.fromJson(<String, dynamic>{'commit_mode': 'courier_first', 'status': 'closed', 'scheduled_slots': []})!.scheduledSlots, isEmpty);
    });

    test('a scheduled slot never opens the pay-time sheets (guide §9: they are for «Så fort som mulig» only)', () {
      const cf = DispatchQuote(commitMode: DispatchQuote.courierFirst, status: DispatchQuote.closed);
      final slot = DispatchSlot(from: DateTime.utc(2026, 12, 2, 17, 30), to: DateTime.utc(2026, 12, 2, 18));
      expect(BudForKjokken.iKassen(henting: false, slotId: slot.id, quote: cf), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: BudForKjokken.snarest, quote: cf), isTrue);
      expect(BudForKjokken.portenGjelder(henting: false, quote: cf), isTrue, reason: 'still the gate\'s slot list');
    });

    test('the harness slots: on the half hour, at least 45 min ahead, an hour apart (the design\'s «18:30» / «19:30»)', () {
      final naa = DateTime.utc(2026, 12, 2, 17, 0);         // 18:00 in Oslo
      final s = HjemHarness.planlagteSlots(naa);
      expect([for (final x in s) DispatchTid.klokke(x.from)], ['19:00', '20:00']);
      expect(s.first.to.difference(s.first.from), const Duration(minutes: 30));
      final s2 = HjemHarness.planlagteSlots(DateTime.utc(2026, 12, 2, 17, 10));
      expect(DispatchTid.klokke(s2.first.from), '19:00');
      final s3 = HjemHarness.planlagteSlots(DateTime.utc(2026, 12, 2, 17, 50));
      expect(DispatchTid.klokke(s3.first.from), '20:00');
      final s4 = HjemHarness.planlagteSlots(DateTime.utc(2026, 12, 2, 16, 40));
      expect(DispatchTid.klokke(s4.first.from), '18:30');
    });
  });

  group('after payment: «Bekreftet» from the start (guide §9)', () {
    Map<String, dynamic> spor(String state, {bool scheduled = false, bool handedBack = false}) => {
      'state': state,
      'dispatch': {'commit_mode': 'courier_first', 'held': false, 'handed_back': handedBack, 'scheduled': scheduled, if (scheduled) 'scheduled_for': '2026-12-02T17:30:00Z'},
    };

    test('a scheduled order in booking has no courier phase; an ASAP one is «Finner bud»', () {
      expect(BudForKjokken.fase('booking', spor('booking', scheduled: true)), isNull);
      expect(BudForKjokken.fase('booking', spor('booking')), BudFase.finner);
      expect(BudForKjokken.planlagt(spor('booking', scheduled: true)), isTrue);
      expect(BudForKjokken.planlagt(spor('booking')), isFalse);
      expect(BudForKjokken.planlagt(null), isFalse);
      expect(TrackingDispatch.fromJson(spor('booking', scheduled: true)['dispatch'])!.scheduledFor, DateTime.utc(2026, 12, 2, 17, 30));
    });

    test('the lock-screen card and an order row follow the same field', () {
      expect(BudForKjokken.faseKort({'state': 'booking', 'dispatch': spor('booking', scheduled: true)['dispatch']}), isNull);
      expect(BudForKjokken.faseKort({'state': 'booking', 'scheduled': true}), isNull);
      expect(BudForKjokken.faseKort({'state': 'booking'}), BudFase.finner);
      expect(BudForKjokken.planlagt({'state': 'booking', 'scheduled': true}), isTrue);
    });

    test('the lock screen says «Bestilling bekreftet», never «Finner bud» nor that the store has it', () {
      final v = NtfLiveCard.view(42, {
        'state': 'booking',
        'stage': 0,
        'store': 'Bryggeloftet',
        'store_area': 'Bryggen',
        'live': true,
        'dispatch': spor('booking', scheduled: true)['dispatch'],
      });
      expect(v['title'], 'Bestilling bekreftet');
      expect(v['sub'], 'Bryggeloftet · Bryggen');
      expect(v['finding'], isFalse);
      expect(v['progress'], greaterThan(0.0));
      expect((v['labels'] as List).first, 'Bekreftet');
      // an ASAP one in booking is still «Finner bud»
      expect(NtfLiveCard.view(42, {'state': 'booking', 'stage': 0, 'store': 'Bryggeloftet', 'live': true})['title'], 'Finner bud');
    });

    test('no missing-courier line or chip for a scheduled order (it is first in line, the server sends no hand-back)', () {
      SpLive live(Map<String, dynamic> j) {
        final full = {'seq': 1, 'v': 2, 'order_id': 42, 'store': {'name': 'Bryggeloftet'}, ...j};
        return SpLive(t: OpsTracking.fromJson(full), s: TrackingSnapshot.fromJson(full), naa: DateTime.now(), rolig: SpRoligKlokke());
      }

      const fallback = 'FALLBACK';
      final planlagt = live({'state': 'ready', 'customer_status': 'preparing', 'courier_progress': 'none', 'dispatch': {'handed_back': true, 'scheduled': true}});
      expect(planlagt.linje(fallback), fallback);
      expect(planlagt.matenKlarChip(), isNull);
      final asap = live({'state': 'ready', 'customer_status': 'preparing', 'courier_progress': 'none', 'dispatch': {'handed_back': true}});
      expect(asap.linje(fallback), 'Maten er klar. Vi finner et nytt bud.');
    });

    test('the harness snapshot `planlagt`: booking, scheduled, Sporing in «Bekreftet»', () {
      final j = HjemHarness.dspSpor('planlagt', naa: DateTime.utc(2026, 12, 2, 17));
      expect(j['state'], 'booking');
      expect(BudForKjokken.fase('${j['state']}', j), isNull);
      expect(OpsTracking.fromJson({...j, 'order_id': 880}).stage, 0);
      expect((j['dispatch'] as Map)['scheduled'], isTrue);
      expect(BudForKjokken.fase('booking', HjemHarness.dspSpor('finner')), BudFase.finner, reason: 'the old phases unchanged');
    });
  });
}
