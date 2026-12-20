import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/favourite_products.dart';
import 'package:aerend_customer/data/ops/favourite_stores.dart';
import 'package:aerend_customer/data/points/league_models.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/favoritter_screen.dart';
import 'package:aerend_customer/screens/bergen/meg/kvitteringer_screen.dart';
import 'package:aerend_customer/screens/bergen/poeng/liga_screen.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// V3-P9-10: with the server down, Kvitteringer, Bergen-ligaen and Favoritter said «none yet» as if true
/// («Ingen kvitteringer ennå», «Ikke med ennå» + a «Bli med» that could not work, «Ingen favorittbutikker ennå»).
/// Now they say they could not load and offer «Prøv igjen»; a real empty answer is still «none».
class _Kv extends OpsCustomerApi {
  List<Map<String, dynamic>>? svar;
  @override
  Future<List<Map<String, dynamic>>?> documentsSvar() async => svar;
}

class _Liga extends FakePointsApi {
  bool nede = true;
  @override
  Future<League?> league() async => nede ? null : super.league();
}

class _Favs extends OpsCustomerApi {
  bool nede = true;
  @override
  Future<Map<String, dynamic>?> favourites() async => nede ? null : {'status': 1, 'store_ids': <int>[], 'total': 0, 'stores': <Object>[]};
  @override
  Future<Map<String, dynamic>?> favouriteProducts() async => nede ? null : {'status': 1, 'product_ids': <int>[], 'total': 0, 'products': <Object>[]};
}

void main() {
  void telefon(WidgetTester t) {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  Future<void> vent(WidgetTester t, [int n = 10]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  group('A3 screens', () {
    setUpAll(() async {
      await a3Bootstrap();
      OpsCustomerApi.networkEnabled = false;
    });
    tearDownAll(() => OpsCustomerApi.networkEnabled = true);

    testWidgets('Kvitteringer: no answer is «Fikk ikke hentet kvitteringene» + Prøv igjen; an empty answer is «Ingen»', (t) async {
      telefon(t);
      final api = _Kv();
      await t.pumpWidget(MaterialApp(home: KvitteringerScreen(api: api)));
      await vent(t);
      expect(find.byKey(const Key('v3-kv-feil')), findsOneWidget);
      expect(find.byKey(const Key('ops-kv-ingen')), findsNothing);
      api.svar = const [];
      await t.tap(find.byKey(const Key('v3-kv-feil-cta')));
      await vent(t);
      expect(find.byKey(const Key('v3-kv-feil')), findsNothing);
      expect(find.byKey(const Key('ops-kv-ingen')), findsOneWidget);
      await vent(t, 40);
    });

    testWidgets('Bergen-ligaen: no answer is «Fikk ikke hentet ligaen» + Prøv igjen and a way back, not «Bli med»', (t) async {
      telefon(t);
      final api = _Liga();
      await t.pumpWidget(a3App(LigaScreen(api: api)));
      await vent(t);
      expect(find.byKey(const Key('v3-liga-feil')), findsOneWidget);
      expect(find.byKey(const Key('liga-list')), findsNothing);
      expect(find.byKey(const Key('liga-tilbake')), findsOneWidget);
      api.nede = false;
      await t.tap(find.byKey(const Key('v3-liga-feil-cta')));
      await vent(t, 30);
      expect(find.byKey(const Key('v3-liga-feil')), findsNothing);
      expect(find.byKey(const Key('liga-list')), findsOneWidget);
      await vent(t, 40);
    });
  });

  testWidgets('Favoritter: no answer is «Fikk ikke hentet favorittene» + Prøv igjen; an empty answer is «Ingen favoritt… ennå»', (t) async {
    SharedPreferences.setMockInitialValues(<String, Object>{prefUserId: 651, prefAccessToken: 'tok'});
    await initSharedPreferences();
    final api = _Favs();
    FavouriteStores.instance.reset(api: api);
    FavouriteProducts.instance.reset(api: api);
    FavoritterScreen.butikkInfo = (id) async => null;
    FavoritterScreen.ordrer = () async => [];
    A3Services.rules = () async => null;
    addTearDown(FavoritterScreen.reset);
    addTearDown(A3Services.reset);
    telefon(t);
    await t.pumpWidget(const MaterialApp(home: FavoritterScreen()));
    await vent(t);
    expect(find.byKey(const Key('v3-fav-feil')), findsOneWidget);
    expect(find.byKey(const Key('fav-butikker-tom')), findsNothing);
    api.nede = false;
    await t.tap(find.byKey(const Key('v3-fav-feil-cta')));
    await vent(t);
    expect(find.byKey(const Key('v3-fav-feil')), findsNothing);
    expect(find.byKey(const Key('fav-butikker-tom')), findsOneWidget);
    await vent(t, 40);
  });
}
