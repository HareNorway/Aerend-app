import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/meg/meg_ark.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_copy.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_nav.dart';

import '../layout/reduced_motion_harness.dart';

/// V2-A11Y-01 (Step 7 back sweep): round back / close keys and the search orb had no screen-reader name, and the
/// orb (tap-down / tap-up) had no tap action at all.
void main() {
  setUpAll(bootstrapGlobals);

  testWidgets('V2-A11Y-01: the search orb is «Søk» with a tap that opens search, then «Lukk»', (tester) async {
    final h = tester.ensureSemantics();
    final open = ValueNotifier(false);
    addTearDown(open.dispose);
    final aegil = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: BergenBottomNav(index: 0, onTab: (_) {}, cartCount: ValueNotifier(0), onSearch: (_) {}, onAegil: aegil.add, showHint: false, searchOpen: open),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.bySemanticsLabel(BergenCopy.sok), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel(BergenCopy.sok));
    await tester.pump(const Duration(milliseconds: 600));
    expect(open.value, isTrue);
    expect(find.bySemanticsLabel(BergenCopy.lukk), findsOneWidget);
    tester.semantics.longPress(find.semantics.byLabel(BergenCopy.lukk));
    await tester.pump(const Duration(milliseconds: 600));
    expect(aegil, hasLength(1));
    h.dispose();
  });

  testWidgets('V2-A11Y-01: a Meg sheet\'s ✕ is «Lukk» and closes it', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) => TextButton(onPressed: () => showMegArk<void>(context, title: 'Ark', mork: true), child: const Text('åpne'))),
      ),
    ));
    await tester.tap(find.text('åpne'));
    await tester.pumpAndSettle();
    expect(find.text('Ark'), findsOneWidget);
    expect(find.bySemanticsLabel(BergenCopy.lukk), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel(BergenCopy.lukk));
    await tester.pumpAndSettle();
    expect(find.text('Ark'), findsNothing);
    h.dispose();
  });
}
