import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_copy_a4.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

/// V3-P9-03: the server does not answer (offline / 5xx): `ordersJson` is null.
class _UtenSvar extends OpsCustomerApi {
  _UtenSvar(this.svar);
  Map<String, dynamic>? svar;
  int kall = 0;

  @override
  Future<Map<String, dynamic>?> ordersJson({int limit = 50}) async {
    kall++;
    return svar;
  }

  @override
  Future<List<Map<String, dynamic>>> pointsLedger() async => const [];
}

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));

  testWidgets('V3-P9-03: no answer is «Fikk ikke hentet bestillingene» + Prøv igjen, not «Ingen bestillinger ennå»', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = _UtenSvar(null);
    await t.pumpWidget(a3App(BestillingerScreen(api: api)));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text(OhCopy.tom), findsNothing);
    expect(find.text(A4MegCopy.v2_meg_ordrer_ukjent), findsOneWidget);
    expect(find.byKey(const Key('oh-under')), findsNothing, reason: 'no «0 bestillinger» either');
    // An empty answer is a real «no orders».
    api.svar = {'orders': <Object>[]};
    await t.tap(find.byKey(const Key('v3_oh_feil_cta')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(api.kall, 2);
    expect(find.text(OhCopy.tom), findsOneWidget);
    expect(find.text(A4MegCopy.v2_meg_ordrer_ukjent), findsNothing);
  });
}
