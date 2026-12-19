import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_varsler.dart';
import 'package:aerend_customer/screens/bergen/kit/live_aerend.dart';

import '../layout/reduced_motion_harness.dart';

/// V2-VAR-03: a reward / referral / league card goes to the Meg tab with the
/// points card open (`/bergen/poeng`, BergenVidere.tilMeg). It pushed
/// `/bergen/meg`, a second Meg with no tab bar and no back key.
class _Logg extends NavigatorObserver {
  final navn = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => navn.add(route.settings.name);
}

void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  final naa = DateTime(2026, 12, 19, 13, 0);

  CusVarsel v(String key, String type, String title) => CusVarsel(
    key: key,
    type: type,
    muteKey: type,
    kind: '',
    sender: 'Ægil',
    title: title,
    body: '',
    at: naa.subtract(const Duration(minutes: 5)),
    read: true,
  );

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  tearDown(() {
    HjemVarsler.reset();
    hjemLiveOrdre.value = null;
  });

  for (final type in ['belonning', 'verving', 'liga']) {
    testWidgets('a «$type» card opens /bergen/poeng, never a bare /bergen/meg', (tester) async {
      phone(tester);
      HjemVarsler.kilde = HjemVarslerKilde(
        pushes: () async => const [],
        aegil: () async => const [],
        unseen: () async => (antall: 0, sett: null),
        markerSett: () async {},
        ordre: (_) async => null,
        inbox: () async => CusInbox(items: [v('n:1', type, 'Du fikk 40 poeng')], unread: 0, mutes: const []),
      );
      final logg = _Logg();
      await tester.pumpWidget(MaterialApp(
        navigatorObservers: [logg],
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true, size: const Size(390, 844), textScaler: const TextScaler.linear(.5)),
          child: app!,
        ),
        home: Scaffold(body: VarslerPanel(naa: naa)),
      ));
      await tester.pump();
      await tester.pump();
      logg.navn.clear();
      await tester.tap(find.text('Du fikk 40 poeng'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(logg.navn, isNotEmpty);
      expect(logg.navn.first, endsWith('/bergen/poeng'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
