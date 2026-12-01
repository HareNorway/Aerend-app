import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/api_base_helper.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_header.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_lager.dart';
import 'package:aerend_customer/screens/bergen/hjem/hjem_varsler.dart';
import 'package:aerend_customer/screens/common/home/bergen/bergen_home.dart';

import '../a3/a3_fakes.dart';

/// Perf plan Step 7 (C3): how often the whole Hjem screen (a 2,700-line State) is built.
///
/// The real screen is pumped with every request answered by a fake. What cannot run in a test host (Firebase
/// sign-in, the platform plugins) fails inside the screen's own start-up calls; those errors are collected here,
/// not asserted on — the test is about the builds.
class _Fake implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    return ResponseBody.fromString(jsonEncode(const {'status': 1}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _innlogget = {'UserId': 815, 'AccessToken': 'tok', 'userVerified': 1};

void main() {
  late HttpClientAdapter ekte;

  setUp(() async {
    await a3Bootstrap(prefs: _innlogget);
    HjemForhent.nullstill();
    HjemLager.klokke = DateTime.now;
    HjemVarsler.reset();
    ekte = ApiHttp.api.httpClientAdapter;
    ApiHttp.api.httpClientAdapter = _Fake();
  });

  tearDown(() {
    ApiHttp.api.httpClientAdapter = ekte;
    HjemForhent.nullstill();
    HjemVarsler.reset();
  });

  testWidgets('the bell, alone, no longer rebuilds the screen; a burst of answers in one frame is one build', (t) async {
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);

    // The splash's early requests have all answered when Hjem starts (perf plan Step 2): a burst.
    const seksjoner = [HjemSeksjon.katalog, HjemSeksjon.tilbud, HjemSeksjon.poser, HjemSeksjon.igjen, HjemSeksjon.snart];
    for (final s in seksjoner) {
      HjemForhent.sett(HjemForhent.kSeksjon(s), () async => <String, dynamic>{'status': 1});
    }

    final feil = <Object>[];
    await runZonedGuarded(() async {
      await t.pumpWidget(const MaterialApp(home: BergenHome()));
    }, (e, _) => feil.add(e));
    expect(BergenHome.byggTeller, greaterThanOrEqualTo(1));

    // The burst: five section answers (and the screen's other start-up answers) land after the first frame.
    final forBurst = BergenHome.byggTeller;
    await t.pump();
    final burst = BergenHome.byggTeller - forBurst;
    // Let the rest of the start-up settle (late answers, the intro).
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    final etterStart = BergenHome.byggTeller;

    // The bell: three new counts, each in its own frame.
    HjemVarsler.uleste.value = 3;
    await t.pump();
    HjemVarsler.uleste.value = 5;
    await t.pump();
    HjemVarsler.uleste.value = 0;
    await t.pump();
    HjemVarsler.uleste.value = 4;
    await t.pump();
    final bjelle = BergenHome.byggTeller - etterStart;

    // Measured 2026-12-01 — before this step: burst 1, bell 4 (one build of the screen per new count); after: 1 and 0.
    // ignore: avoid_print
    print('HJEM_BYGG burst=$burst bjelle=$bjelle start=$etterStart feil=${feil.length}');

    expect(burst, lessThanOrEqualTo(1), reason: 'answers that land in one frame are one build of the screen');
    expect(bjelle, 0, reason: 'the bell\'s count is the header\'s own business');
    // …and the header did follow: it shows the last count.
    final hode = t.widget<HjemHeader>(find.byType(HjemHeader));
    expect(hode.unread, 4);
    expect(hode.bjelleTilt, 2, reason: 'the bell tilted for each rise seen while Hjem was up: 3→5 and 0→4');

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
