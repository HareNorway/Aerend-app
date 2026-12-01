import 'package:dio/dio.dart';

import '../../services/feed_jwt_service.dart';
import '../api_http.dart';

class FeedAuthInterceptor extends Interceptor {
  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final jwt = await FeedJwtService.instance.getValidToken();
      options.headers['Authorization'] = 'Bearer $jwt';
    } catch (_) {
      // Proceed without auth; backend returns missing_token for screens to handle.
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401 &&
        (err.requestOptions.extra['feed_retry'] != true)) {
      try {
        final newToken = await FeedJwtService.instance.forceRefresh();
        final retryOptions = err.requestOptions;
        retryOptions.extra['feed_retry'] = true;
        retryOptions.headers['Authorization'] = 'Bearer $newToken';
        // The retry goes out bare (no interceptors, as before) on the shared
        // connection pool instead of a new client per retry (perf review C1).
        final response = await ApiHttp.plain.fetch(retryOptions);
        handler.resolve(response);
        return;
      } catch (_) {
        // Fall through to the original error.
      }
    }
    handler.next(err);
  }
}
