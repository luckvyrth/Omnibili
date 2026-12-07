/// Proxy routing modes supported by `core/network`.
enum ProxyMode {
  direct,
  system,
  custom,
}

/// Video CDN selection strategy.
enum CdnStrategy {
  autoRace,
  customRegex,
}

/// Immutable network, proxy split-tunneling, and CDN optimizer configuration.
class NetworkConfig {
  final ProxyMode proxyMode;
  final String customProxyUrl;
  final bool splitTunnelBiliDirect;
  final CdnStrategy cdnStrategy;
  final String customCdnMirrorHost;
  final int cdnProbeTimeoutMs;
  final int cdnCacheTtlMinutes;

  const NetworkConfig({
    this.proxyMode = ProxyMode.system,
    this.customProxyUrl = 'http://127.0.0.1:7890',
    this.splitTunnelBiliDirect = true,
    this.cdnStrategy = CdnStrategy.autoRace,
    this.customCdnMirrorHost = '',
    this.cdnProbeTimeoutMs = 1200,
    this.cdnCacheTtlMinutes = 10,
  });

  NetworkConfig copyWith({
    ProxyMode? proxyMode,
    String? customProxyUrl,
    bool? splitTunnelBiliDirect,
    CdnStrategy? cdnStrategy,
    String? customCdnMirrorHost,
    int? cdnProbeTimeoutMs,
    int? cdnCacheTtlMinutes,
  }) {
    return NetworkConfig(
      proxyMode: proxyMode ?? this.proxyMode,
      customProxyUrl: customProxyUrl ?? this.customProxyUrl,
      splitTunnelBiliDirect:
          splitTunnelBiliDirect ?? this.splitTunnelBiliDirect,
      cdnStrategy: cdnStrategy ?? this.cdnStrategy,
      customCdnMirrorHost: customCdnMirrorHost ?? this.customCdnMirrorHost,
      cdnProbeTimeoutMs: cdnProbeTimeoutMs ?? this.cdnProbeTimeoutMs,
      cdnCacheTtlMinutes: cdnCacheTtlMinutes ?? this.cdnCacheTtlMinutes,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NetworkConfig &&
        other.proxyMode == proxyMode &&
        other.customProxyUrl == customProxyUrl &&
        other.splitTunnelBiliDirect == splitTunnelBiliDirect &&
        other.cdnStrategy == cdnStrategy &&
        other.customCdnMirrorHost == customCdnMirrorHost &&
        other.cdnProbeTimeoutMs == cdnProbeTimeoutMs &&
        other.cdnCacheTtlMinutes == cdnCacheTtlMinutes;
  }

  @override
  int get hashCode => Object.hash(
        proxyMode,
        customProxyUrl,
        splitTunnelBiliDirect,
        cdnStrategy,
        customCdnMirrorHost,
        cdnProbeTimeoutMs,
        cdnCacheTtlMinutes,
      );
}
