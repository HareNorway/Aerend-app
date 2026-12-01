import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_pretty_dio_logger/flutter_pretty_dio_logger.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aerend_customer/networking/api_base_helper.dart';
import 'package:aerend_customer/networking/feed/feed_api_helper.dart';
import 'package:aerend_customer/networking/ops/cus_api.dart';
import 'package:aerend_customer/networking/ops/ops_customer_api.dart';
import 'package:aerend_customer/screens/deliveryService/checkout/checkout_repo.dart';

import '../a3/a3_fakes.dart';

/// Records every request and answers from [svar] (default: `{"status":1}`).
class _Fake implements HttpClientAdapter {
  final List<RequestOptions> sett = [];
  ResponseBody Function(RequestOptions o)? svar;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    // Drain the body, as a real adapter would.
    if (requestStream != null) await requestStream.drain<void>();
    sett.add(options);
    return svar?.call(options) ?? json(const {'status': 1});
  }

  static ResponseBody json(Object body, {int status = 200, Map<String, List<String>> headers = const {}}) => ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          ...headers,
        },
      );

  @override
  void close({bool force = false}) {}
}

/// Perf plan Step 2 (review 2026-12-01: C1 one shared client, C5 timeouts, C10 no URL in the log).
void main() {
  late _Fake fake;
  late HttpClientAdapter ekteApi, ektePlain;

  setUp(() async {
    await a3Bootstrap(prefs: {'UserId': 815, 'AccessToken': 'hemmelig-tok', 'UserVerified': 1});
    fake = _Fake();
    ekteApi = ApiHttp.api.httpClientAdapter;
    ektePlain = ApiHttp.plain.httpClientAdapter;
    ApiHttp.api.httpClientAdapter = fake;
    ApiHttp.plain.httpClientAdapter = fake;
  });

  tearDown(() {
    ApiHttp.api.httpClientAdapter = ekteApi;
    ApiHttp.plain.httpClientAdapter = ektePlain;
    OpsCustomerApi.networkEnabled = true;
  });

  group('C1 — one shared client', () {
    test('the helper Dio, the bare Dio and the feed Dio all send through the one connection pool', () {
      expect(ekteApi, same(ApiHttp.adapter));
      expect(ektePlain, same(ApiHttp.adapter));
      expect(FeedApiHelper.instance.dio.httpClientAdapter, same(ApiHttp.adapter));
      // The feed keeps its own options on that pool.
      expect(FeedApiHelper.instance.dio.options.connectTimeout, const Duration(seconds: 15));
      expect(FeedApiHelper.instance.dio.options.headers[FeedApiHelper.featuresHeader], FeedApiHelper.features);
    });

    test('an idle connection is kept between 30 and 60 seconds, so a poll reuses the socket', () {
      expect(ApiHttp.idleKeepAlive, greaterThanOrEqualTo(const Duration(seconds: 30)));
      expect(ApiHttp.idleKeepAlive, lessThanOrEqualTo(const Duration(seconds: 60)));
      final HttpClient client = (ApiHttp.adapter as IOHttpClientAdapter).createHttpClient!();
      expect(client.idleTimeout, ApiHttp.idleKeepAlive);
      client.close(force: true);
    });

    test('helpers with different base URLs share the Dio and each call keeps its own base', () async {
      await ApiBaseHelper().post('home', body: {'a': 1});
      await ApiBaseHelper(baseUrl: BaseUrl.domain).get('api/catalog/home');
      await ApiBaseHelper(baseUrl: ApiConst.baseAgentUrl).get('me/away?x=1');
      await ApiBaseHelper(baseUrl: 'https://annet.example/rot/').get('/ping');

      expect(fake.sett.map((o) => o.uri.toString()), [
        '${BaseUrl.baseUrl}home',
        '${BaseUrl.domain}api/catalog/home',
        '${ApiConst.baseAgentUrl}me/away?x=1',
        // Dio's own join (a doubled slash collapses), exactly as with a Dio per helper.
        'https://annet.example/rot/ping',
      ]);
      // The shared interceptor still runs for every one of them.
      for (final o in fake.sett) {
        expect(o.headers[ApiParam.paramSelectLanguageHeader], 'no');
      }
      // Calls that overlap do not see each other's base URL.
      fake.sett.clear();
      await Future.wait([
        ApiBaseHelper(baseUrl: 'https://a.example/').get('x'),
        ApiBaseHelper(baseUrl: 'https://b.example/').get('x'),
        ApiBaseHelper().get('x'),
      ]);
      expect(fake.sett.map((o) => o.uri.toString()).toSet(), {'https://a.example/x', 'https://b.example/x', '${BaseUrl.baseUrl}x'});
    });

    test('the dev-env override applies to the next call without a new helper', () async {
      final h = ApiBaseHelper();
      await h.get('a');
      BaseUrl.setOverride('https://dev.example/');
      addTearDown(BaseUrl.clearOverride);
      await h.get('b');
      expect(fake.sett.last.uri.toString(), 'https://dev.example/api/customer/b');
      // A fixed base URL is not touched by the override.
      await ApiBaseHelper(baseUrl: 'https://fast.example/').get('c');
      expect(fake.sett.last.uri.toString(), 'https://fast.example/c');
    });

    test('per-call options still hold: 4xx bodies, request headers, 304 with the ETag, the JSON body', () async {
      final h = ApiBaseHelper(baseUrl: 'https://a.example/');
      fake.svar = (o) => _Fake.json(const {'status': 0, 'error': 'QUOTE_EXPIRED'}, status: 422);
      final r = await h.postAllowClientError('p', body: {'k': 'v'});
      expect(r.statusCode, 422);
      expect((r.data as Map)['error'], 'QUOTE_EXPIRED');
      expect(fake.sett.last.data, jsonEncode({'k': 'v'}));
      // The plain post still throws on that status.
      await expectLater(h.post('p', body: const {}), throwsA(isA<String>()));

      fake.svar = (o) => ResponseBody.fromString('', 304, headers: {'etag': ['"v7"']});
      final g = await h.getWithHeaders('t', {'If-None-Match': '"v7"'});
      expect(g.status, 304);
      expect(g.data, isNull);
      expect(g.etag, '"v7"');
      expect(fake.sett.last.headers['If-None-Match'], '"v7"');

      fake.svar = null;
      await h.postWithHeaders('i', {'Idempotency-Key': 'abc'}, body: const {});
      expect(fake.sett.last.headers['Idempotency-Key'], 'abc');
      // One call's headers do not stick to the shared Dio.
      await h.get('etter');
      expect(fake.sett.last.headers.containsKey('Idempotency-Key'), isFalse);
      expect(fake.sett.last.headers.containsKey('If-None-Match'), isFalse);
    });

    test('a test double that overrides the helper still needs no network', () async {
      final h = _Dobbel();
      final a = await CusApi(helper: h).aiLinkActivity(1);
      expect(a, isNotNull);
      expect(fake.sett, isEmpty);
    });
  });

  group('C5 — timeouts', () {
    test('an ordinary call waits 10 s to connect and 20 s for the answer', () async {
      expect(ApiHttp.connectTimeout, const Duration(seconds: 10));
      expect(ApiHttp.receiveTimeout, const Duration(seconds: 20));
      await ApiBaseHelper().get('a');
      await ApiBaseHelper(baseUrl: BaseUrl.domain).post('b', body: const {});
      await ApiBaseHelper().postFormData('c', body: {'felt': 'verdi'});
      for (final o in fake.sett) {
        expect(o.connectTimeout, const Duration(seconds: 10), reason: o.path);
        expect(o.receiveTimeout, const Duration(seconds: 20), reason: o.path);
        expect(o.sendTimeout, isNull, reason: o.path);
      }
    });

    test('a profile reaches the call it wraps and nothing after it', () async {
      final h = ApiBaseHelper();
      await ApiTimeouts.ai.run(() => h.post('chat', body: const {}));
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.ai.receive);
      await ApiTimeouts.payment.run(() async {
        await Future<void>.delayed(Duration.zero);
        return h.postAllowClientError('pay', body: const {});
      });
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      await h.get('etter');
      expect(fake.sett.last.receiveTimeout, ApiHttp.receiveTimeout);
      expect(ApiTimeouts.current, isNull);
    });

    test('a form post that carries a file takes the upload profile by itself', () async {
      final h = ApiBaseHelper();
      await h.postFormData('profil', body: {'navn': 'x', 'photo': MultipartFile.fromBytes([1, 2, 3], filename: 'a.jpg')});
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.upload.receive);
      expect(fake.sett.last.sendTimeout, ApiTimeouts.upload.send);
      await h.postFormDataAllowClientError('flere', body: {
        'photos': [MultipartFile.fromBytes([1], filename: 'a.jpg')],
      });
      expect(fake.sett.last.sendTimeout, ApiTimeouts.upload.send);
      // A photo to an AI endpoint: the upload's send limit and the AI's longer wait.
      await ApiTimeouts.ai.run(() => h.postFormData('skann', body: {'photo': MultipartFile.fromBytes([1], filename: 'a.jpg')}));
      expect(fake.sett.last.sendTimeout, ApiTimeouts.upload.send);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.ai.receive);
    });

    test('every profile is longer than the default and none is back at three minutes', () {
      for (final p in [ApiTimeouts.upload, ApiTimeouts.pdf, ApiTimeouts.ai, ApiTimeouts.payment]) {
        expect(p.receive, greaterThan(ApiHttp.receiveTimeout), reason: '$p');
        expect(p.receive, lessThan(const Duration(minutes: 3)), reason: '$p');
      }
    });

    test('the receipt and document PDFs take the PDF profile; the guest lookup the default', () async {
      fake.svar = (o) => ResponseBody.fromBytes(Uint8List.fromList([37, 80, 68, 70]), 200, headers: {
            Headers.contentTypeHeader: ['application/pdf'],
          });
      final api = OpsCustomerApi();
      expect(await api.receiptPdf(7), [37, 80, 68, 70]);
      expect(fake.sett.last.uri.path, '/api/ops/customer/orders/7/receipt');
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.pdf.receive);
      expect(fake.sett.last.connectTimeout, ApiHttp.connectTimeout);
      expect(await api.documentPdf(9), isNotNull);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.pdf.receive);

      fake.svar = null;
      await api.supportGuest('lookup', {'order': 'A1'});
      expect(fake.sett.last.uri.toString(), '${BaseUrl.domain}api/support/guest/lookup');
      expect(fake.sett.last.receiveTimeout, ApiHttp.receiveTimeout);
      expect(fake.sett.last.headers['Accept'], 'application/json');
    });

    test('the slow calls name their profile: support send, case report, AI payment, checkout', () async {
      final api = OpsCustomerApi();
      await api.supportSend(3, 'hei');
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.ai.receive);
      await api.supportPoll(3, 0);
      expect(fake.sett.last.receiveTimeout, ApiHttp.receiveTimeout);

      final cus = CusApi();
      await cus.issueOpen(5, type: 'missing_item', text: 'mangler');
      expect(fake.sett.last.uri.path, endsWith('orders/5/issue'));
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.ai.receive);
      await cus.aiRequestConfirm('q_1');
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      await cus.aiRequestPay('q_1');
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);

      final kasse = CheckoutRepo();
      await kasse.initiateVippsViaBackend(11);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      await kasse.confirmVippsViaBackend(11);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      await kasse.getPaymentIntentApi(100);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      await kasse.callStorePlaceOrderApi(1, 2, 3, 1, '', '[]', false, '', null, 0, null, clientErrors: true);
      expect(fake.sett.last.receiveTimeout, ApiTimeouts.payment.receive);
      // The order preview is an ordinary call.
      await kasse.callOrderPreviewApi(clientErrors: true);
      expect(fake.sett.last.receiveTimeout, ApiHttp.receiveTimeout);
    });
  });

  group('C10 — nothing about a request reaches the log outside the debug logger', () {
    test('the helpers print nothing: no URL, no access token', () async {
      // The pretty logger is the debug build's only log line; without it (a release build) there is none.
      final loggere = ApiHttp.api.interceptors.whereType<PrettyDioLogger>().toList();
      expect(loggere, hasLength(1), reason: 'the debug logger is wired once, on debug builds');
      ApiHttp.api.interceptors.removeWhere((i) => i is PrettyDioLogger);
      addTearDown(() => ApiHttp.api.interceptors.addAll(loggere));

      final linjer = <String>[];
      await runZoned(
        () async {
          final h = ApiBaseHelper(baseUrl: BaseUrl.domain);
          const q = 'user_id=815&access_token=hemmelig-tok';
          await h.get('api/x?$q');
          await h.post('api/x?$q', body: const {});
          await h.postAllowClientError('api/x?$q', body: const {});
          await h.getAllowClientError('api/x?$q');
          await h.postFormData('api/x?$q', body: const {'a': 'b'});
          await h.postFormDataAllowClientError('api/x?$q', body: const {'a': 'b'});
          await h.put('api/x?$q', '{}');
          await h.patch('api/x?$q', body: const {'a': 'b'});
          await h.delete('api/x?$q');
          await h.deleteAllowClientError('api/x?$q');
          await OpsCustomerApi().receiptPdf(1);
          await Future<void>.delayed(Duration.zero);
        },
        zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => linjer.add(line)),
      );
      expect(fake.sett, hasLength(11));
      expect(linjer, isEmpty);
    });

    test('no source file under lib/networking calls print()', () {
      final treff = <String>[];
      for (final f in Directory('lib/networking').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final linjer = f.readAsLinesSync();
        for (var i = 0; i < linjer.length; i++) {
          final l = linjer[i].trimLeft();
          if (l.startsWith('//')) continue;
          if (RegExp(r'(^|[^A-Za-z_.])print\(').hasMatch(l)) treff.add('${f.path}:${i + 1}');
        }
      }
      expect(treff, isEmpty);
    });

    test('the debug logger is the only logger, and it is off outside debug builds', () {
      // In this (debug) test run it exists; the function is the one gate both Dio instances use.
      expect(ApiHttp.debugLogger(), isA<PrettyDioLogger>());
      expect(ApiHttp.plain.interceptors.whereType<PrettyDioLogger>(), isEmpty);
      final kilde = File('lib/networking/api_http.dart').readAsStringSync();
      expect(kilde, contains('if (!kDebugMode) return null;'));
      for (final f in ['lib/networking/api_base_helper.dart', 'lib/networking/feed/feed_api_helper.dart']) {
        expect(File(f).readAsStringSync(), isNot(contains('PrettyDioLogger(')), reason: f);
      }
    });
  });
}

class _Dobbel extends ApiBaseHelper {
  _Dobbel() : super(baseUrl: 'http://test.local/');

  @override
  Future<dynamic> get(String url) async => {'status': 1, 'activity': [], 'products': []};
}
