import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/api_base_helper.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_lager.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_varsler.dart';
import 'package:aerend_customer/utils/shared_pref_utill.dart';

import '../a3/a3_fakes.dart';

/// Answers every request with [svar] (default `{"status":1}`) and counts them.
class _Fake implements HttpClientAdapter {
  final List<RequestOptions> sett = [];
  Map<String, Object?> Function(RequestOptions o)? svar;
  bool nede = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    sett.add(options);
    if (nede) throw DioException.connectionError(requestOptions: options, reason: 'nede');
    return ResponseBody.fromString(jsonEncode(svar?.call(options) ?? const {'status': 1}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  int antall(String del) => sett.where((o) => o.uri.toString().contains(del)).length;

  @override
  void close({bool force = false}) {}
}

const _innlogget = {'UserId': 815, 'AccessToken': 'tok', 'userVerified': 1};

/// Perf plan Step 2 (review 2026-12-01): C4 — Hjem's saved state, C2 — the requests the splash starts for Hjem,
/// and the safety rule between a saved copy and anything a tap leads to.
void main() {
  late _Fake fake;
  late HttpClientAdapter ekte;

  Future<void> start({Map<String, Object> prefs = _innlogget}) async {
    await a3Bootstrap(prefs: prefs);
    HjemForhent.nullstill();
    HjemLager.klokke = DateTime.now;
    HjemVarsler.reset();
  }

  setUp(() async {
    await start();
    fake = _Fake();
    ekte = ApiHttp.api.httpClientAdapter;
    ApiHttp.api.httpClientAdapter = fake;
  });

  tearDown(() {
    ApiHttp.api.httpClientAdapter = ekte;
    OpsCustomerApi.networkEnabled = true;
    HjemForhent.nullstill();
    HjemLager.klokke = DateTime.now;
    HjemVarsler.reset();
  });

  group('HjemLager — the saved copy', () {
    const katalog = {
      'status': 1,
      'featured': [
        {'id': 4, 'title': 'Reker', 'now_ore': 14900, 'store': {'id': 9, 'name': 'Torgboden'}},
      ],
    };

    test('a section reads back as it was saved, for the user who saved it', () async {
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);
      HjemLager.lagre(HjemSeksjon.katalog, katalog);
      expect(HjemLager.les(HjemSeksjon.katalog), katalog);
      // Each section has its own copy.
      expect(HjemLager.les(HjemSeksjon.poser), isNull);
    });

    test('another user never sees it — and a guest sees nothing', () async {
      HjemLager.lagre(HjemSeksjon.katalog, katalog);
      await prefSetInt(prefUserId, 816);
      expect(HjemLager.les(HjemSeksjon.katalog), isNull, reason: 'another user is logged in on this phone');
      await prefSetInt(prefUserId, 815);
      expect(HjemLager.les(HjemSeksjon.katalog), isNotNull);
      await prefSetString(prefAccessToken, '');
      expect(HjemLager.les(HjemSeksjon.katalog), isNull, reason: 'logged out');
      // Nothing is saved for a guest either.
      HjemLager.lagre(HjemSeksjon.poser, const {'products': []});
      await prefSetString(prefAccessToken, 'tok');
      expect(HjemLager.les(HjemSeksjon.poser), isNull);
    });

    test('logout clears every copy', () async {
      for (final s in HjemSeksjon.values) {
        HjemLager.lagre(s, const {'n': 1});
      }
      // What `logout()` does to the prefs.
      await prefClearWithRemainSomeData();
      await prefSetInt(prefUserId, 815);
      await prefSetString(prefAccessToken, 'tok');
      for (final s in HjemSeksjon.values) {
        expect(HjemLager.les(s), isNull, reason: s.name);
      }
      // And by name.
      HjemLager.lagre(HjemSeksjon.katalog, katalog);
      HjemLager.tom();
      await Future<void>.delayed(Duration.zero);
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);
    });

    test('a copy in another shape version is ignored', () async {
      HjemLager.lagre(HjemSeksjon.katalog, katalog);
      final raw = jsonDecode(prefGetString(HjemLager.nokkel(HjemSeksjon.katalog))) as Map<String, dynamic>;
      expect(raw['v'], HjemLager.versjon);
      expect(raw['u'], 815);
      await prefSetString(HjemLager.nokkel(HjemSeksjon.katalog), jsonEncode({...raw, 'v': HjemLager.versjon + 1}));
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);
      await prefSetString(HjemLager.nokkel(HjemSeksjon.katalog), jsonEncode({...raw, 'v': HjemLager.versjon - 1}));
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);
    });

    test('a copy older than the limit, from the future, or unreadable is ignored', () async {
      final naa = DateTime(2026, 12, 1, 12);
      HjemLager.klokke = () => naa;
      HjemLager.lagre(HjemSeksjon.katalog, katalog);
      HjemLager.klokke = () => naa.add(HjemLager.maksAlder - const Duration(minutes: 1));
      expect(HjemLager.les(HjemSeksjon.katalog), isNotNull);
      HjemLager.klokke = () => naa.add(HjemLager.maksAlder + const Duration(minutes: 1));
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);
      HjemLager.klokke = () => naa.subtract(const Duration(hours: 1));
      expect(HjemLager.les(HjemSeksjon.katalog), isNull);

      HjemLager.klokke = () => naa;
      for (final raw in ['{', '[]', '"x"', '{"v":1,"u":815,"t":"i dag","d":{}}', '{"v":1,"u":815,"t":0,"d":[1]}']) {
        await prefSetString(HjemLager.nokkel(HjemSeksjon.katalog), raw);
        expect(HjemLager.les(HjemSeksjon.katalog), isNull, reason: raw);
      }
    });

    test('a section too large to keep is not saved (and an older copy of it goes)', () async {
      HjemLager.lagre(HjemSeksjon.poser, const {'products': []});
      HjemLager.lagre(HjemSeksjon.poser, {'products': List.filled(4000, 'forundringspose')});
      await Future<void>.delayed(Duration.zero);
      expect(HjemLager.les(HjemSeksjon.poser), isNull);
    });

    test('«Bestill igjen» keeps only the two shops Hjem shows, and reads the same from its copy', () {
      Map<String, dynamic> ordre(int id, int butikk, {String state = 'delivered', bool linjer = true}) => {
            'id': id,
            'state': state,
            'store': {'id': butikk, 'name': 'Butikk $butikk'},
            'items': linjer ? [{'name': 'Vare', 'qty': 1}] : <Object>[],
          };
      final svar = {
        'status': 1,
        'orders': [ordre(9, 3, state: 'cancelled'), ordre(8, 3), ordre(7, 3), ordre(6, 0), ordre(5, 4, linjer: false), ordre(4, 5), ordre(3, 6)],
      };
      final to = HjemKilder.igjenAv(svar);
      expect(to.map((r) => r['id']), [8, 4]);
      final kopi = HjemKilder.tilLager(HjemSeksjon.igjen, svar);
      expect((kopi['orders'] as List), hasLength(2));
      expect(HjemKilder.igjenAv(jsonDecode(jsonEncode(kopi)) as Map<String, dynamic>).map((r) => r['id']), [8, 4]);
      // Other sections keep the answer as it came.
      expect(HjemKilder.tilLager(HjemSeksjon.katalog, katalog), same(katalog));
    });

    test('«no answer» and «nothing» are told apart: a failed call does not replace the copy', () async {
      final api = OpsCustomerApi();
      fake.svar = (o) => {'status': 1, 'products': <Object>[]};
      expect(await api.poserJson(), isNotNull, reason: 'no bags tonight is an answer');
      expect(OpsCustomerApi.poserOf(await api.poserJson()), isEmpty);
      fake.nede = true;
      expect(await api.poserJson(), isNull, reason: 'offline is not');
      expect(await api.poser(), isEmpty, reason: 'the list call folds both, as before');
      expect(await api.ordersJson(limit: 20), isNull);
      expect(await api.launchCategoriesJson(), isNull);
      expect(await api.myOffersJson(), isNull);
      fake.nede = false;
      fake.svar = (o) => {'status': 0, 'error': 'OFF'};
      expect(await api.myOffersJson(), isNull, reason: 'a refusal is not data');
    });
  });

  group('HjemForhent — the requests the splash starts', () {
    test('an answer asked for early is handed over once; nothing is fetched twice', () async {
      var kall = 0;
      Future<int> hent() async {
        kall++;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        return 42;
      }

      HjemForhent.sett('k', hent);
      expect(HjemForhent.har('k'), isTrue);
      // Taken while still under way: the same request.
      expect(await HjemForhent.ta<int>('k', hent), 42);
      expect(kall, 1);
      expect(HjemForhent.har('k'), isFalse);
      // The next call (a refresh) asks for itself.
      expect(await HjemForhent.ta<int>('k', hent), 42);
      expect(kall, 2);
    });

    test('a prefetch that failed is asked again by the caller; one that is old or another user\'s is not used', () async {
      var kall = 0;
      Future<String> ok() async {
        kall++;
        return 'eget';
      }

      HjemForhent.sett('feil', () async => throw StateError('nede'));
      expect(await HjemForhent.ta<String>('feil', ok), 'eget');
      expect(kall, 1);

      final naa = DateTime(2026, 12, 1, 12);
      HjemForhent.klokke = () => naa;
      HjemForhent.sett('gammel', () async => 'tidlig');
      HjemForhent.klokke = () => naa.add(HjemForhent.levetid + const Duration(seconds: 1));
      expect(await HjemForhent.ta<String>('gammel', ok), 'eget');
      HjemForhent.klokke = () => naa;

      HjemForhent.sett('annen', () async => 'bruker 815 sitt');
      await prefSetInt(prefUserId, 816);
      expect(await HjemForhent.ta<String>('annen', ok), 'eget', reason: 'never another user\'s answer');
      await prefSetInt(prefUserId, 815);

      // An answer of the wrong type is not handed over either.
      HjemForhent.sett('type', () async => 7);
      expect(await HjemForhent.ta<String>('type', ok), 'eget');
      // A null answer («the server did not answer», swallowed) is an answer: no second request for it.
      final foer = kall;
      HjemForhent.sett('null', () async => null);
      expect(await HjemForhent.ta<String?>('null', ok), isNull);
      expect(kall, foer);
    });

    test('start() asks for Hjem\'s sections for a logged-in user, and Hjem\'s loaders then make no second request', () async {
      fake.svar = (o) {
        final u = o.uri.toString();
        if (u.contains('catalog/home')) return {'status': 1, 'featured': <Object>[]};
        if (u.contains('kind=pose')) return {'status': 1, 'products': [{'id': 1, 'price_ore': 4900}]};
        return {'status': 1};
      };
      HjemForhent.start();
      for (final s in HjemSeksjon.values) {
        expect(HjemForhent.har(HjemForhent.kSeksjon(s)), isTrue, reason: s.name);
      }
      for (final k in [HjemForhent.kFrakt, HjemForhent.kUnderKaien, HjemForhent.kFunn, HjemForhent.kBorte, HjemForhent.kTrack, HjemForhent.kAdresser]) {
        expect(HjemForhent.har(k), isTrue, reason: k);
      }
      final ll = prefGetLatLng();
      expect(HjemForhent.har(HjemForhent.kHome(ll.latitude, ll.longitude)), isTrue);
      expect(HjemForhent.har(HjemForhent.kSwipe(ll.latitude, ll.longitude)), isTrue);
      expect(HjemForhent.har(HjemForhent.kExplore(ll.latitude, ll.longitude)), isTrue);

      // What Hjem's loaders do when it builds.
      final katalog = await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.katalog), () => HjemKilder.hent(HjemSeksjon.katalog));
      final poser = await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.poser), () => HjemKilder.hent(HjemSeksjon.poser));
      await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.igjen), () => HjemKilder.hent(HjemSeksjon.igjen));
      await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.snart), () => HjemKilder.hent(HjemSeksjon.snart));
      await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.tilbud), () => HjemKilder.hent(HjemSeksjon.tilbud));
      await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kFrakt, () => OpsCustomerApi().freeDelivery());
      expect(katalog?['featured'], isEmpty);
      expect(OpsCustomerApi.poserOf(poser).single['price_ore'], 4900);
      expect(fake.antall('api/catalog/home'), 1);
      expect(fake.antall('kind=pose'), 1);
      expect(fake.antall('api/ops/customer/orders?'), 1);
      expect(fake.antall('api/catalog/launch-categories'), 1);
      expect(fake.antall('api/offers/mine'), 1);
      expect(fake.antall('free-delivery'), 1);

      // A refresh later is its own request.
      await HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.katalog), () => HjemKilder.hent(HjemSeksjon.katalog));
      expect(fake.antall('api/catalog/home'), 2);
    });

    test('start() does nothing for a logged-out start or an unverified account', () async {
      await start(prefs: const {});
      HjemForhent.start();
      expect(HjemForhent.har(HjemForhent.kSeksjon(HjemSeksjon.katalog)), isFalse);
      await start(prefs: const {'UserId': 815, 'AccessToken': 'tok'});
      HjemForhent.start();
      expect(HjemForhent.har(HjemForhent.kSeksjon(HjemSeksjon.katalog)), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(fake.sett, isEmpty);
    });

    test('logout drops what was prefetched', () {
      HjemForhent.sett('k', () async => 1);
      HjemForhent.tom();
      expect(HjemForhent.har('k'), isFalse);
    });

    test('the bell shows its saved count once, and a saved count never replaces a fresh one', () async {
      HjemLager.lagre(HjemSeksjon.varsler, const {'n': 3});
      HjemForhent.malVarsler();
      expect(HjemVarsler.uleste.value, 3);
      // A fresh count arrives; a later Hjem must not paint the saved one over it.
      HjemVarsler.uleste.value = 0;
      HjemForhent.malVarsler();
      expect(HjemVarsler.uleste.value, 0);
    });

    test('a fresh bell count is saved for the next start; a failed one is not', () async {
      HjemVarsler.kilde = HjemVarslerKilde(
        pushes: () async => const [],
        aegil: () async => const [],
        unseen: () async => (antall: 0, sett: null),
        markerSett: () async {},
        ordre: (_) async => null,
        antall: () async => 5,
      );
      expect(await HjemVarsler.oppdater(), isTrue);
      expect(HjemVarsler.uleste.value, 5);
      expect(HjemLager.les(HjemSeksjon.varsler), {'n': 5});
      expect(await HjemKilder.varsler(), {'n': 5});

      HjemVarsler.kilde = HjemVarslerKilde(
        pushes: () async => const [],
        aegil: () async => throw StateError('nede'),
        unseen: () async => throw StateError('nede'),
        markerSett: () async {},
        ordre: (_) async => null,
      );
      expect(await HjemVarsler.oppdater(), isFalse);
      expect(await HjemKilder.varsler(), isNull);
      expect(HjemLager.les(HjemSeksjon.varsler), {'n': 5}, reason: 'the last count the server gave stays');
    });
  });

  group('HjemFersk — the safety rule', () {
    test('a fresh section lets a tap through at once, without asking again', () async {
      final f = HjemFersk();
      var spurt = 0;
      expect(await f.vent(HjemSeksjon.katalog, () async => spurt++), isTrue);
      expect(spurt, 0);
    });

    test('a saved section holds the tap until the request under way has answered', () async {
      final f = HjemFersk()..merkLagret(HjemSeksjon.igjen);
      expect(f.erLagret(HjemSeksjon.igjen), isTrue);
      final svar = Completer<void>();
      unawaited(f.spor(HjemSeksjon.igjen, svar.future.then((_) => f.merkFersk(HjemSeksjon.igjen))));
      var sluppet = false, spurt = 0;
      final tap = f.vent(HjemSeksjon.igjen, () async => spurt++).then((ok) => sluppet = ok);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(sluppet, isFalse, reason: 'nothing happens on the saved copy');
      svar.complete();
      await tap;
      expect(sluppet, isTrue);
      expect(spurt, 0, reason: 'the request under way was enough');
      expect(f.erLagret(HjemSeksjon.igjen), isFalse);
    });

    test('when the request under way gave no answer, it asks once more — and still refuses without one', () async {
      final f = HjemFersk()..merkLagret(HjemSeksjon.katalog);
      unawaited(f.spor(HjemSeksjon.katalog, Future<void>.value()));
      var spurt = 0;
      // Offline: the retry gives no answer either.
      expect(await f.vent(HjemSeksjon.katalog, () async => spurt++), isFalse);
      expect(spurt, 1);
      // Back online: the retry answers, and marks the section fresh.
      expect(
        await f.vent(HjemSeksjon.katalog, () async {
          spurt++;
          f.merkFersk(HjemSeksjon.katalog);
        }),
        isTrue,
      );
      expect(spurt, 2);
      // A retry that throws is «no answer», not a crash.
      f.merkLagret(HjemSeksjon.poser);
      expect(await f.vent(HjemSeksjon.poser, () async => throw StateError('nede')), isFalse);
    });

    test('one section being saved does not hold another', () async {
      final f = HjemFersk()..merkLagret(HjemSeksjon.katalog);
      expect(await f.vent(HjemSeksjon.poser, () async {}), isTrue);
    });
  });

  group('Hjem wires the rule to every tap of a saved section', () {
    final kilde = File('lib/screens/common/home/bergen/bergen_home.dart').readAsStringSync();

    test('the saved copies paint before the loaders, and only through the cache', () {
      final init = kilde.indexOf('_malLagret();');
      expect(init, greaterThan(0));
      expect(kilde.indexOf('_lastSnart();', init), greaterThan(init));
      expect(kilde.indexOf('_lastKatalog();', init), greaterThan(init));
      expect(RegExp(r'HjemLager\.les\(').allMatches(kilde), hasLength(1), reason: 'one place reads a saved copy');
      expect(kilde, contains('_fersk.merkLagret(s);'));
    });

    test('no tap of a saved section acts without the fresh answer', () {
      // The hero offers and the FRAKT campaign (catalog/home).
      expect(kilde, isNot(contains("onTap: storeId != null ? () => BergenRoutes.push(context, '/bergen/butikk/\$storeId') : _toExplore")));
      expect(RegExp(r'_medFersk\(HjemSeksjon\.katalog,').allMatches(kilde), hasLength(2));
      // The pose cards.
      expect(kilde, isNot(contains('onTap: _openPose')));
      expect(RegExp(r'onTap: _trykkPose').allMatches(kilde), hasLength(2));
      expect(kilde, contains('_medFersk(HjemSeksjon.poser,'));
      // The personal coupon: reveal and «Til butikken».
      expect(kilde, contains('_fersk.vent(HjemSeksjon.tilbud, _lastPersonlig)'));
      expect(kilde, contains('void _tilPersonlig() => _medFersk(HjemSeksjon.tilbud,'));
      // «Bestill igjen» — the one that leads straight to an order.
      final igjen = kilde.substring(kilde.indexOf('Future<void> _bestillIgjen(int i) async {'));
      final vent = igjen.indexOf('_fersk.vent(HjemSeksjon.igjen, _lastIgjen)');
      final bestill = igjen.indexOf('await bestillIgjen(');
      expect(vent, greaterThan(0));
      expect(bestill, greaterThan(vent), reason: 'the order call comes after the wait');
    });

    test('a fresh answer is what gets saved, and what clears the «saved» mark', () {
      final hent = kilde.substring(kilde.indexOf('Future<void> _hentSeksjon(HjemSeksjon s)'), kilde.indexOf('Future<void> _medFersk('));
      expect(hent, contains('if (json == null) return;'));
      expect(hent.indexOf('if (json == null) return;'), lessThan(hent.indexOf('HjemLager.lagre(')));
      expect(hent, contains('_fersk.merkFersk(s);'));
      expect(RegExp(r'HjemLager\.lagre\(').allMatches(kilde), hasLength(1));
    });
  });
}
