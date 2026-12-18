import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';

import '../layout/reduced_motion_harness.dart';

/// V1-SW-01: the round back button is a «Tilbake» button for VoiceOver, the
/// size of the button (not the full-width list row it sits in).
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  testWidgets('V1-SW-01 Ordrehistorikk back is a 40 pt «Tilbake» button inside a list row', (tester) async {
    final h = tester.ensureSemantics();
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [Align(alignment: Alignment.centerLeft, child: OhTilbake(onTap: () => tapped++))],
        ),
      ),
    ));

    final f = find.bySemanticsLabel('Tilbake');
    expect(f, findsOneWidget);
    final node = tester.getSemantics(f);
    expect(node.rect.width, lessThan(60));
    expect(node.getSemanticsData().flagsCollection.isButton, isTrue);

    await tester.tap(find.byKey(const Key('oh-tilbake')));
    expect(tapped, 1);
    h.dispose();
  });
}
