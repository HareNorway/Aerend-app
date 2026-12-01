import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pretty_dio_logger/flutter_pretty_dio_logger.dart';

import '../services/customer/beacons.dart';
import '../utils/shared_pref_utill.dart';
import '../constant/constant.dart' show defaultLanguage;
import 'api_constant.dart';

/// The app's HTTP plumbing in one place (perf review 2026-12-01, C1 + C5).
///
/// Before, every `ApiBaseHelper()` built its own `Dio` — and with it its own
/// `HttpClient` — so almost every request opened a new connection (DNS + TCP +
/// TLS) and Dio's default 3 s idle timeout dropped the few that were reused.
/// Now there is ONE [HttpClient] behind one [adapter], and so one connection
/// pool per host, for the whole app:
///
/// * [api] — the one Dio every [ApiBaseHelper] sends through. The base URL and
///   the dev-tunnel header of each helper travel with the request ([baseKey],
///   [tunnelKey]), so helpers with different base URLs share it safely.
/// * [plain] — absolute-URL calls that never had the helper's interceptors
///   (the receipt PDFs, the guest support lookup, the feed's 401 retry).
/// * the feed helper's and the beacons' own Dio keep their options and
///   interceptors and only borrow [adapter].
abstract final class ApiHttp {
  /// How long to wait for the connection (DNS + TCP + TLS).
  static const Duration connectTimeout = Duration(seconds: 10);

  /// How long the server may take to answer an ordinary call. Calls that are
  /// legitimately slow name an [ApiTimeouts] profile instead.
  static const Duration receiveTimeout = Duration(seconds: 20);

  /// An idle connection is kept this long, so the 5–10 s polls and the next
  /// screen's calls reuse the socket. Kept under the server's own keep-alive
  /// (nginx: 75 s by default) so the app never writes on a socket the server
  /// has just closed.
  static const Duration idleKeepAlive = Duration(seconds: 45);

  /// `Options.extra` keys an [ApiBaseHelper] request carries.
  static const String baseKey = 'api.base';
  static const String tunnelKey = 'api.tunnel';

  /// The one connection pool.
  static final HttpClientAdapter adapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()..idleTimeout = idleKeepAlive,
  );

  /// Lets a Dio with its own options and interceptors use the shared pool.
  static Dio pooled(Dio dio) => dio..httpClientAdapter = adapter;

  static Dio? _api;
  static Dio? _plain;

  /// The one Dio behind every [ApiBaseHelper].
  static Dio get api => _api ??= _buildApi();

  /// No interceptors, no base URL: for absolute URLs.
  static Dio get plain => _plain ??= pooled(Dio(BaseOptions(connectTimeout: connectTimeout, receiveTimeout: receiveTimeout)));

  static Dio _buildApi() {
    final dio = pooled(Dio(BaseOptions(
      baseUrl: BaseUrl.baseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
    )));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      // The helper's own base URL (a fixed one, or `BaseUrl.baseUrl` as it was
      // when the call was made — the dev-env override applies without a restart).
      final base = options.extra[baseKey];
      if (base is String) options.baseUrl = base;
      options.headers[ApiParam.paramSelectLanguageHeader] =
          prefGetStringWithDefaultValue(prefSelectedLanguageCode, defaultLanguage);
      final tunnel = options.extra[tunnelKey];
      final tunnelAuth = BaseUrl.devTunnelAuthorizationHeader(tunnel is String ? tunnel : BaseUrl.domain);
      if (tunnelAuth != null) {
        options.headers['X-Tunnel-Authorization'] = tunnelAuth;
      }
      return handler.next(options);
    }, onResponse: (response, handler) {
      return handler.next(response);
    }, onError: (DioException e, handler) {
      // Customer Step 16: a beacon per failed call (endpoint template + status; timeouts on the agent / commerce endpoints).
      CusBeacons.onDio(e);
      return handler.next(e);
    }));
    final logger = debugLogger();
    if (logger != null) dio.interceptors.add(logger);
    return dio;
  }

  /// The request / response logger — debug builds only. A release build must
  /// never write URLs, headers or bodies to the device log: the house auth is
  /// `access_token` in the query string (review C10).
  static Interceptor? debugLogger() {
    if (!kDebugMode) return null;
    return PrettyDioLogger(
      requestHeader: true,
      requestBody: true,
      responseBody: true,
      responseHeader: false,
      error: true,
      canShowLog: true,
      queryParameters: true,
      showProcessingTime: false,
      showCUrl: false,
      logPrint: debugPrint,
    );
  }
}

/// The timeouts of a call that is legitimately slower than
/// [ApiHttp.receiveTimeout] (review C5: «longer only for uploads, PDF and AI
/// chat» — and the payment confirmations, where the server waits on Vipps /
/// Stripe). Every value lives here.
///
/// A call site wraps the request: `ApiTimeouts.ai.run(() => api.post(...))`.
/// The profile rides the zone, so it also reaches a helper a test injected and
/// needs no extra parameter on the helper's methods.
class ApiTimeouts {
  const ApiTimeouts._(this.name, {required this.receive, this.send});

  final String name;

  /// The wait for the server's answer once the request is sent.
  final Duration receive;

  /// The time the request body may take to go up (null: no limit, as before).
  final Duration? send;

  /// A photo or file going up (multipart): slow uplinks, then the server
  /// stores / scans it. [ApiBaseHelper] applies it by itself to every form
  /// post that carries a file.
  static const ApiTimeouts upload = ApiTimeouts._('upload', receive: Duration(seconds: 60), send: Duration(seconds: 120));

  /// A PDF the server renders on demand (the receipt, a stored document).
  static const ApiTimeouts pdf = ApiTimeouts._('pdf', receive: Duration(seconds: 60));

  /// A call that waits for a language model on the server (Ægil's chat and
  /// agents, the support chat's first-line answer, case triage).
  static const ApiTimeouts ai = ApiTimeouts._('ai', receive: Duration(seconds: 90));

  /// Placing / confirming a payment: the server talks to Vipps or Stripe
  /// inside the request. Cutting it short could leave the customer paid with
  /// no answer on screen.
  static const ApiTimeouts payment = ApiTimeouts._('payment', receive: Duration(seconds: 60));

  static const Object _zoneKey = #aerendApiTimeouts;

  /// The profile of the call being made, or null for the defaults.
  static ApiTimeouts? get current => Zone.current[_zoneKey] as ApiTimeouts?;

  /// Runs [call] with these timeouts.
  Future<T> run<T>(Future<T> Function() call) => runZoned(call, zoneValues: {_zoneKey: this});

  /// The longer of the two profiles' limits (a photo posted to an AI endpoint
  /// keeps the upload's send limit and the AI's longer wait).
  ApiTimeouts merge(ApiTimeouts? other) {
    if (other == null || identical(other, this)) return this;
    Duration? s = send ?? other.send;
    if (send != null && other.send != null && other.send! > send!) s = other.send;
    return ApiTimeouts._('$name+${other.name}', receive: receive > other.receive ? receive : other.receive, send: s);
  }

  @override
  String toString() => 'ApiTimeouts($name)';
}
