import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aerend_customer/data/ops/sok_models.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/bergen_routes_agil1.dart';
import 'package:aerend_customer/screens/bergen/butikk/butikk_screen.dart';
import 'package:aerend_customer/screens/bergen/sok/sok_copy.dart';
import 'package:aerend_customer/screens/bergen/sok/sok_screen.dart';
import 'package:aerend_customer/utils/utils.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_nav.dart';

import '../layout/reduced_motion_harness.dart';

/// Søk (Launch prototype, Step 4): the overview (Nylige søk, Spør Ægil,
/// Populært i Bergen nå, Ukens oppdrag), trending falling back to hidden on
/// failure, recent searches in local storage, and the wish rule.
class _FakeApi extends OpsCustomerApi {
  _FakeApi({
    this.terms = const [],
    this.missionPayload,
    this.treff = const SokTreff(),
    this.trendingFails = false,
  });

  final List<String> terms;
  final Map<String, dynamic>? missionPayload;
  final SokTreff treff;
  final bool trendingFails;
  final List<String> searched = [];

  @override
  Future<List<String>> trending() async => trendingFails ? const [] : terms;

  @override
  Future<List<SokTrend>> trendingItems() async => trendingFails
      ? const []
      : [for (var i = 0; i < terms.length; i++) SokTrend(terms[i], 30 - i)];

  @override
  Future<Map<String, dynamic>?> mission() async => missionPayload;

  @override
  Future<SokTreff> search(String query, {double? lat, double? lng}) async {
    searched.add(query);
    return treff;
  }
}

Widget _app(Widget child) => MaterialApp(home: child);

void _frame(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(bootstrapGlobals);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await bootstrapGlobals();
  });

  test('the wish rule: four words, a question, or an errand word', () {
    expect(SokScreen.isWish('sushi'), isFalse);
    expect(SokScreen.isWish('tacokveld for fire under 500 kr'), isTrue);
    expect(SokScreen.isWish('reker under 100 kr'), isTrue);
    expect(SokScreen.isWish('finnes det reker?'), isTrue);
    expect(SokScreen.isWish('kanelboller'), isFalse);
  });

  test('/bergen/sok is in the agil-1 route map', () {
    expect(bergenRoutesAgil1().containsKey('/bergen/sok'), isTrue);
  });

  testWidgets('overview: Nylige søk, Spør Ægil, Populært nå, the mission', (
    tester,
  ) async {
    _frame(tester);
    await tester.pumpWidget(
      _app(
        SokScreen(
          api: _FakeApi(
            terms: ['fiskesuppe', 'kanelboller'],
            missionPayload: {
              'mission': {
                'title': 'Prøv Nordnes Fisk',
                'body': 'Én bestilling teller.',
                'points': 50,
              },
            },
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('a1_sok_title')), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_aegil_card')), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_populaert')), findsOneWidget);
    expect(find.text('fiskesuppe'), findsOneWidget);
    expect(find.text('30 søk'), findsOneWidget); // the week's count
    // No searches yet: the section says so.
    expect(find.byKey(const Key('a1_sok_nylig')), findsOneWidget);
    expect(
      find.text('Ingen søk ennå. Det du søker etter, dukker opp her.'),
      findsOneWidget,
    );
    // The mission sits below the fold of the lazy panel.
    await tester.dragUntilVisible(
      find.byKey(const Key('a1_sok_oppdrag')),
      find.byType(ListView),
      const Offset(0, -120),
    );
    expect(find.byKey(const Key('a1_sok_oppdrag')), findsOneWidget);
    expect(find.text('Prøv Nordnes Fisk'), findsOneWidget);
    expect(find.text('Én bestilling teller.'), findsOneWidget);
    expect(find.text('+50 p'), findsOneWidget);
  });

  testWidgets('trending and the mission fall back to hidden', (tester) async {
    _frame(tester);
    await tester.pumpWidget(
      _app(SokScreen(api: _FakeApi(trendingFails: true))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('a1_sok_populaert')), findsNothing);
    expect(find.byKey(const Key('a1_sok_oppdrag')), findsNothing);
  });

  testWidgets('a wish shows the banner and still lists hits', (tester) async {
    _frame(tester);
    final api = _FakeApi();
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('a1_sok_field')),
      'tacokveld for fire under 500 kr',
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byKey(const Key('a1_sok_onske')), findsOneWidget);
    // V1-SOK-04: its words, not the sentence («fire» is a number).
    expect(api.searched, ['tacokveld']);
    expect(find.byKey(const Key('a1_sok_aegil_card')), findsNothing);
    // A wish never shows the no-hits card.
    expect(find.byKey(const Key('a1_sok_ingen')), findsNothing);
  });

  testWidgets('hits render shops and products with the compare footer', (
    tester,
  ) async {
    _frame(tester);
    final api = _FakeApi(
      treff: const SokTreff(
        butikker: [
          SokButikk(id: 4, name: 'Nordnes Fisk', etaMinutes: 25, rating: '4,8'),
        ],
        produkter: [
          SokProdukt(
            id: 9,
            name: 'Fiskesuppe',
            storeId: 4,
            storeName: 'Nordnes Fisk',
            price: 179,
          ),
        ],
      ),
    );
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'fiskesuppe');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(api.searched, ['fiskesuppe']);
    expect(find.byKey(const Key('a1_sok_treff')), findsOneWidget);
    expect(find.text('Nordnes Fisk'), findsWidgets);
    expect(find.text('179 kr'), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_vanlig_footer')), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_ingen')), findsNothing);
  });

  testWidgets('V1-SOK-03: product prices in Norwegian money («39,90 kr», «1 299 kr»)', (tester) async {
    _frame(tester);
    final api = _FakeApi(
      treff: const SokTreff(
        produkter: [
          SokProdukt(id: 10, name: 'Fiskeboller', storeId: 4, storeName: 'Nordnes Fisk', price: 39.9),
          SokProdukt(id: 11, name: 'Fiskefat', storeId: 4, storeName: 'Nordnes Fisk', price: 1299),
        ],
      ),
    );
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'fisk');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('39,90 kr'), findsOneWidget);
    expect(find.text('1 299 kr'), findsOneWidget);
    expect(find.text('39.90 kr'), findsNothing);
  });

  test('V1-SOK-04: a wish searches its words, not the whole sentence', () {
    expect(SokScreen.nokkelord('kylling til middag under 200 kr'), ['kylling', 'middag']);
    expect(SokScreen.nokkelord('noe billig sushi'), ['sushi']);
    expect(SokScreen.nokkelord('noe billig til meg'), isEmpty);
    expect(SokScreen.nokkelord('pizza med ost og skinke til fredag'), ['skinke', 'fredag']);
  });

  testWidgets('V1-SOK-04: hits under the Ægil card for a wish (design S-07)', (tester) async {
    _frame(tester);
    final api = _FakeApi(
      treff: const SokTreff(
        produkter: [SokProdukt(id: 12, name: 'Kylling Satay', storeId: 4, storeName: 'Wok', price: 139)],
      ),
    );
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'kylling til middag under 200 kr');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(api.searched, ['kylling', 'middag']);
    expect(find.byKey(const Key('a1_sok_onske')), findsOneWidget);
    // Both words found it; it is listed once.
    expect(find.text('Kylling Satay'), findsOneWidget);
  });

  testWidgets('T1 ORD-12: a paused store reads «Stengt · åpner igjen HH:MM»', (tester) async {
    _frame(tester);
    final api = _FakeApi(
      treff: const SokTreff(
        butikker: [
          SokButikk(id: 95, name: 'Red Sun (Test)', category: 'Sunglasses', etaMinutes: 15, open: false, paused: true, reopensAt: '10:19'),
          SokButikk(id: 96, name: 'Red Sun', category: 'Sunglasses', etaMinutes: 15, open: false),
          SokButikk(id: 97, name: 'Red Sun Auto', category: 'Sunglasses', open: false, paused: true),
        ],
      ),
    );
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'Red Sun');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.text('Sunglasses · 15 min · ${SokCopy.a1_sok_pauset('10:19')}'), findsOneWidget);
    expect(SokCopy.a1_sok_pauset('10:19'), 'Stengt · åpner igjen 10:19');
    // Closed by its hours: «Stengt» as before; an auto-pause without an end: «åpner igjen snart».
    expect(find.text('Sunglasses · 15 min · ${SokCopy.a1_sok_closed}'), findsOneWidget);
    expect(find.text('Sunglasses · ${SokCopy.a1_sok_pauset(null)}'), findsOneWidget);
  });

  testWidgets('no hits shows the Ægil fallback', (tester) async {
    _frame(tester);
    await tester.pumpWidget(_app(SokScreen(api: _FakeApi())));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'zzzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.byKey(const Key('a1_sok_ingen')), findsOneWidget);
    // The compare card and the no-hits card both name the query.
    expect(find.textContaining('«zzzz»'), findsNWidgets(2));
    expect(find.byKey(const Key('a1_sok_vanlig_footer')), findsOneWidget);
  });

  testWidgets('a submitted search is remembered locally, last six', (
    tester,
  ) async {
    _frame(tester);
    for (var i = 0; i < 10; i++) {
      SokScreen.remember('term $i');
    }
    expect(SokScreen.readRecent().length, 6);
    expect(SokScreen.readRecent().first, 'term 9');

    await tester.pumpWidget(_app(SokScreen(api: _FakeApi())));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('a1_sok_nylig')), findsOneWidget);
    expect(find.text('term 9'), findsOneWidget);
  });

  testWidgets('Nylige søk: a chip fills the field, ✕ forgets it, Tøm clears', (
    tester,
  ) async {
    _frame(tester);
    SokScreen.remember('gavekort');
    SokScreen.remember('laksesashimi');
    SokScreen.remember('sushi');
    final field = TextEditingController();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      _app(SokScreen(api: _FakeApi(), controller: field, onClose: () {})),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('sushi'), findsOneWidget);
    expect(find.text('Akkurat nå'), findsNWidgets(3));

    await tester.tap(find.text('laksesashimi'));
    await tester.pump();
    expect(field.text, 'laksesashimi');

    field.clear();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Tøm, then each chip's term and its ✕: index 2 is the ✕ on "sushi".
    final x = find.descendant(
      of: find.byKey(const Key('a1_sok_nylig')),
      matching: find.byType(GestureDetector),
    );
    await tester.tap(x.at(2));
    await tester.pump();
    expect(SokScreen.readRecent(), ['laksesashimi', 'gavekort']);

    await tester.tap(find.byKey(const Key('a1_sok_tom_nylig')));
    await tester.pump();
    expect(SokScreen.readRecent(), isEmpty);
    expect(
      find.text('Ingen søk ennå. Det du søker etter, dukker opp her.'),
      findsOneWidget,
    );
  });

  testWidgets('in the shell, the nav field drives Søk', (tester) async {
    _frame(tester);
    final field = TextEditingController();
    addTearDown(field.dispose);
    var closed = false;
    final api = _FakeApi(
      treff: const SokTreff(
        butikker: [SokButikk(id: 4, name: 'Burger King', etaMinutes: 18)],
      ),
    );
    await tester.pumpWidget(
      _app(
        SokScreen(api: api, controller: field, onClose: () => closed = true),
      ),
    );
    await tester.pump();

    // No field of its own: the nav's field is the only input.
    expect(find.byKey(const Key('a1_sok_field')), findsNothing);
    expect(find.byKey(const Key('a1_sok_aegil_card')), findsOneWidget);

    field.text = 'bur';
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(api.searched, ['bur']);
    expect(find.byKey(const Key('a1_sok_treff')), findsOneWidget);
    expect(find.text('Burger King'), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_aegil_card')), findsNothing);

    field.clear();
    await tester.pump();
    expect(find.byKey(const Key('a1_sok_aegil_card')), findsOneWidget);
    expect(closed, isFalse);
  });

  // V1-SOK-01: Søk pushed over a screen that has the shell's nav (the Meg tab's
  // global key mounted) builds its own copy of the nav; closing it must not
  // mount that key twice (it asserted «_dependents.isEmpty» on the simulator).
  testWidgets('standalone over the shell nav, closing does not clash the Meg key', (tester) async {
    _frame(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 100,
                  top: 100,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SokScreen(api: _FakeApi()),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: BergenBottomNav(
                    index: 0,
                    onTab: (_) {},
                    cartCount: ValueNotifier<int>(0),
                    onSearch: (_) {},
                    onAegil: (_) {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SokScreen), findsOneWidget);
    final orb =
        tester.getBottomRight(find.byType(SokScreen)) - const Offset(43, 45);
    await tester.tapAt(orb);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(SokScreen), findsNothing);
    expect(tester.takeException(), isNull);
    expect(BergenBottomNav.megTabKey.currentContext, isNotNull);
  });

  testWidgets('standalone, the nav X closes the route', (tester) async {
    _frame(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SokScreen(api: _FakeApi()),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SokScreen), findsOneWidget);
    expect(find.byKey(const Key('a1_sok_field')), findsOneWidget);

    // The orb (now an X) sits bottom-right.
    final orb =
        tester.getBottomRight(find.byType(SokScreen)) - const Offset(43, 45);
    await tester.tapAt(orb);
    await tester.pump();
    // The search pill closes first (~350 ms fade), then the route pops.
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(SokScreen), findsNothing);
  });

  testWidgets('Søk respects reduced motion', (tester) async {
    _frame(tester);
    await expectRespectsReducedMotion(
      tester,
      () => SokScreen(
        api: _FakeApi(
          terms: ['fiskesuppe'],
          missionPayload: {
            'mission': {'title': 'Prøv Nordnes Fisk', 'points': 50},
          },
        ),
      ),
    );
  });

  testWidgets('the nav orb opens Søk mode and Enter keeps it open', (
    tester,
  ) async {
    _frame(tester);
    final open = ValueNotifier(false);
    final field = TextEditingController();
    addTearDown(open.dispose);
    addTearDown(field.dispose);
    final searched = <String>[];
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: BergenBottomNav(
              index: 0,
              onTab: (_) {},
              cartCount: ValueNotifier(0),
              onSearch: searched.add,
              onAegil: (_) {},
              showHint: false,
              searchController: field,
              searchOpen: open,
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(390 - 43, 844 - 45));
    await tester.pump(const Duration(milliseconds: 500));
    expect(open.value, isTrue);

    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'bur');
    expect(field.text, 'bur');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(searched, ['bur']);
    expect(open.value, isTrue);

    // With text (or focus) the orb spins away and the field takes its
    // place (`orbSkjulOp`); cleared and let go, the orb is back to close.
    await tester.tap(find.byKey(const Key('a1_sok_null')));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tapAt(const Offset(390 - 43, 844 - 45));
    await tester.pump(const Duration(milliseconds: 500));
    expect(open.value, isFalse);
    expect(field.text, isEmpty);
  });

  testWidgets('tapping a product opens its store for the sheet, not the cart', (
    tester,
  ) async {
    _frame(tester);
    OpsCustomerApi.networkEnabled = false;
    addTearDown(() => OpsCustomerApi.networkEnabled = true);
    final api = _FakeApi(
      treff: const SokTreff(
        produkter: [
          SokProdukt(
            id: 56,
            name: 'Classic Fries',
            storeId: 6,
            storeName: 'Holy Cow',
            price: 59,
          ),
        ],
      ),
    );
    await tester.pumpWidget(_app(SokScreen(api: api)));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('a1_sok_field')), 'fries');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Classic Fries'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // `gaa('butikk')` + `produkt`: the store route, asked to open product 56.
    final butikk = tester.widget<ButikkScreen>(find.byType(ButikkScreen));
    expect(butikk, isNotNull);
    final route = ModalRoute.of(tester.element(find.byType(ButikkScreen)))!;
    final args = route.settings.arguments as Map;
    expect(args['product_id'], '56');
    expect(route.settings.name, endsWith('/bergen/butikk/6'));
    expect(prefGetInt(prefCartCount), 0);
  });
}
