import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/sok_models.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/sok/sok_copy.dart';
import 'package:aerend_customer/screens/bergen/sok/sok_screen.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P9-02: a search the server never answered is not «Ingen treff».
class _FeilApi extends OpsCustomerApi {
  int kall = 0;
  bool feiler = true;

  @override
  Future<List<String>> trending() async => const [];

  @override
  Future<List<SokTrend>> trendingItems() async => const [];

  @override
  Future<Map<String, dynamic>?> mission() async => null;

  @override
  Future<SokTreff> search(String query, {double? lat, double? lng}) async {
    kall++;
    return feiler
        ? const SokTreff(feilet: true)
        : const SokTreff(
            butikker: [SokButikk(id: 7, name: 'Sushi Bar', open: true)],
          );
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await bootstrapGlobals();
  });

  test('flett: failed only when every part failed', () {
    expect(SokTreff.flett(const [SokTreff(feilet: true), SokTreff(feilet: true)]).feilet, isTrue);
    expect(SokTreff.flett(const [SokTreff(feilet: true), SokTreff()]).feilet, isFalse);
    expect(SokTreff.flett(const []).feilet, isFalse);
  });

  testWidgets('a failed search says so and retries, not «Ingen treff»', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FeilApi();
    await tester.pumpWidget(MaterialApp(home: SokScreen(api: api)));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'sushi');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byKey(const Key('a1_sok_ingen')), findsNothing);
    expect(find.byKey(const Key('v3_sok_feil')), findsOneWidget);
    expect(find.text(SokCopy.a1_sok_feil_title), findsOneWidget);

    api.feiler = false;
    await tester.ensureVisible(find.byKey(const Key('v3_sok_feil_cta')));
    await tester.tap(find.byKey(const Key('v3_sok_feil_cta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.kall, 2);
    expect(find.byKey(const Key('v3_sok_feil')), findsNothing);
    expect(find.text('Sushi Bar'), findsWidgets);
  });
}
