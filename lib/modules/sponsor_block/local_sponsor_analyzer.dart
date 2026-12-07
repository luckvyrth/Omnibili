import 'dart:math' as math;

import '../../core/models/video_detail.dart';
import '../../core/models/video_interaction.dart';
import '../../core/plugin_api/danmaku_filter.dart';
import 'sponsor_segment.dart';

/// Built-in zero-config local multi-signal SponsorBlock engine.
///
/// Extracts commercial sponsor / promo / intro / outro windows directly from:
/// 1. UP video chapters (`OmniVideoChapter`)
/// 2. Danmaku pointer clustering (`DanmakuItem`, deduplicated by `midHash`)
/// 3. Hot comment timestamp guides (`OmniCommentItem`)
class LocalSponsorAnalyzer {
  static final RegExp _hmsRegex = RegExp(r'(\d{1,2})[:：](\d{2})[:：](\d{2})');
  static final RegExp _msRegex = RegExp(r'(?<!\d)(\d{1,3})[:：](\d{2})(?!\d)');
  static final RegExp _commaMsRegex =
      RegExp(r'(?<!\d)(\d{1,2}),(\d{2})(?!\d)');
  static final RegExp _zhMsRegex = RegExp(r'(\d{1,3})分(\d{1,2})秒?');
  static final RegExp _cnNumMsRegex = RegExp(
    r'([零〇一二两三四五六七八九十]{1,3})分([零〇一二两三四五六七八九十半]{1,3})秒?',
  );
  static final RegExp _rangeRegex = RegExp(
    r'(\d{1,2}[:：]\d{2}(?:[:：]\d{2})?|\d{1,3}分\d{1,2}秒?)\s*[-~～—–至到]+\s*(\d{1,2}[:：]\d{2}(?:[:：]\d{2})?|\d{1,3}分\d{1,2}秒?)',
  );

  static const List<String> _sponsorKeywords = <String>[
    '恰饭',
    '广告',
    '赞助',
    '商务',
    '推广',
    '带货',
    '金主',
    '种草',
    '好物推荐',
    '福利时间',
    '甲方',
  ];

  static const List<String> _jumpCueKeywords = <String>[
    '空降',
    '跳伞',
    '起飞',
    '指挥部',
    '指挥',
    '课代表',
    '跳过',
    '右滑',
    '向右',
    '进度条',
    '回来',
    '正片',
    '结束',
    '已安全',
    '感谢',
    '指路',
    '莫斯码',
    '摩斯',
    '侠',
    '郎',
    '君',
    '零帧起手',
    ..._sponsorKeywords,
  ];

  static const List<String> _introKeywords = <String>[
    '片头',
    'op',
    '开场白',
    '前情提要',
  ];

  static const List<String> _outroKeywords = <String>[
    '片尾',
    'ed',
    '鸣谢',
    '下期预告',
  ];

  /// Analyzes UP-authored video chapters.
  static List<SponsorSegment> analyzeChapters(
    List<OmniVideoChapter> chapters, {
    double durationSeconds = 0,
  }) {
    if (chapters.isEmpty) return const <SponsorSegment>[];
    final out = <SponsorSegment>[];
    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final start = ch.fromSeconds.toDouble();
      final end = ch.toSeconds.toDouble();
      if (end - start <= 5.0 || end - start > 420.0) continue;
      if (durationSeconds > 0 && end > durationSeconds + 2.0) continue;

      final lower = ch.title.toLowerCase();
      String? category;
      if (_containsAny(lower, _sponsorKeywords)) {
        category = 'sponsor';
      } else if (_containsAny(lower, _introKeywords)) {
        category = 'intro';
      } else if (_containsAny(lower, _outroKeywords)) {
        category = 'outro';
      }
      if (category == null) continue;

      out.add(
        SponsorSegment(
          uuid: 'local_ch_${start.round()}_${end.round()}_$i',
          startSeconds: start,
          endSeconds: end,
          category: category,
          confidence: SponsorConfidence.high,
          source: SponsorSegmentSource.videoChapter,
          sourceDetail: ch.title.isNotEmpty ? ch.title : 'UP章节',
        ),
      );
    }
    return out;
  }

  /// Analyzes danmaku timestamp-pointing clusters deduplicated by `midHash`.
  static List<SponsorSegment> analyzeDanmaku(
    List<DanmakuItem> items, {
    required double durationSeconds,
  }) {
    if (items.isEmpty) return const <SponsorSegment>[];

    final points = <_DanmakuPointer>[];
    final landingTimes = <double>[];

    for (final item in items) {
      final text = item.text.trim();
      if (text.isEmpty) continue;
      final lower = text.toLowerCase();

      // Collect landing confirmation markers ("欢迎回来", "感谢...侠/郎/君/指挥部").
      final isWelcomeBack = lower.contains('欢迎回来') ||
          (lower.contains('感谢') &&
              (lower.contains('侠') ||
                  lower.contains('郎') ||
                  lower.contains('君') ||
                  lower.contains('指挥部') ||
                  lower.contains('课代表') ||
                  lower.contains('指路')));
      if (isWelcomeBack) {
        landingTimes.add(item.timeSeconds);
      }

      if (!_containsAny(lower, _jumpCueKeywords) &&
          !_cnNumMsRegex.hasMatch(text)) {
        continue;
      }

      final target = _extractFirstTimestamp(text);
      if (target == null) continue;
      if (durationSeconds > 0 && target > durationSeconds) continue;

      final start = item.timeSeconds;
      if (start < 0 || target - start <= 5.0 || target - start > 360.0) {
        continue;
      }

      final userKey = item.midHash.trim().isNotEmpty
          ? item.midHash.trim()
          : '${text.hashCode}_${(start / 3).round()}';
      final isExplicitSponsor = _containsAny(lower, _sponsorKeywords);

      points.add(
        _DanmakuPointer(
          start: start,
          end: target,
          userKey: userKey,
          explicitSponsor: isExplicitSponsor,
        ),
      );
    }

    if (points.length < 2) return const <SponsorSegment>[];
    points.sort((a, b) => a.start.compareTo(b.start));

    final used = List<bool>.filled(points.length, false);
    final clusters = <SponsorSegment>[];

    for (var i = 0; i < points.length; i++) {
      if (used[i]) continue;
      final seed = points[i];
      final members = <_DanmakuPointer>[seed];
      final uniqueUsers = <String>{seed.userKey};
      used[i] = true;

      for (var j = i + 1; j < points.length; j++) {
        if (used[j]) continue;
        final cand = points[j];
        if (cand.start - seed.start > 14.0) break;
        if ((cand.end - seed.end).abs() <= 6.0) {
          used[j] = true;
          members.add(cand);
          uniqueUsers.add(cand.userKey);
        }
      }

      final distinctCount = uniqueUsers.length;
      if (distinctCount < 2) continue;

      final avgStart =
          members.fold<double>(0.0, (s, p) => s + p.start) / members.length;
      final avgEnd =
          members.fold<double>(0.0, (s, p) => s + p.end) / members.length;
      if (avgEnd - avgStart <= 5.0 || avgEnd - avgStart > 360.0) continue;

      final hasLandingConfirm =
          landingTimes.any((lt) => (lt - avgEnd).abs() <= 6.0);
      final sponsorVotes = members.where((m) => m.explicitSponsor).length;
      final isHigh = (distinctCount >= 3 && (sponsorVotes >= 1 || distinctCount >= 4)) ||
          (distinctCount >= 2 && hasLandingConfirm);

      clusters.add(
        SponsorSegment(
          uuid: 'local_dm_${avgStart.round()}_${avgEnd.round()}',
          startSeconds: avgStart.roundToDouble(),
          endSeconds: avgEnd.roundToDouble(),
          category:
              (sponsorVotes > 0 || hasLandingConfirm) ? 'sponsor' : 'selfpromo',
          confidence:
              isHigh ? SponsorConfidence.high : SponsorConfidence.medium,
          source: SponsorSegmentSource.danmakuCluster,
          sourceDetail: '$distinctCount人指路',
        ),
      );
    }

    return clusters;
  }

  /// Analyzes top/high-like comments for "课代表" sponsor timestamp lines.
  static List<SponsorSegment> analyzeHotComments(
    List<OmniCommentItem> comments, {
    required double durationSeconds,
  }) {
    if (comments.isEmpty) return const <SponsorSegment>[];
    final results = <SponsorSegment>[];

    for (final c in comments) {
      if (!c.isTop && c.likeCount < 5) continue;
      final lines = c.message.split(RegExp(r'[\r\n]+'));
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        final lower = line.toLowerCase();
        final hasSponsor = _containsAny(lower, _sponsorKeywords);
        final hasIntro = _containsAny(lower, _introKeywords);
        final hasOutro = _containsAny(lower, _outroKeywords);
        final hasCue =
            hasSponsor || hasIntro || hasOutro || _containsAny(lower, _jumpCueKeywords);
        if (!hasCue) continue;

        final rangeMatch = _rangeRegex.firstMatch(line);
        if (rangeMatch == null) continue;
        final start = _parseTimestampToken(rangeMatch.group(1) ?? '');
        final end = _parseTimestampToken(rangeMatch.group(2) ?? '');
        if (start == null || end == null) continue;
        if (end - start <= 5.0 || end - start > 420.0) continue;
        if (durationSeconds > 0 && end > durationSeconds + 2.0) continue;

        final category = hasSponsor
            ? 'sponsor'
            : (hasIntro ? 'intro' : (hasOutro ? 'outro' : 'selfpromo'));
        final highConfidence =
            (hasSponsor || hasIntro || hasOutro) && (c.isTop || c.likeCount >= 20);

        results.add(
          SponsorSegment(
            uuid: 'local_cm_${c.rpid}_${start.round()}_${end.round()}',
            startSeconds: start,
            endSeconds: end,
            category: category,
            confidence: highConfidence
                ? SponsorConfidence.high
                : SponsorConfidence.medium,
            source: SponsorSegmentSource.hotComment,
            sourceDetail: c.isTop ? '置顶热评' : '${c.likeCount}赞',
          ),
        );
      }
    }

    return results;
  }

  /// Merges and deduplicates segments across community + local analyzers.
  ///
  /// Priority: community > videoChapter > danmakuCluster > hotComment.
  static List<SponsorSegment> mergeSegments(List<SponsorSegment> input) {
    if (input.length <= 1) {
      return List<SponsorSegment>.unmodifiable(input);
    }

    final sorted = List<SponsorSegment>.from(input)
      ..sort((a, b) => a.startSeconds.compareTo(b.startSeconds));

    final merged = <SponsorSegment>[];
    for (final cand in sorted) {
      if (cand.endSeconds <= cand.startSeconds) continue;
      var replaced = false;
      for (var i = 0; i < merged.length; i++) {
        final existing = merged[i];
        if (_shouldMerge(existing, cand)) {
          if (_priority(cand) > _priority(existing)) {
            merged[i] = cand;
          }
          replaced = true;
          break;
        }
      }
      if (!replaced) {
        merged.add(cand);
      }
    }

    merged.sort((a, b) => a.startSeconds.compareTo(b.startSeconds));
    return List<SponsorSegment>.unmodifiable(merged);
  }

  static bool _shouldMerge(SponsorSegment a, SponsorSegment b) {
    final overlapStart = math.max(a.startSeconds, b.startSeconds);
    final overlapEnd = math.min(a.endSeconds, b.endSeconds);
    final overlap = overlapEnd - overlapStart;
    if (overlap <= 0) {
      return (a.startSeconds - b.startSeconds).abs() <= 3.0 &&
          (a.endSeconds - b.endSeconds).abs() <= 4.0;
    }
    final minLen = math.min(
      a.endSeconds - a.startSeconds,
      b.endSeconds - b.startSeconds,
    );
    return minLen > 0 && (overlap / minLen) >= 0.45;
  }

  static int _priority(SponsorSegment seg) {
    final sourceRank = switch (seg.source) {
      SponsorSegmentSource.community => 40,
      SponsorSegmentSource.videoChapter => 30,
      SponsorSegmentSource.danmakuCluster => 20,
      SponsorSegmentSource.hotComment => 10,
    };
    final confRank = seg.confidence == SponsorConfidence.high ? 5 : 0;
    return sourceRank + confRank;
  }

  static bool _containsAny(String lowerText, List<String> keywords) {
    for (final kw in keywords) {
      if (lowerText.contains(kw)) return true;
    }
    return false;
  }

  static double? _extractFirstTimestamp(String text) {
    final hms = _hmsRegex.firstMatch(text);
    if (hms != null) {
      return _parseHms(hms);
    }
    final ms = _msRegex.firstMatch(text);
    if (ms != null) {
      return _parseMs(ms);
    }
    final comma = _commaMsRegex.firstMatch(text);
    if (comma != null) {
      return _parseMs(comma);
    }
    final zh = _zhMsRegex.firstMatch(text);
    if (zh != null) {
      return _parseMs(zh);
    }
    final cn = _cnNumMsRegex.firstMatch(text);
    if (cn != null) {
      return _parseChineseMs(cn);
    }
    return null;
  }

  static double? _parseTimestampToken(String token) {
    final trimmed = token.trim();
    final hms = _hmsRegex.firstMatch(trimmed);
    if (hms != null) return _parseHms(hms);
    final ms = _msRegex.firstMatch(trimmed);
    if (ms != null) return _parseMs(ms);
    final zh = _zhMsRegex.firstMatch(trimmed);
    if (zh != null) return _parseMs(zh);
    return null;
  }

  static double? _parseHms(RegExpMatch m) {
    final h = int.tryParse(m.group(1) ?? '');
    final min = int.tryParse(m.group(2) ?? '');
    final sec = int.tryParse(m.group(3) ?? '');
    if (h == null || min == null || sec == null) return null;
    if (min >= 60 || sec >= 60) return null;
    return (h * 3600 + min * 60 + sec).toDouble();
  }

  static double? _parseMs(RegExpMatch m) {
    final min = int.tryParse(m.group(1) ?? '');
    final sec = int.tryParse(m.group(2) ?? '');
    if (min == null || sec == null || sec >= 60) return null;
    return (min * 60 + sec).toDouble();
  }

  static double? _parseChineseMs(RegExpMatch m) {
    final min = _parseChineseNumber(m.group(1) ?? '');
    final secRaw = m.group(2) ?? '';
    final sec = secRaw == '半' ? 30 : _parseChineseNumber(secRaw);
    if (min == null || sec == null || sec >= 60) return null;
    return (min * 60 + sec).toDouble();
  }

  static int? _parseChineseNumber(String s) {
    const digits = <String, int>{
      '零': 0,
      '〇': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    final chars = s.split('');
    if (chars.isEmpty) return null;
    if (chars.length == 1) {
      if (chars[0] == '十') return 10;
      return digits[chars[0]];
    }
    final tenIdx = chars.indexOf('十');
    if (tenIdx >= 0) {
      final tens = tenIdx == 0 ? 1 : digits[chars[0]];
      if (tens == null) return null;
      final ones =
          tenIdx + 1 < chars.length ? digits[chars[tenIdx + 1]] : 0;
      if (ones == null) return null;
      return tens * 10 + ones;
    }
    if (chars[0] == '零' || chars[0] == '〇') {
      return digits[chars[1]];
    }
    // Handles shorthand like "二五" if ever written, or returns null.
    final a = digits[chars[0]];
    final b = digits[chars[1]];
    if (a != null && b != null && chars.length == 2) {
      return a * 10 + b;
    }
    return null;
  }
}

class _DanmakuPointer {
  final double start;
  final double end;
  final String userKey;
  final bool explicitSponsor;

  const _DanmakuPointer({
    required this.start,
    required this.end,
    required this.userKey,
    required this.explicitSponsor,
  });
}
