import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/betaling_merke.dart';
import 'package:aerend_customer/data/ops/bud_for_kjokken.dart';
import 'package:aerend_customer/data/ops/dispatch_v1.dart';
import 'package:aerend_customer/screens/bergen/kit/delivery_line.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v1.1 (design pass, customer Steps 2–4): the rules the December guide asks for, as pure functions — the
/// shared check (DP-3), the courier phase, D9's «will be authorised».
void main() {
  setUpAll(() async {
    await bootstrapGlobals();
  });

  const cf = DispatchQuote(commitMode: DispatchQuote.courierFirst, status: DispatchQuote.open);
  const ingen = DispatchQuote();

  group('BudForKjokken.iKassen (DP-3, guide §1)', () {
    test('courier delivery + «Så fort som mulig» + courier_first: yes', () {
      expect(BudForKjokken.iKassen(henting: false, slotId: 'asap', quote: cf), isTrue);
    });

    test('pickup, another time, no quote or commit_mode null: no', () {
      expect(BudForKjokken.iKassen(henting: true, slotId: 'asap', quote: cf), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: 'flex', quote: cf), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: 'slot1', quote: cf), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: 'asap', quote: null), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: 'asap', quote: ingen), isFalse);
    });

    test('the gate itself (the slot list) is delivery + courier_first, any time', () {
      expect(BudForKjokken.portenGjelder(henting: false, quote: cf), isTrue);
      expect(BudForKjokken.portenGjelder(henting: true, quote: cf), isFalse);
      expect(BudForKjokken.portenGjelder(henting: false, quote: ingen), isFalse);
    });

    test('a courier_first store that delivers everything itself: no gate, but the payment is still reserved (v1.1)', () {
      final selv = DispatchQuote.fromJson(<String, dynamic>{'commit_mode': 'courier_first', 'status': 'open', 'courier_delivered': false});
      expect(selv!.courierDelivered, isFalse);
      expect(BudForKjokken.portenGjelder(henting: false, quote: selv), isFalse);
      expect(BudForKjokken.iKassen(henting: false, slotId: BudForKjokken.snarest, quote: selv), isFalse);
      expect(BudForKjokken.reserveres(quote: selv, total: 120), isTrue);
      expect(DispatchQuote.fromJson(<String, dynamic>{'commit_mode': 'courier_first', 'status': 'open'})!.courierDelivered, isTrue);
    });
  });

  group('BudForKjokken after payment (guide §2)', () {
    Map<String, dynamic> spor(String state, {Map<String, dynamic>? dispatch, String? reason}) => {
      'state': state,
      'cancel_reason': reason,
      'dispatch': dispatch,
    };
    const d = {'commit_mode': 'courier_first', 'held': false};

    test('only an order with a dispatch block finds a courier before the kitchen', () {
      expect(BudForKjokken.etterBetaling(spor('booking', dispatch: d)), isTrue);
      expect(BudForKjokken.etterBetaling(spor('booking')), isFalse);
      expect(BudForKjokken.etterBetaling(null), isFalse);
    });

    test('the phases: finner · holdes · ikke · empty', () {
      expect(BudForKjokken.fase('booking', spor('booking', dispatch: d)), BudFase.finner);
      expect(BudForKjokken.fase('booked', spor('booked', dispatch: {...d, 'held': true})), BudFase.holdes);
      expect(BudForKjokken.fase('cancelled', spor('cancelled', dispatch: d, reason: 'no_courier_before_store')), BudFase.ikke);
      expect(BudForKjokken.fase('booked', spor('booked', dispatch: d)), isNull, reason: 'the store has it: Bekreftet');
      expect(BudForKjokken.fase('cancelled', spor('cancelled', dispatch: d, reason: 'customer')), isNull);
      expect(BudForKjokken.fase('booking', spor('booking')), isNull, reason: 'no dispatch block: today\'s flow');
    });
  });

  group('D9: reserved where the server authorises', () {
    test('courier_first store and a total: reserved (delivery and pickup alike)', () {
      expect(BudForKjokken.reserveres(quote: cf, total: 112), isTrue);
      expect(BudForKjokken.reserveres(quote: const DispatchQuote(commitMode: DispatchQuote.courierFirst, status: DispatchQuote.closed), total: 112), isTrue);
    });

    test('not courier_first, no quote, or nothing to pay: today\'s text', () {
      expect(BudForKjokken.reserveres(quote: ingen, total: 112), isFalse);
      expect(BudForKjokken.reserveres(quote: null, total: 112), isFalse);
      expect(BudForKjokken.reserveres(quote: cf, total: 0), isFalse);
    });
  });

  group('the live card asks the same phase (DP-3)', () {
    test('booking → finding; booked with the kitchen ahead → held; past it → no phase', () {
      final naa = DateTime.utc(2026, 12, 2, 17);
      expect(BudForKjokken.faseKort({'state': 'booking'}, naa: naa), BudFase.finner);
      expect(BudForKjokken.faseKort({'state': 'booked', 'kitchen_start_at': '2026-12-02T17:06:00Z'}, naa: naa), BudFase.holdes);
      expect(BudForKjokken.faseKort({'state': 'booked', 'kitchen_start_at': '2026-12-02T16:50:00Z'}, naa: naa), isNull);
      expect(BudForKjokken.faseKort({'state': 'placed'}, naa: naa), isNull);
      expect(NtfLiveCard.view(1, {'state': 'booking', 'store': 'Bryggeloftet', 'live': true})['progress'], 0.0);
    });
  });

  // Step 4.1 (guide §6): one rule for the badge, the summary heading and the summary badge.
  group('the payment badge (guide §6)', () {
    // As the server sends it: an Oslo timestamp (the badge reads it in Oslo time whatever the phone's zone, review R-K K8).
    final at = DateTime.parse('2026-12-02T18:04:00+01:00');

    test('the server\'s payment_badge: reserved · paid · not_charged · null', () {
      expect(BetalingMerke.fra({'state': 'reserved', 'at': at.toIso8601String()}).tilstand, BetalingTilstand.reservert);
      expect(BetalingMerke.fra({'state': 'paid', 'at': null}).tilstand, BetalingTilstand.betalt);
      expect(BetalingMerke.fra({'state': 'not_charged'}).tilstand, BetalingTilstand.ikkeBelastet);
      expect(BetalingMerke.fra({'state': null}).tilstand, isNull);
      expect(BetalingMerke.fra(null).tilstand, isNull);
    });

    test('reserved: «Reservert» · «Reservert med Vipps» · «Reservert 18:04» (the payment time)', () {
      final b = SporingCopy.betaling(BetalingMerke(tilstand: BetalingTilstand.reservert, at: at), navn: 'Vipps', klokke: '17:59');
      expect(b.merke, 'Reservert');
      expect(b.overskrift, 'Reservert med Vipps');
      expect(b.sammendrag, 'Reservert 18:04');
      expect(SporingCopy.betaling(BetalingMerke(tilstand: BetalingTilstand.reservert, at: at), navn: 'Kort', klokke: '17:59').overskrift, 'Reservert med kort');
    });

    test('paid: «Betalt» · «Betalt med Vipps» · «Betalt {the payment time}», never the capture time (review R-K K4)', () {
      // `at` for «paid» is the capture (at pickup); guide §6: the time shown is the payment time — the order's.
      final b = SporingCopy.betaling(BetalingMerke(tilstand: BetalingTilstand.betalt, at: at), navn: 'Vipps', klokke: '17:59');
      expect((b.merke, b.overskrift, b.sammendrag), ('Betalt', 'Betalt med Vipps', 'Betalt 17:59'));
    });

    test('not charged: «Ikke belastet» · «Vipps» · «Ikke belastet»', () {
      final b = SporingCopy.betaling(const BetalingMerke(tilstand: BetalingTilstand.ikkeBelastet), navn: 'Vipps', klokke: '17:59');
      expect((b.merke, b.overskrift, b.sammendrag), ('Ikke belastet', 'Vipps', 'Ikke belastet'));
    });

    test('no badge from the server: today\'s texts (the order time)', () {
      final b = SporingCopy.betaling(BetalingMerke.ingen, navn: 'Vipps', klokke: '17:59');
      expect((b.merke, b.overskrift, b.sammendrag), ('Betalt', 'Betalt med Vipps', 'Betalt 17:59'));
    });
  });

  // Step 4.2 (guide §8): «Bare henting nå» replaces the ETA and hides the fee — never «39 kr · Bare henting nå».
  group('DeliveryLine (guide §8)', () {
    test('open: the ETA and the fee; closed: «Bare henting nå» alone', () {
      expect(DeliveryLine.deler(bareHenting: false, foran: ['Åpent til 22:30'], eta: '25–35 min', fee: 'Levering 39 kr'), ['Åpent til 22:30', '25–35 min', 'Levering 39 kr']);
      expect(DeliveryLine.deler(bareHenting: true, foran: ['Åpent til 22:30'], eta: '25–35 min', fee: 'Levering 39 kr'), ['Åpent til 22:30', 'Bare henting nå']);
      expect(DeliveryLine.deler(bareHenting: true, foran: ['Casa Maria'], eta: '25 min').join(' · '), 'Casa Maria · Bare henting nå');
      expect(DeliveryLine.deler(bareHenting: false), isEmpty);
    });

    testWidgets('the component follows the store\'s zone: «Casa Maria · 25 min» → «Casa Maria · Bare henting nå»', (tester) async {
      LeveringsSone.sett(7, false);
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: DeliveryLine(storeId: 7, foran: ['Casa Maria'], eta: '25 min', fee: 'Levering 39 kr', style: TextStyle(fontSize: 10)),
      ));
      expect(find.text('Casa Maria · 25 min · Levering 39 kr'), findsOneWidget);
      LeveringsSone.sett(7, true);
      await tester.pump();
      expect(find.text('Casa Maria · Bare henting nå'), findsOneWidget);
      expect(find.textContaining('39 kr'), findsNothing);
      LeveringsSone.sett(7, false);
    });
  });

  // Step 4.3 (guide §11): time never goes backwards.
  group('the time clamp (guide §11)', () {
    final naa = DateTime.utc(2026, 12, 2, 17, 0);
    DateTime kl(int h, int m) => DateTime.utc(2026, 12, 2, h, m);
    setUp(SpTidMinne.glem);

    test('a window earlier than the checkout\'s is moved to start there (both ends, by the same amount)', () {
      final r = SpRoligKlokke()..hevGulv(kl(17, 20));
      final v = r.vindu(kl(17, 12), kl(17, 22));
      expect(v.fra, kl(17, 20));
      expect(v.til, kl(17, 30));
      final senere = r.vindu(kl(17, 24), kl(17, 34));
      expect(senere.fra, kl(17, 24), reason: 'a later window is shown as it is, and becomes the floor');
      expect(r.vindu(kl(17, 20), kl(17, 36)).fra, kl(17, 24));
    });

    test('a point ETA is never before the floor nor before the last time shown', () {
      final r = SpRoligKlokke()..hevGulv(kl(17, 20));
      expect(r.oppdater(kl(17, 15), naa), kl(17, 20), reason: '«KOMMER» never before the window the customer got');
      expect(r.oppdater(kl(17, 23), naa), kl(17, 23));
      expect(r.oppdater(kl(17, 21), naa), kl(17, 23), reason: 'never earlier than the last shown');
      expect(r.oppdater(kl(17, 25), naa), kl(17, 25));
    });

    test('kept per order: a new Sporing for the same order clamps the same way', () {
      final a = SpRoligKlokke()..ordre = 42;
      a
        ..hevGulv(kl(17, 24))
        ..oppdater(kl(17, 27), naa);
      final b = SpRoligKlokke()..ordre = 42;
      expect(b.gulv, kl(17, 24));
      expect(b.oppdater(kl(17, 25), naa), kl(17, 27));
      final annen = SpRoligKlokke()..ordre = 43;
      expect(annen.oppdater(kl(17, 10), naa), kl(17, 10));
    });

    test('the dispatch block carries the checkout window', () {
      final d = TrackingDispatch.fromJson({'promised_from': '2026-12-02T17:20:00Z', 'promised_to': '2026-12-02T17:36:00Z'})!;
      expect(d.promisedFrom, kl(17, 20));
      expect(d.promisedTo, kl(17, 36));
    });
  });
}
