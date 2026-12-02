import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/dispatch_v1.dart';
import 'package:aerend_customer/data/ops/kasse_models.dart';
import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/networking/ops/ops_kasse_api.dart';
import 'package:aerend_customer/screens/bergen/kasse/finner_bud.dart';
import 'package:aerend_customer/screens/bergen/kasse/kasse_copy.dart';
import 'package:aerend_customer/screens/bergen/kasse/kjop_sekvens.dart';
import 'package:aerend_customer/screens/bergen/kasse/kurv_screen.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/screens/common/manageAddress/manage_address_dl.dart';
import 'package:aerend_customer/screens/deliveryService/checkout/checkout_dl.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v1 Step 8 (customer app): the quote and its fallback, Kassen's three gate states, the pay errors (422
/// `DELIVERY_UNAVAILABLE`, 409 `QUOTE_CHANGED`), «Finner bud» → Sporing / the call-off, and Sporing's lines before
/// pickup (CONTRACT-V1 §1, spec v2.2 §15.2, Annex A.1).

// 2026-12-02 17:12Z = 18:12 in Oslo (winter time); the Mac's own zone never enters.
final DateTime _fra = DateTime.utc(2026, 12, 2, 17, 12);
final DateTime _til = DateTime.utc(2026, 12, 2, 17, 22);

Map<String, dynamic> _quoteJson(String status, {int? id = 77, DateTime? fra, DateTime? til}) => {
  'commit_mode': 'courier_first',
  'status': status,
  'window_from': status == 'closed' ? null : (fra ?? _fra).toIso8601String(),
  'window_to': status == 'closed' ? null : (til ?? _til).toIso8601String(),
  'kitchen_start_at': status == 'closed' ? null : _fra.subtract(const Duration(minutes: 20)).toIso8601String(),
  'quote_id': status == 'closed' ? null : id,
  'busy': status == 'later',
  'reason': status == 'closed' ? 'min_couriers' : null,
  'valid_until': _fra.toIso8601String(),
};

class _Kasse extends OpsKasseApi {
  _Kasse({this.gate, this.placeResponses = const [], this.vipps});

  DispatchQuote? gate;
  final List<Map<String, dynamic>?> placeResponses;
  final ({String? url, int status, String? error, DispatchQuote? quote})? vipps;
  final List<Map<String, dynamic>> places = [];
  int quoteCalls = 0;

  @override
  Future<KurvState> cart() async => KurvState(
    lines: const [KurvLine(cartId: 1, productId: 10, name: 'Burger', quantity: 1, unitPrice: 200, storeId: 7)],
    storeId: 7,
  );

  @override
  Future<OrderPreviewPojo?> preview({bool flex = false, bool? useFreeDelivery}) async =>
      OrderPreviewPojo(status: 1, storeId: 7, storeName: 'Burger King', deliveryCost: 39, minOrderAmount: 0);

  @override
  Future<List<AddressListItem>> addresses() async => [
    AddressListItem.fromJson({'address_id': 5, 'type': 'Hjem', 'address': 'Nygårdsgaten 5, Bergen', 'lat': '60.39', 'long': '5.32', 'flat_no': '', 'landmark': ''}),
  ];

  @override
  Future<DispatchQuote?> dispatchQuote({required int storeId, int? addressId, double? lat, double? lng}) async {
    quoteCalls++;
    return gate;
  }

  @override
  Future<Map<String, dynamic>?> placeOrder({
    required int storeId,
    required int addressId,
    required int paymentType,
    required bool pickup,
    required List<int> cartIds,
    String note = '',
    String? scheduleDateTime,
    double tip = 0,
    String? quoteId,
    bool flex = false,
    String? companyName,
    String? companyOrgNr,
    bool? useFreeDelivery,
    int? premieLineClaimId,
    int? dispatchQuoteId,
  }) async {
    places.add({'dispatchQuoteId': dispatchQuoteId, 'pickup': pickup, 'scheduleDateTime': scheduleDateTime});
    return placeResponses.isEmpty ? {'status': 0, 'message': 'stop here'} : placeResponses.removeAt(0);
  }

  @override
  Future<({String? url, int status, String? error, DispatchQuote? quote})> vippsInitiate(int orderId, {int? dispatchQuoteId}) async =>
      vipps ?? (url: null, status: 0, error: null, quote: null);
}

class _Customer extends OpsCustomerApi {
  _Customer(this.answers);

  /// The tracking answers in turn; the last one repeats.
  final List<Map<String, dynamic>> answers;
  int reads = 0;
  int cancels = 0;

  @override
  Future<Map<String, dynamic>> tracking(int orderId) async {
    reads++;
    return answers.length > 1 ? answers.removeAt(0) : answers.first;
  }

  @override
  Future<({int status, String? error})> cancelBooking(int orderId) async {
    cancels++;
    return (status: 200, error: null);
  }

  @override
  Future<List<Map<String, dynamic>>> orders({int limit = 50}) async => const [];
}

Map<String, dynamic> _booking({DateTime? frist}) => {
  'order_id': 42,
  'state': 'booking',
  'customer_status': 'placed',
  'store': {'name': 'Bryggeloftet'},
  'dispatch': {
    'commit_mode': 'courier_first',
    'booking_started_at': DateTime.now().toUtc().toIso8601String(),
    'booking_deadline_at': (frist ?? DateTime.now().add(const Duration(seconds: 90))).toUtc().toIso8601String(),
    'held': false,
    'handed_back': false,
  },
};

Widget _app(Widget child) => MaterialApp(home: child);

void _frame(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _last(WidgetTester tester, Widget w) async {
  await tester.pumpWidget(_app(w));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

Future<void> _dragToPay(WidgetTester tester) async {
  final slider = find.byKey(const Key('a1_kasse_betal'));
  final box = tester.getRect(slider);
  await tester.dragFrom(Offset(box.left + 30, box.center.dy), Offset(box.width - 40, 0));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _openTid(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, -150));
  await tester.pump();
  await tester.tap(find.descendant(of: find.byKey(const Key('a1_kasse_rad_tid')), matching: find.text(KasseCopy.a1_kasse_endre)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);

  group('the quote (CONTRACT §1.1)', () {
    test('courier_first: the window as Oslo clock times, the id, the states', () {
      final q = DispatchQuote.fromJson(_quoteJson('open'))!;
      expect(q.isCourierFirst, isTrue);
      expect(q.isOpen, isTrue);
      expect(q.quoteId, 77);
      expect(q.vindu, '18:12–18:22');
      final later = DispatchQuote.fromJson(_quoteJson('later'))!;
      expect(later.isLater, isTrue);
      expect(later.busy, isTrue);
      final closed = DispatchQuote.fromJson(_quoteJson('closed'))!;
      expect(closed.isClosed, isTrue);
      expect(closed.quoteId, isNull);
      expect(closed.vindu, isNull);
      expect(closed.reason, 'min_couriers');
    });

    test('summer time: 16:12Z reads 18:12', () {
      expect(DispatchTid.klokke(DateTime.utc(2026, 7, 2, 16, 12)), '18:12');
      expect(DispatchTid.klokke(DateTime.utc(2026, 12, 2, 17, 12)), '18:12');
    });

    test('commit_mode null keeps today: no gate, «open», no window', () {
      final q = DispatchQuote.fromJson({'commit_mode': null, 'status': 'open', 'window_from': null, 'window_to': null, 'quote_id': null})!;
      expect(q.isCourierFirst, isFalse);
      expect(q.isOpen || q.isLater || q.isClosed, isFalse);
      expect(q.hasWindow, isFalse);
    });

    test('an error envelope or nothing is not a quote', () {
      expect(DispatchQuote.fromJson(null), isNull);
      expect(DispatchQuote.fromJson({'status': 0, 'message': 'x', 'error': 'NOT_FOUND'}), isNull);
    });

    test('the tracking block: booking, the deadline, the call-off reason', () {
      final b = DispatchBooking.fromTracking(_booking());
      expect(b.isBooking, isTrue);
      expect(b.storeName, 'Bryggeloftet');
      expect(FinnerBudScreen.vises(b), isTrue);
      expect(FinnerBudScreen.vises(DispatchBooking.fromTracking(_booking(frist: DateTime.now().subtract(const Duration(minutes: 1))))), isFalse);
      final av = DispatchBooking.fromTracking({'state': 'cancelled', 'cancel_reason': 'no_courier_before_store'});
      expect(av.isCalledOff, isTrue);
      expect(DispatchBooking.fromTracking({'state': 'booked'}).toSporing, isTrue);
      final snap = TrackingSnapshot.fromJson({'seq': 1, 'v': 2, 'state': 'booked', 'cancel_reason': null, 'dispatch': {'held': true}});
      expect(snap.isHeld, isTrue);
      expect(TrackingSnapshot.fromJson({'seq': 1, 'v': 2, 'state': 'placed'}).dispatch, isNull);
    });
  });

  group('Kassen', () {
    testWidgets('no gate (commit_mode null): the fixed 30 min and every slot, as today', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: const DispatchQuote());
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      expect(api.quoteCalls, greaterThan(0));
      expect(find.textContaining('Hos deg'), findsNothing);
      await _openTid(tester);
      expect(find.byKey(const Key('a1_kasse_slot_slot1')), findsOneWidget);
      expect(find.byKey(const Key('a1_kasse_slot_slot2')), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_ark_merknad')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('open: «Hos deg 18:12–18:22» on the time row; the scheduled slots are hidden', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: DispatchQuote.fromJson(_quoteJson('open')));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      expect(find.text(KasseCopy.dsp_hos_deg('18:12–18:22')), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_travelt')), findsNothing);
      await _openTid(tester);
      expect(find.byKey(const Key('a1_kasse_slot_asap')), findsOneWidget);
      expect(find.byKey(const Key('a1_kasse_slot_slot1')), findsNothing);
      expect(find.byKey(const Key('a1_kasse_slot_slot2')), findsNothing);
      // Pickup in the sheet keeps its times.
      await tester.tap(find.byKey(const Key('a1_kasse_ark_henting')));
      await tester.pump();
      expect(find.byKey(const Key('a1_kasse_slot_slot1')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('later: the later window and the busy line under the time row and on top of the sheet', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: DispatchQuote.fromJson(_quoteJson('later', fra: _fra.add(const Duration(minutes: 20)), til: _til.add(const Duration(minutes: 20)))));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      expect(find.text(KasseCopy.dsp_hos_deg('18:32–18:42')), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_travelt')), findsOneWidget);
      expect(find.text('Mange bestiller nå. Leveringen tar litt lenger tid enn vanlig.'), findsOneWidget);
      await _openTid(tester);
      expect(find.byKey(const Key('dsp_kasse_ark_merknad')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    // Dispatch v1.1 (design, guide §3): closed keeps Levering selectable; the time row says why, the slider reads «Ingen
    // ledige bud akkurat nå», dimmed and locked; the sheet has no «Så fort som mulig» card.
    testWidgets('closed: the row and the locked slider say «Ingen ledige bud akkurat nå»; paying places nothing; pickup unlocks', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: DispatchQuote.fromJson(_quoteJson('closed')));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      expect(find.text('Ingen ledige bud akkurat nå'), findsNWidgets(2));
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsOneWidget);
      expect(find.text('Prøv igjen om litt, eller hent selv.'), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_hent_selv')), findsNothing);
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places, isEmpty, reason: 'never a choice that fails when the customer pays');
      await _openTid(tester);
      expect(find.byKey(const Key('a1_kasse_slot_asap')), findsNothing);
      expect(find.text('Ingen ledige bud akkurat nå.'), findsOneWidget);
      expect(find.text('Bekreft levering'), findsOneWidget);
      await tester.tap(find.byKey(const Key('a1_kasse_ark_henting')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_bruk_dette')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsNothing, reason: 'pickup pays as usual');
      // Back on Levering the slider locks again (the toggle is never greyed).
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_levering')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('pay with the gate open sends the dispatch quote; 422 DELIVERY_UNAVAILABLE: the sheet, «Lukk» stays closed', (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 0, 'error': 'DELIVERY_UNAVAILABLE', 'http_status': 422, 'quote': _quoteJson('closed')},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places.single['dispatchQuoteId'], 77);
      expect(find.text('Det siste ledige budet ble opptatt. Du er ikke belastet.'), findsOneWidget);
      expect(find.text('Lukk'), findsOneWidget);
      expect(find.text('Hent selv'), findsOneWidget);
      await tester.tap(find.text('Lukk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Det siste ledige budet ble opptatt. Du er ikke belastet.'), findsNothing);
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsOneWidget, reason: 'delivery becomes Closed; the customer stays');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('422 DELIVERY_UNAVAILABLE and «Hent selv»: Kassen switches to pickup', (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 0, 'error': 'DELIVERY_UNAVAILABLE', 'http_status': 422, 'quote': _quoteJson('closed')},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Hent selv'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(KasseCopy.a1_kasse_hent_selv), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('409 QUOTE_CHANGED: «Tiden er oppdatert: Hos deg …», Bekreft pays again with the new quote', (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 0, 'error': 'QUOTE_CHANGED', 'http_status': 409, 'quote': _quoteJson('open', id: 78, fra: _fra.add(const Duration(minutes: 10)), til: _til.add(const Duration(minutes: 10)))},
          {'status': 0, 'message': 'stop here'},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Tiden er oppdatert'), findsOneWidget);
      expect(find.text('Hos deg 18:22–18:32'), findsWidgets);
      expect(find.text(KasseCopy.dsp_avbryt), findsOneWidget);
      await tester.tap(find.text(KasseCopy.dsp_bekreft));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places.map((p) => p['dispatchQuoteId']).toList(), [77, 78]);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('409 QUOTE_CHANGED and Avbryt: nothing more is placed', (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 0, 'error': 'QUOTE_CHANGED', 'http_status': 409, 'quote': _quoteJson('open', id: 78)},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(KasseCopy.dsp_avbryt));
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Vipps start answers 422 DELIVERY_UNAVAILABLE: the line and the closed state', (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 1, 'order_id': 501, 'http_status': 200},
        ],
        vipps: (url: null, status: 422, error: 'DELIVERY_UNAVAILABLE', quote: DispatchQuote.fromJson(_quoteJson('closed'))),
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(KasseCopy.dsp_unavailable), findsOneWidget);
      await tester.tap(find.text('Lukk'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  // Dispatch v1.1 (design pass, Step 2, D9): the payment row and the transition say «Reserver…» only where the
  // server authorises the payment — a courier_first store (the quote's commit_mode), any mode, a total above zero.
  group('v1.1 Kassen: reserved, not charged (D9)', () {
    testWidgets('courier_first store: «Reserveres nå · trekkes når maten hentes», in pickup too', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: DispatchQuote.fromJson(_quoteJson('open')));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pump();
      expect(find.text('Reserveres nå · trekkes når maten hentes'), findsOneWidget);
      expect(find.text(KasseCopy.a1_kasse_betaling_ved), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('not courier_first: today\'s «Betales ved bestilling»', (tester) async {
      _frame(tester);
      final api = _Kasse(gate: const DispatchQuote());
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pump();
      expect(find.text(KasseCopy.a1_kasse_betaling_ved), findsOneWidget);
      expect(find.text('Reserveres nå · trekkes når maten hentes'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the transition: «Reservert · 112 kr» from Kassen\'s word; the server\'s badge wins', (tester) async {
      _frame(tester);
      await tester.pumpWidget(_app(KjopBekreftetScreen(orderId: 42, sum: 112, reservert: true, customerApi: _Customer([{..._booking(), 'payment_badge': null}]))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.text('Reservert · 112 kr'), findsOneWidget);
      expect(find.text(KasseCopy.a1_kasse_gjor_klar), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(KjopBekreftetScreen(orderId: 43, sum: 112, reservert: true, customerApi: _Customer([{..._booking(), 'payment_badge': {'state': 'paid', 'at': null}}]))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.text('Betalt · 112 kr'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      KjopBekreftetScreen.merkReservert(44);
      await tester.pumpWidget(_app(KjopBekreftetScreen(orderId: 44, sum: 99, customerApi: _Customer([{..._booking(), 'payment_badge': null}]))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.text('Reservert · 99 kr'), findsOneWidget, reason: 'the Vipps return: Kassen marked the order');
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Finner bud and the call-off', () {
    tearDown(() => FinnerBudScreen.sporingRute = null);

    Route<void> sporing(int id) => MaterialPageRoute<void>(builder: (_) => Scaffold(body: Text('SPORING $id')));

    testWidgets('the texts word for word; booking then booked → Sporing', (tester) async {
      _frame(tester);
      FinnerBudScreen.sporingRute = sporing;
      final api = _Customer([_booking(), _booking(), {'order_id': 42, 'state': 'booked', 'dispatch': {'held': true}}]);
      await _last(tester, FinnerBudScreen(orderId: 42, customerApi: api));
      expect(find.text('Finner bud'), findsOneWidget);
      expect(find.text('Vi finner et bud før Bryggeloftet begynner på maten. Det tar som regel noen sekunder.'), findsOneWidget);
      expect(find.text('Avbryt bestillingen'), findsOneWidget);
      await tester.pump(FinnerBudScreen.pollEvery);
      await tester.pump();
      await tester.pump(FinnerBudScreen.pollEvery);
      await tester.pump();
      await tester.pump();
      expect(find.text('SPORING 42'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('cancelled no_courier_before_store → «Vi fant ikke bud», not charged, Prøv igjen / Hent selv', (tester) async {
      _frame(tester);
      FinnerBudScreen.sporingRute = sporing;
      final api = _Customer([_booking(), {'order_id': 42, 'state': 'cancelled', 'cancel_reason': 'no_courier_before_store'}]);
      await _last(tester, FinnerBudScreen(orderId: 42, customerApi: api));
      await tester.pump(FinnerBudScreen.pollEvery);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('dsp_avlyst')), findsOneWidget);
      expect(find.text('Vi fant ikke bud'), findsOneWidget);
      expect(find.text('Bestillingen er avlyst, og du er ikke belastet.'), findsOneWidget);
      expect(find.text('Prøv igjen'), findsOneWidget);
      expect(find.text('Hent selv'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('never longer than the deadline: past it (and the grace) it reads once more and goes to Sporing', (tester) async {
      _frame(tester);
      FinnerBudScreen.sporingRute = sporing;
      final api = _Customer([_booking(frist: DateTime.now().add(const Duration(seconds: 5)))]);
      await _last(tester, FinnerBudScreen(orderId: 42, customerApi: api));
      expect(find.byKey(const Key('dsp_finner_bud')), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await tester.pump();
      expect(find.text('SPORING 42'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('«Avbryt bestillingen» posts cancel_booking and hands over to Sporing', (tester) async {
      _frame(tester);
      FinnerBudScreen.sporingRute = sporing;
      final api = _Customer([_booking()]);
      await _last(tester, FinnerBudScreen(orderId: 42, customerApi: api));
      await tester.tap(find.byKey(const Key('dsp_finner_avbryt')));
      await tester.pump();
      await tester.pump();
      expect(api.cancels, 1);
      expect(find.text('SPORING 42'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Betalt hands a booking order to «Finner bud» instead of Sporing', (tester) async {
      _frame(tester);
      final api = _Customer([_booking()]);
      await tester.pumpWidget(_app(KjopBekreftetScreen(orderId: 42, sum: 200, customerApi: api)));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byKey(const Key('dsp_finner_bud')), findsOneWidget);
      expect(find.text(KasseCopy.dsp_finner_tittel), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Sporing before pickup (Annex A.1)', () {
    SpLive live(Map<String, dynamic> j) {
      final full = {'seq': 1, 'v': 2, 'order_id': 42, 'store': {'name': 'Bryggeloftet'}, ...j};
      return SpLive(t: OpsTracking.fromJson(full), s: TrackingSnapshot.fromJson(full), naa: DateTime.now(), rolig: SpRoligKlokke());
    }

    const fallback = 'FALLBACK';

    test('held: booked, the store starts at {kl} (Oslo)', () {
      final l = live({'state': 'booked', 'customer_status': 'placed', 'courier_progress': 'assigned', 'dispatch': {'held': true, 'kitchen_start_at': '2026-12-02T17:05:00Z'}});
      expect(l.linje(fallback), 'Budet er booket. Bryggeloftet begynner på maten 18:05, så den er fersk når budet kommer.');
    });

    test('assigned, not left: Bekreftet and Tilberedes', () {
      expect(live({'state': 'accepted', 'customer_status': 'placed', 'courier_progress': 'assigned', 'dispatch': {'held': false}}).linje(fallback), 'Bryggeloftet har fått bestillingen.');
      expect(live({'state': 'seen', 'customer_status': 'preparing', 'courier_progress': 'assigned', 'dispatch': {'held': false}}).linje(fallback), 'Bryggeloftet lager maten. Et bud er klart til å hente den.');
    });

    test('the courier fell away: the two lines and the chip', () {
      final lager = live({'state': 'seen', 'customer_status': 'preparing', 'courier_progress': 'none', 'dispatch': {'handed_back': true}});
      expect(lager.linje(fallback), 'Bryggeloftet lager maten. Vi finner et nytt bud.');
      expect(lager.matenKlarChip(), isNull);
      final klar = live({'state': 'ready', 'customer_status': 'preparing', 'courier_progress': 'none', 'dispatch': {'handed_back': true}});
      expect(klar.linje(fallback), 'Maten er klar. Vi finner et nytt bud.');
      expect(klar.matenKlarChip(), SporingCopy.dsp_chip_maten_klar);
    });

    test('no courier is on the way before en_route_pickup (D25); en_route_pickup keeps today\'s line', () {
      final klar = live({'state': 'ready', 'customer_status': 'preparing', 'courier_progress': 'assigned', 'dispatch': {'held': false}});
      expect(klar.linje(fallback), 'Maten er klar. Et bud er klart til å hente den.');
      final paaVei = live({'state': 'seen', 'customer_status': 'preparing', 'courier_progress': 'en_route_pickup', 'dispatch': {'held': false}});
      expect(paaVei.linje(fallback), SporingCopy.live_line_to_store('Bryggeloftet'));
    });

    test('without the dispatch block nothing changes', () {
      expect(live({'state': 'seen', 'customer_status': 'preparing', 'courier_progress': 'assigned'}).linje(fallback), fallback);
    });

    test('the live card: booking and booked never say the store has it', () {
      final booking = NtfLiveCard.view(42, {'state': 'booking', 'stage': 0, 'store': 'Bryggeloftet', 'live': true});
      expect(booking['title'], 'Finner bud');
      expect(booking['sub'], 'Vi finner et bud før Bryggeloftet begynner på maten. Det tar som regel noen sekunder.');
      final booked = NtfLiveCard.view(42, {'state': 'booked', 'stage': 0, 'store': 'Bryggeloftet', 'kitchen_start_at': '2026-12-02T17:05:00Z', 'live': true});
      expect(booked['sub'], 'Budet er booket. Bryggeloftet begynner på maten 18:05, så den er fersk når budet kommer.');
    });
  });
}
