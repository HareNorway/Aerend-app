import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/ops/bud_for_kjokken.dart';
import 'package:aerend_customer/data/ops/dispatch_v1.dart';
import 'package:aerend_customer/data/ops/fee_quote.dart';
import 'package:aerend_customer/data/ops/kasse_models.dart';
import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/data/ops/tracking_snapshot.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/networking/ops/ops_kasse_api.dart';
import 'package:aerend_customer/screens/bergen/kasse/kasse_copy.dart';
import 'package:aerend_customer/screens/bergen/kasse/kjop_sekvens.dart';
import 'package:aerend_customer/screens/bergen/kasse/kurv_screen.dart';
import 'package:aerend_customer/screens/bergen/kasse/kasse_sheets.dart' show KasseArkHode, showLeveringSheet;
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/kit/live_aerend.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_live.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_panel.dart' show SpPanel;
import 'package:aerend_customer/screens/bergen/sporing/sporing_screen.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_tid.dart';
import 'package:aerend_customer/screens/common/manageAddress/manage_address_dl.dart';
import 'package:aerend_customer/screens/deliveryService/checkout/checkout_dl.dart';
import 'package:aerend_customer/services/ntf/ntf_live_card.dart';

import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../layout/reduced_motion_harness.dart';

/// Dispatch v1 Step 8 (customer app): the quote and its fallback, Kassen's three gate states, the pay errors (422
/// `DELIVERY_UNAVAILABLE`, 409 `QUOTE_CHANGED`), «Finner bud» → Sporing / the call-off, and Sporing's lines before
/// pickup (CONTRACT-V1 §1, spec v2.2 §15.2, Annex A.1).

// 2026-12-02 17:12Z = 18:12 in Oslo (winter time); the Mac's own zone never enters.
final DateTime _fra = DateTime.utc(2026, 12, 2, 17, 12);
final DateTime _til = DateTime.utc(2026, 12, 2, 17, 22);

Map<String, dynamic> _quoteJson(String status, {int? id = 77, DateTime? fra, DateTime? til, String? reason, DateTime? opensAt}) => {
  'commit_mode': 'courier_first',
  'status': status,
  'window_from': status == 'closed' ? null : (fra ?? _fra).toIso8601String(),
  'window_to': status == 'closed' ? null : (til ?? _til).toIso8601String(),
  'kitchen_start_at': status == 'closed' ? null : _fra.subtract(const Duration(minutes: 20)).toIso8601String(),
  'quote_id': status == 'closed' ? null : id,
  'busy': status == 'later',
  'reason': status == 'closed' ? (reason ?? 'min_couriers') : null,
  'store_opens_at': opensAt?.toIso8601String(),
  'valid_until': _fra.toIso8601String(),
};

class _Kasse extends OpsKasseApi {
  _Kasse({this.gate, this.placeResponses = const [], this.vipps, this.fee});

  /// Egen levering (guide §7.4): the fee engine's quote, so the receipt's delivery row opens the fee sheet.
  final FeeQuoteView? fee;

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
      OrderPreviewPojo(status: 1, storeId: 7, storeName: 'Burger King', deliveryCost: 39, minOrderAmount: 0)..feeQuote = fee;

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
  int cancelStatus = 200;

  @override
  Future<Map<String, dynamic>> tracking(int orderId) async {
    reads++;
    return answers.length > 1 ? answers.removeAt(0) : answers.first;
  }

  @override
  Future<({int status, String? error})> cancelBooking(int orderId) async {
    cancels++;
    return (status: cancelStatus, error: cancelStatus == 409 ? 'TOO_LATE' : null);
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

    test('quote reasons (2026-12-10): the store as the cause, its opening time, the texts', () {
      final kl = DateTime.now().toUtc();
      final stengt = DispatchQuote.fromJson(_quoteJson('closed', reason: 'store_not_live', opensAt: kl))!;
      expect(stengt.storeIsReason, isTrue);
      expect(stengt.storeOpensAt, isNotNull);
      expect(KasseCopy.dsp_stengt_tittel(stengt), 'Stengt nå');
      expect(KasseCopy.dsp_stengt_linje(stengt), 'Åpner ${DispatchTid.klokke(kl)}');
      final iMorgen = DispatchQuote.fromJson(_quoteJson('closed', reason: 'store_not_live', opensAt: kl.add(const Duration(days: 1))))!;
      expect(KasseCopy.dsp_stengt_linje(iMorgen), 'Åpner ${DispatchTid.klokke(kl)} i morgen');
      final pause = DispatchQuote.fromJson(_quoteJson('closed', reason: 'store_not_live'))!;
      expect(KasseCopy.dsp_stengt_linje(pause), 'Butikken tar ikke imot bestillinger nå');
      expect(KasseCopy.dsp_utilgjengelig(pause), 'Butikken tar ikke imot bestillinger nå. Du er ikke belastet.');
      final stenger = DispatchQuote.fromJson(_quoteJson('closed', reason: 'store_closing'))!;
      expect([KasseCopy.dsp_stengt_tittel(stenger), KasseCopy.dsp_stengt_linje(stenger)], ['Butikken stenger snart', 'Den stenger før maten ville vært klar']);
      final bud = DispatchQuote.fromJson(_quoteJson('closed'))!;
      expect(bud.storeIsReason, isFalse);
      expect([KasseCopy.dsp_stengt_tittel(bud), KasseCopy.dsp_stengt_linje(bud), KasseCopy.dsp_utilgjengelig(bud)],
          ['Ingen ledige bud akkurat nå', 'Prøv igjen om litt, eller hent selv.', 'Det siste ledige budet ble opptatt. Du er ikke belastet.']);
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
      // V1-KAS-05: as in the design, inside the time row (its text column) and inside the sheet's head.
      expect(find.descendant(of: find.byKey(const Key('a1_kasse_rad_tid')), matching: find.byKey(const Key('dsp_kasse_travelt'))), findsOneWidget);
      await _openTid(tester);
      expect(find.byKey(const Key('dsp_kasse_ark_merknad')), findsOneWidget);
      expect(find.descendant(of: find.byType(KasseArkHode), matching: find.byKey(const Key('dsp_kasse_ark_merknad'))), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('V1-KAS-07: closed — «Til middag» on top keeps its own title and time tile, not the boat card', (tester) async {
      _frame(tester);
      const slots = [
        KasseSlot(id: 'asap', label: 'Ingen ledige bud akkurat nå', line: 'Prøv igjen om litt, eller hent selv.'),
        KasseSlot(id: 'slot1', label: '19:30', line: 'Budet venter med å hente til det er ferskt'),
        KasseSlot(id: 'slot2', label: '20:30', line: 'Etter Fløibanen har gått for kvelden'),
      ];
      await tester.pumpWidget(_app(Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () => showLeveringSheet(c, slots: slots, pickup: false, onModeChanged: (_) {}, leveringStengt: true),
            child: const Text('aapne'),
          ),
        ),
      )));
      await tester.tap(find.text('aapne'));
      await tester.pumpAndSettle();
      final middag = find.byKey(const Key('a1_kasse_slot_slot1'));
      expect(find.byKey(const Key('a1_kasse_slot_asap')), findsNothing);
      expect(find.descendant(of: middag, matching: find.text(KasseCopy.a1_kasse_lev_middag)), findsOneWidget);
      expect(find.descendant(of: middag, matching: find.text('19:30')), findsOneWidget, reason: 'the time in its tile');
      // V1-KAS-08: the tile's time is white on the dark glass (Mørk), mint once picked — not the light theme's ink.
      Color? farge(String t) => tester.widget<Text>(find.text(t)).style?.color;
      expect(farge('20:30'), Colors.white);
      await tester.tap(find.byKey(const Key('a1_kasse_slot_slot2')));
      await tester.pump();
      expect(farge('20:30'), const Color(0xFF7FF0CB));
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

    testWidgets('quote reasons: a store closed by its hours says «Stengt nå» and when it opens, never the couriers; no «Hent selv»', (tester) async {
      _frame(tester);
      final kl = DateTime.now().toUtc();
      final api = _Kasse(gate: DispatchQuote.fromJson(_quoteJson('closed', reason: 'store_not_live', opensAt: kl)));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      expect(find.text('Ingen ledige bud akkurat nå'), findsNothing);
      expect(find.text('Stengt nå'), findsWidgets);
      expect(find.text('Åpner ${DispatchTid.klokke(kl)}'), findsOneWidget);
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsOneWidget);
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places, isEmpty);
      await _openTid(tester);
      expect(find.text('Åpner ${DispatchTid.klokke(kl)}'), findsWidgets, reason: "the Levering sheet's line names the store too");
      expect(find.text('Ingen ledige bud akkurat nå.'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets("quote reasons: 422 DELIVERY_UNAVAILABLE for a closed store — the store's line, not charged, no «Hent selv»", (tester) async {
      _frame(tester);
      final api = _Kasse(
        gate: DispatchQuote.fromJson(_quoteJson('open')),
        placeResponses: [
          {'status': 0, 'error': 'DELIVERY_UNAVAILABLE', 'http_status': 422, 'quote': _quoteJson('closed', reason: 'store_closing')},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Butikken stenger snart'), findsWidgets);
      expect(find.text('Den stenger før maten ville vært klar. Du er ikke belastet.'), findsOneWidget);
      expect(find.text('Hent selv'), findsNothing);
      expect(find.text('Lukk'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    // Dispatch v3 Step 9 (review K1): a scheduled slot is sold while «Så fort som mulig» is closed (the server takes the
    // scheduled path first) — choosing it pays; only ASAP stays refused.
    testWidgets('closed with a scheduled slot today: choosing it unlocks the slider and places the order at that time', (tester) async {
      _frame(tester);
      final n = DateTime.now().toUtc();
      final fra = DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
      final slot = {'from': fra.toIso8601String(), 'to': fra.add(const Duration(minutes: 30)).toIso8601String()};
      final api = _Kasse(gate: DispatchQuote.fromJson({..._quoteJson('closed'), 'scheduled_slots': [slot]}));
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _openTid(tester);
      await tester.tap(find.byKey(Key('a1_kasse_slot_dsp:${fra.toIso8601String()}')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_bruk_dette')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('dsp_kasse_betal_laast')), findsNothing);
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places, hasLength(1), reason: 'the closed sheet is for «Så fort som mulig» only');
      expect(api.places.single['scheduleDateTime'], isNotNull);
      await tester.pumpWidget(const SizedBox());
    });

    // Review K4: a sold-out scheduled slot never turns into «Så fort som mulig» by itself — the time sheet opens again.
    testWidgets('422 SLOT_TAKEN: the toast and the time sheet again; nothing else is placed', (tester) async {
      _frame(tester);
      final n = DateTime.now().toUtc();
      final fra = DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
      final slot = {'from': fra.toIso8601String(), 'to': fra.add(const Duration(minutes: 30)).toIso8601String()};
      final api = _Kasse(
        gate: DispatchQuote.fromJson({..._quoteJson('open'), 'scheduled_slots': [slot]}),
        placeResponses: [
          {'status': 0, 'error': 'SLOT_TAKEN', 'http_status': 422, 'quote': {..._quoteJson('open'), 'scheduled_slots': []}},
        ],
      );
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
      await _openTid(tester);
      await tester.tap(find.byKey(Key('a1_kasse_slot_dsp:${fra.toIso8601String()}')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_bruk_dette')));
      await tester.pump(const Duration(milliseconds: 600));
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places, hasLength(1));
      expect(api.places.single['scheduleDateTime'], isNotNull);
      expect(find.byKey(const Key('a1_kasse_bruk_dette')), findsOneWidget, reason: 'the customer chooses again');
      expect(find.byKey(Key('a1_kasse_slot_dsp:${fra.toIso8601String()}')), findsNothing, reason: 'the sold-out slot is gone');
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

  // Dispatch v1.1 (design pass, Step 3; customer guide §5): «Finner bud», held and the call-off are Sporing's states.
  group('v1.1 Sporing: the courier phase', () {
    Map<String, dynamic> snap(String fase, {String? badge, String store = 'Bryggeloftet'}) => {
      'v': 2,
      'seq': 1,
      'order_id': 42,
      'server_ms': DateTime.now().millisecondsSinceEpoch,
      ...HjemHarness.dspSpor(fase, badge: badge, store: store),
    };

    Future<void> sporing(WidgetTester tester, Map<String, dynamic> p, {_Customer? api}) async {
      _frame(tester);
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: api ?? _Customer([p]), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump();
    }

    tearDown(() {
      KurvScreen.apneHenting = false;
      KurvScreen.apneToast = null;
    });

    testWidgets('finding: «Finner bud», Ægil\'s line, no «Neste: …» (D10), no MOTTATT, «Avbryt bestillingen»', (tester) async {
      await sporing(tester, snap('finner'));
      expect(find.text('Finner bud'), findsOneWidget);
      expect(find.text('Vi finner et bud før Bryggeloftet begynner på maten. Det tar som regel noen sekunder.'), findsOneWidget);
      expect(find.byKey(const Key('a1_sporing_neste_hint')), findsNothing);
      expect(find.byKey(const Key('sp-kai-mottatt')), findsNothing);
      expect(find.byKey(const Key('dsp_sporing_avbryt')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('held: «Bekreftet», the kitchen start, no MOTTATT yet, «Avbryt bestillingen»', (tester) async {
      await sporing(tester, snap('holdes'));
      expect(find.text('Bekreftet'), findsWidgets);
      expect(find.textContaining('Budet er booket. Bryggeloftet begynner på maten '), findsOneWidget);
      expect(find.byKey(const Key('sp-kai-mottatt')), findsNothing);
      expect(find.byKey(const Key('dsp_sporing_avbryt')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('V1-SPO-17: held, the panel grows by «Avbryt bestillingen» and keeps its last row on the screen', (tester) async {
      await sporing(tester, snap('booked'));
      final uten = tester.getRect(find.byType(SpPanel));
      await sporing(tester, snap('holdes'));
      final med = tester.getRect(find.byType(SpPanel));
      final ring = tester.getRect(find.byKey(const Key('a1_sporing_ring')));
      expect(uten.top - med.top, greaterThan(50), reason: 'booked $uten, held $med');
      expect(ring.bottom, lessThanOrEqualTo(844), reason: 'the call key $ring');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a courier said yes and the store has it: MOTTATT, no «Avbryt bestillingen»', (tester) async {
      await sporing(tester, snap('booked'));
      expect(find.byKey(const Key('sp-kai-mottatt')), findsOneWidget);
      expect(find.byKey(const Key('dsp_sporing_avbryt')), findsNothing);
      expect(find.text('Finner bud'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('called off: «Avlyst», no time block, Ægil\'s line, the card; «Hent selv» opens Kassen in pickup', (tester) async {
      await sporing(tester, snap('ikke'));
      expect(find.text('Avlyst'), findsOneWidget);
      expect(find.text(SporingCopy.a1_sporing_kommer), findsNothing);
      expect(find.text('Vi fant ikke bud. Du er ikke belastet.'), findsOneWidget);
      expect(find.byKey(const Key('dsp_sporing_avlyst_kort')), findsOneWidget);
      expect(find.text('Vi fant ikke bud'), findsOneWidget);
      expect(find.text('Bestillingen er avlyst, og du er ikke belastet.'), findsOneWidget);
      expect(find.byKey(const Key('a1_sporing_neste_hint')), findsNothing);
      await tester.tap(find.byKey(const Key('dsp_sporing_hent_selv')));
      expect(KurvScreen.apneHenting, isTrue);
      expect(KurvScreen.apneToast, isNull, reason: 'the toast is for «Avbryt bestillingen» only');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('«Avbryt bestillingen» posts cancel_booking and goes back to Kassen with the toast', (tester) async {
      final api = _Customer([snap('finner')]);
      await sporing(tester, snap('finner'), api: api);
      String? toast;
      KurvScreen.apneToast = null;
      await tester.tap(find.byKey(const Key('dsp_sporing_avbryt')));
      // The cancel answers in a microtask; Kassen is pushed then (and reads the toast on its first build).
      await tester.runAsync(() async {
        for (var i = 0; i < 20 && toast == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          toast = KurvScreen.apneToast;
        }
      });
      expect(api.cancels, 1);
      expect(toast, 'Bestillingen er avbrutt. Du er ikke belastet.');
      expect(KurvScreen.apneHenting, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('409 TOO_LATE: stays on Sporing', (tester) async {
      final api = _Customer([snap('booked')])..cancelStatus = 409;
      await sporing(tester, snap('holdes'), api: api);
      await tester.tap(find.byKey(const Key('dsp_sporing_avbryt')));
      await tester.pump();
      await tester.pump();
      expect(api.cancels, 1);
      expect(KurvScreen.apneToast, isNull);
      expect(find.byType(SporingScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('«Ordrestatus» = the pill; the payment badge rule in both sheets (guide §6)', (tester) async {
      // A short store name: the test font's 1-em glyphs overflow the quay's sign once the scene has settled.
      await sporing(tester, snap('finner', badge: 'reserved', store: 'Mat'));
      await tester.tap(find.byKey(const Key('a1_sporing_detaljer')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.widget<Text>(find.byKey(const Key('dsp_sporing_ordrestatus'))).data, 'Finner bud');
      await tester.drag(find.byKey(const Key('cus-sporing-detaljer')), const Offset(0, -300));
      await tester.pump();
      expect(find.byKey(const Key('dsp_sporing_betalt_merke')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('dsp_sporing_betalt_merke')), matching: find.text('Reservert')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await sporing(tester, snap('ikke', badge: 'not_charged', store: 'Mat'));
      await tester.tap(find.byKey(const Key('a1_sporing_sammendrag')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.descendant(of: find.byKey(const Key('dsp_sporing_betalt_sammendrag')), matching: find.text('Ikke belastet')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the live button: «Finner bud» «0/4» while finding, «Bekreftet» «1/4» held', (tester) async {
      _frame(tester);
      // The test font's glyphs are 1 em wide: half-size text keeps the pill's rows inside it.
      Widget pille(HjemLiveData d) => _app(MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(.5)), child: Scaffold(body: Center(child: HjemLiveAerend(key: UniqueKey(), data: d, onTap: (_) {})))));
      await tester.pumpWidget(pille(const HjemLiveData(stadie: 0, restSek: 1500, fase: BudFase.finner)));
      await tester.pump();
      expect(find.text('FINNER BUD'), findsOneWidget);
      expect(find.text('0/4'), findsOneWidget);
      await tester.pumpWidget(pille(const HjemLiveData(stadie: 0, restSek: 1500, fase: BudFase.holdes)));
      await tester.pump();
      expect(find.text('BEKREFTET'), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('delivered: the pill turns «Levert!» with the ✓ and the ✕; the ✕ closes it for good, the pill still opens Sporing', (tester) async {
      _frame(tester);
      addTearDown(() {
        hjemLiveOrdre.value = null;
        liveLukket.clear();
      });
      // On its way (3/4), as the phone showed after Sporing closed.
      hjemLiveOrdre.value = (orderId: 801, data: const HjemLiveData(stadie: 2, restSek: 300));
      liveFraSporing(801, OpsTracking.fromJson({'order_id': 801, 'mode': 'delivery', 'state': 'delivered', 'stage': 3}));
      expect(hjemLiveOrdre.value!.data.stadie, 3);
      // Another order's tracking never touches the pill.
      liveFraSporing(999, OpsTracking.fromJson({'order_id': 999, 'mode': 'delivery', 'state': 'cancelled', 'stage': 0}));
      expect(hjemLiveOrdre.value!.orderId, 801);

      var apnet = 0, lukket = 0;
      await tester.pumpWidget(_app(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(.5)),
        child: Scaffold(body: Center(child: HjemLiveAerend(data: hjemLiveOrdre.value!.data, onTap: (_) => apnet++, onLukk: () => lukket++))),
      )));
      await tester.pump();
      // Finished: the badge is the ✓ (design), the time row «Levert!».
      expect(find.text('✓'), findsOneWidget);
      expect(find.text('Levert!'), findsOneWidget);
      await tester.tap(find.byKey(const Key('live-lukk')));
      expect((lukket, apnet), (1, 0), reason: 'the ✕ closes, it does not open Sporing');
      await tester.tap(find.text('Levert!'));
      expect(apnet, 1, reason: 'the rest of the pill still opens Sporing');
      await tester.pumpWidget(const SizedBox());

      // Closed: a later tracking for that order does not bring the pill back.
      liveLukket.add(801);
      liveFraSporing(801, OpsTracking.fromJson({'order_id': 801, 'mode': 'delivery', 'state': 'delivered', 'stage': 3}));
      expect(hjemLiveOrdre.value, isNull);
    });

    testWidgets('V1-HJ-07: a late order\'s pill stops at «00:45 snart!», never «00:00»', (tester) async {
      _frame(tester);
      Widget pille(HjemLiveData d) => _app(MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(.5)), child: Scaffold(body: Center(child: HjemLiveAerend(key: UniqueKey(), data: d, onTap: (_) {})))));
      await tester.pumpWidget(pille(const HjemLiveData(stadie: 1, restSek: 0)));
      await tester.pump();
      expect(find.text('00:00'), findsNothing);
      expect(find.text('00:45'), findsOneWidget);
      expect(find.text('snart!'), findsOneWidget);
      await tester.pumpWidget(pille(const HjemLiveData(stadie: 1, restSek: 600)));
      await tester.pump();
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('til døra'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Betalt hands every order to Sporing (no screen of its own for «Finner bud»)', (tester) async {
      _frame(tester);
      final api = _Customer([_booking()]);
      await tester.pumpWidget(_app(KjopBekreftetScreen(orderId: 42, sum: 200, customerApi: api)));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.byKey(const Key('dsp_finner_bud')), findsNothing);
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

    // Dispatch v1.1 (guide §7, DP-6): finding — «Finner bud» / «Vi finner et bud til bestillingen», progress 0; held —
    // «Bestilling bekreftet» / «{butikk} begynner på maten {kl}». Neither says the store has it.
    test('the live card: finding and held never say the store has it', () {
      final booking = NtfLiveCard.view(42, {'state': 'booking', 'stage': 0, 'store': 'Bryggeloftet', 'live': true});
      expect(booking['title'], 'Finner bud');
      expect(booking['sub'], 'Vi finner et bud til bestillingen');
      expect(booking['progress'], 0.0);
      final kl = DateTime.now().add(const Duration(minutes: 10));
      final booked = NtfLiveCard.view(42, {'state': 'booked', 'stage': 0, 'store': 'Bryggeloftet', 'kitchen_start_at': kl.toUtc().toIso8601String(), 'live': true});
      expect(booked['title'], 'Bestilling bekreftet');
      expect(booked['sub'], 'Bryggeloftet begynner på maten ${DispatchTid.klokke(kl)}');
      final utenKl = NtfLiveCard.view(42, {'state': 'booked', 'stage': 0, 'store': 'Bryggeloftet', 'live': true});
      expect(utenKl['sub'], 'Budet er booket.');
      for (final v in [booking, booked, utenKl]) {
        expect('${v['sub']}', isNot(contains('har fått bestillingen')));
      }
    });
  });

  // Partner Self-Delivery v2.1 §9 and §12.1: the store delivers.
  group('own delivery (pd.actor_at_quote)', () {
    Map<String, dynamic> egen({String? mode, String status = 'open', String? reason, String actor = 'partner', String? later = 'partner', int? id = 91, DateTime? fra, DateTime? til}) => {
      ..._quoteJson(status, id: id, fra: fra, til: til, reason: reason),
      'commit_mode': mode,
      'courier_delivered': actor != 'partner',
      'kitchen_start_at': null,
      'delivery_actor': actor,
      'actor_reason': 'default',
      'scheduled_actor': later,
      'scheduled_slots': null,
    };
    Future<void> kasse(WidgetTester tester, _Kasse api) async {
      _frame(tester);
      await _last(tester, KurvScreen(embedded: false, api: api, customerApi: _Customer([_booking()])));
    }

    test('the quote: a window in both orders of things; without the two fields nothing changes', () {
      for (final m in [null, 'courier_first']) {
        final q = DispatchQuote.fromJson(egen(mode: m))!;
        expect([q.isOwn, q.scheduledOwn, q.hasWindow, q.vindu, q.quoteId], [true, true, true, '18:12–18:22', 91]);
        expect(BudForKjokken.portenGjelder(henting: false, quote: q), isFalse, reason: 'no gate, no «Finner bud»');
      }
      final foer = DispatchQuote.fromJson({..._quoteJson('open'), 'commit_mode': null})!;
      expect([foer.hasActor, foer.isOwn, foer.scheduledOwn, foer.hasWindow], [false, false, false, false]);
      final ute = DispatchQuote.fromJson(egen(status: 'closed', reason: 'outside_radius'))!;
      expect([ute.isClosed, ute.outsideRadius, ute.storeIsReason], [true, true, false]);
    });

    testWidgets('«Hos deg …» with «Leveres av {butikk}», the texts say «sjåføren», the tip goes to the store', (tester) async {
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen())));
      expect(find.text(KasseCopy.dsp_hos_deg('18:12–18:22')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('a1_kasse_rad_tid')), matching: find.text('Leveres av Burger King')), findsOneWidget);
      expect(find.text('Beskjed til sjåføren', skipOffstage: false), findsOneWidget);
      expect(find.text('Gi litt ekstra til Burger King?', skipOffstage: false), findsOneWidget);
      expect(find.text('Alt går uavkortet til Burger King.', skipOffstage: false), findsOneWidget);
      expect(find.textContaining(RegExp('[Bb]udet'), skipOffstage: false), findsNothing);
      await _openTid(tester);
      expect(find.text('Burger King leverer på døra.'), findsOneWidget);
      expect(find.byKey(const Key('a1_kasse_slot_slot1')), findsOneWidget);
      expect(find.byKey(const Key('a1_kasse_slot_slot2')), findsOneWidget);
      expect(find.textContaining('Maten lages så den er fersk til '), findsOneWidget);
      await tester.tap(find.byKey(const Key('a1_kasse_ark_henting')));
      await tester.pump();
      expect(find.text(KasseCopy.a1_kasse_lev_sub_hent), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    // Guide §7.4: the fee sheet names the store when it delivers; the fee and its lines are the quoted ones either way.
    testWidgets('the fee sheet says «Leveres av {butikk}» when the store delivers, and nothing of it for a courier', (tester) async {
      FeeQuoteView fee() => FeeQuoteView(
        quoteId: 'fq_a',
        totalOre: 3900,
        flex: false,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
        lines: const [FeeLine(key: 'base', label: 'Grunnpris', amountOre: 3900, detail: 'inkl. 2,0 km')],
      );
      final Finder linje = find.text('Leveres av Burger King', skipOffstage: false);
      Future<void> aapne() async {
        await tester.dragUntilVisible(find.byKey(const Key('a1_kasse_frakt')), find.byType(ListView).first, const Offset(0, -200));
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pump();
        await tester.tap(find.byKey(const Key('a1_kasse_frakt')));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byKey(const Key('fee_breakdown_sheet')), findsOneWidget);
        expect(find.text('Grunnpris'), findsOneWidget);
      }

      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen()), fee: fee()));
      final int paaRaden = linje.evaluate().length;
      await aapne();
      expect(linje.evaluate().length, paaRaden + 1, reason: 'the sheet says it too');
      await tester.pumpWidget(const SizedBox());
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen(actor: 'aerend_courier', later: 'aerend_courier')), fee: fee()));
      await aapne();
      expect(find.textContaining('Leveres av', skipOffstage: false), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the pay call names the quote; 409 opens «Tiden er oppdatert» and pays with the new one', (tester) async {
      final api = _Kasse(
        gate: DispatchQuote.fromJson(egen()),
        placeResponses: [
          {'status': 0, 'error': 'QUOTE_CHANGED', 'http_status': 409, 'quote': egen(id: 92, fra: _fra.add(const Duration(minutes: 10)), til: _til.add(const Duration(minutes: 10)))},
          {'status': 0, 'message': 'stop here'},
        ],
      );
      await kasse(tester, api);
      await _dragToPay(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Tiden er oppdatert'), findsOneWidget);
      await tester.tap(find.text(KasseCopy.dsp_bekreft));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.places.map((p) => p['dispatchQuoteId']).toList(), [91, 92]);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a time for later: sent as chosen, without the quote, and it stays the time that was picked', (tester) async {
      final api = _Kasse(gate: DispatchQuote.fromJson(egen(mode: 'courier_first')));
      await kasse(tester, api);
      await _openTid(tester);
      await tester.tap(find.byKey(const Key('a1_kasse_slot_slot1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_bruk_dette')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Leveres av Burger King'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pump();
      await _dragToPay(tester);
      expect(api.places.single['scheduleDateTime'], isNotNull);
      expect(api.places.single['dispatchQuoteId'], isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a courier now, the store by default: «budet» for now, the store for later', (tester) async {
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen(mode: 'courier_first', actor: 'aerend_courier'))));
      expect(find.text('Leveres av Burger King'), findsNothing);
      expect(find.text('Beskjed til budet', skipOffstage: false), findsOneWidget);
      await _openTid(tester);
      expect(find.text(KasseCopy.a1_kasse_lev_sub_lev), findsOneWidget);
      await tester.tap(find.byKey(const Key('a1_kasse_slot_slot1')));
      await tester.pump();
      expect(find.text('Burger King leverer på døra.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the store now, couriers by default (courier first, no slots sold): only «Så fort som mulig»', (tester) async {
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen(mode: 'courier_first', later: 'aerend_courier'))));
      expect(find.text('Leveres av Burger King'), findsOneWidget);
      await _openTid(tester);
      expect(find.byKey(const Key('a1_kasse_slot_asap')), findsOneWidget);
      expect(find.byKey(const Key('a1_kasse_slot_slot1')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    // Review EL-R: the sheet's delivery list is built while Kassen is on «Henting» too; the store still delivers it.
    testWidgets('the time sheet opened from «Henting»: the delivery tab says the store makes the food fresh, not that a courier waits', (tester) async {
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen())));
      await tester.tap(find.byKey(const Key('a1_kasse_henting')));
      await tester.pump(const Duration(milliseconds: 600));
      await _openTid(tester);
      await tester.tap(find.byKey(const Key('a1_kasse_ark_levering')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Burger King leverer på døra.'), findsOneWidget);
      expect(find.textContaining('Maten lages så den er fersk til '), findsOneWidget);
      expect(find.text(KasseCopy.a1_kasse_lev_middag_line), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    // Review EL-R (spec Example 1, row 6): no courier now, but the store delivers a time for later.
    testWidgets('couriers closed now, the store delivers later: a chosen time says «Leveres av {butikk}»', (tester) async {
      await kasse(tester, _Kasse(gate: DispatchQuote.fromJson(egen(mode: 'courier_first', status: 'closed', reason: 'no_couriers', actor: 'aerend_courier'))));
      expect(find.text('Leveres av Burger King'), findsNothing, reason: 'as soon as possible is a courier, and closed');
      await _openTid(tester);
      await tester.tap(find.byKey(const Key('a1_kasse_slot_slot1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('a1_kasse_bruk_dette')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.descendant(of: find.byKey(const Key('a1_kasse_rad_tid')), matching: find.text('Leveres av Burger King')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('outside the radius: said before paying, nothing is placed', (tester) async {
      final api = _Kasse(gate: DispatchQuote.fromJson(egen(status: 'closed', reason: 'outside_radius')));
      await kasse(tester, api);
      expect(find.text(KasseCopy.a1_kasse_utenfor), findsOneWidget);
      await _dragToPay(tester);
      expect(api.places, isEmpty);
      expect(find.text(KasseCopy.a1_kasse_velg_henting), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('tracking after a request: the courier variant, said once for the order', (tester) async {
      _frame(tester);
      final p = {'order_id': 42, 'state': 'ready', 'stage': 1, 'mode': 'delivery', 'delivery_actor': 'aerend_courier', 'actor_reason': 'store_request', 'delivered_by_label': 'Bud', 'store': {'name': 'Bryggeloftet'}};
      expect(OpsTracking.fromJson(p).budTokOver, isTrue);
      expect(OpsTracking.fromJson({...p, 'actor_reason': 'default'}).budTokOver, isFalse);
      expect(OpsTracking.fromJson({...p, 'delivery_actor': 'partner', 'actor_reason': 'mode'}).egenButikk, 'Bryggeloftet');
      expect(OpsTracking.fromJson({...p, 'delivery_actor': 'partner', 'actor_reason': null}).egenButikk, isNull);
      prefSetBool('pd_bud_tar_over_42', false);
      for (final ganger in [1, 0]) {
        await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: _Customer([p]), poll: false, showMap: false)));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Et Ærend-bud leverer bestillingen'), findsNWidgets(ganger));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
      }
    });

    // Design guide §7.6: Ægil's line becomes the same sentence, and it stays until På vei.
    testWidgets('tracking after a request: Ægil says «Et Ærend-bud leverer bestillingen.» until På vei', (tester) async {
      _frame(tester);
      prefSetBool('pd_bud_tar_over_42', true);
      final p = {'order_id': 42, 'state': 'accepted', 'stage': 1, 'stage_label': 'Tilberedes', 'mode': 'delivery', 'delivery_actor': 'aerend_courier', 'actor_reason': 'store_request', 'delivered_by_label': 'Bud', 'store': {'name': 'Bryggeloftet'}};
      for (final (q, funn) in [
        (p, findsWidgets),
        ({...p, 'state': 'ready', 'stage_label': 'Klar · budet henter'}, findsWidgets),
        ({...p, 'state': 'picked_up', 'stage': 2, 'stage_label': 'På vei'}, findsNothing),
        ({...p, 'actor_reason': 'default'}, findsNothing),
      ]) {
        await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: _Customer([q]), preloaded: OpsTracking.fromJson(q), poll: false, showMap: false)));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Et Ærend-bud leverer bestillingen.'), funn, reason: '${q['state']} ${q['actor_reason']}');
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
      }
    });

    // v2.1 §8.3: the store's minutes at «Kjør» do not replace the promise; a time that ends after it is «Ny tid».
    testWidgets('tracking of an own delivery on its way: «Ny tid» only when the store\'s time ends after the promise', (tester) async {
      _frame(tester);
      final naa = DateTime.now();
      final p = {
        'order_id': 42, 'state': 'picked_up', 'stage': 2, 'stage_label': 'På vei', 'mode': 'delivery', 'delivery_actor': 'partner', 'actor_reason': 'default',
        'delivered_by_label': 'Bryggeloftet', 'store': {'name': 'Bryggeloftet'},
        'promised_start': naa.add(const Duration(minutes: 40)).toIso8601String(), 'promised_end': naa.add(const Duration(minutes: 45)).toIso8601String(),
      };
      expect(OpsTracking.fromJson({...p, 'new_time': true}).butikkNyTid, isTrue);
      expect(OpsTracking.fromJson(p).butikkNyTid, isFalse);
      expect(OpsTracking.fromJson({...p, 'new_time': true, 'delivery_actor': 'aerend_courier'}).butikkNyTid, isFalse);
      for (final (senere, funn) in [(true, findsOneWidget), (false, findsNothing)]) {
        final q = {...p, 'new_time': senere};
        await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 42, api: _Customer([q]), preloaded: OpsTracking.fromJson(q), poll: false, showMap: false)));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(const Key('dsp-sp-ny-tid')), funn);
        expect(find.text('Ny tid'), funn);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
