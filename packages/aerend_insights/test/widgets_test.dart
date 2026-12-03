import 'package:aerend_insights/aerend_insights.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'insights_test.dart' show FakeTransport;

/// Insights v1.0 Step 4: the two widgets. A card scrolled half off its list is half visible; a card on a covered route
/// is not visible; a tap sends its element key (and on a tap-map screen its position from 0 to 1); a scroll is no tap.
void main() {
  late FakeTransport t;

  setUp(() async {
    t = FakeTransport();
    await Insights.start(const InsightsConfig(source: 'kunde', appVersion: '1', platform: 'android', deviceId: 'd'),
        transport: t, store: InsightsMemoryStore(), timer: false);
    await Insights.i.setConsent(true);
  });

  testWidgets('the visible share follows the scroll view and the route', (WidgetTester tester) async {
    final ScrollController sc = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 300,
          child: ListView(controller: sc, children: <Widget>[
            for (int n = 0; n < 6; n++)
              InsightsImpression(list: 'category', itemType: 'store', itemId: '$n', position: n, child: SizedBox(height: 100, child: Text('card $n'))),
          ]),
        ),
      ),
    ));
    double share(int n) {
      final dynamic s = tester.state(find.byWidgetPredicate((Widget w) => w is InsightsImpression && w.itemId == '$n', skipOffstage: false));
      return (s as dynamic).visibleFraction() as double;
    }

    expect(share(0), 1.0);
    expect(share(2), 1.0);
    sc.jumpTo(50);
    await tester.pump();
    expect(share(0), closeTo(0.5, 0.001));
    expect(share(3), closeTo(0.5, 0.001));

    Navigator.of(tester.element(find.text('card 1'))).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('over'))));
    await tester.pumpAndSettle();
    expect(share(1), 0.0, reason: 'a covered route shows nothing');
  });

  testWidgets('a tap sends the element key, with its position only where asked; a drag is no tap', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: <Widget>[
          InsightsTap(element: 'cart.pay', withPosition: true, child: ElevatedButton(onPressed: () {}, child: const Text('Betal'))),
          InsightsTap(element: 'home.search', child: GestureDetector(onTap: () {}, child: const SizedBox(width: 200, height: 100, child: Text('Søk')))),
        ]),
      ),
    ));
    await tester.tap(find.text('Betal'));
    await tester.tap(find.text('Søk'));
    await tester.drag(find.text('Søk'), const Offset(0, 60));
    final List<InsightsEvent> taps = Insights.i.queue.events.where((InsightsEvent e) => e.name == 'tap').toList();
    expect(taps.map((InsightsEvent e) => e.props['element']), <String>['cart.pay', 'home.search']);
    expect(taps.first.props['x'], isA<double>());
    expect((taps.first.props['y']! as double) < 0.2, isTrue);
    expect(taps.last.props.containsKey('x'), isFalse);
  });
}
