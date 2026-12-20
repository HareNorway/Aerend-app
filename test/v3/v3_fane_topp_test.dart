import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/fane_topp.dart';

/// V3-P11: a tap on the active tab takes that tab's list to the top over 420 ms (Reduce Motion: at once); other
/// tabs' lists stay where they are.
void main() {
  Future<(ScrollController, ScrollController)> host(WidgetTester tester, {bool rolig = false}) async {
    final a = ScrollController(), b = ScrollController();
    late VoidCallback la, lb;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: rolig),
        child: Builder(builder: (c) {
          la = FaneTopp.lytt(0, a, () => c);
          lb = FaneTopp.lytt(3, b, () => c);
          return Row(children: [
            for (final s in [a, b])
              Expanded(child: ListView.builder(controller: s, itemCount: 100, itemBuilder: (_, i) => SizedBox(height: 80, child: Text('$i')))),
          ]);
        }),
      ),
    ));
    addTearDown(() {
      la();
      lb();
    });
    a.jumpTo(1200);
    b.jumpTo(900);
    await tester.pump();
    return (a, b);
  }

  testWidgets('the tapped tab glides to the top, the other stays', (tester) async {
    final (a, b) = await host(tester);
    FaneTopp.send(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(a.offset, inExclusiveRange(0, 1200));
    await tester.pumpAndSettle();
    expect(a.offset, 0);
    expect(b.offset, 900);
  });

  testWidgets('Reduce Motion: straight to the top', (tester) async {
    final (a, _) = await host(tester, rolig: true);
    FaneTopp.send(0);
    await tester.pump();
    expect(a.offset, 0);
  });
}
