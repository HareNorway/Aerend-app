import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/api_base_helper.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_lager.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_varsler.dart';
import 'package:aerend_customer/screens/common/auth/launch/lf_splash.dart';
import 'package:aerend_customer/screens/common/splash/splash.dart';

import '../a3/a3_fakes.dart';

class _Fake implements HttpClientAdapter {
  final List<RequestOptions> sett = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    sett.add(options);
    return ResponseBody.fromString(jsonEncode(const {'status': 1}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  int antall(String sti) => sett.where((o) => o.uri.path.endsWith(sti)).length;

  @override
  void close({bool force = false}) {}
}

/// Perf plan Step 2 (review 2026-12-01, C2): the splash holds ~1.2 s instead of ~2.9 s, plays the same scene, rests
/// on its settled frame while it waits, and starts Hjem's requests with its first frame.
void main() {
  late _Fake fake;
  late HttpClientAdapter ekte;

  setUp(() async {
    // Logged out unless a group says otherwise: the splash then asks for nothing.
    await a3Bootstrap();
    HjemForhent.nullstill();
    fake = _Fake();
    ekte = ApiHttp.api.httpClientAdapter;
    ApiHttp.api.httpClientAdapter = fake;
  });

  tearDown(() {
    ApiHttp.api.httpClientAdapter = ekte;
    OpsCustomerApi.networkEnabled = true;
    HjemForhent.nullstill();
    HjemVarsler.reset();
  });

  Widget vert({required VoidCallback onExit, bool rolig = false}) => MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: rolig),
            child: Splash(onExit: onExit),
          ),
        ),
      );

  void telefon(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // The test font is wider than Plus Jakarta Sans, so the wordmark's row reports an overflow that the app's
    // font does not have. That one layout report is not what these tests are about; every other error still fails.
    final forrige = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('A RenderFlex overflowed')) return;
      forrige?.call(d);
    };
    addTearDown(() => FlutterError.onError = forrige);
  }

  double klokke(WidgetTester tester) => tester.widget<LfSplashScene>(find.byType(LfSplashScene)).t;

  test('the minimum hold is one constant: about 1.2 s, and never later than the old 2.9 s', () {
    expect(kSplashMinHoldMs, inInclusiveRange(1000, 1500));
    expect(kSplashMinHoldMs, lessThan(kLfSplashFadeAt));
    // The scene's own clock is untouched (the prototype's keyframe times).
    expect(kLfSplashMs, 3400);
    expect(kLfSplashFadeAt, closeTo(2924, .001));
    // The exit under the cross-fade keeps its real-time length.
    expect(kSplashExitMs, 476);
  });

  testWidgets('the whole scene up to its exit plays in the minimum hold, then the splash asks to leave — once', (tester) async {
    telefon(tester);
    var ut = 0;
    await tester.pumpWidget(vert(onExit: () => ut++));
    expect(klokke(tester), 0);

    // Half way through the hold the scene is half way to its exit: the same drawing, at an even faster pace.
    await tester.pump(const Duration(milliseconds: kSplashMinHoldMs ~/ 2));
    expect(klokke(tester), closeTo(kLfSplashFadeAt / 2, 30));
    expect(ut, 0);

    await tester.pump(const Duration(milliseconds: kSplashMinHoldMs ~/ 2 - 50));
    expect(ut, 0, reason: 'not before the minimum hold');

    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(ut, 1, reason: 'at the minimum hold');
    expect(klokke(tester), closeTo(kLfSplashFadeAt, .5));
  });

  testWidgets('while the next screen is not known the scene rests on its settled frame; leaving plays the exit', (tester) async {
    telefon(tester);
    var ut = 0;
    await tester.pumpWidget(vert(onExit: () => ut++));
    await tester.pump(const Duration(milliseconds: kSplashMinHoldMs + 20));
    await tester.pump();
    expect(ut, 1);

    // A slow version check: seconds pass. The logo stays; nothing ticks.
    await tester.pump(const Duration(seconds: 3));
    expect(klokke(tester), closeTo(kLfSplashFadeAt, .5));
    expect(SchedulerBinding.instance.transientCallbackCount, 0, reason: 'the resting splash schedules no frames');
    expect(ut, 1, reason: 'asked once');

    // The bloc opens the next screen: the last 14% plays in real time under the cross-fade.
    tester.state<SplashState>(find.byType(Splash)).leaving();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: kSplashExitMs ~/ 2));
    expect(klokke(tester), closeTo((kLfSplashFadeAt + kLfSplashMs) / 2, 30));
    await tester.pump(const Duration(milliseconds: kSplashExitMs));
    expect(klokke(tester), kLfSplashMs);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('reduced motion: the still settled frame, no ticker, leaving after the short hold as before', (tester) async {
    telefon(tester);
    var ut = 0;
    await tester.pumpWidget(vert(onExit: () => ut++, rolig: true));
    final stille = klokke(tester);
    expect(stille, 2700, reason: 'every stroke, letter and the tagline in place');
    expect(SchedulerBinding.instance.transientCallbackCount, 0, reason: 'nothing animates under reduced motion');

    await tester.pump(const Duration(milliseconds: 650));
    expect(ut, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(ut, 1, reason: 'the 700 ms hold is unchanged — already under the minimum hold');
    expect(klokke(tester), stille);

    // Leaving does not start the exit animation either.
    tester.state<SplashState>(find.byType(Splash)).leaving();
    await tester.pump(const Duration(milliseconds: 500));
    expect(klokke(tester), stille);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('a logged-out start asks for nothing', (tester) async {
    telefon(tester);
    await tester.pumpWidget(vert(onExit: () {}));
    await tester.pump(const Duration(milliseconds: 200));
    expect(HjemForhent.har(HjemForhent.kSeksjon(HjemSeksjon.katalog)), isFalse);
    expect(fake.sett, isEmpty);
    await tester.pump(const Duration(milliseconds: kSplashMinHoldMs));
  });

  group('logged in', () {
    setUp(() async {
      await a3Bootstrap(prefs: {'UserId': 815, 'AccessToken': 'tok', 'userVerified': 1});
      HjemVarsler.kilde = HjemVarslerKilde(
        pushes: () async => const [],
        aegil: () async => const [],
        unseen: () async => (antall: 0, sett: null),
        markerSett: () async {},
        ordre: (_) async => null,
        antall: () async => 2,
      );
    });

    testWidgets('the splash starts the requests of Hjem with its first frame, and Hjem does not ask again', (tester) async {
      telefon(tester);
      await tester.pumpWidget(vert(onExit: () {}));
      for (final s in HjemSeksjon.values) {
        expect(HjemForhent.har(HjemForhent.kSeksjon(s)), isTrue, reason: s.name);
      }
      expect(HjemForhent.har(HjemForhent.kTrack), isTrue);

      // Long before the splash is done the answers are in.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(fake.antall('api/catalog/home'), 1);
      expect(fake.antall('api/offers/mine'), 1);
      expect(HjemVarsler.uleste.value, 2);

      // Hjem then takes them instead of asking again.
      Map<String, dynamic>? katalog;
      HjemForhent.ta<Map<String, dynamic>?>(HjemForhent.kSeksjon(HjemSeksjon.katalog), () => HjemKilder.hent(HjemSeksjon.katalog)).then((v) => katalog = v);
      await tester.pump(const Duration(milliseconds: 50));
      expect(katalog, isNotNull);
      expect(fake.antall('api/catalog/home'), 1);

      await tester.pump(const Duration(milliseconds: kSplashMinHoldMs));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
