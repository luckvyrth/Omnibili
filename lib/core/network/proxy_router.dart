import 'dart:io';

import 'network_config.dart';

const List<String> _biliRootDomains = <String>[
  'bilibili.com',
  'bilivideo.com',
  'hdslb.com',
  'b23.tv',
];

/// Supported proxy schemes for outbound routing.
enum ProxyScheme {
  http,
  https,
  socks5,
}

/// Structured proxy endpoint parsed from user settings or environment variables.
class ParsedProxy {
  final ProxyScheme scheme;
  final String host;
  final int port;
  final String? username;
  final String? password;

  const ParsedProxy({
    required this.scheme,
    required this.host,
    required this.port,
    this.username,
    this.password,
  });

  String get hostPort => '$host:$port';

  bool get isSocks5 => scheme == ProxyScheme.socks5;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ParsedProxy &&
        other.scheme == scheme &&
        other.host == host &&
        other.port == port &&
        other.username == username &&
        other.password == password;
  }

  @override
  int get hashCode => Object.hash(scheme, host, port, username, password);
}

/// Returns whether [host] belongs to Bilibili's domestic domain matrix.
bool isBilibiliDomain(String host) {
  final normalized = host.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  for (final domain in _biliRootDomains) {
    if (normalized == domain || normalized.endsWith('.$domain')) {
      return true;
    }
  }
  return false;
}

/// Parses a user-supplied proxy URL (`http://host:port`, `https://host:port`,
/// `socks5://host:port`, `socks5h://host:port`, optional `user:pass@`, or
/// bare `host:port`) into a [ParsedProxy], or returns `null` if invalid.
ParsedProxy? parseProxyUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final withScheme = trimmed.contains('://') ? trimmed : 'http://$trimmed';
  final uri = Uri.tryParse(withScheme);
  if (uri == null ||
      uri.host.isEmpty ||
      !uri.hasPort ||
      uri.port <= 0 ||
      uri.port > 65535) {
    return null;
  }

  final scheme = switch (uri.scheme.toLowerCase()) {
    'http' => ProxyScheme.http,
    'https' => ProxyScheme.https,
    'socks5' || 'socks5h' => ProxyScheme.socks5,
    _ => null,
  };
  if (scheme == null) return null;

  String? username;
  String? password;
  if (uri.userInfo.isNotEmpty) {
    final colonIdx = uri.userInfo.indexOf(':');
    if (colonIdx >= 0) {
      username = Uri.decodeComponent(uri.userInfo.substring(0, colonIdx));
      password = Uri.decodeComponent(uri.userInfo.substring(colonIdx + 1));
    } else {
      username = Uri.decodeComponent(uri.userInfo);
    }
  }

  return ParsedProxy(
    scheme: scheme,
    host: uri.host,
    port: uri.port,
    username: username,
    password: password,
  );
}

/// Parses a user-supplied proxy URL into `host:port`, or returns `null`.
String? parseProxyHostPort(String raw) => parseProxyUrl(raw)?.hostPort;

/// Validates a custom proxy input string for the Settings UI.
bool isValidProxyUrl(String input) => parseProxyUrl(input) != null;

/// Resolves the effective [ParsedProxy] for [uri] given [config] and optional
/// [environment] variables, or returns `null` when routing directly.
ParsedProxy? resolveEffectiveProxy(
  Uri uri,
  NetworkConfig config, {
  Map<String, String>? environment,
}) {
  switch (config.proxyMode) {
    case ProxyMode.direct:
      return null;
    case ProxyMode.custom:
      if (config.splitTunnelBiliDirect && isBilibiliDomain(uri.host)) {
        return null;
      }
      return parseProxyUrl(config.customProxyUrl);
    case ProxyMode.system:
      if (config.splitTunnelBiliDirect && isBilibiliDomain(uri.host)) {
        return null;
      }
      final env = environment ?? Platform.environment;
      final candidates = <String?>[
        if (uri.scheme.toLowerCase() == 'https') ...[
          env['https_proxy'],
          env['HTTPS_PROXY'],
        ] else ...[
          env['http_proxy'],
          env['HTTP_PROXY'],
        ],
        env['all_proxy'],
        env['ALL_PROXY'],
      ];
      for (final raw in candidates) {
        if (raw == null || raw.trim().isEmpty) continue;
        final parsed = parseProxyUrl(raw);
        if (parsed != null) return parsed;
      }
      return null;
  }
}

/// Resolves the `HttpClient.findProxy` directive for [uri] given [config].
String resolveProxyDirective(
  Uri uri,
  NetworkConfig config, {
  Map<String, String>? environment,
}) {
  switch (config.proxyMode) {
    case ProxyMode.direct:
      return 'DIRECT';
    case ProxyMode.system:
      if (config.splitTunnelBiliDirect && isBilibiliDomain(uri.host)) {
        return 'DIRECT';
      }
      return HttpClient.findProxyFromEnvironment(
        uri,
        environment: environment,
      );
    case ProxyMode.custom:
      if (config.splitTunnelBiliDirect && isBilibiliDomain(uri.host)) {
        return 'DIRECT';
      }
      final parsed = parseProxyUrl(config.customProxyUrl);
      if (parsed == null) return 'DIRECT';
      return 'PROXY ${parsed.hostPort}';
  }
}
