import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/screens/bergen/hjelp/noe_galt_sheet.dart';
import 'package:aerend_customer/screens/bergen/hjelp/support.dart';
import 'package:aerend_customer/ui/kit/ae_haptic.dart';
import 'package:aerend_customer/ui/kit/ae_kopi.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';
import 'package:aerend_customer/ui/kit/kglatt.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart' show initSharedPreferences;

import '../layout/reduced_motion_harness.dart';

/// V3-P7: a copy is copied exactly as before and is felt as a success (firm tap); P7 off: copied, silent.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  late List<AeVib> spilt;
  late List<String> utklipp;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initSharedPreferences();
    AeHaptikk.nullstill();
    KGlatt.nullstill();
    spilt = [];
    utklipp = [];
    AeHaptikk.native = (k) async => spilt.add(k);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') utklipp.add((c.arguments as Map)['text'] as String);
      return null;
    });
  });

  tearDown(() {
    AeHaptikk.nullstill();
    KFolelse.sett(const {}, ombygg: false);
  });

  test('P7 on: copied, then the firm tap', () async {
    await aeKopier('Æ-2E6-1');
    expect(utklipp, ['Æ-2E6-1']);
    expect(spilt, [AeVib.fast]);
  });

  test('P7 off: copied, no vibration (as before)', () async {
    KFolelse.sett(const {'folP7': false}, ombygg: false);
    await aeKopier('Æ-2E6-1');
    expect(utklipp, ['Æ-2E6-1']);
    expect(spilt, isEmpty);
  });

  testWidgets('a real site: «Kopier» on the noe-galt case reference copies it and is felt', (tester) async {
    tester.view.physicalSize = const Size(1320, 2868);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => visNoeGalt(
                c,
                ordre: const SupportOrdre(id: 1, kode: 'Æ-2D8', butikk: 'Red Sun', total: 750, status: 'delivered', levert: true),
                linjer: const [(1, 'Special Deluxe Menu', 750)],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('noe-galt-quality')).hitTestable().first, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('noe-galt-linje-0')).hitTestable().first, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    spilt.clear();
    await tester.tap(find.byKey(const Key('noe-galt-kopier')).hitTestable().first, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(utklipp.single, contains('Æ-2D8'));
    expect(spilt, contains(AeVib.fast));
  });
}
