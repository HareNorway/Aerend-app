import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/screens/bergen/meg/varsler_innst.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_routes.dart' show BergenRoutes;
import 'package:aerend_customer/screens/bergen/meg/mork_rad.dart' show MorkBryter;

import '../layout/reduced_motion_harness.dart';

/// V3-P12: a notification switch moves at once (it waited for the server); a failed save puts back only that
/// switch with «ikke lagret»; P12 off: it waits, as before.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  const ready = CusVarselType(type: 'customer.order.ready', cls: 'operational', label: 'Klar', alwaysOn: false, push: true, inApp: true, sound: true);

  Future<Completer<CusVarselPrefs?>> host(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    late Completer<CusVarselPrefs?> svar;
    VarslerInnstScreen.kilde = VarslerInnstKilde(
      hent: () async => const CusVarselPrefs(types: [ready]),
      lagre: (t, {push, lyd}) {
        svar = Completer<CusVarselPrefs?>();
        return svar.future;
      },
      samtykke: (_) async => true,
    );
    addTearDown(() => VarslerInnstScreen.kilde = VarslerInnstKilde.standard());
    await tester.pumpWidget(MaterialApp(
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: const TextScaler.linear(.5)),
        child: app!,
      ),
      home: const Scaffold(body: VarslerInnstScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('push-customer.order.ready')));
    await tester.pump();
    return svar;
  }

  bool push(WidgetTester tester) => tester.widget<MorkBryter>(find.descendant(of: find.byKey(const Key('push-customer.order.ready')), matching: find.byType(MorkBryter))).paa;

  testWidgets('P12 on: the switch moves at once; a failed save puts it back with «ikke lagret»', (tester) async {
    final svar = await host(tester);
    expect(push(tester), isFalse, reason: 'moved before the server answered');
    svar.complete(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(push(tester), isTrue);
    expect(find.text(BergenRoutes.ikkeLagret), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('P12 on: a good save keeps the server\'s answer', (tester) async {
    final svar = await host(tester);
    svar.complete(const CusVarselPrefs(types: [CusVarselType(type: 'customer.order.ready', cls: 'operational', label: 'Klar', alwaysOn: false, push: false, inApp: true, sound: true)]));
    await tester.pump();
    expect(push(tester), isFalse);
    expect(find.text(BergenRoutes.ikkeLagret), findsNothing);
  });

  testWidgets('P12 off: it waits for the server, as before', (tester) async {
    KFolelse.sett(const {'folP12': false}, ombygg: false);
    addTearDown(() => KFolelse.sett(const {}, ombygg: false));
    final svar = await host(tester);
    expect(push(tester), isTrue);
    svar.complete(null);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
  });
}
