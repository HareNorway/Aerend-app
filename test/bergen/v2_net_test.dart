import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/points/points_models.dart';
import 'package:aerend_customer/data/aegil/aegil_app_models.dart';
import 'package:aerend_customer/screens/common/manageAddress/manage_address_dl.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_screen.dart';
import 'package:aerend_customer/screens/bergen/kit/laster_dra.dart';
import 'package:aerend_customer/screens/bergen/poeng/premiehylla_screen.dart';

import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// UI Polish V2 Step 7: a server that fails (offline, 5xx) is said as a failure with «Prøv igjen», never as a
/// true-looking empty or zero state.
class _Nede extends FakePointsApi {
  bool nede = true;

  @override
  Future<PointsBalance?> balance() => nede ? Future<PointsBalance?>.error(Exception('GET points/balance: 500')) : super.balance();

  @override
  Future<Premiehylla?> shelf() => nede ? Future<Premiehylla?>.error(Exception('GET points/shelf: 500')) : super.shelf();
}

class _UtenBillett extends FakePointsApi {
  bool nede = true;
  int kall = 0;

  @override
  Future<Referral?> referral() {
    kall++;
    return nede ? Future<Referral?>.error(Exception('GET points/referral: 500')) : super.referral();
  }
}

void main() {
  setUpAll(() => a3Bootstrap());
  setUp(() {
    A3Services.rules = () async => null;
    A3Services.addressList = () async => const [];
  });
  tearDown(A3Services.reset);

  testWidgets('V2-NET-01: Premiehylla with balance and shelf both failing says «Fikk ikke hentet premiehylla», not «0 poeng»; «Prøv igjen» loads it', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _Nede();
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: p)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const Key('v2_hylla_feil')), findsOneWidget);
    expect(find.text('Fikk ikke hentet premiehylla'), findsOneWidget);
    expect(find.byKey(const Key('hylla-poeng')), findsNothing, reason: 'no «0 poeng» pill when the balance never came');
    expect(find.byKey(const Key('hylla-list')), findsNothing, reason: 'no shelf (Ægil velger «UTSOLGT») from no data');

    p.nede = false;
    await tester.tap(find.byKey(const Key('v2_hylla_feil_cta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const Key('v2_hylla_feil')), findsNothing);
    expect(find.byKey(const Key('hylla-list')), findsOneWidget);
    expect(find.byKey(const Key('hylla-poeng')), findsOneWidget);
  });

  testWidgets('V2-NET-02: Meg says «Fikk ikke hentet bestillingene» while the server never answered, and keeps the orders it had when a refresh fails', (tester) async {
    tester.view.physicalSize = const Size(440, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<Map<String, dynamic>>? svar;
    A3Services.orders = () async => svar;
    var adrNede = false;
    A3Services.addressList = () async => adrNede ? throw Exception('POST address-list: 500') : [AddressListItem.fromJson({'address_id': 1, 'type': 'home', 'address': 'Torggaten 9, 5014 Bergen'})];
    A3Services.addressLine = () async => null;
    Widget app() => a3App(MegScreenBody(api: FakePointsApi(), aegil: FakeAegilApi(), aegilRepo: FakeAegilRepo()));
    Future<void> vent() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 2));
    }

    String under([String rad = 'meg-rad-ordrer']) => find.descendant(of: find.byKey(Key(rad)), matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data ?? '').join(' | ');

    await tester.pumpWidget(app());
    await vent();
    expect(under(), contains('Fikk ikke hentet bestillingene'), reason: 'offline is not «no orders»');

    svar = const [];
    unawaited(tester.widget<BergenDraLaster>(find.byType(BergenDraLaster)).onRefresh!());
    await vent();
    expect(under(), contains('Ingen bestillinger ennå'), reason: 'an empty answer is «no orders»');

    svar = [
      {'id': 1, 'ordered_at': '2026-12-15T12:00:00Z'},
      {'id': 2, 'ordered_at': '2026-12-01T12:00:00Z'},
    ];
    unawaited(tester.widget<BergenDraLaster>(find.byType(BergenDraLaster)).onRefresh!());
    await vent();
    expect(under(), contains('2 bestillinger'));
    expect(under('meg-rad-adresser'), contains('Torggaten 9'));

    svar = null;
    adrNede = true;
    unawaited(tester.widget<BergenDraLaster>(find.byType(BergenDraLaster)).onRefresh!());
    await vent();
    expect(under(), contains('2 bestillinger'), reason: 'a failed refresh keeps the orders');
    expect(under('meg-rad-adresser'), contains('Torggaten 9'), reason: 'and the addresses');
  });

  testWidgets('V2-NET-05: Gullbilletten without a code (no answer, none saved) is not opened, copied or shared — it says so; with an answer it opens', (tester) async {
    tester.view.physicalSize = const Size(440, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _UtenBillett();
    // No code saved at login either (a3Bootstrap saves KARI200).
    await prefSetString(prefReferralCode, '');
    addTearDown(() => prefSetString(prefReferralCode, 'KARI200'));
    await tester.pumpWidget(a3App(MegScreenBody(api: p, aegil: FakeAegilApi(), aegilRepo: FakeAegilRepo())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));
    final forLast = p.kall;

    await tester.tap(find.byKey(const Key('meg-gullbillett')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(p.kall, forLast + 1, reason: 'asked once more');
    expect(find.text('Fikk ikke hentet gullbilletten. Prøv igjen.'), findsOneWidget);
    expect(find.byKey(const Key('meg-billett-kode')), findsNothing, reason: 'no ticket with an empty code');
    await tester.pump(const Duration(seconds: 4));

    await tester.tap(find.byKey(const Key('meg-del')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Fikk ikke hentet gullbilletten. Prøv igjen.'), findsOneWidget, reason: '«Del» does not share an empty code');
    await tester.pump(const Duration(seconds: 4));

    p.nede = false;
    await tester.tap(find.byKey(const Key('meg-gullbillett')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(const Key('meg-billett-kode')), findsOneWidget);
    expect(find.text('KARI200'), findsWidgets);
    await tester.pump(const Duration(seconds: 4));
  });
}
