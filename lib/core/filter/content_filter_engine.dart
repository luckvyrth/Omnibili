import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/video_interaction.dart';
import '../models/video_item.dart';
import '../storage/key_value_storage.dart';
import 'filter_subscription.dart';

export 'filter_subscription.dart';

/// Single quick-block / filter record supporting one-click undo.
class OmniFilterRecord {
  final String id;
  final String title;
  final String reason;
  final String kind; // 'up' | 'keyword' | 'bvid'
  final String value;
  final int timestampMs;

  const OmniFilterRecord({
    required this.id,
    required this.title,
    required this.reason,
    required this.kind,
    required this.value,
    required this.timestampMs,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'reason': reason,
        'kind': kind,
        'value': value,
        'timestampMs': timestampMs,
      };

  factory OmniFilterRecord.fromJson(Map<String, dynamic> json) {
    return OmniFilterRecord(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      reason: (json['reason'] ?? '').toString(),
      kind: (json['kind'] ?? 'bvid').toString(),
      value: (json['value'] ?? '').toString(),
      timestampMs: (json['timestampMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Persisted rule configuration for Phase 6 content purification & ad filter.
class ContentFilterRuleSet {
  final bool enabled;
  final bool hideCommercialAds;
  final bool filterLowQuality;
  final int minDurationSeconds;
  final int minViewCount;
  final bool filterCommentAds;
  final List<int> blockedUpMids;
  final Map<int, String> blockedUpNames;
  final List<String> blockedKeywords;
  final List<String> blockedBvids;
  final int filteredCardCount;
  final int filteredCommentCount;
  final List<OmniFilterRecord> recentRecords;
  final List<OmniFilterSubscription> subscriptions;

  const ContentFilterRuleSet({
    this.enabled = true,
    this.hideCommercialAds = true,
    this.filterLowQuality = false,
    this.minDurationSeconds = 15,
    this.minViewCount = 500,
    this.filterCommentAds = true,
    this.blockedUpMids = const <int>[],
    this.blockedUpNames = const <int, String>{},
    this.blockedKeywords = const <String>[],
    this.blockedBvids = const <String>[],
    this.filteredCardCount = 0,
    this.filteredCommentCount = 0,
    this.recentRecords = const <OmniFilterRecord>[],
    this.subscriptions = const <OmniFilterSubscription>[],
  });

  ContentFilterRuleSet copyWith({
    bool? enabled,
    bool? hideCommercialAds,
    bool? filterLowQuality,
    int? minDurationSeconds,
    int? minViewCount,
    bool? filterCommentAds,
    List<int>? blockedUpMids,
    Map<int, String>? blockedUpNames,
    List<String>? blockedKeywords,
    List<String>? blockedBvids,
    int? filteredCardCount,
    int? filteredCommentCount,
    List<OmniFilterRecord>? recentRecords,
    List<OmniFilterSubscription>? subscriptions,
  }) {
    return ContentFilterRuleSet(
      enabled: enabled ?? this.enabled,
      hideCommercialAds: hideCommercialAds ?? this.hideCommercialAds,
      filterLowQuality: filterLowQuality ?? this.filterLowQuality,
      minDurationSeconds: minDurationSeconds ?? this.minDurationSeconds,
      minViewCount: minViewCount ?? this.minViewCount,
      filterCommentAds: filterCommentAds ?? this.filterCommentAds,
      blockedUpMids: blockedUpMids ?? this.blockedUpMids,
      blockedUpNames: blockedUpNames ?? this.blockedUpNames,
      blockedKeywords: blockedKeywords ?? this.blockedKeywords,
      blockedBvids: blockedBvids ?? this.blockedBvids,
      filteredCardCount: filteredCardCount ?? this.filteredCardCount,
      filteredCommentCount: filteredCommentCount ?? this.filteredCommentCount,
      recentRecords: recentRecords ?? this.recentRecords,
      subscriptions: subscriptions ?? this.subscriptions,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'hideCommercialAds': hideCommercialAds,
        'filterLowQuality': filterLowQuality,
        'minDurationSeconds': minDurationSeconds,
        'minViewCount': minViewCount,
        'filterCommentAds': filterCommentAds,
        'blockedUpMids': blockedUpMids,
        'blockedUpNames': <String, String>{
          for (final e in blockedUpNames.entries) '${e.key}': e.value,
        },
        'blockedKeywords': blockedKeywords,
        'blockedBvids': blockedBvids,
        'filteredCardCount': filteredCardCount,
        'filteredCommentCount': filteredCommentCount,
        'recentRecords': recentRecords.map((r) => r.toJson()).toList(),
        'subscriptions': subscriptions.map((s) => s.toJson()).toList(),
      };

  factory ContentFilterRuleSet.fromJson(Map<String, dynamic> json) {
    final upNames = <int, String>{};
    final rawNames = json['blockedUpNames'];
    if (rawNames is Map) {
      for (final entry in rawNames.entries) {
        final mid = int.tryParse(entry.key.toString());
        if (mid != null && mid > 0) {
          upNames[mid] = entry.value.toString();
        }
      }
    }
    final rawRecords = json['recentRecords'] as List<dynamic>? ?? const [];
    final rawSubscriptions =
        json['subscriptions'] as List<dynamic>? ?? const [];
    return ContentFilterRuleSet(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      hideCommercialAds: json['hideCommercialAds'] is bool
          ? json['hideCommercialAds'] as bool
          : true,
      filterLowQuality: json['filterLowQuality'] is bool
          ? json['filterLowQuality'] as bool
          : false,
      minDurationSeconds:
          ((json['minDurationSeconds'] as num?)?.toInt() ?? 15).clamp(0, 600),
      minViewCount:
          ((json['minViewCount'] as num?)?.toInt() ?? 500).clamp(0, 1000000),
      filterCommentAds: json['filterCommentAds'] is bool
          ? json['filterCommentAds'] as bool
          : true,
      blockedUpMids: (json['blockedUpMids'] as List<dynamic>? ?? const [])
          .map((e) => (e as num?)?.toInt() ?? 0)
          .where((e) => e > 0)
          .toList(growable: false),
      blockedUpNames: upNames,
      blockedKeywords: (json['blockedKeywords'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      blockedBvids: (json['blockedBvids'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      filteredCardCount:
          ((json['filteredCardCount'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      filteredCommentCount:
          ((json['filteredCommentCount'] as num?)?.toInt() ?? 0)
              .clamp(0, 1 << 30),
      recentRecords: rawRecords
          .whereType<Map<String, dynamic>>()
          .map(OmniFilterRecord.fromJson)
          .where((r) => r.id.isNotEmpty)
          .take(30)
          .toList(growable: false),
      subscriptions: rawSubscriptions
          .whereType<Map<String, dynamic>>()
          .map(OmniFilterSubscription.fromJson)
          .where((s) => s.id.isNotEmpty && s.url.isNotEmpty)
          .toList(growable: false),
    );
  }
}

/// High-performance content filter & ad-blocker engine with precompiled
/// RegExp cache, session deduplication, undo stack, and JSON import/export.
class ContentFilterEngine extends ChangeNotifier {
  static const String _storageKey = 'app_content_filter_rules_v1';
  static const int _maxCountedSessionIds = 500;
  static const List<String> _commercialAdTagKeywords = <String>[
    '广告',
    '推广',
    '商业推广',
    '赞助',
    '恰饭',
    '领券',
    '百亿补贴',
    '限时秒杀',
    '拼多多',
  ];
  static const List<String> _commercialAdTitleKeywords = <String>[
    '【广告】',
    '[广告]',
    '【推广】',
    '[推广]',
    '【恰饭】',
    '[恰饭]',
    '领券',
    '百亿补贴',
    '限时秒杀',
    '拼多多',
  ];
  static const List<String> _commentSpamKeywords = <String>[
    '领券下单',
    '点击下方链接',
    '转发抽奖',
    '白菜价',
    '扫码领',
  ];

  final KeyValueStorage storage;
  final OmniFilterSubscriptionFetcher _subscriptionFetcher;
  final DateTime Function() _clock;
  ContentFilterRuleSet _rules = const ContentFilterRuleSet();
  final List<_CompiledRule> _compiledKeywords = <_CompiledRule>[];
  final Set<int> _effectiveBlockedUpMids = <int>{};
  final Set<String> _effectiveBlockedBvids = <String>{};
  final Set<String> _refreshingSubscriptionIds = <String>{};
  final Set<String> _countedSessionIds = <String>{};
  Timer? _statsPersistTimer;
  bool _disposed = false;

  ContentFilterEngine({
    required this.storage,
    OmniFilterSubscriptionFetcher? subscriptionFetcher,
    DateTime Function()? clock,
  })  : _subscriptionFetcher =
            subscriptionFetcher ?? defaultFilterSubscriptionFetcher,
        _clock = clock ?? DateTime.now;

  ContentFilterRuleSet get rules => _rules;
  int get totalFilteredCount =>
      _rules.filteredCardCount + _rules.filteredCommentCount;
  bool isSubscriptionRefreshing(String id) =>
      _refreshingSubscriptionIds.contains(id);
  bool get isAnySubscriptionRefreshing => _refreshingSubscriptionIds.isNotEmpty;
  int get effectiveSubscribedRuleCount => _rules.subscriptions
      .where((s) => s.enabled)
      .fold(0, (acc, s) => acc + s.ruleCount);

  Future<void> init() async {
    final raw = await storage.readString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _rules = ContentFilterRuleSet.fromJson(decoded);
        }
      } catch (_) {}
    }
    _rebuildCompiledRules();
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    await storage.writeString(_storageKey, jsonEncode(_rules.toJson()));
  }

  void _scheduleStatsPersist() {
    _statsPersistTimer?.cancel();
    _statsPersistTimer = Timer(const Duration(milliseconds: 800), () {
      if (!_disposed) {
        unawaited(_persist());
      }
    });
  }

  void _rebuildCompiledRules() {
    _compiledKeywords.clear();
    _effectiveBlockedUpMids
      ..clear()
      ..addAll(_rules.blockedUpMids);
    _effectiveBlockedBvids
      ..clear()
      ..addAll(_rules.blockedBvids);

    final rawKeywords = <String>{..._rules.blockedKeywords};
    for (final sub in _rules.subscriptions) {
      if (!sub.enabled) continue;
      _effectiveBlockedUpMids.addAll(sub.blockedUpMids);
      _effectiveBlockedBvids.addAll(sub.blockedBvids);
      rawKeywords.addAll(sub.keywords);
    }

    for (final raw in rawKeywords) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('/') && trimmed.length >= 3) {
        final lastSlash = trimmed.lastIndexOf('/');
        if (lastSlash > 0) {
          final pattern = trimmed.substring(1, lastSlash);
          final flags = trimmed.substring(lastSlash + 1);
          if (pattern.length <= OmniFilterRuleParser.maxRuleLength) {
            try {
              final regex = RegExp(
                pattern,
                caseSensitive: !flags.contains('i'),
              );
              _compiledKeywords.add(_CompiledRule.regex(regex));
              continue;
            } catch (_) {
              // Invalid regex safely falls back to case-insensitive substring.
            }
          }
        }
      }
      _compiledKeywords.add(_CompiledRule.plain(trimmed.toLowerCase()));
    }
  }

  bool _matchesUserKeyword(String text) {
    if (_compiledKeywords.isEmpty || text.isEmpty) return false;
    final lower = text.toLowerCase();
    for (final rule in _compiledKeywords) {
      if (rule.matches(text, lower)) return true;
    }
    return false;
  }

  bool shouldHideVideo(OmniVideoItem item) {
    if (!_rules.enabled) return false;
    if (item.bvid.isNotEmpty && _effectiveBlockedBvids.contains(item.bvid)) {
      return true;
    }
    if (item.authorMid > 0 &&
        _effectiveBlockedUpMids.contains(item.authorMid)) {
      return true;
    }
    if (_rules.hideCommercialAds) {
      final tagLower = item.tagText.toLowerCase();
      final titleLower = item.title.toLowerCase();
      for (final kw in _commercialAdTagKeywords) {
        if (tagLower.contains(kw)) {
          return true;
        }
      }
      for (final kw in _commercialAdTitleKeywords) {
        if (titleLower.contains(kw)) {
          return true;
        }
      }
    }
    if (_rules.filterLowQuality) {
      if (item.durationSeconds > 0 &&
          item.durationSeconds < _rules.minDurationSeconds) {
        return true;
      }
      if (item.viewCount > 0 && item.viewCount < _rules.minViewCount) {
        return true;
      }
    }
    if (_matchesUserKeyword('${item.title} ${item.authorName} ${item.tagText}')) {
      return true;
    }
    return false;
  }

  List<OmniVideoItem> filterVideos(List<OmniVideoItem> items) {
    if (!_rules.enabled || items.isEmpty) return items;
    final out = <OmniVideoItem>[];
    var newlyCounted = 0;
    for (final item in items) {
      if (shouldHideVideo(item)) {
        final key = 'v:${item.bvid.isNotEmpty ? item.bvid : item.title}';
        if (_countedSessionIds.add(key)) {
          newlyCounted++;
          if (_countedSessionIds.length > _maxCountedSessionIds) {
            _countedSessionIds.remove(_countedSessionIds.first);
          }
        }
      } else {
        out.add(item);
      }
    }
    if (newlyCounted > 0) {
      _rules = _rules.copyWith(
        filteredCardCount: _rules.filteredCardCount + newlyCounted,
      );
      _scheduleStatsPersist();
    }
    return out;
  }

  bool shouldHideComment(OmniCommentItem comment) {
    if (!_rules.enabled) return false;
    if (comment.authorMid > 0 &&
        _effectiveBlockedUpMids.contains(comment.authorMid)) {
      return true;
    }
    if (_rules.filterCommentAds) {
      final msgLower = comment.message.toLowerCase();
      for (final kw in _commentSpamKeywords) {
        if (msgLower.contains(kw)) return true;
      }
    }
    if (_matchesUserKeyword('${comment.message} ${comment.authorName}')) {
      return true;
    }
    return false;
  }

  List<OmniCommentItem> filterComments(List<OmniCommentItem> comments) {
    if (!_rules.enabled || comments.isEmpty) return comments;
    final out = <OmniCommentItem>[];
    var newlyCounted = 0;
    for (final c in comments) {
      if (shouldHideComment(c)) {
        final key = 'c:${c.rpid}';
        if (_countedSessionIds.add(key)) {
          newlyCounted++;
          if (_countedSessionIds.length > _maxCountedSessionIds) {
            _countedSessionIds.remove(_countedSessionIds.first);
          }
        }
      } else {
        out.add(c);
      }
    }
    if (newlyCounted > 0) {
      _rules = _rules.copyWith(
        filteredCommentCount: _rules.filteredCommentCount + newlyCounted,
      );
      _scheduleStatsPersist();
    }
    return out;
  }

  String _makeRecordId(String prefix, String val) =>
      '$prefix:$val:${DateTime.now().microsecondsSinceEpoch}';

  void _prependRecord(OmniFilterRecord record) {
    final nextRecords = <OmniFilterRecord>[
      record,
      ..._rules.recentRecords,
    ].take(30).toList(growable: false);
    _rules = _rules.copyWith(recentRecords: nextRecords);
  }

  Future<String> blockUp(
    int mid, {
    String name = '',
    String sourceTitle = '',
  }) async {
    if (mid <= 0) return '';
    final nextMids = <int>{..._rules.blockedUpMids, mid}.toList(growable: false);
    final nextNames = <int, String>{..._rules.blockedUpNames};
    if (name.trim().isNotEmpty) {
      nextNames[mid] = name.trim();
    }
    final recId = _makeRecordId('up', '$mid');
    _rules = _rules.copyWith(
      blockedUpMids: nextMids,
      blockedUpNames: nextNames,
    );
    _rebuildCompiledRules();
    _prependRecord(
      OmniFilterRecord(
        id: recId,
        title: sourceTitle.isNotEmpty ? sourceTitle : 'UP 主 $name ($mid)',
        reason: '屏蔽 UP 主: ${name.isNotEmpty ? name : mid}',
        kind: 'up',
        value: '$mid',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _safeNotify();
    await _persist();
    return recId;
  }

  Future<void> unblockUp(int mid) async {
    final nextMids =
        _rules.blockedUpMids.where((m) => m != mid).toList(growable: false);
    final nextNames = <int, String>{..._rules.blockedUpNames}..remove(mid);
    _rules = _rules.copyWith(
      blockedUpMids: nextMids,
      blockedUpNames: nextNames,
    );
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
  }

  Future<String> addKeyword(
    String keyword, {
    String sourceTitle = '',
  }) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return '';
    final nextKeywords = <String>{..._rules.blockedKeywords, trimmed}
        .toList(growable: false);
    final recId = _makeRecordId('kw', trimmed);
    _rules = _rules.copyWith(blockedKeywords: nextKeywords);
    _rebuildCompiledRules();
    _prependRecord(
      OmniFilterRecord(
        id: recId,
        title: sourceTitle.isNotEmpty ? sourceTitle : '关键词规则: $trimmed',
        reason: '命中规则: $trimmed',
        kind: 'keyword',
        value: trimmed,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _safeNotify();
    await _persist();
    return recId;
  }

  Future<void> removeKeyword(String keyword) async {
    final nextKeywords = _rules.blockedKeywords
        .where((k) => k != keyword)
        .toList(growable: false);
    _rules = _rules.copyWith(blockedKeywords: nextKeywords);
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
  }

  Future<String> dismissVideo(OmniVideoItem item) async {
    if (item.bvid.isEmpty) return '';
    final nextBvids =
        <String>{..._rules.blockedBvids, item.bvid}.toList(growable: false);
    final recId = _makeRecordId('bv', item.bvid);
    _rules = _rules.copyWith(blockedBvids: nextBvids);
    _rebuildCompiledRules();
    _prependRecord(
      OmniFilterRecord(
        id: recId,
        title: item.title,
        reason: '不感兴趣 · ${item.authorName}',
        kind: 'bvid',
        value: item.bvid,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _safeNotify();
    await _persist();
    return recId;
  }

  Future<void> undoRecord(String recordId) async {
    final idx = _rules.recentRecords.indexWhere((r) => r.id == recordId);
    if (idx < 0) return;
    final rec = _rules.recentRecords[idx];
    final remainingRecords = _rules.recentRecords
        .where((r) => r.id != recordId)
        .toList(growable: false);
    switch (rec.kind) {
      case 'up':
        final mid = int.tryParse(rec.value);
        if (mid != null) {
          final nextNames = <int, String>{..._rules.blockedUpNames}
            ..remove(mid);
          _rules = _rules.copyWith(
            blockedUpMids: _rules.blockedUpMids
                .where((m) => m != mid)
                .toList(growable: false),
            blockedUpNames: nextNames,
            recentRecords: remainingRecords,
          );
          _rebuildCompiledRules();
        }
      case 'keyword':
        _rules = _rules.copyWith(
          blockedKeywords: _rules.blockedKeywords
              .where((k) => k != rec.value)
              .toList(growable: false),
          recentRecords: remainingRecords,
        );
        _rebuildCompiledRules();
      case 'bvid':
      default:
        _rules = _rules.copyWith(
          blockedBvids: _rules.blockedBvids
              .where((b) => b != rec.value)
              .toList(growable: false),
          recentRecords: remainingRecords,
        );
        _rebuildCompiledRules();
    }
    _safeNotify();
    await _persist();
  }

  Future<void> setEnabled(bool value) async {
    _rules = _rules.copyWith(enabled: value);
    _safeNotify();
    await _persist();
  }

  Future<void> setHideCommercialAds(bool value) async {
    _rules = _rules.copyWith(hideCommercialAds: value);
    _safeNotify();
    await _persist();
  }

  Future<void> setFilterLowQuality(bool value) async {
    _rules = _rules.copyWith(filterLowQuality: value);
    _safeNotify();
    await _persist();
  }

  Future<void> setMinDurationSeconds(int value) async {
    _rules = _rules.copyWith(minDurationSeconds: value.clamp(0, 600));
    _safeNotify();
    await _persist();
  }

  Future<void> setMinViewCount(int value) async {
    _rules = _rules.copyWith(minViewCount: value.clamp(0, 1000000));
    _safeNotify();
    await _persist();
  }

  Future<void> setFilterCommentAds(bool value) async {
    _rules = _rules.copyWith(filterCommentAds: value);
    _safeNotify();
    await _persist();
  }

  String exportJson() =>
      const JsonEncoder.withIndent('  ').convert(_rules.toJson());

  Future<bool> importJson(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;
      _rules = ContentFilterRuleSet.fromJson(decoded);
      _rebuildCompiledRules();
      _safeNotify();
      await _persist();
      return true;
    } catch (_) {
      return false;
    }
  }

  String _defaultNameForUri(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.isNotEmpty) return segments.last;
    return uri.host;
  }

  Future<OmniFilterSubscription?> addSubscription({
    required String url,
    String name = '',
    int autoUpdateHours = 24,
  }) async {
    final uri = OmniFilterRuleParser.validateSubscriptionUrl(url);
    if (uri == null) return null;
    final normalizedUrl = uri.toString();
    final duplicate = _rules.subscriptions.any((s) => s.url == normalizedUrl);
    if (duplicate) return null;

    final resolvedName =
        name.trim().isNotEmpty ? name.trim() : _defaultNameForUri(uri);
    final sub = OmniFilterSubscription(
      id: 'sub_${_clock().microsecondsSinceEpoch}',
      name: resolvedName,
      url: normalizedUrl,
      enabled: true,
      autoUpdateHours: autoUpdateHours.clamp(0, 720),
    );
    _rules = _rules.copyWith(
      subscriptions: <OmniFilterSubscription>[..._rules.subscriptions, sub],
    );
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
    return sub;
  }

  Future<void> removeSubscription(String id) async {
    _refreshingSubscriptionIds.remove(id);
    _rules = _rules.copyWith(
      subscriptions: _rules.subscriptions
          .where((s) => s.id != id)
          .toList(growable: false),
    );
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
  }

  Future<void> setSubscriptionEnabled(String id, bool enabled) async {
    var changed = false;
    final nextSubs = _rules.subscriptions.map((s) {
      if (s.id != id) return s;
      if (s.enabled == enabled) return s;
      changed = true;
      return s.copyWith(enabled: enabled);
    }).toList(growable: false);
    if (!changed) return;
    _rules = _rules.copyWith(subscriptions: nextSubs);
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
  }

  Future<void> setSubscriptionAutoUpdateHours(String id, int hours) async {
    final clamped = hours.clamp(0, 720);
    var changed = false;
    final nextSubs = _rules.subscriptions.map((s) {
      if (s.id != id) return s;
      if (s.autoUpdateHours == clamped) return s;
      changed = true;
      return s.copyWith(autoUpdateHours: clamped);
    }).toList(growable: false);
    if (!changed) return;
    _rules = _rules.copyWith(subscriptions: nextSubs);
    _safeNotify();
    await _persist();
  }

  String _formatFetchError(Object error) {
    if (error is FormatException) return error.message;
    if (error is DioException) {
      final code = error.response?.statusCode;
      if (code != null) return 'HTTP $code';
      return switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          '请求超时',
        DioExceptionType.connectionError => '网络连接失败',
        _ => '网络请求失败',
      };
    }
    return error.toString();
  }

  Future<OmniSubscriptionRefreshOutcome> refreshSubscription(String id) async {
    final initialIdx = _rules.subscriptions.indexWhere((s) => s.id == id);
    if (initialIdx < 0) {
      return OmniSubscriptionRefreshOutcome(
        subscriptionId: id,
        success: false,
        error: '订阅不存在',
      );
    }
    if (_refreshingSubscriptionIds.contains(id)) {
      return OmniSubscriptionRefreshOutcome(
        subscriptionId: id,
        success: false,
        error: '正在更新中',
      );
    }

    final initialSub = _rules.subscriptions[initialIdx];
    final uri = OmniFilterRuleParser.validateSubscriptionUrl(initialSub.url);
    if (uri == null) {
      return OmniSubscriptionRefreshOutcome(
        subscriptionId: id,
        success: false,
        error: '订阅地址无效',
      );
    }

    _refreshingSubscriptionIds.add(id);
    _safeNotify();

    try {
      final res = await _subscriptionFetcher(
        uri,
        etag: initialSub.etag.isEmpty ? null : initialSub.etag,
      );
      if (_disposed) {
        return OmniSubscriptionRefreshOutcome(
          subscriptionId: id,
          success: false,
          error: '引擎已释放',
        );
      }

      final currentIdx = _rules.subscriptions.indexWhere((s) => s.id == id);
      if (currentIdx < 0) {
        return OmniSubscriptionRefreshOutcome(
          subscriptionId: id,
          success: false,
          error: '订阅已删除',
        );
      }
      final currentSub = _rules.subscriptions[currentIdx];
      final nowMs = _clock().millisecondsSinceEpoch;

      if (res.statusCode == 304) {
        final updated = currentSub.copyWith(
          lastUpdatedMs: nowMs,
          lastError: '',
        );
        final nextSubs = List<OmniFilterSubscription>.from(_rules.subscriptions);
        nextSubs[currentIdx] = updated;
        _rules = _rules.copyWith(subscriptions: nextSubs);
        await _persist();
        return OmniSubscriptionRefreshOutcome(
          subscriptionId: id,
          success: true,
          notModified: true,
          ruleCount: updated.ruleCount,
        );
      }

      if (res.statusCode != 200) {
        throw FormatException('HTTP ${res.statusCode}');
      }

      final parsed = OmniFilterRuleParser.parse(res.body);
      final defaultName = _defaultNameForUri(uri);
      final nextName = (parsed.detectedTitle != null &&
              currentSub.name == defaultName)
          ? parsed.detectedTitle!
          : currentSub.name;

      final updated = currentSub.copyWith(
        name: nextName,
        keywords: parsed.keywords,
        blockedUpMids: parsed.blockedUpMids,
        blockedBvids: parsed.blockedBvids,
        lastUpdatedMs: nowMs,
        lastError: '',
        etag: (res.etag ?? '').trim(),
      );
      final nextSubs = List<OmniFilterSubscription>.from(_rules.subscriptions);
      nextSubs[currentIdx] = updated;
      _rules = _rules.copyWith(subscriptions: nextSubs);
      _rebuildCompiledRules();
      await _persist();
      return OmniSubscriptionRefreshOutcome(
        subscriptionId: id,
        success: true,
        ruleCount: updated.ruleCount,
      );
    } catch (e) {
      if (_disposed) {
        return OmniSubscriptionRefreshOutcome(
          subscriptionId: id,
          success: false,
          error: '引擎已释放',
        );
      }
      final msg = _formatFetchError(e);
      final currentIdx = _rules.subscriptions.indexWhere((s) => s.id == id);
      if (currentIdx >= 0) {
        final currentSub = _rules.subscriptions[currentIdx];
        final nextSubs = List<OmniFilterSubscription>.from(_rules.subscriptions);
        nextSubs[currentIdx] = currentSub.copyWith(lastError: msg);
        _rules = _rules.copyWith(subscriptions: nextSubs);
        await _persist();
      }
      return OmniSubscriptionRefreshOutcome(
        subscriptionId: id,
        success: false,
        error: msg,
      );
    } finally {
      _refreshingSubscriptionIds.remove(id);
      _safeNotify();
    }
  }

  Future<List<OmniSubscriptionRefreshOutcome>> refreshAllSubscriptions({
    bool onlyEnabled = true,
  }) async {
    final targetIds = _rules.subscriptions
        .where((s) => !onlyEnabled || s.enabled)
        .map((s) => s.id)
        .toList(growable: false);
    if (targetIds.isEmpty) return const <OmniSubscriptionRefreshOutcome>[];
    return Future.wait(targetIds.map(refreshSubscription));
  }

  Future<List<OmniSubscriptionRefreshOutcome>> refreshDueSubscriptions() async {
    final nowMs = _clock().millisecondsSinceEpoch;
    final dueIds = _rules.subscriptions
        .where((s) => s.isDueForUpdate(nowMs))
        .map((s) => s.id)
        .toList(growable: false);
    if (dueIds.isEmpty) return const <OmniSubscriptionRefreshOutcome>[];
    return Future.wait(dueIds.map(refreshSubscription));
  }

  Future<void> resetDefaults() async {
    _refreshingSubscriptionIds.clear();
    _rules = const ContentFilterRuleSet();
    _countedSessionIds.clear();
    _rebuildCompiledRules();
    _safeNotify();
    await _persist();
  }

  @override
  void dispose() {
    _disposed = true;
    _statsPersistTimer?.cancel();
    super.dispose();
  }
}

class _CompiledRule {
  final RegExp? regex;
  final String? plainLower;

  const _CompiledRule._({this.regex, this.plainLower});

  factory _CompiledRule.regex(RegExp re) => _CompiledRule._(regex: re);
  factory _CompiledRule.plain(String p) => _CompiledRule._(plainLower: p);

  bool matches(String raw, String lower) {
    if (regex != null) return regex!.hasMatch(raw);
    if (plainLower != null) return lower.contains(plainLower!);
    return false;
  }
}
