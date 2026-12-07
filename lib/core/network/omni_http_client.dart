import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import 'bili_endpoints.dart';
import 'cdn_optimizer.dart';
import 'network_config.dart';
import 'omni_cookie_store.dart';
import 'omni_http_adapter.dart';
import 'retry_interceptor.dart';
import 'wbi_signer.dart';

/// Shared HTTP client singleton wrapper configured with HTTP/2 multiplexing,
/// split-tunneling proxy routing (HTTP & SOCKS5), cookie persistence,
/// exponential retry, and Wbi signing.
class OmniHttpClient {
  final OmniCookieStore cookieStore;
  final CdnOptimizer cdnOptimizer;
  final bool enableHttp2;
  late final Dio dio;
  late final WbiSigner wbiSigner;

  NetworkConfig _config;
  bool _buvidEnsured = false;

  OmniHttpClient({
    required this.cookieStore,
    NetworkConfig initialConfig = const NetworkConfig(),
    CdnOptimizer? cdnOptimizer,
    this.enableHttp2 = true,
  })  : _config = initialConfig,
        cdnOptimizer = cdnOptimizer ?? CdnOptimizer() {
    dio = Dio(
      BaseOptions(
        baseUrl: BiliEndpoints.apiBaseUrl,
        connectTimeout: const Duration(milliseconds: 10000),
        receiveTimeout: const Duration(milliseconds: 12000),
        sendTimeout: const Duration(milliseconds: 10000),
        persistentConnection: true,
        responseDecoder: decodeResponseBytes,
        headers: const <String, Object?>{
          'user-agent': BiliEndpoints.pcUserAgent,
          'referer': BiliEndpoints.biliReferer,
          'accept-encoding': 'gzip, deflate',
        },
        validateStatus: (status) =>
            status != null && status >= 200 && status < 400,
      ),
    );

    dio.httpClientAdapter = _buildAdapter(_config);
    dio.interceptors.addAll(<Interceptor>[
      OmniCookieInterceptor(cookieStore),
      ExponentialRetryInterceptor(dio),
    ]);

    wbiSigner = WbiSigner(
      fetcher: () async {
        final response = await dio.get<Map<String, dynamic>>(BiliEndpoints.nav);
        final data = response.data?['data'];
        if (data is Map<String, dynamic>) {
          final wbiImg = data['wbi_img'];
          if (wbiImg is Map<String, dynamic>) {
            return (
              imgUrl: (wbiImg['img_url'] ?? '').toString(),
              subUrl: (wbiImg['sub_url'] ?? '').toString(),
            );
          }
        }
        return (imgUrl: '', subUrl: '');
      },
    );
  }

  NetworkConfig get config => _config;

  /// Decompresses `gzip` or `deflate` HTTP response bytes uniformly across
  /// `Http2Adapter` and `IOHttpClientAdapter`.
  static List<int> decompressBytes(
    List<int> bytes,
    Map<String, List<String>> headers,
  ) {
    if (bytes.isEmpty) return bytes;

    String? encoding;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'content-encoding' &&
          entry.value.isNotEmpty) {
        encoding = entry.value.first.trim().toLowerCase();
        break;
      }
    }

    if (encoding == 'gzip') {
      try {
        return gzip.decode(bytes);
      } catch (_) {
        return bytes;
      }
    }
    if (encoding == 'deflate') {
      try {
        return zlib.decode(bytes);
      } catch (_) {
        try {
          return ZLibDecoder(raw: true).convert(bytes);
        } catch (_) {
          return bytes;
        }
      }
    }
    return bytes;
  }

  /// Decodes decompressed HTTP response bytes into UTF-8 text.
  static String decodeResponseBytes(
    List<int> responseBytes,
    RequestOptions options,
    ResponseBody responseBody,
  ) {
    if (responseBytes.isEmpty) return '';
    final decoded = decompressBytes(responseBytes, responseBody.headers);
    return utf8.decode(decoded, allowMalformed: true);
  }

  HttpClientAdapter _buildAdapter(NetworkConfig config) {
    return OmniRoutingHttpAdapter(
      config: config,
      enableHttp2: enableHttp2,
    );
  }

  /// Updates the active [NetworkConfig] and rebuilds the connection adapter.
  void updateConfig(NetworkConfig newConfig) {
    if (_config == newConfig) return;
    _config = newConfig;
    dio.httpClientAdapter.close(force: true);
    dio.httpClientAdapter = _buildAdapter(newConfig);
    cdnOptimizer.clearCache();
  }

  /// Fetches `buvid3` / `buvid4` via `/x/frontend/finger/spi` if missing.
  Future<void> ensureBuvid() async {
    if (_buvidEnsured ||
        (cookieStore.buvid3.isNotEmpty && cookieStore.buvid4.isNotEmpty)) {
      _buvidEnsured = true;
      return;
    }
    try {
      final response =
          await dio.get<Map<String, dynamic>>(BiliEndpoints.fingerSpi);
      final body = response.data;
      if (body != null && body['code'] == 0) {
        final data = body['data'];
        if (data is Map<String, dynamic>) {
          final b3 = (data['b_3'] ?? '').toString();
          final b4 = (data['b_4'] ?? '').toString();
          if (b3.isNotEmpty) {
            await cookieStore.setCookie('buvid3', b3);
          }
          if (b4.isNotEmpty) {
            await cookieStore.setCookie('buvid4', b4);
          }
        }
      }
    } catch (_) {
      // Non-fatal: requests can still proceed and retry later.
    } finally {
      _buvidEnsured = true;
    }
  }

  Future<void> dispose() async {
    dio.close(force: true);
  }
}
