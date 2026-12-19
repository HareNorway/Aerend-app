import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/points/points_models.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/poeng/premiehylla_screen.dart';

import '../a3/a3_fakes.dart';

/// UI Polish V2 Step 7: a server that fails (offline, 5xx) is said as a failure with «Prøv igjen», never as a
/// true-looking empty or zero state.
class _Nede extends FakePointsApi {
  bool nede = true;

  @override
  Future<PointsBalance?> balance() => nede ? Future<PointsBalance?>.error(Exception('GET points/balance: 500')) : super.balance();

  @override
  Future<Premiehylla?> shelf() => nede ? Future<Premiehylla?>.error(Exception('GET points/shelf: 500')) : super.shelf();
}

void main() {
  setUpAll(() => a3Bootstrap());
  setUp(() {
    A3Services.rules = () async => null;
    A3Services.addressList = () async => const [];
  });
  tearDown(A3Services.reset);

  testWidgets('V2-NET-01: Premiehylla with balance and shelf both failing says «Fikk ikke hentet premiehylla», not «0 poeng»; «Prøv igjen» loads it', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _Nede();
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: p)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const Key('v2_hylla_feil')), findsOneWidget);
    expect(find.text('Fikk ikke hentet premiehylla'), findsOneWidget);
    expect(find.byKey(const Key('hylla-poeng')), findsNothing, reason: 'no «0 poeng» pill when the balance never came');
    expect(find.byKey(const Key('hylla-list')), findsNothing, reason: 'no shelf (Ægil velger «UTSOLGT») from no data');

    p.nede = false;
    await tester.tap(find.byKey(const Key('v2_hylla_feil_cta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const Key('v2_hylla_feil')), findsNothing);
    expect(find.byKey(const Key('hylla-list')), findsOneWidget);
    expect(find.byKey(const Key('hylla-poeng')), findsOneWidget);
  });
}
