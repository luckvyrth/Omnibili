import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:socks5_proxy/socks_client.dart';

import 'network_config.dart';
import 'proxy_router.dart';

/// Unified Dio [HttpClientAdapter] supporting HTTP/2 multiplexing (with
/// automatic HTTP/1.1 ALPN fallback), domestic Bilibili split-tunneling, and
/// pure SOCKS5 proxy routing.
class OmniRoutingHttpAdapter implements HttpClientAdapter {
  final NetworkConfig config;
  final bool enableHttp2;

  late final IOHttpClientAdapter _http11FallbackAdapter;
  late final Http2Adapter _http2Adapter;
  final Map<ParsedProxy, IOHttpClientAdapter> _socks5Adapters =
      <ParsedProxy, IOHttpClientAdapter>{};
  final Map<String, InternetAddress> _resolvedHosts =
      <String, InternetAddress>{};

  OmniRoutingHttpAdapter({
    required this.config,
    this.enableHttp2 = true,
  }) {
    _http11FallbackAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient()
          ..idleTimeout = const Duration(seconds: 15)
          ..autoUncompress = false;
        client.findProxy = (uri) => resolveProxyDirective(uri, config);
        return client;
      },
    );

    _http2Adapter = Http2Adapter(
      ConnectionManager(
        idleTimeout: const Duration(seconds: 15),
        supportedProtocols: const <String>['h2', 'http/1.1'],
        onClientCreate: (uri, clientSetting) {
          final proxy = resolveEffectiveProxy(uri, config);
          if (proxy != null && !proxy.isSocks5) {
            final userInfo = proxy.username != null
                ? '${Uri.encodeComponent(proxy.username!)}'
                    '${proxy.password != null ? ':${Uri.encodeComponent(proxy.password!)}' : ''}'
                : null;
            clientSetting.proxy = Uri(
              scheme: proxy.scheme == ProxyScheme.https ? 'https' : 'http',
              host: proxy.host,
              port: proxy.port,
              userInfo: userInfo,
            );
          } else {
            clientSetting.proxy = null;
          }
        },
      ),
      fallbackAdapter: _http11FallbackAdapter,
    );
  }

  Future<InternetAddress> _resolveHostAddress(String host) async {
    final cached = _resolvedHosts[host];
    if (cached != null) return cached;

    final parsed = InternetAddress.tryParse(host);
    if (parsed != null) {
      _resolvedHosts[host] = parsed;
      return parsed;
    }

    if (host.toLowerCase() == 'localhost') {
      _resolvedHosts[host] = InternetAddress.loopbackIPv4;
      return InternetAddress.loopbackIPv4;
    }

    final lookedUp = await InternetAddress.lookup(host);
    if (lookedUp.isEmpty) {
      throw SocketException('Unable to resolve SOCKS5 proxy host: $host');
    }
    _resolvedHosts[host] = lookedUp.first;
    return lookedUp.first;
  }

  Future<IOHttpClientAdapter> _getSocks5Adapter(ParsedProxy proxy) async {
    final existing = _socks5Adapters[proxy];
    if (existing != null) return existing;

    final address = await _resolveHostAddress(proxy.host);
    return _socks5Adapters.putIfAbsent(proxy, () {
      return IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient()
            ..idleTimeout = const Duration(seconds: 15)
            ..autoUncompress = false;
          SocksTCPClient.assignToHttpClient(
            client,
            <ProxySettings>[
              ProxySettings(
                address,
                proxy.port,
                username: proxy.username,
                password: proxy.password,
              ),
            ],
          );
          return client;
        },
      );
    });
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final proxy = resolveEffectiveProxy(options.uri, config);
    if (proxy != null && proxy.isSocks5) {
      final socksAdapter = await _getSocks5Adapter(proxy);
      return socksAdapter.fetch(options, requestStream, cancelFuture);
    }

    if (enableHttp2 && options.uri.scheme.toLowerCase() == 'https') {
      return _http2Adapter.fetch(options, requestStream, cancelFuture);
    }
    return _http11FallbackAdapter.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {
    _http2Adapter.close(force: force);
    _http11FallbackAdapter.close(force: force);
    for (final adapter in _socks5Adapters.values) {
      adapter.close(force: force);
    }
    _socks5Adapters.clear();
    _resolvedHosts.clear();
  }
}
