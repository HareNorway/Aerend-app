import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/data/points/league_models.dart';
import 'package:aerend_customer/data/points/points_models.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/kit/laster_dra.dart';
import 'package:aerend_customer/screens/bergen/meg/kvitteringer_screen.dart';
import 'package:aerend_customer/screens/bergen/poeng/liga_screen.dart';
import 'package:aerend_customer/screens/bergen/poeng/premiehylla_screen.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';

import '../a3/a3_fakes.dart';

/// V3-P6: Premiehylla, Bergen-ligaen and Kvitteringer take the design's pull (`scrollLaster`): a pull past the
/// arm line reloads the screen (Kvitteringer had Material's spinner).
class _Kv extends OpsCustomerApi {
  int n = 0;
  @override
  Future<List<Map<String, dynamic>>?> documentsSvar() async {
    n++;
    return const [];
  }
}

class _Poeng extends FakePointsApi {
  int liga = 0, saldo = 0;
  @override
  Future<League?> league() {
    liga++;
    return super.league();
  }

  @override
  Future<PointsBalance?> balance() {
    saldo++;
    return super.balance();
  }
}

void main() {
  setUpAll(() async {
    await a3Bootstrap();
    OpsCustomerApi.networkEnabled = false;
  });

  Future<void> trekk(WidgetTester tester, Finder liste) async {
    expect(find.ancestor(of: liste, matching: find.byType(BergenDraLaster)), findsOneWidget);
    final g = await tester.startGesture(tester.getTopLeft(liste) + const Offset(60, 40));
    for (var i = 0; i < 22; i++) {
      await g.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> ferdig(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void telefon(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('Kvitteringer: a pull reloads the documents', (tester) async {
    telefon(tester);
    final api = _Kv();
    await tester.pumpWidget(MaterialApp(home: KvitteringerScreen(api: api)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.n, 1);
    await trekk(tester, find.byKey(const Key('ops-kvitteringer')));
    expect(api.n, 2);
    await ferdig(tester);
  });

  testWidgets('Bergen-ligaen: a pull reloads the league', (tester) async {
    telefon(tester);
    final api = _Poeng();
    await tester.pumpWidget(a3App(LigaScreen(api: api)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final for_ = api.liga;
    await trekk(tester, find.byKey(const Key('liga-list')));
    expect(api.liga, for_ + 1);
    await ferdig(tester);
  });

  testWidgets('Premiehylla: a pull reloads the shelf', (tester) async {
    telefon(tester);
    final api = _Poeng();
    await tester.pumpWidget(a3App(PremiehyllaScreen(api: api)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final for_ = api.saldo;
    await trekk(tester, find.byKey(const Key('hylla-list')));
    expect(api.saldo, for_ + 1);
    await ferdig(tester);
  });

  testWidgets('P6 off: Kvitteringer keeps Material\'s pull, Liga has none (as before)', (tester) async {
    telefon(tester);
    KFolelse.sett(const {'folP6': false}, ombygg: false);
    addTearDown(() => KFolelse.sett(const {}, ombygg: false));
    await tester.pumpWidget(MaterialApp(home: KvitteringerScreen(api: _Kv())));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BergenDraLaster), findsNothing);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    await tester.pumpWidget(a3App(LigaScreen(api: _Poeng())));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final dra = tester.widget<BergenDraLaster>(find.byType(BergenDraLaster));
    expect(dra.aktiv, isFalse);
    await ferdig(tester);
  });
}
