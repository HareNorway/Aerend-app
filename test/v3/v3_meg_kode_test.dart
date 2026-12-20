import 'package:aerend_customer/data/points/points_models.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_harness.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_copy_a4.dart';
import 'package:aerend_customer/screens/bergen/meg/meg_screen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

/// The prefs save fails (offline / 5xx): `updatePrefs` gives null.
class _LagringFeiler extends FakePointsApi {
  @override
  Future<CustomerPrefs?> updatePrefs({bool? alwaysCode, bool? doorProfileConsent, bool markNotificationsSeen = false}) async {
    calls.add('prefs:$alwaysCode');
    return null;
  }
}

void main() {
  setUpAll(() => a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'}));

  testWidgets('V3-MEG-01: «Krev kode» save fails → «Fikk ikke lagret», not «Kode kreves alltid»', (t) async {
    t.view.physicalSize = const Size(390, 4200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    HjemHarness.megArk = 'kode';
    final api = _LagringFeiler();
    await t.pumpWidget(a3App(MegScreenBody(api: api, aegil: FakeAegilApi(), aegilRepo: FakeAegilRepo())));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('meg-kode-sheet')), findsOneWidget);
    await t.tap(find.text(A4MegCopy.a4_meg_slaa_paa));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(api.calls, contains('prefs:true'));
    expect(find.text(A4MegCopy.a4_meg_kode_alltid), findsNothing);
    expect(find.text(A4MegCopy.a4_meg_lagret_feil), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
  });
}
