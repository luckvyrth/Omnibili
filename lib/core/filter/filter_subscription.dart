import 'dart:convert';

import 'package:dio/dio.dart';

/// Persisted remote filter rule subscription.
class OmniFilterSubscription {
  final String id;
  final String name;
  final String url;
  final bool enabled;
  final int autoUpdateHours;
  final int lastUpdatedMs;
  final String lastError;
  final String etag;
  final List<String> keywords;
  final List<int> blockedUpMids;
  final List<String> blockedBvids;

  const OmniFilterSubscription({
    required this.id,
    required this.name,
    required this.url,
    this.enabled = true,
    this.autoUpdateHours = 24,
    this.lastUpdatedMs = 0,
    this.lastError = '',
    this.etag = '',
    this.keywords = const <String>[],
    this.blockedUpMids = const <int>[],
    this.blockedBvids = const <String>[],
  });

  int get ruleCount =>
      keywords.length + blockedUpMids.length + blockedBvids.length;

  bool isDueForUpdate(int nowMs) {
    if (!enabled || autoUpdateHours <= 0) return false;
    if (lastUpdatedMs <= 0) return true;
    return nowMs - lastUpdatedMs >= autoUpdateHours * 3600 * 1000;
  }

  OmniFilterSubscription copyWith({
    String? id,
    String? name,
    String? url,
    bool? enabled,
    int? autoUpdateHours,
    int? lastUpdatedMs,
    String? lastError,
    String? etag,
    List<String>? keywords,
    List<int>? blockedUpMids,
    List<String>? blockedBvids,
  }) {
    return OmniFilterSubscription(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
      autoUpdateHours: autoUpdateHours ?? this.autoUpdateHours,
      lastUpdatedMs: lastUpdatedMs ?? this.lastUpdatedMs,
      lastError: lastError ?? this.lastError,
      etag: etag ?? this.etag,
      keywords: keywords ?? this.keywords,
      blockedUpMids: blockedUpMids ?? this.blockedUpMids,
      blockedBvids: blockedBvids ?? this.blockedBvids,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'url': url,
        'enabled': enabled,
        'autoUpdateHours': autoUpdateHours,
        'lastUpdatedMs': lastUpdatedMs,
        'lastError': lastError,
        'etag': etag,
        'keywords': keywords,
        'blockedUpMids': blockedUpMids,
        'blockedBvids': blockedBvids,
      };

  factory OmniFilterSubscription.fromJson(Map<String, dynamic> json) {
    return OmniFilterSubscription(
      id: (json['id'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      url: (json['url'] ?? '').toString().trim(),
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      autoUpdateHours:
          ((json['autoUpdateHours'] as num?)?.toInt() ?? 24).clamp(0, 720),
      lastUpdatedMs:
          ((json['lastUpdatedMs'] as num?)?.toInt() ?? 0).clamp(0, 1 << 62),
      lastError: (json['lastError'] ?? '').toString(),
      etag: (json['etag'] ?? '').toString(),
      keywords: (json['keywords'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(OmniFilterRuleParser.maxKeywordsPerSubscription)
          .toList(growable: false),
      blockedUpMids: (json['blockedUpMids'] as List<dynamic>? ?? const [])
          .map((e) => (e as num?)?.toInt() ?? 0)
          .where((e) => e > 0)
          .take(OmniFilterRuleParser.maxMidsPerSubscription)
          .toList(growable: false),
      blockedBvids: (json['blockedBvids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(OmniFilterRuleParser.maxBvidsPerSubscription)
          .toList(growable: false),
    );
  }
}

/// Parsed result from a remote filter subscription payload.
class OmniParsedSubscriptionRules {
  final String? detectedTitle;
  final List<String> keywords;
  final List<int> blockedUpMids;
  final List<String> blockedBvids;
  final bool isStructuredJson;

  const OmniParsedSubscriptionRules({
    this.detectedTitle,
    required this.keywords,
    required this.blockedUpMids,
    required this.blockedBvids,
    required this.isStructuredJson,
  });

  int get totalCount =>
      keywords.length + blockedUpMids.length + blockedBvids.length;
}

/// Multi-format parser & URL validator for remote filter subscriptions.
abstract final class OmniFilterRuleParser {
  static const int maxPayloadBytes = 512 * 1024;
  static const int maxKeywordsPerSubscription = 2000;
  static const int maxMidsPerSubscription = 2000;
  static const int maxBvidsPerSubscription = 2000;
  static const int maxRuleLength = 256;

  static final RegExp _githubBlobRegex = RegExp(
    r'^https://github\.com/([^/]+)/([^/]+)/blob/([^/]+)/(.+)$',
  );
  static final RegExp _titleCommentRegex = RegExp(
    r'^[!#]\s*Title\s*:\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _uidLineRegex = RegExp(
    r'^(?:uid|up)\s*[:=]\s*(\d+)$',
    caseSensitive: false,
  );
  static final RegExp _bvidLineRegex = RegExp(
    r'^bvid?\s*[:=]\s*(BV[0-9A-Za-z]{8,14})$',
    caseSensitive: false,
  );
  static final RegExp _bareBvidRegex = RegExp(r'^BV[0-9A-Za-z]{8,14}$');

  static String normalizeSubscriptionUrl(String raw) {
    final trimmed = raw.trim();
    final match = _githubBlobRegex.firstMatch(trimmed);
    if (match != null) {
      final owner = match.group(1)!;
      final repo = match.group(2)!;
      final ref = match.group(3)!;
      final path = match.group(4)!;
      return 'https://raw.githubusercontent.com/$owner/$repo/$ref/$path';
    }
    return trimmed;
  }

  static Uri? validateSubscriptionUrl(String raw) {
    final normalized = normalizeSubscriptionUrl(raw);
    if (normalized.isEmpty) return null;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return null;
    if ((uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  static OmniParsedSubscriptionRules parse(String raw) {
    if (utf8.encode(raw).length > maxPayloadBytes) {
      throw const FormatException('规则文件过大（上限 512 KB）');
    }

    var text = raw;
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    text = text.trim();
    if (text.isEmpty) {
      throw const FormatException('规则内容为空');
    }

    final lowerHead = text.length > 32
        ? text.substring(0, 32).toLowerCase()
        : text.toLowerCase();
    if (lowerHead.startsWith('<!doctype html') ||
        lowerHead.startsWith('<html')) {
      throw const FormatException(
        '返回内容为 HTML 网页而非规则文本（如为 GitHub 链接请使用 Raw 地址）',
      );
    }

    if (text.startsWith('{') || text.startsWith('[')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, dynamic>) {
          return _parseJsonMap(decoded);
        }
        if (decoded is List<dynamic>) {
          return _parseLines(decoded.map((e) => e.toString()));
        }
      } on FormatException {
        rethrow;
      } catch (_) {
        throw const FormatException('JSON 规则格式无效');
      }
    }

    return _parseLines(text.split(RegExp(r'\r?\n')));
  }

  static OmniParsedSubscriptionRules _parseJsonMap(Map<String, dynamic> json) {
    final rawTitle = (json['name'] ?? json['title'] ?? '').toString().trim();
    final detectedTitle = rawTitle.isEmpty
        ? null
        : (rawTitle.length > 64 ? rawTitle.substring(0, 64) : rawTitle);

    final keywords = <String>{};
    final rawKeywords =
        json['blockedKeywords'] ?? json['keywords'] ?? const <dynamic>[];
    if (rawKeywords is List) {
      for (final entry in rawKeywords) {
        final kw = entry.toString().trim();
        if (kw.isEmpty || kw.length > maxRuleLength) continue;
        keywords.add(kw);
        if (keywords.length >= maxKeywordsPerSubscription) break;
      }
    }

    final mids = <int>{};
    final rawMids =
        json['blockedUpMids'] ?? json['upMids'] ?? json['uids'] ?? const [];
    if (rawMids is List) {
      for (final entry in rawMids) {
        final mid =
            entry is num ? entry.toInt() : int.tryParse(entry.toString().trim());
        if (mid != null && mid > 0) {
          mids.add(mid);
          if (mids.length >= maxMidsPerSubscription) break;
        }
      }
    }

    final bvids = <String>{};
    final rawBvids = json['blockedBvids'] ?? json['bvids'] ?? const <dynamic>[];
    if (rawBvids is List) {
      for (final entry in rawBvids) {
        final bv = entry.toString().trim();
        if (bv.isEmpty || bv.length > maxRuleLength) continue;
        bvids.add(bv);
        if (bvids.length >= maxBvidsPerSubscription) break;
      }
    }

    final result = OmniParsedSubscriptionRules(
      detectedTitle: detectedTitle,
      keywords: keywords.toList(growable: false),
      blockedUpMids: mids.toList(growable: false),
      blockedBvids: bvids.toList(growable: false),
      isStructuredJson: true,
    );
    if (result.totalCount == 0) {
      throw const FormatException('未解析到有效过滤规则');
    }
    return result;
  }

  static OmniParsedSubscriptionRules _parseLines(Iterable<String> lines) {
    String? detectedTitle;
    final keywords = <String>{};
    final mids = <int>{};
    final bvids = <String>{};

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('!') || line.startsWith('#')) {
        if (detectedTitle == null) {
          final m = _titleCommentRegex.firstMatch(line);
          if (m != null) {
            final t = m.group(1)!.trim();
            if (t.isNotEmpty) {
              detectedTitle = t.length > 64 ? t.substring(0, 64) : t;
            }
          }
        }
        continue;
      }

      if (line.length > maxRuleLength) continue;

      final uidMatch = _uidLineRegex.firstMatch(line);
      if (uidMatch != null) {
        final mid = int.tryParse(uidMatch.group(1)!);
        if (mid != null && mid > 0 && mids.length < maxMidsPerSubscription) {
          mids.add(mid);
        }
        continue;
      }

      final bvidMatch = _bvidLineRegex.firstMatch(line);
      if (bvidMatch != null) {
        if (bvids.length < maxBvidsPerSubscription) {
          bvids.add(bvidMatch.group(1)!);
        }
        continue;
      }

      if (_bareBvidRegex.hasMatch(line)) {
        if (bvids.length < maxBvidsPerSubscription) {
          bvids.add(line);
        }
        continue;
      }

      if (keywords.length < maxKeywordsPerSubscription) {
        keywords.add(line);
      }
    }

    final result = OmniParsedSubscriptionRules(
      detectedTitle: detectedTitle,
      keywords: keywords.toList(growable: false),
      blockedUpMids: mids.toList(growable: false),
      blockedBvids: bvids.toList(growable: false),
      isStructuredJson: false,
    );
    if (result.totalCount == 0) {
      throw const FormatException('未解析到有效过滤规则');
    }
    return result;
  }
}

/// HTTP response snapshot for a remote filter subscription fetch.
class OmniSubscriptionFetchResult {
  final int statusCode;
  final String body;
  final String? etag;

  const OmniSubscriptionFetchResult({
    required this.statusCode,
    this.body = '',
    this.etag,
  });
}

typedef OmniFilterSubscriptionFetcher = Future<OmniSubscriptionFetchResult>
    Function(Uri uri, {String? etag});

/// Default HTTP fetcher using a short-lived Dio client with ETag support.
Future<OmniSubscriptionFetchResult> defaultFilterSubscriptionFetcher(
  Uri uri, {
  String? etag,
}) async {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
      responseType: ResponseType.plain,
      validateStatus: (status) =>
          status != null && (status == 200 || status == 304),
    ),
  );
  try {
    final headers = <String, dynamic>{};
    if (etag != null && etag.trim().isNotEmpty) {
      headers['If-None-Match'] = etag.trim();
    }
    final response = await dio.getUri<String>(
      uri,
      options: Options(headers: headers),
    );
    final statusCode = response.statusCode ?? 500;
    final body = response.data ?? '';
    if (statusCode == 200 &&
        utf8.encode(body).length > OmniFilterRuleParser.maxPayloadBytes) {
      throw const FormatException('规则文件过大（上限 512 KB）');
    }
    final respEtag = response.headers.value('etag')?.trim();
    return OmniSubscriptionFetchResult(
      statusCode: statusCode,
      body: body,
      etag: respEtag,
    );
  } finally {
    dio.close();
  }
}

/// Outcome of refreshing a single subscription.
class OmniSubscriptionRefreshOutcome {
  final String subscriptionId;
  final bool success;
  final bool notModified;
  final int ruleCount;
  final String error;

  const OmniSubscriptionRefreshOutcome({
    required this.subscriptionId,
    required this.success,
    this.notModified = false,
    this.ruleCount = 0,
    this.error = '',
  });
}
