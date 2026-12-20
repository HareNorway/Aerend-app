import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/screens/bergen/meg/varsler_innst.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P9-05: «Fikk ikke hentet innstillingene» gets a «Prøv igjen» that loads again (it was text only).
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  testWidgets('a failed read offers a retry that loads the settings', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var kall = 0;
    VarslerInnstScreen.kilde = VarslerInnstKilde(
      hent: () async {
        kall++;
        if (kall == 1) return null;
        return const CusVarselPrefs(types: [
          CusVarselType(type: 'customer.order.ready', cls: 'operational', label: 'Klar', alwaysOn: true, push: true, inApp: true, sound: true),
        ]);
      },
      lagre: (t, {push, lyd}) async => null,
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
    expect(find.byKey(const Key('varsler-innst-tomt')), findsOneWidget);

    await tester.tap(find.byKey(const Key('v3_vi_prov_igjen')));
    await tester.pumpAndSettle();
    expect(kall, 2);
    expect(find.byKey(const Key('varsler-innst-tomt')), findsNothing);
    expect(find.byKey(const Key('varsler-innst')), findsOneWidget);
  });
}
