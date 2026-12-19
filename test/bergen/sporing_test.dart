import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aerend_customer/screens/bergen/lopet/lopet_copy.dart';
import 'package:aerend_customer/screens/bergen/kit/ae_mynt.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/tracking_models.dart';
import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/bergen_routes_agil1.dart';
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/screens/bergen/sporing/hjelp_sheet.dart';
import 'package:aerend_customer/screens/bergen/sporing/leveringskode_card.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_copy.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_panel.dart';
import 'package:aerend_customer/screens/bergen/sporing/sporing_screen.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_bilder.dart';
import 'package:aerend_customer/screens/bergen/sporing/live/sp_live_kart.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../layout/reduced_motion_harness.dart';

/// AGIL-1 v2 Phase 6: stage rendering for every state × actor × mode from
/// server-provided payloads (the app never maps states), the partner
/// variant (no courier widget, no marker, store contact), Finner bud, the
/// Hjelp states, Levert, and the retired tracking widgets' assertions ported
/// to LeveringskodeCard / BudIdentitetPill.
class _FakeApi extends OpsCustomerApi {
  _FakeApi({
    this.payload,
    this.points,
    this.ledger,
    this.contactResult,
    this.problemResult,
    this.referralJson,
  });

  Map<String, dynamic>? payload;
  final Map<String, dynamic>? points;
  final Map<String, dynamic>? ledger;
  final Map<String, dynamic>? contactResult;
  final Map<String, dynamic>? problemResult;
  final Map<String, dynamic>? referralJson;
  final List<Map<String, dynamic>> contacts = [];
  final List<Map<String, dynamic>> problems = [];

  /// Live Tracking Step 18: «Jeg kommer ned» answers this status (and its keys are kept).
  int comingDownStatus = 200;
  final List<String> comingDownKeys = [];

  @override
  Future<({int status, Map<String, dynamic>? json})> comingDown(int orderId, String idempotencyKey) async {
    comingDownKeys.add(idempotencyKey);
    return (
      status: comingDownStatus,
      json: comingDownStatus == 200
          ? <String, dynamic>{'ok': true, 'customer_reply': {'kind': 'coming_down', 'at': DateTime.now().toUtc().toIso8601String()}, 'seq': 10}
          : <String, dynamic>{'ok': false, 'error': 'NOT_AT_DOOR'},
    );
  }

  @override
  Future<Map<String, dynamic>> tracking(int orderId) async {
    final p = payload;
    if (p == null) throw StateError('offline');
    return p;
  }

  @override
  Future<Map<String, dynamic>?> pointsMe() async => points;
  @override
  Future<Map<String, dynamic>?> pointsForOrder(int orderId) async => ledger;
  @override
  Future<Map<String, dynamic>?> referral() async => referralJson;
  @override
  Future<Map<String, dynamic>?> contact(
    int orderId, {
    required String kind,
    String? message,
  }) async {
    contacts.add({'kind': kind, 'message': message});
    return contactResult;
  }

  @override
  Future<Map<String, dynamic>?> problem(
    int orderId, {
    required String kind,
    String? words,
    List<String>? items,
  }) async {
    problems.add({'kind': kind, 'words': words, 'items': items});
    return problemResult;
  }
}

/// The order's thread (`GET api/customer/orders/{id}/messages`) as the server holds it.
class _FakeCus extends CusApi {
  _FakeCus([this.server = const []]);

  List<CusMelding> server;
  int hentet = 0;

  @override
  Future<List<CusMelding>> meldinger(int orderId) async {
    hentet++;
    return server;
  }
}

/// A §5.1 payload as the server would send it for the given state.
Map<String, dynamic> payload({
  required String state,
  required int stage,
  required String label,
  String mode = 'delivery',
  String actor = 'aerend_courier',
  bool findingCourier = false,
  bool withCourier = true,
  Map<String, dynamic>? livePosition,
  Map<String, dynamic>? code,
  bool unseen = false,
  String? deliveredAt,
  Map<String, dynamic>? game,
}) {
  final partner = actor == 'partner';
  return {
    'order_id': '4471',
    'code': 'Æ-42K',
    'mode': mode,
    'state': state,
    'stage': stage,
    'stage_label': label,
    'promised_start': '2026-09-25T18:12:00+02:00',
    'promised_end': '2026-09-25T18:22:00+02:00',
    'adjusted_by_minutes': 0,
    'delivery_actor': actor,
    'delivered_by_label': partner ? 'Sandviken Bakeri' : 'Bud',
    'finding_courier': findingCourier,
    'courier': partner || !withCourier
        ? null
        : {
            'id': 19,
            'first_name': 'Jonas',
            'avatar_url': null,
            'verified': true,
            'vehicle': 'sykkel',
          },
    'store': {
      'id': 45,
      'name': 'Sandviken Bakeri',
      'address': 'Bryggen 7',
      'lat': 60.39,
      'lng': 5.32,
    },
    'contact': {
      'call_target': partner || stage < 2 ? 'store' : 'courier',
      'message_target': partner || stage < 2 ? 'store' : 'courier',
    },
    'delivery_code': code,
    'live_position': livePosition,
    'unseen_by_store': unseen,
    'policy_version': 12,
    'events_since': 4471,
    'delivery_address': 'Nygårdsgaten 5',
    if (deliveredAt != null) 'delivered_at': deliveredAt,
    if (game != null) 'game': game,
  };
}

/// V2-SPO-01: the order is not there (the server's 404).
class _Borte extends _FakeApi {
  @override
  Future<Map<String, dynamic>> tracking(int orderId) async => throw 'GET tracking: 404';
}

Widget _app(Widget child) => MaterialApp(home: child);

void _frame(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pumpSporing(
  WidgetTester tester,
  Map<String, dynamic> p, {
  _FakeApi? api,
}) async {
  _frame(tester);
  await tester.pumpWidget(
    _app(
      SporingScreen(
        key: UniqueKey(),
        orderId: 4471,
        api: api ?? _FakeApi(payload: p),
        preloaded: OpsTracking.fromJson(p),
        poll: false,
        showMap: false,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() async {
    await bootstrapGlobals();
    OpsCustomerApi.networkEnabled = false;
  });
  tearDownAll(() => OpsCustomerApi.networkEnabled = true);

  test(
    'the Phase 6 routes are in the agil-1 map, hjelp resolves with an id',
    () {
      expect(
        bergenRoutesAgil1().keys,
        containsAll([
          '/bergen/sporing',
          '/bergen/sporing/hjelp',
          '/bergen/levert',
          '/bergen/kundeservice',
        ]),
      );
    },
  );

  group(
    'stage rendering — 8 states × 2 actors × 2 modes, from the payload',
    () {
      const courierDelivery = {
        'placed': (0, 'Bekreftet'),
        'accepted': (1, 'Tilberedes'),
        'seen': (1, 'Tilberedes'),
        'ready': (1, 'Tilberedes'),
        'picked_up': (2, 'På vei'),
        'arrived_customer': (2, 'På vei'),
        'delivered': (3, 'Levert'),
        'cancelled': (0, 'Avbestilt'),
      };
      const partnerDelivery = {
        'placed': (0, 'Bekreftet'),
        'accepted': (0, 'Bekreftet'),
        'seen': (0, 'Bekreftet'),
        'ready': (1, 'Tilberedes'),
        'picked_up': (2, 'På vei'),
        'arrived_customer': (2, 'På vei'),
        'delivered': (3, 'Levert'),
        'cancelled': (0, 'Avbestilt'),
      };
      const pickup = {
        'placed': (0, 'Bekreftet'),
        'accepted': (1, 'Tilberedes'),
        'seen': (1, 'Tilberedes'),
        'ready': (2, 'Klar for henting'),
        'picked_up': (3, 'Hentet'),
        'arrived_customer': (3, 'Hentet'),
        'delivered': (3, 'Hentet'),
        'cancelled': (0, 'Avbestilt'),
      };

      for (final (actor, mode, table) in [
        ('aerend_courier', 'delivery', courierDelivery),
        ('partner', 'delivery', partnerDelivery),
        ('aerend_courier', 'pickup', pickup),
        ('partner', 'pickup', pickup),
      ]) {
        for (final entry in table.entries) {
          testWidgets('$actor · $mode · ${entry.key}', (tester) async {
            final (stage, label) = entry.value;
            await _pumpSporing(
              tester,
              payload(
                state: entry.key,
                stage: stage,
                label: label,
                mode: mode,
                actor: actor,
                deliveredAt: entry.key == 'delivered'
                    ? '2026-09-25T18:11:00+02:00'
                    : null,
              ),
            );
            expect(find.byKey(const Key('a1_sporing_stepper')), findsOneWidget);
            final top = tester
                .widget<Text>(find.byKey(const Key('a1_sporing_topline')))
                .data!;
            expect(top, entry.key == 'cancelled' ? SporingCopy.a1_sporing_avbestilt : label);
            final cardKey = switch (stage) {
              0 => 'a1_sporing_kort_bekreftet',
              // A ready delivery order shows the counter with the bag, not the kitchen.
              1 => entry.key == 'ready' && mode == 'delivery' ? 'a1_sporing_kort_klar' : 'a1_sporing_kort_tilberedes',
              2 =>
                mode == 'pickup'
                    ? 'a1_sporing_kort_hentklar'
                    : 'a1_sporing_kort_paavei',
              // 03 test pass (CUS-A22): a pickup order ends at the counter.
              _ => mode == 'pickup' ? 'a1_sporing_kort_hentet' : 'a1_sporing_kort_levert',
            };
            expect(
              find.byKey(Key(cardKey)),
              findsOneWidget,
              reason: 'stage $stage card',
            );
            if (actor == 'partner' && mode == 'delivery') {
              expect(
                find.byKey(const Key('a1_sporing_leveres_av')),
                findsOneWidget,
              );
              expect(
                find.text('Jonas'),
                findsNothing,
                reason: 'spec §5: no courier identity',
              );
              expect(
                find.byKey(const Key('a1_sporing_live_marker')),
                findsNothing,
                reason: 'no live map for partner',
              );
            }
            // A delivered courier order marks the onboarding's «first delivery» (OnbStatus.merkLevert), whose server
            // sync waits 600 ms to gather changes: let it run before the tree goes (it was the «Timer is still pending»
            // failure on «aerend_courier · delivery · delivered»).
            await tester.pump(const Duration(seconds: 1));
          });
        }
      }
    },
  );

  testWidgets(
    'Finner bud replaces the top line and the Ægil hint, never for partner',
    (tester) async {
      await _pumpSporing(
        tester,
        payload(
          state: 'accepted',
          stage: 1,
          label: 'Tilberedes',
          findingCourier: true,
          withCourier: false,
        ),
      );
      expect(
        find.text(SporingCopy.order_status_finding_courier),
        findsOneWidget,
      );
      expect(find.text(SporingCopy.a1_sporing_finner_bud_hint), findsOneWidget);
    },
  );

  testWidgets(
    'På vei shows the live marker only with a position, bike from the courier',
    (tester) async {
      await _pumpSporing(
        tester,
        payload(
          state: 'picked_up',
          stage: 2,
          label: 'På vei',
          livePosition: {'lat': 60.39, 'lng': 5.32},
        ),
      );
      expect(find.byKey(const Key('a1_sporing_live_marker')), findsOneWidget);
      expect(find.byKey(const Key('a1_sporing_kort_paavei')), findsOneWidget);
      expect(find.byKey(const Key('a1_sporing_bud_pill')), findsOneWidget);
      expect(
        find.byKey(const Key('a1_sporing_bud_verifisert')),
        findsOneWidget,
      );

      await _pumpSporing(
        tester,
        payload(state: 'picked_up', stage: 2, label: 'På vei'),
      );
      expect(find.byKey(const Key('a1_sporing_ingen_marker')), findsOneWidget);
    },
  );

  testWidgets(
    'a partner delivery shows the store icon in the identity pill and the store as contact',
    (tester) async {
      await _pumpSporing(
        tester,
        payload(
          state: 'picked_up',
          stage: 2,
          label: 'På vei',
          actor: 'partner',
        ),
      );
      expect(
        find.byKey(const Key('a1_sporing_bud_store_icon')),
        findsOneWidget,
      );
      expect(find.text('Jonas'), findsNothing);
    },
  );

  testWidgets(
    'Valg som venter shows when the store has not seen the order; Vent posts wait; Avbestill cancels',
    (tester) async {
      final api = _FakeApi(
        payload: payload(
          state: 'accepted',
          stage: 0,
          label: 'Bekreftet',
          actor: 'partner',
          unseen: true,
        ),
        problemResult: {'kind': 'wait'},
      );
      await _pumpSporing(
        tester,
        payload(
          state: 'accepted',
          stage: 0,
          label: 'Bekreftet',
          actor: 'partner',
          unseen: true,
        ),
        api: api,
      );
      expect(find.byKey(const Key('a1_sporing_valg')), findsOneWidget);
      await tester.tap(find.byKey(const Key('a1_sporing_valg_vent')), warnIfMissed: false);
      await tester.pump();
      await tester.pump();
      expect(api.problems.first['kind'], 'wait');
      expect(find.byKey(const Key('a1_sporing_valg')), findsNothing);
    },
  );

  testWidgets(
    'the delivery code card (21 Oct): the QR of qr_url, «Bare PIN» remembered per order, PIN only offline',
    (tester) async {
      _frame(tester);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await initSharedPreferences();
      final t = OpsTracking.fromJson(payload(state: 'arrived_customer', stage: 3, label: 'Fremme'));
      const code = OpsDeliveryCode(
        pin: '4821',
        reason: 'value',
        reasonCopyKey: 'a1_sporing_kode_reason_value',
        qrPayload: 'aerend:code:abc',
        qrUrl: 'https://aerend.no/k/42K-4821',
      );
      Finder iPin(String d) => find.descendant(of: find.byKey(const Key('ops-delivery-code-pin')), matching: find.text(d));

      await tester.pumpWidget(_app(Scaffold(body: LeveringskodeCard(code: code, tracking: t))));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('ops-delivery-code-card')), findsOneWidget);
      expect(find.byKey(const Key('ops-delivery-code-qr')), findsOneWidget);
      expect(find.text(SporingCopy.a1_sporing_vis_budet), findsOneWidget);
      expect(find.byKey(const Key('cus-kode-qr-linje')), findsOneWidget);

      await tester.tap(find.byKey(const Key('cus-kode-bare-pin')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('ops-delivery-code-qr')), findsNothing);
      for (final d in ['4', '8', '2', '1']) {
        expect(iPin(d), findsOneWidget);
      }
      expect(prefGetString(LeveringskodeCard.prefVis(t.orderId)), 'pin', reason: 'remembered for this order');

      // A fresh card for the same order opens on the PIN.
      await tester.pumpWidget(_app(Scaffold(body: LeveringskodeCard(key: UniqueKey(), code: code, tracking: t))));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('ops-delivery-code-qr')), findsNothing);
      expect(find.byKey(const Key('cus-kode-vis-qr')), findsOneWidget);

      // Offline: the PIN alone, no switch, «Uten nett».
      await tester.pumpWidget(_app(Scaffold(body: LeveringskodeCard(key: UniqueKey(), code: code, tracking: t, offline: true))));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('ops-delivery-code-qr')), findsNothing);
      expect(find.byKey(const Key('cus-kode-vis-qr')), findsNothing);
      expect(find.text(CusKodeCopy.cus_kode_uten_nett(t.courier!.firstName)), findsOneWidget);

      // No QR URL (flag off): the PIN only.
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: LeveringskodeCard(key: UniqueKey(), code: const OpsDeliveryCode(pin: '1111', reasonCopyKey: 'x')),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('ops-delivery-code-qr')), findsNothing, reason: 'no QR without qr_url');
    },
  );

  test('the QR is version 3 (29 × 29) of the URL', () {
    final m = LeveringskodeCard.moduler('https://aerend.no/k/42K-4821');
    expect(m.length, 29);
    expect(m.every((r) => r.length == 29), isTrue);
  });

  testWidgets(
    'the identity pill: name, verification, vehicle; unverified omits the badge',
    (tester) async {
      _frame(tester);
      final t = OpsTracking.fromJson(
        payload(state: 'picked_up', stage: 2, label: 'På vei'),
      );
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: BudIdentitetPill(key: UniqueKey(), tracking: t),
          ),
        ),
      );
      expect(find.textContaining('Jonas'), findsOneWidget);
      expect(
        find.byKey(const Key('a1_sporing_bud_verifisert')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('a1_sporing_bud_kjoretoy')), findsOneWidget);

      final p = payload(state: 'picked_up', stage: 2, label: 'På vei');
      (p['courier'] as Map)['verified'] = false;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: BudIdentitetPill(
              key: UniqueKey(),
              tracking: OpsTracking.fromJson(p),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('a1_sporing_bud_verifisert')), findsNothing);
    },
  );

  group('Hjelp', () {
    testWidgets(
      'main → melding sends through ops.customer.contact; dør and mangler post problems',
      (tester) async {
        _frame(tester);
        final api = _FakeApi(
          contactResult: {'kind': 'message', 'target': 'courier'},
          problemResult: {'kind': 'door'},
        );
        final t = OpsTracking.fromJson(
          payload(state: 'arrived_customer', stage: 2, label: 'På vei'),
        );
        await tester.pumpWidget(
          _app(
            HjelpScreen(
              key: UniqueKey(),
              orderId: 4471,
              tracking: t,
              api: api,
              items: const ['Pizza', 'Cola'],
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('a1_sporing_hjelp_main')), findsOneWidget);
        expect(find.textContaining('Jonas'), findsWidgets, reason: 'the courier card');

        await tester.tap(find.byKey(const Key('a1_sporing_hjelp_melding')));
        await tester.pumpAndSettle();
        // V1-SPO-08: the chat is headed with the courier's name (2 Dec design), not «Melding til bud».
        expect(find.text('Jonas'), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_hjelp_melding(SporingCopy.a1_sporing_bud)), findsNothing);
        // V1-SPO-09: no theme outline inside the pill.
        final felt = tester.widget<TextField>(find.byKey(const Key('a1_sporing_meld_felt')));
        expect(felt.decoration?.enabledBorder, InputBorder.none);
        expect(felt.decoration?.focusedBorder, InputBorder.none);
        await tester.enterText(
          find.byKey(const Key('a1_sporing_meld_felt')),
          'Ring på',
        );
        await tester.tap(find.byKey(const Key('a1_sporing_meld_send')));
        await tester.pump();
        await tester.pump();
        expect(api.contacts.single['kind'], 'message');
        expect(find.text('Ring på'), findsWidgets);
        expect(find.text(SporingCopy.a1_sporing_sendt_tekst('Jonas')), findsOneWidget, reason: 'picked up: the courier got it');

        // Back to main, then Finner ikke døra.
        await tester.tap(find.byKey(const Key('a1_sporing_hjelp_tilbake')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('a1_sporing_hjelp_dor')));
        await tester.pumpAndSettle();
        // V1-SPO-07: the page is titled as its row, and says what the courier sees under it.
        expect(find.text('${SporingCopy.a1_sporing_Budet} finner ikke døra'), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_dor_tittel(SporingCopy.a1_sporing_Budet)), findsNothing);
        expect(find.text(SporingCopy.a1_sporing_dette_ser('Jonas')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('a1_sporing_dor_felt')),
          'Gul dør',
        );
        await tester.tap(find.byKey(const Key('a1_sporing_dor_send')));
        await tester.pumpAndSettle();
        expect(api.problems.single['kind'], 'door');
        expect(find.byKey(const Key('a1_sporing_hjelp_sendt')), findsOneWidget);
      },
    );

    // T1 (order 819): paid, the store had not tapped Godta — the server routes Ring / Send melding to the STORE
    // (`contact.message_target`), so the sheet must not say «Budet er budet ditt» / «Budet har fått beskjeden».
    testWidgets(
      'before pickup the contact is the store: header, «Melding til butikken», hint, quick replies and the confirmation name it',
      (tester) async {
        _frame(tester);
        final api = _FakeApi(contactResult: {'kind': 'message', 'target': 'store'});
        final cus = _FakeCus();
        Future<void> pump(Map<String, dynamic> p) async {
          await tester.pumpWidget(_app(HjelpScreen(key: UniqueKey(), orderId: 4471, tracking: OpsTracking.fromJson(p), api: api, cus: cus)));
          await tester.pump();
        }

        // A courier already on the run, the bag still in the kitchen («Klar»): still the store.
        await pump(payload(state: 'ready', stage: 1, label: 'Maten er klar'));
        expect(find.text(SporingCopy.a1_sporing_har_bestillingen('Sandviken Bakeri')), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_er_budet('Jonas')), findsNothing);

        await pump(payload(state: 'placed', stage: 0, label: 'Bekreftet', withCourier: false));
        expect(find.text(SporingCopy.a1_sporing_har_bestillingen('Sandviken Bakeri')), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_er_budet(SporingCopy.a1_sporing_Budet)), findsNothing);

        await tester.tap(find.byKey(const Key('a1_sporing_hjelp_melding')));
        await tester.pumpAndSettle();
        // V1-SPO-08: headed with the store's name.
        expect(find.text('Sandviken Bakeri'), findsOneWidget);
        expect(find.text('Jonas'), findsNothing);
        expect(find.text(SporingCopy.a1_sporing_til_butikken_linje), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_aktiv_naa), findsNothing);
        expect(find.text(SporingCopy.a1_sporing_skriv_til('Sandviken Bakeri')), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_hurtig_butikk.first), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_hurtig_launch.first), findsNothing, reason: '«Jeg står utenfor» is for the door');

        await tester.enterText(find.byKey(const Key('a1_sporing_meld_felt')), 'Har dere soyasaus til sushien?');
        await tester.tap(find.byKey(const Key('a1_sporing_meld_send')));
        await tester.pump();
        await tester.pump();
        expect(api.contacts.single, {'kind': 'message', 'message': 'Har dere soyasaus til sushien?'});
        expect(find.text(SporingCopy.a1_sporing_sendt_tekst('Sandviken Bakeri')), findsOneWidget);
        expect(find.text(SporingCopy.a1_sporing_sendt_tekst(SporingCopy.a1_sporing_Budet)), findsNothing);
        await tester.pumpAndSettle();

        // ORD-14: the store answers in Partner (`customer.store_answer`); the next read of the thread (every 8 s while
        // «Melding til butikken» is open) shows it under the question — the question once, its «… har fått beskjeden.» kept.
        final lest = cus.hentet;
        cus.server = [
          CusMelding(fraMeg: true, tekst: 'Har dere soyasaus til sushien?', at: DateTime(2026, 11, 23, 18, 2), fra: 'customer', til: 'store'),
          CusMelding(fraMeg: false, tekst: 'Ja, den ligger i posen', at: DateTime(2026, 11, 23, 18, 4), fra: 'store', navn: 'Sandviken Bakeri'),
        ];
        await tester.pump(const Duration(seconds: 8));
        await tester.pumpAndSettle();
        expect(cus.hentet, greaterThan(lest), reason: 'polled while open');
        expect(find.text('Ja, den ligger i posen'), findsOneWidget);
        expect(find.text('Har dere soyasaus til sushien?'), findsOneWidget, reason: 'the sent line is not doubled by the server copy');
        expect(find.text(SporingCopy.a1_sporing_sendt_tekst('Sandviken Bakeri')), findsOneWidget);
        final y = [for (final t in ['Har dere soyasaus til sushien?', SporingCopy.a1_sporing_sendt_tekst('Sandviken Bakeri'), 'Ja, den ligger i posen']) tester.getTopLeft(find.text(t)).dy];
        expect(y[0] < y[1] && y[1] < y[2], isTrue, reason: 'question, confirmation, answer: $y');
      },
    );

    testWidgets(
      'opened straight on «Melding til butikken» (Sporing\'s chat key), the store\'s earlier answer is already there',
      (tester) async {
        _frame(tester);
        final cus = _FakeCus([
          CusMelding(fraMeg: true, tekst: 'Kan jeg få ekstra wasabi?', at: DateTime(2026, 11, 23, 18, 1), fra: 'customer', til: 'store'),
          CusMelding(fraMeg: false, tekst: 'Ja, skriv det her', at: DateTime(2026, 11, 23, 18, 3), fra: 'store', navn: 'Sandviken Bakeri'),
        ]);
        final t = OpsTracking.fromJson(payload(state: 'accepted', stage: 1, label: 'Tilberedes', withCourier: false));
        await tester.pumpWidget(_app(HjelpScreen(key: UniqueKey(), orderId: 4471, tracking: t, api: _FakeApi(), cus: cus, initial: HjelpState.melding)));
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('a1_sporing_hjelp_melding_state')), findsOneWidget);
        expect(find.text('Kan jeg få ekstra wasabi?'), findsOneWidget);
        expect(find.text('Ja, skriv det her'), findsOneWidget);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Noe mangler opens the support chat on the order; a picked line files the case; kontaktRolle is butikken for partner',
      (tester) async {
        _frame(tester);
        SharedPreferences.setMockInitialValues(<String, Object>{prefUserId: 656, prefAccessToken: 'tok', prefUserName: 'Kari Nordmann'});
        await initSharedPreferences();
        final api = _FakeApi(problemResult: {'kind': 'missing', 'problem_id': 7, 'customer_sees': 'Vi sjekker bestillingen din med butikken.'});
        SupportStore.instance.reset(api: api);
        final t = OpsTracking.fromJson(
          payload(
            state: 'delivered',
            stage: 3,
            label: 'Levert',
            actor: 'partner',
          ),
        );
        await tester.pumpWidget(
          _app(
            HjelpScreen(
              key: UniqueKey(),
              orderId: 4471,
              tracking: t,
              api: api,
              initial: HjelpState.mangler,
              items: const ['Pizza', 'Cola'],
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('a1_hjelp_chat')), findsOneWidget);
        expect(find.text(SupportCopy.emneMangler), findsOneWidget);
        expect(find.byKey(const Key('a1_hjelp_kort_ordre')), findsOneWidget);
        await tester.tap(find.text('Cola'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pump();
        expect(api.problems.single['items'], ['Cola']);
        expect(find.byKey(const Key('a1_hjelp_kort_sak')), findsOneWidget);
        expect(find.textContaining('SAK-7'), findsOneWidget);

        await tester.pumpWidget(
          _app(
            HjelpScreen(key: UniqueKey(), orderId: 4471, tracking: t, api: api),
          ),
        );
        await tester.pump();
        expect(
          find.textContaining('Sandviken Bakeri'),
          findsWidgets,
          reason: 'the store card for a partner order',
        );
        await tester.tap(find.byKey(const Key('a1_sporing_hjelp_melding')));
        await tester.pumpAndSettle();
        expect(find.text('Sandviken Bakeri'), findsOneWidget, reason: 'V1-SPO-08: the store\'s name heads the chat');
      },
    );

    testWidgets(
      'Kundeservice standalone shows hours, chat and the number, no order line',
      (tester) async {
        _frame(tester);
        // The number comes from `support/config` (backend plan Step 5).
        SupportConfig.settFra({'phone': '55 00 12 34'});
        addTearDown(() => SupportConfig.telefon = null);
        await tester.pumpWidget(_app(KundeserviceScreen(api: _FakeApi())));
        await tester.pump();
        expect(
          find.byKey(const Key('a1_sporing_kundeservice')),
          findsOneWidget,
        );
        expect(find.text(SporingCopy.a1_sporing_ring_nummer_til('55 00 12 34')), findsOneWidget);
        expect(find.byKey(const Key('a1_sporing_ks_ordre')), findsNothing);
      },
    );
  });


  // Bug-7a (TestFlight feedback 2026-11-13): «some of the text and modules are crashing» on På vei — the map's labels
  // slid under the clock, «om N min» and the courier's pill, and the arrival card under the panel.
  for (final (String navn, Size size, double topp, double bunn) d in const <(String, Size, double, double)>[
    ('iPhone 15/16 Pro', Size(393, 852), 59, 34),
    ('iPhone 17e', Size(390, 844), 47, 34),
    ('iPhone 17 Pro Max', Size(440, 956), 62, 34),
  ]) {
    testWidgets('På vei on ${d.$1}: nothing on the map hides under the clock, the pill or the courier', (tester) async {
      tester.view.physicalSize = d.$2;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: d.$3, bottom: d.$4);
      addTearDown(tester.view.reset);
      final p = payload(state: 'picked_up', stage: 2, label: 'På vei');
      // As on the manager's phone: the window half an hour ahead (the countdown reads «30:00», not a stale date).
      final naa = DateTime.now();
      p['promised_start'] = naa.add(const Duration(minutes: 25)).toIso8601String();
      p['promised_end'] = naa.add(const Duration(minutes: 30)).toIso8601String();
      final slutt = OpsTracking.fromJson(p).promisedEnd!.toLocal();
      final kl = '${slutt.hour.toString().padLeft(2, '0')}:${slutt.minute.toString().padLeft(2, '0')}';
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      Rect r(Finder f) => tester.getRect(f.first);
      final over = <String, Rect>{
        'klokke': r(find.byKey(const Key('a1_sporing_om_min'))).expandToInclude(r(find.textContaining(kl))),
        'bud': r(find.byType(BudIdentitetPill)),
      };
      for (final label in ['Fisketorget', 'Torgallmenningen', 'Lille Lungegårdsvann']) {
        final l = r(find.text(label));
        over.forEach((k, o) => expect(o.overlaps(l), isFalse, reason: '$k $o covers «$label» $l'));
      }
      final panelTopp = r(find.byType(SpPanel)).top;
      final ankommer = r(find.byKey(const Key('a1_sporing_nedtelling')));
      // Bug-8 follow-up: the map stays full width (it runs on under the panel; only the arrival card rises).
      final kart = r(find.byKey(const Key('a1_sporing_kort_paavei')));
      expect(kart.width, closeTo(d.$2.width, .5), reason: 'map $kart');
      // The countdown reads above the panel (its middle: the test font draws the line taller than Inter does) — and,
      // since the Vivo pass, the whole arrival card with its «N km igjen» line, which rises over a tall panel.
      expect(ankommer.center.dy, lessThan(panelTopp), reason: 'arrival card $ankommer under the panel at $panelTopp');
      final kort = r(find.ancestor(of: find.byKey(const Key('a1_sporing_nedtelling')), matching: find.byWidgetPredicate((w) => w is KeyedSubtree && w.key is GlobalKey)));
      expect(kort.bottom, lessThanOrEqualTo(panelTopp), reason: 'arrival card $kort under the panel at $panelTopp');
    });
  }

  // Bug-8 (TestFlight feedback 2026-11-14): the panel covered the river and the boat at Bekreftet and the house at Levert;
  // a first fix scaled the scenes down, which on the Vivo left bare strips of sky at their sides. Every scene stays at
  // full width, and its point stays clear: the boat's hull above the panel, the house's door above the courier's pill.
  for (final (String navn, Size size, double topp, double bunn) d in const <(String, Size, double, double)>[
    ('iPhone 15/16 Pro', Size(393, 852), 59, 34),
    ('iPhone 17e', Size(390, 844), 47, 34),
    ('iPhone 17 Pro Max', Size(440, 956), 62, 34),
    ('Vivo V40 frame', Size(390, 867), 33, 16),
    // TestFlight 6 (Levert «all blocked by the module»): the short phones.
    ('iPhone 13 mini', Size(375, 812), 50, 34),
    ('iPhone SE', Size(375, 667), 20, 0),
  ]) {
    for (final (String state, int stage, String label, String key, double hoyde, double linje) st in const <(String, int, String, String, double, double)>[
      // The hull's foot (scene 326).
      ('placed', 0, 'Bekreftet', 'a1_sporing_kort_bekreftet', 472, 326),
      ('accepted', 1, 'Tilberedes', 'a1_sporing_kort_tilberedes', 0, 0),
      // The door's foot with the step (scene 306).
      ('delivered', 3, 'Levert', 'a1_sporing_kort_levert', 480, 306),
    ]) {
      testWidgets('${st.$3} on ${d.$1}: the scene is full width and its point stays clear', (tester) async {
        tester.view.physicalSize = d.$2;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = FakeViewPadding(top: d.$3, bottom: d.$4);
        addTearDown(tester.view.reset);
        final p = payload(state: st.$1, stage: st.$2, label: st.$3, deliveredAt: st.$2 == 3 ? DateTime.now().toIso8601String() : null);
        await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        final scene = tester.getRect(find.byKey(Key(st.$4)));
        // Full bleed: edge to edge, not a shrunk box with sky at its sides.
        expect(scene.left, closeTo(0, .5), reason: 'scene $scene');
        expect(scene.width, closeTo(d.$2.width, .5), reason: 'scene $scene');
        if (st.$6 == 0) return;
        final y = scene.top + scene.height * st.$6 / st.$5;
        final pille = find.byType(BudIdentitetPill);
        final dekke = st.$2 == 3 && pille.evaluate().isNotEmpty ? tester.getRect(pille.first).top : tester.getRect(find.byType(SpPanel)).top;
        expect(y, lessThanOrEqualTo(dekke + 1), reason: 'scene $scene: its point at $y, covered from $dekke');
      });
    }
  }

  // TestFlight 6 feedback (Levert «all blocked by the module», «responsive in all the mobile screens»): the panel stops
  // at the house's line (scene 365, the design's panel top) and scrolls; the grab bar opens it; the delivery code
  // always shows whole.
  for (final (String navn, Size size, double topp, double bunn) d in const <(String, Size, double, double)>[
    ('iPhone SE', Size(375, 667), 20, 0),
    ('iPhone 13 mini', Size(375, 812), 50, 34),
    ('iPhone 17', Size(402, 874), 62, 34),
  ]) {
    testWidgets('TestFlight 6 · Levert with the Fjordløpet row on ${d.$1}: the door shows, the rest scrolls, the bar opens it', (tester) async {
      tester.view.physicalSize = d.$2;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: d.$3, bottom: d.$4);
      addTearDown(tester.view.reset);
      final p = payload(
        state: 'delivered',
        stage: 3,
        label: 'Levert',
        deliveredAt: DateTime.now().toIso8601String(),
        game: {'open': false, 'runs_left': 0, 'best_m': 540, 'gate': 1, 'points': 9, 'place': 4, 'losgrad': 'Lettmatros', 'goal': null},
      );
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final scene = tester.getRect(find.byKey(const Key('a1_sporing_kort_levert')));
      final skala = scene.width / 390;
      final panel = tester.getRect(find.byType(SpPanel));
      // The door's foot (scene 306) above the courier's pill; the panel no higher than the house's line (365).
      expect(scene.top + 306 * skala, lessThanOrEqualTo(tester.getRect(find.byType(BudIdentitetPill).first).top + 1), reason: '${d.$1}: door covered');
      // (On the SE the line leaves less than the panel's floor — grab bar, first card, a key — so the floor wins there.)
      final linje = math.min(scene.top + 365 * skala, d.$2.height - SporingScreen.panelGulv * skala);
      expect(panel.top, greaterThanOrEqualTo(linje - 1), reason: '${d.$1}: panel $panel over the house\'s line $linje');
      // «Avslutt bestillingen» is always reachable: on screen, or by scrolling the panel.
      final avslutt = find.byKey(const Key('a1_sporing_avslutt'));
      await tester.dragUntilVisible(avslutt, find.byKey(const Key('a1_sporing_panel_rull')), const Offset(0, -80));
      await tester.pump();
      expect(tester.getRect(avslutt).bottom, lessThanOrEqualTo(d.$2.height + .5), reason: '${d.$1}: «Avslutt» off screen');
      expect(avslutt.hitTestable(), findsOneWidget, reason: '${d.$1}: «Avslutt» not tappable');
      // The grab bar opens the panel up to under the clock, and back.
      await tester.tap(find.byKey(const Key('a1_sporing_panel_grep')));
      await tester.pump();
      final apen = tester.getRect(find.byType(SpPanel));
      expect(apen.top, lessThanOrEqualTo(panel.top), reason: '${d.$1}: opened $apen, closed $panel');
      await tester.tap(find.byKey(const Key('a1_sporing_panel_grep')));
      await tester.pump();
      expect(tester.getRect(find.byType(SpPanel)).top, closeTo(panel.top, 1));
    });

    testWidgets('TestFlight 6 · the delivery code on the way on ${d.$1}: the whole code card shows', (tester) async {
      tester.view.physicalSize = d.$2;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: d.$3, bottom: d.$4);
      addTearDown(tester.view.reset);
      final p = payload(state: 'arrived_customer', stage: 2, label: 'På vei', code: {'pin': '4827', 'qr_payload': 'aerend:code:abc', 'reason_copy_key': 'a1_sporing_kode_reason_default'});
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final kort = tester.getRect(find.byType(LeveringskodeCard));
      expect(kort.top, greaterThanOrEqualTo(0));
      expect(kort.bottom, lessThanOrEqualTo(d.$2.height - d.$4), reason: '${d.$1}: code card $kort cut off');
    });
  }

  testWidgets('Levert: the courier\'s pill sits on the panel\'s edge and «Takk» shares the row with «Avslutt»', (tester) async {
    _frame(tester);
    final p = payload(state: 'delivered', stage: 3, label: 'Levert', deliveredAt: DateTime.now().toIso8601String());
    await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final pille = tester.getRect(find.byType(BudIdentitetPill));
    final panel = tester.getRect(find.byType(SpPanel));
    expect(pille.top, lessThan(panel.top));
    expect(pille.bottom, greaterThan(panel.top), reason: 'pill $pille rides on the panel edge at ${panel.top}');
    final takk = tester.getRect(find.byKey(const Key('cus-sporing-takk')));
    final avslutt = tester.getRect(find.byKey(const Key('a1_sporing_avslutt')));
    expect(takk.center.dy, closeTo(avslutt.center.dy, 2), reason: 'takk $takk, avslutt $avslutt');
    expect(takk.right, lessThan(avslutt.left));
    // The header's stage pill stays its own size between the keys (it may give way for long names, never stretch).
    final livePill = tester.getRect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_LivePill'));
    expect(livePill.width, lessThan(200), reason: 'stage pill $livePill');
  });

  testWidgets('V1-SPO-15: Levert ends in «Avslutt bestillingen» under the keys; «Noe galt» comes after it', (tester) async {
    _frame(tester);
    final p = payload(state: 'delivered', stage: 3, label: 'Levert', deliveredAt: DateTime.now().toIso8601String());
    p['issue_window'] = {'open': true, 'sla_minutes': 30};
    // Loaded through the API (not `preloaded`): the issue window is read from a fetched payload.
    await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), poll: false, showMap: false)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final keys = tester.getRect(find.byKey(const Key('a1_sporing_detaljer')));
    final avslutt = tester.getRect(find.byKey(const Key('a1_sporing_avslutt')));
    final noeGalt = tester.getRect(find.byKey(const Key('oh-noe-galt')));
    expect(avslutt.top, greaterThan(keys.bottom));
    expect(avslutt.top - keys.bottom, lessThan(24), reason: 'nothing between the keys $keys and «Avslutt» $avslutt');
    expect(noeGalt.top, greaterThan(avslutt.bottom), reason: '«Noe galt» $noeGalt follows «Avslutt» $avslutt');
  });

  testWidgets('V1-SPO-16: with the referral ticket the Levert panel stands 70 higher, as in the design', (tester) async {
    _frame(tester);
    final p = payload(state: 'delivered', stage: 3, label: 'Levert', deliveredAt: DateTime.now().toIso8601String());
    Future<Rect> panel({required bool fersk}) async {
      await tester.pumpWidget(
        _app(
          SporingScreen(
            key: UniqueKey(),
            orderId: 4471,
            api: _FakeApi(payload: p, referralJson: const {'referral': {'code': 'DIDRIK-B7', 'points_for_me': 200}}),
            preloaded: OpsTracking.fromJson(p),
            poll: false,
            showMap: false,
            fersk: fersk,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      return tester.getRect(find.byType(SpPanel));
    }

    final uten = await panel(fersk: false);
    final med = await panel(fersk: true);
    expect(find.text('DIDRIK-B7'), findsOneWidget);
    expect(uten.top - med.top, greaterThan(60), reason: 'without the ticket $uten, with it $med');
    final avslutt = tester.getRect(find.byKey(const Key('a1_sporing_avslutt')));
    expect(avslutt.bottom, lessThanOrEqualTo(844), reason: '«Avslutt» $avslutt in sight');
    await tester.pumpWidget(const SizedBox());
  });

  // Design 21 Nov plan Step 5 (A4).
  testWidgets('Levert: the Fjordløpet row sits under Sammendrag · Detaljer and over «Avslutt», with the coin and «Fjordløpet: …»', (tester) async {
    _frame(tester);
    final p = payload(
      state: 'delivered',
      stage: 3,
      label: 'Levert',
      deliveredAt: DateTime.now().toIso8601String(),
      game: {'open': false, 'runs_left': 0, 'best_m': 540, 'gate': 1, 'points': 9, 'place': 4, 'losgrad': 'Lettmatros', 'goal': null},
    );
    await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final rad = find.byKey(const Key('a1_sporing_lopet_levert'));
    expect(rad, findsOneWidget);
    expect(find.descendant(of: rad, matching: find.byType(AeMynt)), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_lopet_tekst'))).data, LopetCopy.levert(LopetCopy.porter[1], 540, 9));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_lopet_tekst'))).data, startsWith('Fjordløpet: '));
    final r = tester.getRect(rad), keys = tester.getRect(find.byKey(const Key('a1_sporing_detaljer'))), avslutt = tester.getRect(find.byKey(const Key('a1_sporing_avslutt')));
    expect(r.top, greaterThan(keys.bottom));
    expect(r.bottom, lessThan(avslutt.top));
    expect(r.height, greaterThanOrEqualTo(54));
  });

  testWidgets('Levert without a run: no Fjordløpet row', (tester) async {
    _frame(tester);
    final p = payload(state: 'delivered', stage: 3, label: 'Levert', deliveredAt: DateTime.now().toIso8601String(), game: {'open': false, 'runs_left': 0, 'best_m': null, 'gate': null, 'points': 0});
    await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const Key('a1_sporing_lopet_levert')), findsNothing);
  });

  // ── Live Tracking Step 6 (v1.1 §4.5, T1): the screen drawn from the snapshot ─────────────────────────────────

  /// The old payload with a v2 snapshot over it, as GET tracking answers with `tracking.snapshot_v2` on.
  Map<String, dynamic> v2({required String state, required String status, bool near = false, Map<String, dynamic>? arrival, int stops = 0, Map<String, dynamic>? position, String? progress}) {
    final now = DateTime.now().toUtc();
    final stage = switch (status) { 'placed' => 0, 'preparing' => 1, 'on_the_way' || 'at_door' => 2, _ => 3 };
    return {
      ...payload(state: state, stage: stage, label: const ['Bekreftet', 'Tilberedes', 'På vei', 'Levert'][stage]),
      'v': 2,
      'seq': 9,
      'server_ms': now.millisecondsSinceEpoch,
      'customer_status': status,
      'near': near,
      'courier_progress': progress,
      'times': {'picked_up_at': now.subtract(const Duration(minutes: 3)).toIso8601String()},
      'eta': stage == 2
          ? {'kind': 'point', 'at': now.add(const Duration(minutes: 6, seconds: 10)).toIso8601String(), 'confidence': 'high'}
          : {'kind': 'window', 'from': now.add(const Duration(minutes: 20)).toIso8601String(), 'to': now.add(const Duration(minutes: 34)).toIso8601String()},
      'courier': {'id': 19, 'first_name': 'Kari', 'verified': true, 'vehicle': 'sykkel', 'vehicle_kind': 'ebike'},
      'stops_before': stops,
      'arrival': arrival,
      'tracking_mode': 'live',
      'address': {'label': 'Nygårdsgaten 5', 'place': 'Hjem'},
      'position': position ?? {'pos_seq': 3, 'lat': 60.39, 'lng': 5.32, 'fix_ts': now.subtract(const Duration(seconds: 3)).toIso8601String(), 'moving': true},
      'config': {'stale_after_s': 20, 'lost_after_s': 120, 'arrival_far_m': 150},
      'flags': {'snapshot_v2': true},
    };
  }

  testWidgets('T1: «Ved døra» in the pill, the time block and the stepper — and no «om … min» anywhere', (tester) async {
    await _pumpSporing(tester, v2(state: 'arrived_customer', status: 'at_door', arrival: {'by': 'geofence', 'distance_m': 12}));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, 'Ved døra');
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_eta_label'))).data, 'NYGÅRDSGATEN 5');
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_eta'))).data, 'BUDET ER HER');
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_eta'))).style!.fontSize, 27);
    expect(find.descendant(of: find.byKey(const Key('a1_sporing_stepper')), matching: find.text('Ved døra')), findsOneWidget);
    expect(find.byKey(const Key('a1_sporing_om_min')), findsNothing);
    expect(find.textContaining(RegExp(r'om (ca\. )?\d+ min')), findsNothing);
    expect(find.byKey(const Key('a1_sporing_nedtelling')), findsNothing, reason: 'the mm:ss countdown is gone');
    expect(find.textContaining('Jeg står utenfor Nygårdsgaten 5.'), findsWidgets);
  });

  testWidgets('arrival by override far away: «Budet melder at det er framme» at 17 dp', (tester) async {
    await _pumpSporing(tester, v2(state: 'arrived_customer', status: 'at_door', arrival: {'by': 'override', 'distance_m': 6400, 'reason': 'gps_wrong'}));
    final tid = tester.widget<Text>(find.byKey(const Key('a1_sporing_eta')));
    expect(tid.data, 'Budet melder at det er framme');
    expect(tid.style!.fontSize, 17);
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, 'Ved døra');
    expect(find.textContaining('Budet melder at det er framme. Jeg ser etter det.'), findsWidgets);
  });

  testWidgets('På vei: one time from the snapshot, whole minutes, no countdown; «Like ved» from the server\'s near', (tester) async {
    await _pumpSporing(tester, v2(state: 'picked_up', status: 'on_the_way'));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, 'På vei');
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_om_min'))).data, 'om 7 min');
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_eta'))).data, matches(RegExp(r'^\d\d:\d\d$')));
    expect(find.byKey(const Key('a1_sporing_nedtelling')), findsNothing);
    expect(find.textContaining('Jeg sykler fra Sandviken Bakeri nå. 7 minutter til Nygårdsgaten 5.'), findsWidgets);

    await _pumpSporing(tester, v2(state: 'picked_up', status: 'on_the_way', near: true));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, 'Like ved');
    expect(find.descendant(of: find.byKey(const Key('a1_sporing_stepper')), matching: find.text('På vei')), findsOneWidget, reason: '«Like ved» is not a stage');
    expect(find.textContaining('Jeg er like ved.'), findsWidgets);
  });

  testWidgets('an old position: «ca.» at 34 dp, «om ca.», the age chip; a stop first: the chip and the line', (tester) async {
    final old = DateTime.now().toUtc().subtract(const Duration(seconds: 37)).toIso8601String();
    await _pumpSporing(tester, v2(state: 'picked_up', status: 'on_the_way', position: {'pos_seq': 3, 'lat': 60.39, 'lng': 5.32, 'fix_ts': old}));
    final tid = tester.widget<Text>(find.byKey(const Key('a1_sporing_eta')));
    expect(tid.data, startsWith('ca. '));
    expect(tid.style!.fontSize, 34);
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_om_min'))).data, startsWith('om ca.'));
    expect(find.descendant(of: find.byKey(const Key('sp-live-alder')), matching: find.text('Sist oppdatert for 35 s siden')), findsOneWidget);

    await _pumpSporing(tester, v2(state: 'picked_up', status: 'on_the_way', stops: 1));
    expect(find.descendant(of: find.byKey(const Key('sp-live-stopp')), matching: find.text('Ett stopp før deg')), findsOneWidget);
    expect(find.textContaining('Jeg leverer ett ærende på veien.'), findsWidgets);
  });

  testWidgets('before pickup: the window and Ægil\'s line from courier_progress (T22)', (tester) async {
    await _pumpSporing(tester, v2(state: 'seen', status: 'preparing', progress: 'en_route_pickup', position: const {}));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_eta'))).data, matches(RegExp(r'^\d\d:\d\d–\d\d:\d\d$')));
    expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_om_min'))).data, 'om ca. 25 min');
    expect(find.textContaining('Budet er på vei til Sandviken Bakeri.'), findsWidgets);
  });

  // ── Live Tracking Steps 13–18 (app): the moving map in the screen ─────────────────────────────────────────

  testWidgets('Step 13: with tracking.live_marker the «På vei» card is the moving map; without it the old map', (tester) async {
    SpLiveBilder.glem();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
    addTearDown(() {
      SpLiveBilder.googleFont = true;
      SpLiveBilder.utenTegning = false;
      SpLiveBilder.glem();
    });
    final p = v2(state: 'picked_up', status: 'on_the_way');
    await _pumpSporing(tester, {...p, 'flags': {'snapshot_v2': true, 'live_marker': true}});
    expect(find.byType(SpLiveKart), findsOneWidget);
    expect(find.textContaining('Jeg sykler fra Sandviken Bakeri nå.'), findsWidgets, reason: "Ægil's line stays in the sheet");
    await _pumpSporing(tester, p);
    expect(find.byType(SpLiveKart), findsNothing, reason: "flag off: today's map");
  });

  testWidgets("heat review fix D: the panel's backdrop blur is off while the live map is under it, and only then", (tester) async {
    SpLiveBilder.glem();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
    addTearDown(() {
      SpLiveBilder.googleFont = true;
      SpLiveBilder.utenTegning = false;
      SpLiveBilder.glem();
    });
    BackdropFilter blur() => tester.widget<BackdropFilter>(find.descendant(of: find.byType(SpPanel), matching: find.byType(BackdropFilter)).first);
    final p = v2(state: 'picked_up', status: 'on_the_way');
    await _pumpSporing(tester, {...p, 'flags': {'snapshot_v2': true, 'live_marker': true}});
    expect(find.byType(SpLiveKart), findsOneWidget);
    expect(tester.widget<SpPanel>(find.byType(SpPanel)).kartUnder, isTrue);
    expect(blur().enabled, isFalse, reason: 'the live map is under the panel: no Gaussian pass per frame');
    await _pumpSporing(tester, p);
    expect(find.byType(SpLiveKart), findsNothing);
    expect(tester.widget<SpPanel>(find.byType(SpPanel)).kartUnder, isFalse);
    expect(blur().enabled, isTrue, reason: "no live map: the design's blur, as before");
    // The kitchen (no map at all): as before too.
    await _pumpSporing(tester, v2(state: 'accepted', status: 'preparing'));
    expect(blur().enabled, isTrue);
  });

  // Heat review 2026-12-01: the whole screen with the courier standing. Before the review it drew a frame on every
  // vsync (601 in 10 s at 60 Hz, 1201 at 120 Hz): the map's ticker, and the little loops around it — the «LIVE» dot,
  // the time block's dots and sheen, Ægil's glow in the sheet; at the door the card's glow and bell and the rings.
  // Now the map asks for nothing while nothing moves, and the loops share 20 frames a second.
  for (final hz in const [60.0, 120.0]) {
    for (final vedDora in const [false, true]) {
      testWidgets('heat review: ${vedDora ? '«Ved døra»' : '«På vei», the courier standing'} at ${hz.round()} Hz — the screen draws about 20 frames a second, the map none', (tester) async {
        SpLiveBilder.glem();
        SpLiveBilder.googleFont = false;
        SpLiveBilder.utenTegning = true;
        addTearDown(() {
          SpLiveBilder.googleFont = true;
          SpLiveBilder.utenTegning = false;
          SpLiveBilder.glem();
        });
        tester.view.display.refreshRate = hz;
        addTearDown(tester.view.display.reset);
        final now = DateTime.now().toUtc();
        final p = v2(
          state: vedDora ? 'arrived_customer' : 'picked_up',
          status: vedDora ? 'at_door' : 'on_the_way',
          arrival: vedDora ? {'by': 'geofence', 'distance_m': 12} : null,
          position: {'pos_seq': 3, 'lat': vedDora ? 60.3846 : 60.3925, 'lng': vedDora ? 5.3310 : 5.3275, 'fix_ts': now.subtract(const Duration(seconds: 3)).toIso8601String(), 'moving': false, 'speed_mps': 0},
        );
        await _pumpSporing(tester, {
          ...p,
          'home': {'lat': 60.3845, 'lng': 5.3310},
          'flags': {'snapshot_v2': true, 'live_marker': true, 'door_card': true, 'coming_down': true},
        });
        final steg = Duration(microseconds: (1e6 / hz).round());
        // The entrances, the chip's first 1.8 s, the lean coming to rest, the arrival at the door.
        for (var i = 0; i < (6 * hz).round(); i++) {
          await tester.pump(steg);
        }
        final st = tester.state<SpLiveKartState>(find.byType(SpLiveKart));
        expect(st.hviler, isTrue, reason: 'nothing moves on the map: its ticker rests');
        if (vedDora) expect(find.text('Budet er her!'), findsOneWidget);
        final t0 = st.teller.kopi();
        var rammer = 0;
        var teller = true;
        tester.binding.addPersistentFrameCallback((_) {
          if (teller) rammer++;
        });
        for (var i = 0; i < (10 * hz).round(); i++) {
          await tester.pump(steg);
        }
        teller = false;
        final t = st.teller;
        debugPrint('PERF_KART_TEST Sporing ${vedDora ? 'at the door' : 'standing'}, 10 s at ${hz.round()} Hz: screen frames $rammer · map ticks ${t.tikk - t0.tikk} · map setState ${t.setStates - t0.setStates} (ring ${t.ringPush - t0.ringPush}) · marker pushes ${t.markorPush - t0.markorPush}');
        expect(rammer, lessThanOrEqualTo(215), reason: 'was ${(10 * hz).round() + 1}: 20 a second for the loops, and the ring in their frames');
        expect(rammer, greaterThan(150), reason: 'the dots still pulse');
        expect(t.tikk - t0.tikk, lessThanOrEqualTo(3), reason: 'was ${(10 * hz).round()}');
        expect(t.markorPush - t0.markorPush, 0, reason: 'was 100');
        expect(t.setStates - t0.setStates, lessThanOrEqualTo(vedDora ? 2 : 152), reason: 'the ring, 15 × a second in the loop frames (none at the door; 5 stuttered, 2026-12-08)');
      });
    }
  }

  testWidgets('Step 18: «Jeg kommer ned» — on 200 the third form and the toast; one key per order', (tester) async {
    SpLiveBilder.glem();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
    addTearDown(() {
      SpLiveBilder.googleFont = true;
      SpLiveBilder.utenTegning = false;
      SpLiveBilder.glem();
    });
    final p = {
      ...v2(state: 'arrived_customer', status: 'at_door', arrival: {'by': 'geofence', 'distance_m': 12}),
      'flags': {'snapshot_v2': true, 'live_marker': true, 'door_card': true, 'coming_down': true},
    };
    final api = _FakeApi(payload: p);
    await _pumpSporing(tester, p, api: api);
    expect(find.text('Budet er her!'), findsOneWidget);
    // The sheet covers the card's foot in this 390 × 844 test frame: call the button (the device gate hit-tests it).
    tester.widget<GestureDetector>(find.byKey(const Key('sp-doer-knapp'))).onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.comingDownKeys, hasLength(1));
    expect(find.text('Kari vet at du kommer'), findsOneWidget);
    expect(find.text('Kari har fått beskjed: du kommer ned'), findsOneWidget);
    expect(find.byKey(const Key('sp-doer-knapp')), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Step 18: «Jeg kommer ned» refused — «Fikk ikke sendt. Prøv igjen.» and the button returns; the retry keeps its key', (tester) async {
    SpLiveBilder.glem();
    SpLiveBilder.googleFont = false;
    SpLiveBilder.utenTegning = true;
    addTearDown(() {
      SpLiveBilder.googleFont = true;
      SpLiveBilder.utenTegning = false;
      SpLiveBilder.glem();
    });
    final p = {
      ...v2(state: 'arrived_customer', status: 'at_door', arrival: {'by': 'geofence', 'distance_m': 12}),
      'flags': {'snapshot_v2': true, 'live_marker': true, 'door_card': true, 'coming_down': true},
    };
    final api = _FakeApi(payload: p)..comingDownStatus = 409;
    await _pumpSporing(tester, p, api: api);
    // The sheet covers the card's foot in this 390 × 844 test frame: call the button (the device gate hit-tests it).
    tester.widget<GestureDetector>(find.byKey(const Key('sp-doer-knapp'))).onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fikk ikke sendt. Prøv igjen.'), findsOneWidget);
    expect(find.text('Jeg kommer ned'), findsOneWidget);
    // The sheet covers the card's foot in this 390 × 844 test frame: call the button (the device gate hit-tests it).
    tester.widget<GestureDetector>(find.byKey(const Key('sp-doer-knapp'))).onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.comingDownKeys, hasLength(2));
    expect(api.comingDownKeys.toSet(), hasLength(1), reason: 'the same Idempotency-Key on the retry');
  });


  // ── V1 polish (Sporing times) ───────────────────────────────────────────────────────────────────────────────────
  group('V1-SPO: the times on one screen', () {
    testWidgets('V1-SPO-01: a window that has ended says «straks», never «om 0 min»; a future one counts minutes', (tester) async {
      // The seeded «delayed» order: the store has not confirmed and the promised window ended hours ago.
      await _pumpSporing(tester, payload(state: 'seen', stage: 1, label: 'Tilberedes'));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_om_min'))).data, 'straks');
      expect(find.text('om 0 min'), findsNothing);

      final naa = DateTime.now().toUtc();
      await _pumpSporing(tester, {
        ...payload(state: 'seen', stage: 1, label: 'Tilberedes'),
        'promised_start': naa.subtract(const Duration(minutes: 5)).toIso8601String(),
        'promised_end': naa.add(const Duration(minutes: 7, seconds: 30)).toIso8601String(),
      });
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_om_min'))).data, 'om 7 min');
    });

    testWidgets('V1-SPO-02: the delay card\'s «ny tid» is on the phone\'s clock, the same window as «Vent · …»', (tester) async {
      // The server formats the body in its own zone (Oslo); this phone is 4 h 30 min behind it (IST vs Oslo in winter,
      // whatever zone the test machine has).
      final fra = DateTime.now().toUtc().add(const Duration(minutes: 30));
      final til = fra.add(const Duration(minutes: 16));
      final server = DateTime.now().timeZoneOffset + const Duration(hours: 4, minutes: 30);
      final serverVindu = '${OpsTracking.hhmm(fra.add(server))}–${OpsTracking.hhmm(til.add(server))}';
      final lokalt = '${OpsTracking.hhmm(fra.toLocal())}–${OpsTracking.hhmm(til.toLocal())}';
      await _pumpSporing(tester, {
        ...payload(state: 'seen', stage: 1, label: 'Tilberedes'),
        'notice': {
          'key': 'n:2246',
          'kind': 'delay_notice',
          'title': 'Bestillingen din er forsinket',
          'body': 'Red Sun (Test) har ikke bekreftet bestillingen Æ-2CA ennå. Vil du vente (ny tid $serverVindu) eller avbestille?',
          'options': [
            {'key': 'wait', 'label': 'Vent', 'window_start': fra.toIso8601String(), 'window_end': til.toIso8601String()},
            {'key': 'cancel', 'label': 'Avbestill', 'policy': 'full_refund'},
          ],
        },
      });
      expect(find.byKey(const Key('cus-sporing-varsel')), findsOneWidget);
      expect(find.text('Vent · $lokalt'), findsOneWidget);
      expect(find.textContaining('(ny tid $lokalt)'), findsOneWidget);
      expect(find.textContaining(serverVindu), findsNothing);
    });

    testWidgets('V1-SPO-03: a payload with no stage_label still names the step in the pill, never «LIVE» alone', (tester) async {
      await _pumpSporing(tester, payload(state: 'accepted', stage: 0, label: ''));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, SporingCopy.stages(false)[0]);

      await _pumpSporing(tester, payload(state: 'seen', stage: 1, label: '  '));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, SporingCopy.stages(false)[1]);

      // The server's own label still wins when it has one.
      await _pumpSporing(tester, payload(state: 'seen', stage: 1, label: 'Kjøkkenet lager maten'));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_topline'))).data, 'Kjøkkenet lager maten');
    });

    testWidgets('V1-SPO-06: the help sheet\'s courier line leaves the minutes out when late, never «0 min unna»', (tester) async {
      final naa = DateTime.now();
      Future<void> vis(Duration tilSlutt) async {
        final p = payload(state: 'picked_up', stage: 2, label: 'På vei')
          ..['promised_start'] = naa.subtract(const Duration(minutes: 30)).toIso8601String()
          ..['promised_end'] = naa.add(tilSlutt).toIso8601String();
        await tester.pumpWidget(_app(HjelpScreen(key: UniqueKey(), orderId: 4471, tracking: OpsTracking.fromJson(p), api: _FakeApi(payload: p), items: const ['Pizza'])));
        await tester.pump();
        expect(find.byKey(const Key('a1_sporing_hjelp_main')), findsOneWidget);
      }

      await vis(const Duration(minutes: -5));
      expect(find.textContaining('0 min unna'), findsNothing);
      expect(find.textContaining('min unna'), findsNothing);

      await vis(const Duration(minutes: 4, seconds: 30));
      expect(find.textContaining(RegExp(r'· [45] min unna')), findsOneWidget);
    });

    testWidgets('V1-SPO-10: the kitchen chip never says «0 min igjen» once the time is up', (tester) async {
      final p = payload(state: 'seen', stage: 1, label: 'Tilberedes');
      await _pumpSporing(tester, p);
      expect(find.text(SporingCopy.a1_sporing_paa_komfyren), findsOneWidget);
      expect(find.text(SporingCopy.a1_sporing_min_igjen(0)), findsNothing);
    });

    testWidgets('V1-SPO-11: the delay card sits solid at the panel\'s top, over Ægil\'s card — not across it', (tester) async {
      final fra = DateTime.now().toUtc().add(const Duration(minutes: 30));
      final til = fra.add(const Duration(minutes: 16));
      await _pumpSporing(tester, {
        ...payload(state: 'seen', stage: 1, label: 'Tilberedes'),
        'notice': {
          'key': 'n:11',
          'kind': 'delay_notice',
          'title': 'Bestillingen din er forsinket',
          'body': 'Vil du vente eller avbestille?',
          'options': [
            {'key': 'wait', 'label': 'Vent', 'window_start': fra.toIso8601String(), 'window_end': til.toIso8601String()},
            {'key': 'cancel', 'label': 'Avbestill', 'policy': 'full_refund'},
          ],
        },
      });
      await tester.pump(const Duration(milliseconds: 300));
      final kort = tester.getRect(find.byKey(const Key('a1_sporing_valg')));
      final panel = tester.getRect(find.byType(SpPanel));
      expect(kort.top, closeTo(panel.top + 12, 1.5), reason: 'card $kort, panel $panel');
      final deko = tester.widget<Container>(find.byKey(const Key('a1_sporing_valg'))).decoration! as BoxDecoration;
      expect(deko.color!.a, 1.0, reason: 'solid: nothing of the panel shows through');
    });

    testWidgets('V1-SPO-12: in the kitchen the panel\'s last row (chat, ring) stays on the screen, as at «På vei»', (tester) async {
      tester.view.physicalSize = const Size(440, 956);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(tester.view.reset);
      final p = payload(state: 'seen', stage: 1, label: 'Tilberedes');
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      final ring = tester.getRect(find.byKey(const Key('a1_sporing_ring')));
      expect(ring.bottom, lessThanOrEqualTo(956), reason: 'the ring button $ring fell off the bottom');
      final kjokkenTopp = tester.getRect(find.byType(SpPanel)).top;

      // V1-SPO-13: and with the food ready at the counter (still «Tilberedes» for a delivery): the same line.
      final klar = payload(state: 'ready', stage: 1, label: 'Maten er klar');
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: klar), preloaded: OpsTracking.fromJson(klar), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.getRect(find.byType(SpPanel)).top, closeTo(kjokkenTopp, 1), reason: 'the counter panel stands at the kitchen\'s line');

      // V1-SPO-14: pickup, ready at the counter: the panel at the same line, «Vis veien» and the call on the screen.
      final hent = payload(state: 'ready', stage: 2, label: 'Klar for henting', mode: 'pickup');
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: hent), preloaded: OpsTracking.fromJson(hent), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      // Its scene starts 126 down (the kitchen's 130): the same line, 4 higher.
      expect(tester.getRect(find.byType(SpPanel)).top, closeTo(kjokkenTopp - 4, 1), reason: 'pickup counter at the kitchen\'s line');
    });

    testWidgets('V1-SPO-05: the old map card says «Straks» past the end, «Like utenfor» at the door — never «00:00» / «0,0 km»', (tester) async {
      final p = payload(state: 'picked_up', stage: 2, label: 'På vei');
      final naa = DateTime.now();
      p['promised_start'] = naa.subtract(const Duration(minutes: 40)).toIso8601String();
      p['promised_end'] = naa.subtract(const Duration(minutes: 5)).toIso8601String();
      p['distance_metres'] = 12;
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_nedtelling'))).data, 'Straks');
      expect(find.text('ANKOMMER'), findsOneWidget);
      expect(find.text('ANKOMMER OM'), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_km_igjen'))).data, SporingCopy.live_box_outside);
      expect(find.text('00:00'), findsNothing);

      // A courier on the way still counts down and reads the kilometres.
      p['promised_end'] = naa.add(const Duration(minutes: 9, seconds: 30)).toIso8601String();
      p['distance_metres'] = 1400;
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 4471, api: _FakeApi(payload: p), preloaded: OpsTracking.fromJson(p), poll: false, showMap: false)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_nedtelling'))).data, matches(RegExp(r'^0\d:\d\d$')));
      expect(tester.widget<Text>(find.byKey(const Key('a1_sporing_km_igjen'))).data, contains('1,4'));
    });
  });

  testWidgets('V2-SPO-01: «Fant ikke bestillingen» and the load error have a white back key and a light status bar', (tester) async {
    for (final (api, key) in [(_Borte(), 'a1_sporing_ikke_funnet'), (_FakeApi(), 'v1_sporing_feil')]) {
      await tester.pumpWidget(_app(SporingScreen(key: UniqueKey(), orderId: 999999, api: api, poll: false, showMap: false)));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.iconTheme?.color, Colors.white, reason: key);
      expect(bar.systemOverlayStyle, SystemUiOverlayStyle.light, reason: key);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
