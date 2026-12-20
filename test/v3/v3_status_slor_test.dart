import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/favourite_products.dart';
import 'package:aerend_customer/data/ops/favourite_stores.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/kit/bergen_status_slor.dart';
import 'package:aerend_customer/screens/bergen/meg/a3_services.dart';
import 'package:aerend_customer/screens/bergen/meg/bestillinger_screen.dart';
import 'package:aerend_customer/screens/bergen/meg/favoritter_screen.dart';
import 'package:aerend_customer/ui/kit/kfolelse.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// V3-HO-01 (D-R39): cards no longer scroll bare under the status-bar clock
/// on Ordrehistorikk / Favoritter; a band of the screen's own background
/// fades them out, and Favoritter's sticky tabs pin below the clock.
class _Favs extends OpsCustomerApi {
  final Set<int> server = {for (var i = 1; i <= 8; i++) i};

  @override
  Future<Map<String, dynamic>?> favourites() async => {
    'status': 1,
    'store_ids': server.toList(),
    'total': server.length,
    'stores': [
      for (final id in server) {'store_id': id, 'name': 'Butikk $id', 'eta_minutes': 25, 'open': true},
    ],
  };

  @override
  Future<Map<String, dynamic>?> favouriteProducts() async => {'status': 1, 'product_ids': <int>[], 'total': 0, 'products': <Object>[]};
}

class _Ordrer extends OpsCustomerApi {
  @override
  Future<Map<String, dynamic>?> ordersJson({int limit = 50}) async => {'orders': <Object>[]};

  @override
  Future<List<Map<String, dynamic>>> pointsLedger() async => const [];
}

const _topp = 50.0;

void _skjerm(WidgetTester t) {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: _topp);
  addTearDown(t.view.reset);
}

Future<void> _favoritter(WidgetTester t) async {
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
  _skjerm(t);
  await t.pumpWidget(const MaterialApp(home: FavoritterScreen()));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  tearDown(() => KFolelse.sett({}, ombygg: false));

  testWidgets('the band covers the status bar (+ ekstra) and is gone with folelse:false or no status bar', (t) async {
    Widget app() => MaterialApp(home: Stack(children: [Positioned.fill(child: BergenStatusSlor(bakgrunn: Container(color: Colors.teal)))]));
    _skjerm(t);
    await t.pumpWidget(app());
    final band = find.byKey(const Key('v3-status-slor'));
    expect(band, findsOneWidget);
    expect(t.getSize(band).height, _topp + 18);
    expect(t.getTopLeft(band).dy, 0);

    KFolelse.sett({'folelse': false}, ombygg: false);
    await t.pumpWidget(Container());
    await t.pumpWidget(app());
    expect(band, findsNothing);

    KFolelse.sett({}, ombygg: false);
    t.view.padding = FakeViewPadding.zero;
    await t.pumpWidget(Container());
    await t.pumpWidget(app());
    expect(band, findsNothing);
  });

  testWidgets('Ordrehistorikk: the band sits over the status bar, on top of the list', (t) async {
    await a3Bootstrap(prefs: {prefUserId: 656, prefAccessToken: 'tok', prefContactNumber: '41234567'});
    _skjerm(t);
    await t.pumpWidget(a3App(BestillingerScreen(api: _Ordrer())));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    final band = find.byKey(const Key('v3-status-slor'));
    expect(band, findsOneWidget);
    expect(t.getTopLeft(band).dy, 0);
    expect(t.getSize(band).height, _topp + 18);
  });

  testWidgets('Favoritter: the sticky tabs pin below the clock, under the band', (t) async {
    await _favoritter(t);
    expect(find.byKey(const Key('v3-status-slor')), findsOneWidget);
    final fane = find.byKey(const Key('fav-fane-butikker'));
    final hvile = t.getTopLeft(fane).dy;
    await t.drag(find.byKey(const Key('fav-liste')), const Offset(0, -700));
    await t.pump(const Duration(seconds: 1));
    final pinnet = t.getTopLeft(fane).dy;
    expect(pinnet, lessThan(hvile), reason: 'the list scrolled');
    expect(pinnet, greaterThanOrEqualTo(_topp), reason: 'the tabs are not under the clock');
    // The cards still slide up under the band: the list does not clip.
    expect(t.widget<CustomScrollView>(find.byKey(const Key('fav-liste'))).clipBehavior, Clip.none);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('Favoritter with folelse:false keeps the old layout (tabs pin at the very top)', (t) async {
    KFolelse.sett({'folelse': false}, ombygg: false);
    await _favoritter(t);
    expect(find.byKey(const Key('v3-status-slor')), findsNothing);
    final fane = find.byKey(const Key('fav-fane-butikker'));
    await t.drag(find.byKey(const Key('fav-liste')), const Offset(0, -700));
    await t.pump(const Duration(seconds: 1));
    expect(t.getTopLeft(fane).dy, lessThan(_topp));
    expect(t.widget<CustomScrollView>(find.byKey(const Key('fav-liste'))).clipBehavior, Clip.hardEdge);
    await t.pump(const Duration(seconds: 4));
  });
}
