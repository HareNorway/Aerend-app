import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/common/home/bergen/bergen_copy.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_rails.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../layout/reduced_motion_harness.dart';

/// V3-P10: an empty Hjem rail gets one way on («Se alle i Utforsk»); P10 off or no action: the line alone.
void main() {
  setUpAll(() => bootstrapGlobals(locale: 'no'));

  Widget host(Widget rail) => MaterialApp(home: Scaffold(backgroundColor: const Color(0xFF173E48), body: Center(child: rail)));

  testWidgets('empty stores and products rails offer Utforsk', (tester) async {
    var n = 0;
    await tester.pumpWidget(host(Column(children: [
      BergenStoreRail(stores: const [], onOpen: (_) {}, onTom: () => n++),
      BergenProductRail(products: const [], onOpen: (_) {}, onAdd: (_) {}, onTom: () => n++),
    ])));
    expect(find.text(BergenCopy.noStoresYet), findsOneWidget);
    expect(find.text(BergenCopy.tomUtforsk), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('v3-rail-tom-butikker')));
    await tester.tap(find.byKey(const Key('v3-rail-tom-varer')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(n, 2);
  });

  testWidgets('P10 off, or no action: the line alone (as before)', (tester) async {
    KFolelse.sett(const {'folP10': false}, ombygg: false);
    addTearDown(() => KFolelse.sett(const {}, ombygg: false));
    await tester.pumpWidget(host(BergenStoreRail(stores: const [], onOpen: (_) {}, onTom: () {})));
    expect(find.text(BergenCopy.tomUtforsk), findsNothing);
    KFolelse.sett(const {}, ombygg: false);
    await tester.pumpWidget(host(BergenStoreRail(key: const Key('b'), stores: const [], onOpen: (_) {})));
    expect(find.text(BergenCopy.tomUtforsk), findsNothing);
  });
}
