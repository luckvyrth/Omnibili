import 'dart:async';

import 'package:dio/dio.dart';

import 'bili_endpoints.dart';
import 'network_config.dart';

typedef CdnHeadProber = Future<bool> Function(
  Uri uri,
  Duration timeout,
  Map<String, String> headers,
);

/// Video CDN node optimizer supporting custom mirror regex replacement and
/// concurrent HEAD race with 10-minute host caching.
class CdnOptimizer {
  final CdnHeadProber _prober;
  final DateTime Function() _now;

  String? _cachedWinningHost;
  DateTime? _cachedAt;

  CdnOptimizer({
    CdnHeadProber? prober,
    DateTime Function()? now,
  })  : _prober = prober ?? _defaultProber,
        _now = now ?? DateTime.now;

  static Future<bool> _defaultProber(
    Uri uri,
    Duration timeout,
    Map<String, String> headers,
  ) async {
    final effectiveTimeout = timeout.inMilliseconds > 700
        ? const Duration(milliseconds: 700)
        : timeout;
    final dio = Dio(
      BaseOptions(
        connectTimeout: effectiveTimeout,
        receiveTimeout: effectiveTimeout,
        sendTimeout: effectiveTimeout,
        followRedirects: true,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
      ),
    );
    try {
      final response = await dio.getUri<ResponseBody>(
        uri,
        options: Options(
          responseType: ResponseType.stream,
          headers: <String, String>{
            ...headers,
            'range': 'bytes=0-0',
          },
        ),
      );
      unawaited(response.data?.stream.drain<void>().catchError((_) {}));
      final code = response.statusCode ?? 0;
      return code >= 200 && code < 400;
    } catch (_) {
      return false;
    } finally {
      dio.close(force: true);
    }
  }

  /// Clears the cached winning CDN host.
  void clearCache() {
    _cachedWinningHost = null;
    _cachedAt = null;
  }

  bool _isCacheValid(int ttlMinutes) {
    if (_cachedWinningHost == null || _cachedAt == null) return false;
    return _now().difference(_cachedAt!) < Duration(minutes: ttlMinutes);
  }

  /// Selects the optimal CDN URL from [baseUrl] and [backupUrls].
  Future<String> selectBestUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
    required NetworkConfig config,
  }) async {
    final trimmedBase = baseUrl.trim();
    if (trimmedBase.isEmpty) return trimmedBase;

    // Priority 1: Custom mirror host replacement (0ms added startup latency).
    if (config.cdnStrategy == CdnStrategy.customRegex) {
      final mirror = _normalizeMirrorHost(config.customCdnMirrorHost);
      if (mirror.isNotEmpty) {
        final parsed = Uri.tryParse(trimmedBase);
        if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
          return parsed.replace(host: mirror).toString();
        }
      }
      return trimmedBase;
    }

    final candidates = <String>{
      trimmedBase,
      ...backupUrls.map((e) => e.trim()).where((e) => e.isNotEmpty),
    }.toList(growable: false);

    if (candidates.length == 1) {
      return candidates.first;
    }

    // Priority 2: Reuse cached winning host if still within TTL.
    if (_isCacheValid(config.cdnCacheTtlMinutes)) {
      for (final url in candidates) {
        final host = Uri.tryParse(url)?.host;
        if (host != null && host == _cachedWinningHost) {
          return url;
        }
      }
    }

    // Concurrent HEAD race with strict timeout; first valid response wins.
    final timeout = Duration(milliseconds: config.cdnProbeTimeoutMs);
    final headers = <String, String>{
      'referer': BiliEndpoints.biliReferer,
      'user-agent': BiliEndpoints.pcUserAgent,
    };

    final completer = Completer<String>();
    var remaining = candidates.length;

    for (final candidate in candidates) {
      final uri = Uri.tryParse(candidate);
      if (uri == null || !uri.hasScheme) {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(trimmedBase);
        }
        continue;
      }

      unawaited(() async {
        var ok = false;
        try {
          ok = await _prober(uri, timeout, headers).timeout(
            timeout,
            onTimeout: () => false,
          );
        } catch (_) {
          ok = false;
        }

        if (ok && !completer.isCompleted) {
          _cachedWinningHost = uri.host;
          _cachedAt = _now();
          completer.complete(candidate);
        } else {
          remaining--;
          if (remaining == 0 && !completer.isCompleted) {
            completer.complete(trimmedBase);
          }
        }
      }());
    }

    return completer.future;
  }

  static String _normalizeMirrorHost(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.contains('://')) {
      return Uri.tryParse(trimmed)?.host ?? '';
    }
    return trimmed.split('/').first.trim();
  }
}
