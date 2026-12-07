import 'dart:convert';

/// Declarative community SponsorBlock source descriptor.
class SponsorSourceConfig {
  static const String sharePrefix = 'omnibili-sb://';

  static const String presetTemplateJson = '''{
  "id": "custom_community_source",
  "name": "社区空降源",
  "baseUrl": "https://example-sb.org",
  "queryPath": "/api/skipSegments?videoID={bvid}",
  "categories": ["sponsor", "selfpromo", "intro", "outro"]
}''';

  final String id;
  final String name;
  final String baseUrl;
  final String queryPath;
  final bool enabled;
  final List<String> categories;
  final bool builtIn;

  const SponsorSourceConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.queryPath = '/api/skipSegments',
    this.enabled = true,
    this.categories = const <String>[
      'sponsor',
      'selfpromo',
      'intro',
      'outro',
    ],
    this.builtIn = false,
  });

  SponsorSourceConfig copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? queryPath,
    bool? enabled,
    List<String>? categories,
    bool? builtIn,
  }) {
    return SponsorSourceConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      queryPath: queryPath ?? this.queryPath,
      enabled: enabled ?? this.enabled,
      categories: categories ?? this.categories,
      builtIn: builtIn ?? this.builtIn,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'queryPath': queryPath,
        'enabled': enabled,
        'categories': categories,
        'builtIn': builtIn,
      };

  factory SponsorSourceConfig.fromJson(Map<String, dynamic> json) {
    final baseUrl =
        (json['baseUrl'] ?? '').toString().trim().replaceAll(RegExp(r'/+$'), '');
    final rawName = (json['name'] ?? '').toString().trim();
    final rawId = (json['id'] ?? '').toString().trim();
    final rawPath = (json['queryPath'] ?? '/api/skipSegments').toString().trim();
    final cats = (json['categories'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false) ??
        const <String>['sponsor', 'selfpromo', 'intro', 'outro'];

    return SponsorSourceConfig(
      id: rawId.isNotEmpty ? rawId : 'src_${baseUrl.hashCode.abs()}',
      name: rawName.isNotEmpty ? rawName : baseUrl,
      baseUrl: baseUrl,
      queryPath: rawPath.isNotEmpty ? rawPath : '/api/skipSegments',
      enabled: json['enabled'] != false,
      categories: cats,
      builtIn: json['builtIn'] == true,
    );
  }

  String toShareCode() {
    final bytes = utf8.encode(jsonEncode(toJson()));
    return '$sharePrefix${base64Url.encode(bytes)}';
  }

  /// Parses JSON text, an `omnibili-sb://` share code, or a plain HTTPS URL.
  static ({SponsorSourceConfig? config, String? error}) parseUserInput(
    String raw,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (config: null, error: '请输入 JSON 配置、分享码或服务器地址');
    }

    if (trimmed.startsWith(sharePrefix)) {
      final encoded = trimmed.substring(sharePrefix.length).trim();
      try {
        final jsonStr = utf8.decode(base64Url.decode(encoded));
        return parseUserJson(jsonStr);
      } catch (_) {
        return (config: null, error: '分享码解析失败，请检查是否完整');
      }
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty) {
        return (config: null, error: '服务器地址格式无效');
      }
      final normalized = trimmed.replaceAll(RegExp(r'/+$'), '');
      return (
        config: SponsorSourceConfig(
          id: 'custom_${uri.host}_${normalized.hashCode.abs()}',
          name: uri.host,
          baseUrl: normalized,
        ),
        error: null,
      );
    }

    return parseUserJson(trimmed);
  }

  /// Validates and parses declarative JSON text into [SponsorSourceConfig].
  static ({SponsorSourceConfig? config, String? error}) parseUserJson(
    String raw,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (config: null, error: 'JSON 内容不能为空');
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        return (config: null, error: '根节点必须为 JSON 对象');
      }
      final baseUrl = (decoded['baseUrl'] ?? '').toString().trim();
      final uri = Uri.tryParse(baseUrl);
      if (baseUrl.isEmpty ||
          uri == null ||
          !(uri.isScheme('https') || uri.isScheme('http')) ||
          uri.host.isEmpty) {
        return (config: null, error: '缺少有效的 http/https baseUrl 字段');
      }
      return (
        config: SponsorSourceConfig.fromJson(decoded).copyWith(builtIn: false),
        error: null,
      );
    } catch (_) {
      return (config: null, error: 'JSON 语法有误，请检查引号或逗号');
    }
  }
}

/// Circuit-breaker health tracker for a single community source.
class SponsorSourceHealth {
  static const int failureThreshold = 2;
  static const Duration cooldownDuration = Duration(minutes: 30);

  int consecutiveFailures = 0;
  DateTime? cooldownUntil;
  DateTime? lastSuccessAt;
  int? lastLatencyMs;

  bool isInCooldown(DateTime now) {
    final until = cooldownUntil;
    if (until == null) return false;
    if (now.isBefore(until)) return true;
    cooldownUntil = null;
    consecutiveFailures = 0;
    return false;
  }

  void recordSuccess({required int latencyMs, DateTime? now}) {
    consecutiveFailures = 0;
    cooldownUntil = null;
    lastSuccessAt = now ?? DateTime.now();
    lastLatencyMs = latencyMs;
  }

  void recordFailure({DateTime? now}) {
    final t = now ?? DateTime.now();
    consecutiveFailures++;
    if (consecutiveFailures >= failureThreshold) {
      cooldownUntil = t.add(cooldownDuration);
    }
  }

  /// Returns plain user-facing status without engineer jargon.
  String statusLabel({DateTime? now}) {
    final current = now ?? DateTime.now();
    if (isInCooldown(current)) {
      final remainingMins =
          cooldownUntil!.difference(current).inMinutes.clamp(1, 60);
      return '暂不可用 · $remainingMins分后重试';
    }
    if (lastSuccessAt != null) {
      return '运行正常';
    }
    return '待检测';
  }
}
