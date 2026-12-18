import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/screens/bergen/kit/sveip_tilbake.dart';
import 'package:aerend_customer/screens/bergen/kit/vann_overganger.dart';

/// V1-NAV-01: the Bergen screen routes draw their own transitions and had no
/// iOS edge swipe back. [MeniskRoute] now has it (via SveipTilbake).
void main() {
  Future<void> open(WidgetTester tester, {bool canPop = true, TargetPlatform platform = TargetPlatform.iOS}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MeniskRoute<void>(
                    builder: (_) => PopScope(canPop: canPop, child: const Scaffold(body: Center(child: Text('skjerm')))),
                  ),
                ),
                child: const Text('åpne'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('åpne'));
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsOneWidget);
  }

  testWidgets('iOS: a swipe from the left edge pops a Menisk screen', (tester) async {
    await open(tester);
    await tester.dragFrom(const Offset(4, 300), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsNothing);
    expect(find.text('åpne'), findsOneWidget);
  });

  testWidgets('iOS: a short slow swipe settles back on the screen', (tester) async {
    await open(tester);
    final g = await tester.startGesture(const Offset(4, 300));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsOneWidget);
  });

  testWidgets('a drag that starts away from the edge does not pop', (tester) async {
    await open(tester);
    await tester.dragFrom(const Offset(120, 300), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsOneWidget);
  });

  testWidgets('PopScope(canPop: false) keeps the screen', (tester) async {
    await open(tester, canPop: false);
    await tester.dragFrom(const Offset(4, 300), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsOneWidget);
  });

  testWidgets('Android: no edge swipe (system back instead)', (tester) async {
    await open(tester, platform: TargetPlatform.android);
    await tester.dragFrom(const Offset(4, 300), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsOneWidget);
  });

  // V1-NAV-02: the onboarding's steps (one route) step back on the iOS swipe.
  Future<List<int>> steg(WidgetTester tester, {bool paa = true}) async {
    final n = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: KantSveip(paa: paa, onTilbake: () => n.add(1), child: const Scaffold(body: Center(child: Text('steg')))),
      ),
    );
    return n;
  }

  testWidgets('KantSveip: a long swipe from the edge steps back once', (tester) async {
    final n = await steg(tester);
    await tester.dragFrom(const Offset(4, 300), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(n, [1]);
  });

  testWidgets('KantSveip: a short slow swipe, a mid-screen drag or paa:false do nothing', (tester) async {
    final n = await steg(tester);
    final g = await tester.startGesture(const Offset(4, 300));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g.up();
    await tester.dragFrom(const Offset(150, 300), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(n, isEmpty);
    final m = await steg(tester, paa: false);
    await tester.dragFrom(const Offset(4, 300), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(m, isEmpty);
  });

  testWidgets('SveipTilbakeRute: a route whose transition changes shape while moving still pops on the swipe', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(_FormRute(builder: (_) => const Scaffold(body: Center(child: Text('skjerm'))))),
                child: const Text('åpne'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('åpne'));
    await tester.pumpAndSettle();
    // Frames between the moves, as on a phone: the tree changes shape mid-swipe.
    final g = await tester.startGesture(const Offset(4, 300));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('skjerm'), findsNothing);
  });
}

/// Like LiveApneRoute: the bare page at rest, a Stack around it while moving.
class _FormRute extends PageRouteBuilder<void> with SveipTilbakeRute<void> {
  _FormRute({required WidgetBuilder builder})
    : super(
        pageBuilder: (c, _, _) => builder(c),
        transitionsBuilder: (c, a, _, child) =>
            a.status == AnimationStatus.completed ? child : Stack(children: [Opacity(opacity: a.value, child: child)]),
      );
}
