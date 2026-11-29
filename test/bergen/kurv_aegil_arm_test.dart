import 'package:aerend_customer/screens/bergen/kasse/kurv_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../a3/a3_fakes.dart';

/// Gamification plan Step 10 (design «Kurv · Ægils arm»): the empty basket's Ægil waves his arm over the cart.
void main() {
  testWidgets('the empty basket shows Ægil\'s waving arm', (t) async {
    await a3Bootstrap();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: KurvTom(onBrowse: () {})))));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('a1_kasse_tom')), findsOneWidget);
    expect(find.byKey(const Key('kurv-aegil-arm')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1700)); // half of the wave: it keeps painting
    expect(find.byKey(const Key('kurv-aegil-arm')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
