import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/bud_for_kjokken.dart';
import 'package:aerend_customer/data/ops/dispatch_v1.dart';

/// Dispatch v1.1 (design pass, customer Steps 2–4): the rules the December guide asks for, as pure functions — the
/// shared check (DP-3), the courier phase, D9's «will be authorised».
void main() {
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
}
