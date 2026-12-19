import 'package:aerend_customer/l10n/app_localizations.dart';
import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/screens/bergen/insights/innsikt_samtykke.dart';
import 'package:aerend_customer/screens/bergen/meg/min_bio.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_rails.dart';
import 'package:aerend_customer/services/insights/kunde_insights.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';
import 'package:aerend_insights/aerend_insights.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Insights v1.0 Step 5 (spec §3.4 Kunde, §3.5, §4, §12): the consent sheet word for word with two buttons of equal
/// weight; TI7 in the app (a «Nei takk» queues no behaviour event, and the answer goes to the server); TI11 (the bio
/// save sends `bio.saved` and nothing of the bio); the screen keys; only the rail's front card is an impression.
class _Transport implements InsightsTransport {
  final List<bool> consents = <bool>[];
  final List<Map<String, Object?>> batches = <Map<String, Object?>>[];

  @override
  Future<bool> consent(bool yes, Map<String, Object?> header) async {
    consents.add(yes);
    return true;
  }

  @override
  Future<InsightsReply?> send(Map<String, Object?> batch) async {
    batches.add(batch);
    return InsightsReply(<String, String>{for (final Object? e in batch['events']! as List<Object?>) '${(e! as Map)['event_id']}': 'stored'});
  }
}

class _Cus extends CusApi {
  Map<String, dynamic>? sent;

  @override
  Future<({CusBio? bio, String? feil})> bioLagre(Map<String, dynamic> kropp, {bool samtykke = false, String versjon = 'v1'}) async {
    sent = kropp;
    return (bio: const CusBio(allergener: <String>['peanøtter']), feil: null);
  }
}

void main() {
  late _Transport t;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await initSharedPreferences();
    t = _Transport();
    InnsiktSamtykke.reset();
    await Insights.start(const InsightsConfig(source: 'kunde', appVersion: '3.5.0', platform: 'android', deviceId: 'd'), transport: t, store: PrefsInsightsStore(), timer: false);
  });

  Widget app(Widget child) => MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Builder(builder: (BuildContext c) => child)),
      );

  testWidgets('the consent sheet: the spec\'s words, two buttons of equal weight; «Nei takk» queues no behaviour', (WidgetTester tester) async {
    await tester.pumpWidget(app(Builder(builder: (BuildContext c) => TextButton(onPressed: () => InnsiktSamtykke.vis(c), child: const Text('åpne')))));
    await tester.tap(find.text('åpne'));
    await tester.pumpAndSettle();
    expect(find.text('Vil du hjelpe oss å gjøre appen bedre?'), findsOneWidget);
    expect(find.text('Vi ser hvilke skjermer og knapper som brukes, og hva folk søker etter. Vi bruker det bare selv, aldri til reklame, og vi selger det ikke. Du kan endre valget når som helst.'), findsOneWidget);
    expect(find.text('Ja, det er greit'), findsOneWidget);
    expect(find.text('Nei takk'), findsOneWidget);
    expect(find.text('Ægil'), findsOneWidget, reason: 'spoken by Ægil (spec §12)');
    final Size ja = tester.getSize(find.byKey(const Key('cus-innsikt-ja')));
    final Size nei = tester.getSize(find.byKey(const Key('cus-innsikt-nei')));
    expect(ja, nei, reason: 'two buttons of equal weight');

    await tester.ensureVisible(find.byKey(const Key('cus-innsikt-nei')));
    await tester.tap(find.byKey(const Key('cus-innsikt-nei')));
    await tester.pumpAndSettle();
    expect(Insights.i.consent, isFalse);
    expect(t.consents, <bool>[false]);
    expect(prefGetString('aerend_insights.consent'), '0', reason: 'kept on the phone');
    Insights.i.screen('home');
    Insights.i.track('search.submitted', <String, Object?>{'text': 'sushi', 'results': 0});
    expect(Insights.i.queue.events.where((InsightsEvent e) => e.isBehaviour), isEmpty, reason: 'TI7: nothing is queued after a no');
    expect(Insights.i.needsConsent, isFalse, reason: 'asked once');
  });

  test('TI11: the bio save sends bio.saved and not one field of the bio', () async {
    await Insights.i.setConsent(true);
    final _Cus api = _Cus();
    await minBioLagreCus(api, const MinBio(tekst: 'Jeg tåler ikke peanøtter', ingen: false), samtykke: true);
    expect(api.sent, isNotNull);
    final List<InsightsEvent> saved = Insights.i.queue.events.where((InsightsEvent e) => e.name == 'bio.saved').toList();
    expect(saved.length, 1);
    expect(saved.single.props, isEmpty, reason: 'only that it was saved');
    final String all = Insights.i.queue.events.map((InsightsEvent e) => e.toJson().toString()).join();
    expect(all.contains('peanøtter'), isFalse);
  });

  test('screen keys: /bergen/x/y → x.y, ids gone, other routes by name, the shell is its tab', () {
    expect(KundeInsights.screenKey('/bergen/sporing/hjelp'), 'sporing.hjelp');
    expect(KundeInsights.screenKey('/bergen/butikk'), 'butikk');
    expect(KundeInsights.screenKey('/bergen/kategori/{slug}'), 'kategori');
    expect(KundeInsights.screenKey('/login'), 'login');
    expect(KundeInsights.screenKey('/'), isNull);
    expect(KundeInsights.screenKey('MaterialPageRoute'), isNull);
    expect(KundeInsights.tabScreen, 'home');
  });

  testWidgets('V1-NET-05: with the consent settings unread (offline at start) the sheet waits for the next run', (WidgetTester tester) async {
    await prefSetInt(prefUserId, 663);
    await prefSetString(prefAccessToken, 'tok');
    Future<void> kjor(bool lest) async {
      InnsiktSamtykke.reset();
      KundeInsights.innstillingerLest = lest;
      await tester.pumpWidget(app(Builder(builder: (BuildContext c) => TextButton(onPressed: () => InnsiktSamtykke.visHvisTrengs(c), child: const Text('start')))));
      await tester.tap(find.text('start'));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 600));
    }

    await kjor(false);
    expect(find.text(InnsiktSamtykke.tittel), findsNothing);
    await kjor(true);
    expect(find.text(InnsiktSamtykke.tittel), findsOneWidget);
    KundeInsights.innstillingerLest = false;
  });

  testWidgets('only the card that faces the customer on the home rail counts', (WidgetTester tester) async {
    await Insights.i.setConsent(true);
    await tester.pumpWidget(app(BergenStoreRail(
      stores: const <BergenStoreCard>[
        BergenStoreCard(id: 11, name: 'A', subtitle: '', open: true),
        BergenStoreCard(id: 12, name: 'B', subtitle: '', open: true),
        BergenStoreCard(id: 13, name: 'C', subtitle: '', open: true),
      ],
      onOpen: (_) {},
    )));
    await tester.pump(const Duration(milliseconds: 100));
    final List<InsightsImpression> cards = tester.widgetList<InsightsImpression>(find.byType(InsightsImpression, skipOffstage: false)).toList();
    expect(cards.length, 3);
    expect(cards.where((InsightsImpression w) => w.active).length, 1, reason: 'the turntable shows one card to the front');
    expect(cards.map((InsightsImpression w) => w.list).toSet(), <String>{'home_rail:stores'});
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
