import 'package:dio/dio.dart';

/// Retries idempotent `GET`/`HEAD` requests on transient network errors using
/// exponential backoff.
class ExponentialRetryInterceptor extends Interceptor {
  final Dio _client;
  final int maxRetries;
  final int baseDelayMs;

  ExponentialRetryInterceptor(
    this._client, {
    this.maxRetries = 2,
    this.baseDelayMs = 400,
  });

  static bool _isIdempotent(String method) {
    final upper = method.toUpperCase();
    return upper == 'GET' || upper == 'HEAD';
  }

  static bool _isTransientError(DioException err) {
    if (err.response != null) return false;
    return switch (err.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        true,
      _ => false,
    };
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (options.responseType == ResponseType.stream ||
        !_isIdempotent(options.method) ||
        !_isTransientError(err)) {
      handler.next(err);
      return;
    }

    final attempt = (options.extra['_omniRetryCount'] as int? ?? 0) + 1;
    if (attempt > maxRetries) {
      handler.next(err);
      return;
    }

    options.extra['_omniRetryCount'] = attempt;
    final delayMs = baseDelayMs * (1 << (attempt - 1));
    await Future<void>.delayed(Duration(milliseconds: delayMs));

    try {
      final response = await _client.fetch<dynamic>(options);
      handler.resolve(response);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }
}
