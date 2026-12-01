import 'dart:convert';

import 'package:dio/dio.dart';

import '../utils/utils.dart';
import 'api_constant.dart';
import 'api_exceptions.dart';
import 'api_http.dart';

export 'api_constant.dart';
export 'api_exceptions.dart';
export 'api_http.dart' show ApiHttp, ApiTimeouts;
export 'api_response.dart';

/// The app's JSON calls. Cheap to construct — every instance sends through the
/// one shared [ApiHttp.api] Dio (one connection pool, perf review C1); what an
/// instance owns is only its base URL ([_fixedBaseUrl], or `BaseUrl.baseUrl`
/// re-read on every call so the dev-env override applies without a restart).
///
/// Timeouts are [ApiHttp.connectTimeout] / [ApiHttp.receiveTimeout]; a slow
/// call names a profile: `ApiTimeouts.ai.run(() => helper.post(...))`. A form
/// post that carries a file takes [ApiTimeouts.upload] by itself.
///
/// Nothing here writes to the device log: the house auth is `access_token` in
/// the URL, so a printed URL is a leaked session (review C10). Debug builds
/// log through [ApiHttp.debugLogger].
class ApiBaseHelper {
  final String? _fixedBaseUrl;

  ApiBaseHelper({String? baseUrl}) : _fixedBaseUrl = baseUrl;

  Dio get _dio => ApiHttp.api;

  static bool _validClientError(int? s) => s != null && s >= 200 && s < 500;

  /// This call's options on the shared Dio: this helper's base URL and
  /// dev-tunnel base, and the timeouts of the profile in force (none: the
  /// shared defaults).
  Options _opts({Map<String, dynamic>? headers, bool allowClientError = false, bool upload = false}) {
    final profile = upload ? ApiTimeouts.upload.merge(ApiTimeouts.current) : ApiTimeouts.current;
    return Options(
      headers: headers,
      validateStatus: allowClientError ? _validClientError : null,
      receiveTimeout: profile?.receive,
      sendTimeout: profile?.send,
      extra: <String, dynamic>{
        ApiHttp.baseKey: _fixedBaseUrl ?? BaseUrl.baseUrl,
        ApiHttp.tunnelKey: _fixedBaseUrl ?? BaseUrl.domain,
      },
    );
  }

  /// True when a form body carries a file (a `MultipartFile`, alone or in a list).
  static bool _hasFile(dynamic body) {
    if (body is! Map) return false;
    return body.values.any((v) => v is MultipartFile || (v is Iterable && v.any((e) => e is MultipartFile)));
  }

  Future<dynamic> get(String url) async {
    dynamic responseJson;
    try {
      final response = await _dio.get(url, options: _opts());
      responseJson = _returnResponse(response);
    } catch (e) {
      throw _handleError(e);
    }
    return responseJson;
  }

  Future<dynamic> post(String url, {dynamic body}) async {
    dynamic responseJson;
    try {
      Response response = await _dio.post(url, data: jsonEncode(body), options: _opts());
      responseJson = _returnResponse(response);
    } catch (e) {
      throw _handleError(e);
    }
    return responseJson;
  }

  /// Like [post] but returns client-error (4xx, status < 500) bodies instead of
  /// throwing, so callers can read structured error payloads such as
  /// `{status:0, code:'change_locked', ...}`. 5xx and network/timeout failures
  /// still throw via [_handleError] exactly like [post]. Same interceptors,
  /// headers and base URL; only validateStatus is relaxed for this request.
  Future<ApiClientResult> postAllowClientError(String url, {dynamic body}) async {
    try {
      final response = await _dio.post(
        url,
        data: jsonEncode(body),
        options: _opts(allowClientError: true),
      );
      return ApiClientResult(
        response.statusCode ?? 0,
        _normalizeResponseData(response.data),
      );
    } catch (e) {
      throw _handleError(e);
    }
  }

  /// Like [get] but returns client-error (4xx) bodies instead of throwing, as [postAllowClientError] does for POST —
  /// so a caller can tell «not found / closed» from «offline» (Fjordløpet v1.3 plan Step 5).
  Future<ApiClientResult> getAllowClientError(String url) async {
    try {
      final response = await _dio.get(
        url,
        options: _opts(allowClientError: true),
      );
      return ApiClientResult(response.statusCode ?? 0, _normalizeResponseData(response.data));
    } catch (e) {
      throw _handleError(e);
    }
  }

  /// Live Tracking Step 6 (v1.1 §4.2 path 4): a GET with request headers (`If-None-Match`) that answers 304 instead of
  /// throwing, with the response's `ETag`. 4xx bodies come back as with [getAllowClientError]; 5xx and network fail.
  Future<({int status, dynamic data, String? etag})> getWithHeaders(String url, Map<String, String> headers) async {
    try {
      final response = await _dio.get(
        url,
        options: _opts(headers: headers, allowClientError: true),
      );
      return (status: response.statusCode ?? 0, data: response.statusCode == 304 ? null : _normalizeResponseData(response.data), etag: response.headers.value('etag'));
    } catch (e) {
      throw _handleError(e);
    }
  }

  /// A POST with request headers (`Idempotency-Key`), answering 4xx bodies with their status as [postAllowClientError].
  Future<ApiClientResult> postWithHeaders(String url, Map<String, String> headers, {dynamic body}) async {
    try {
      final response = await _dio.post(
        url,
        data: jsonEncode(body),
        options: _opts(headers: headers, allowClientError: true),
      );
      return ApiClientResult(response.statusCode ?? 0, _normalizeResponseData(response.data));
    } catch (e) {
      throw _handleError(e);
    }
  }

  Future<dynamic> postFormData(String url, {dynamic body, onProgress}) async {
    dynamic responseJson;
    try {
      Response response = await _dio.post(url,
          data: FormData.fromMap(body),
          options: _opts(upload: _hasFile(body)),
          onSendProgress: (sent, total) =>
              onProgress != null ? onProgress(sent / total) : null);
      responseJson = _returnResponse(response);
    } catch (e) {
      // throw FetchDataException('No Internet connection');
      throw _handleError(e);
    }
    return responseJson;
  }

  Future<dynamic> put(String url, dynamic body) async {
    dynamic responseJson;
    try {
      final response = await _dio.put(url, data: body, options: _opts());
      responseJson = _returnResponse(response);
    } catch (e) {
      // throw FetchDataException('No Internet connection');
      throw _handleError(e);
    }
    return responseJson;
  }

  Future<dynamic> patch(String url, {dynamic body}) async {
    dynamic responseJson;
    try {
      final response = await _dio.patch(url, data: body is Map ? jsonEncode(body) : body, options: _opts());
      responseJson = _returnResponse(response);
    } catch (e) {
      throw _handleError(e);
    }
    return responseJson;
  }

  /// [postFormData] that returns 4xx bodies instead of throwing (Customer v2 Step 1:
  /// `store-place-order` answers 422 `QUOTE_EXPIRED` with the new quote, `OUT_OF_COVERAGE`).
  Future<ApiClientResult> postFormDataAllowClientError(String url, {required Map<String, dynamic> body}) async {
    try {
      final response = await _dio.post(
        url,
        data: FormData.fromMap(body),
        options: _opts(allowClientError: true, upload: _hasFile(body)),
      );
      return ApiClientResult(response.statusCode ?? 0, _normalizeResponseData(response.data));
    } catch (e) {
      throw _handleError(e);
    }
  }

  /// [delete] that returns 4xx bodies instead of throwing (Customer Step 12:
  /// `DELETE points/claims/{id}` answers 422 with the reason code).
  Future<ApiClientResult> deleteAllowClientError(String url) async {
    try {
      final response = await _dio.delete(
        url,
        options: _opts(allowClientError: true),
      );
      return ApiClientResult(
        response.statusCode ?? 0,
        _normalizeResponseData(response.data),
      );
    } catch (e) {
      throw _handleError(e);
    }
  }

  Future<dynamic> delete(String url) async {
    dynamic apiResponse;
    try {
      final response = await _dio.delete(url, options: _opts());
      apiResponse = _returnResponse(response);
    } catch (e) {
      // throw FetchDataException('No Internet connection');
      throw _handleError(e);
    }
    return apiResponse;
  }
}

/// Result of [ApiBaseHelper.postAllowClientError] — carries the HTTP status code
/// alongside the (normalized) response body so callers can branch on 2xx vs 4xx.
class ApiClientResult {
  final int statusCode;
  final dynamic data;

  ApiClientResult(this.statusCode, this.data);
}

class ApiMapHelper {
  final Dio _dio = ApiHttp.pooled(Dio());

  ApiMapHelper() {
    _dio.options.baseUrl = BaseUrl.mapBaseUrl;
    _dio.options.connectTimeout = ApiHttp.connectTimeout;
    _dio.options.receiveTimeout = ApiHttp.receiveTimeout;
    final logger = ApiHttp.debugLogger();
    if (logger != null) _dio.interceptors.add(logger);
  }

  Future<dynamic> get(String url) async {
    dynamic responseJson;
    try {
      final response = await _dio.get(url);
      responseJson = _returnResponse(response);
    } catch (e) {
      // throw FetchDataException('No Internet connection');
      throw _handleError(e);
    }
    return responseJson;
  }
}

class ApiFirebaseHelper {
  final Dio _dio = ApiHttp.pooled(Dio());

  ApiFirebaseHelper(String auth2Token) {
    _dio.options.baseUrl = '';
    _dio.options.connectTimeout = ApiHttp.connectTimeout;
    _dio.options.receiveTimeout = ApiHttp.receiveTimeout;
    Map<String, String> requestHeaders = {
      'Content-type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $auth2Token'
    };
    _dio.options.headers.addAll(requestHeaders);
    final logger = ApiHttp.debugLogger();
    if (logger != null) _dio.interceptors.add(logger);
  }

  /// [url] is ignored; the FCM endpoint is always [BaseUrl.firebaseMessagingSendEndpoint].
  Future<dynamic> postFormData(String url, {dynamic body}) async {
    dynamic responseJson;
    try {
      final Response response = await _dio.post(
        BaseUrl.firebaseMessagingSendEndpoint,
        data: jsonEncode(body),
      );
      responseJson = _returnResponse(response);
    } catch (e) {
      // throw FetchDataException('No Internet connection');
      throw _handleError(e);
    }
    return responseJson;
  }
}

dynamic _returnResponse(Response response) {
  switch (response.statusCode) {
    case 200:
    case 201:
      return _normalizeResponseData(response.data);
    case 400:
      throw BadRequestException(response.data.toString());
    case 401:
    case 403:
      throw UnauthorisedException(response.data.toString());
    case 500:
    default:
      throw FetchDataException(
          'Error occured while Communication with Server with StatusCode : ${response.statusCode}');
  }
}

dynamic _normalizeResponseData(dynamic data) {
  if (data is Map || data is List) return data;
  if (data is String) {
    final trimmed = data.trim();
    if (trimmed.isEmpty) return data;
    if (trimmed.startsWith('{') ||
        trimmed.startsWith('[') ||
        trimmed.startsWith('"')) {
      try {
        return jsonDecode(trimmed);
      } catch (_) {
        return data;
      }
    }
  }
  return data;
}

String _handleError(dynamic error) {
  String errorDescription = "";
  if (error is DioException) {
    DioException dioError = error;
    switch (dioError.type) {
      case DioExceptionType.cancel:
        errorDescription = languages.apiErrorCancelMsg;
        break;
      case DioExceptionType.connectionTimeout:
        errorDescription = languages.apiErrorConnectTimeoutMsg;
        break;
      case DioExceptionType.unknown:
        errorDescription = languages.apiErrorOtherMsg;
        break;
      case DioExceptionType.receiveTimeout:
        errorDescription = languages.apiErrorReceiveTimeoutMsg;
        break;
      case DioExceptionType.badResponse:
        errorDescription =
            "${languages.apiErrorResponseMsg}: ${dioError.response?.statusCode}";
        break;
      case DioExceptionType.sendTimeout:
        errorDescription = languages.apiErrorSendTimeoutMsg;
        break;
      case DioExceptionType.badCertificate:
        errorDescription = languages.apiErrorUnexpectedErrorMsg;
        break;
      case DioExceptionType.connectionError:
        errorDescription = languages.apiErrorConnectTimeoutMsg;
        break;
    }
  } else {
    errorDescription = languages.apiErrorUnexpectedErrorMsg;
  }
  return errorDescription;
}