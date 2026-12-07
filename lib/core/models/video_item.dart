/// Unified immutable video item model shared across all 6 desktop feed pages.
class OmniVideoItem {
  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final String coverUrl;
  final String authorName;
  final String authorFace;
  final int authorMid;
  final int durationSeconds;
  final int viewCount;
  final int danmakuCount;
  final int replyCount;
  final String pubDateText;
  final String tagText;

  const OmniVideoItem({
    required this.bvid,
    this.aid = 0,
    this.cid = 0,
    required this.title,
    required this.coverUrl,
    required this.authorName,
    this.authorFace = '',
    this.authorMid = 0,
    this.durationSeconds = 0,
    this.viewCount = 0,
    this.danmakuCount = 0,
    this.replyCount = 0,
    this.pubDateText = '',
    this.tagText = '',
  });

  /// Normalizes protocol-relative (`//...`) and `http://` cover URLs to HTTPS.
  static String normalizeCoverUrl(String? raw) {
    if (raw == null) return '';
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    if (trimmed.startsWith('http://')) {
      return 'https://${trimmed.substring(7)}';
    }
    return trimmed;
  }

  static final RegExp _htmlTagExp = RegExp(r'<[^>]*>');

  /// Strips HTML highlight tags (e.g. `<em class="keyword">`) and decodes
  /// common entities from Bilibili search results.
  static String stripHtmlTags(String raw) {
    return raw
        .replaceAll(_htmlTagExp, '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .trim();
  }

  /// Formats [seconds] as `MM:SS` or `HH:MM:SS`.
  static String formatDuration(int seconds) {
    if (seconds <= 0) return '00:00';
    final hours = seconds ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Formats large view/danmaku counts in compact Chinese units.
  static String formatCount(int count) {
    if (count < 0) return '0';
    if (count >= 100000000) {
      return '${(count / 100000000).toStringAsFixed(1)}亿';
    }
    if (count >= 10000) {
      return '${(count / 10000).toStringAsFixed(1)}万';
    }
    return '$count';
  }

  /// Formats a Unix timestamp (seconds) into a Bilibili-style publish date.
  static String formatPubDate(Object? rawTimestamp, {DateTime? now}) {
    final seconds = _parseInt(rawTimestamp);
    if (seconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final ref = now ?? DateTime.now();
    final diff = ref.difference(dt);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays == 1) return '昨天';
    if (diff.inDays < 7) return '${diff.inDays}天前';
    if (dt.year == ref.year) return '${dt.month}-${dt.day}';
    return '${dt.year}-${dt.month}-${dt.day}';
  }

  /// Formats a Unix timestamp (seconds) as `yyyy-MM-dd HH:mm:ss`.
  static String formatExactDateTime(int unixSeconds) {
    if (unixSeconds <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000);
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d $hh:$mm:$ss';
  }

  static int _parseInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  static int _parseDurationText(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final parts = raw.trim().split(':');
      if (parts.length == 2) {
        final m = int.tryParse(parts[0]) ?? 0;
        final s = int.tryParse(parts[1]) ?? 0;
        return m * 60 + s;
      }
      if (parts.length == 3) {
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        final s = int.tryParse(parts[2]) ?? 0;
        return h * 3600 + m * 60 + s;
      }
      return int.tryParse(raw.trim()) ?? 0;
    }
    return 0;
  }

  static int _parseStatText(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final s = raw.trim();
      if (s.endsWith('万')) {
        final v = double.tryParse(s.substring(0, s.length - 1)) ?? 0;
        return (v * 10000).round();
      }
      if (s.endsWith('亿')) {
        final v = double.tryParse(s.substring(0, s.length - 1)) ?? 0;
        return (v * 100000000).round();
      }
      return int.tryParse(s) ?? 0;
    }
    return 0;
  }

  /// Parses an entry from `/x/polymer/web-dynamic/v1/feed/all`.
  /// Returns `null` for non-video dynamics.
  static OmniVideoItem? tryFromDynamicJson(Map<String, dynamic> json) {
    final modules = json['modules'];
    if (modules is! Map<String, dynamic>) return null;
    final dynamicMod = modules['module_dynamic'];
    if (dynamicMod is! Map<String, dynamic>) return null;
    final major = dynamicMod['major'];
    if (major is! Map<String, dynamic>) return null;
    if (major['type'] != 'MAJOR_TYPE_ARCHIVE') return null;

    final archive = major['archive'];
    if (archive is! Map<String, dynamic>) return null;

    final author = modules['module_author'];
    final authorMap = author is Map<String, dynamic> ? author : const {};
    final stat = archive['stat'];
    final statMap = stat is Map<String, dynamic> ? stat : const {};

    final bvid = (archive['bvid'] ?? '').toString();
    if (bvid.isEmpty) return null;

    return OmniVideoItem(
      bvid: bvid,
      aid: _parseInt(archive['aid']),
      title: (archive['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(archive['cover']?.toString()),
      authorName: (authorMap['name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(authorMap['face']?.toString()),
      authorMid: _parseInt(authorMap['mid']),
      durationSeconds: _parseDurationText(archive['duration_text']),
      viewCount: _parseStatText(statMap['play']),
      danmakuCount: _parseStatText(statMap['danmaku']),
      pubDateText: (authorMap['pub_time'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/web-interface/wbi/index/top/feed/rcmd`.
  /// Returns `null` for non-UGC entries (`goto != 'av'`).
  static OmniVideoItem? tryFromRecommendJson(Map<String, dynamic> json) {
    if (json['goto'] != 'av') return null;
    final bvid = (json['bvid'] ?? '').toString();
    if (bvid.isEmpty) return null;

    final owner = json['owner'];
    final ownerMap = owner is Map<String, dynamic> ? owner : const {};
    final stat = json['stat'];
    final statMap = stat is Map<String, dynamic> ? stat : const {};

    return OmniVideoItem(
      bvid: bvid,
      aid: _parseInt(json['id']),
      cid: _parseInt(json['cid']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['pic']?.toString()),
      authorName: (ownerMap['name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(ownerMap['face']?.toString()),
      authorMid: _parseInt(ownerMap['mid']),
      durationSeconds: _parseInt(json['duration']),
      viewCount: _parseInt(statMap['view']),
      danmakuCount: _parseInt(statMap['danmaku']),
      replyCount: _parseInt(statMap['reply']),
      pubDateText: formatPubDate(json['pubdate']),
      tagText: (json['rcmd_reason']?['content'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/v2/history/toview/web`.
  factory OmniVideoItem.fromWatchLaterJson(Map<String, dynamic> json) {
    final owner = json['owner'];
    final ownerMap = owner is Map<String, dynamic> ? owner : const {};
    final stat = json['stat'];
    final statMap = stat is Map<String, dynamic> ? stat : const {};

    return OmniVideoItem(
      bvid: (json['bvid'] ?? '').toString(),
      aid: _parseInt(json['aid']),
      cid: _parseInt(json['cid']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['pic']?.toString()),
      authorName: (ownerMap['name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(ownerMap['face']?.toString()),
      authorMid: _parseInt(ownerMap['mid']),
      durationSeconds: _parseInt(json['duration']),
      viewCount: _parseInt(statMap['view']),
      danmakuCount: _parseInt(statMap['danmaku']),
      replyCount: _parseInt(statMap['reply']),
      pubDateText: formatPubDate(json['pubdate']),
      tagText: (json['tname'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/web-interface/history/cursor`.
  /// Returns `null` when `history.business != 'archive'`.
  static OmniVideoItem? tryFromHistoryJson(Map<String, dynamic> json) {
    final history = json['history'];
    final historyMap = history is Map<String, dynamic> ? history : const {};
    if (historyMap['business'] != 'archive') return null;

    final bvid = (historyMap['bvid'] ?? '').toString();
    if (bvid.isEmpty) return null;

    return OmniVideoItem(
      bvid: bvid,
      aid: _parseInt(historyMap['oid']),
      cid: _parseInt(historyMap['cid']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['cover']?.toString()),
      authorName: (json['author_name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(json['author_face']?.toString()),
      authorMid: _parseInt(json['author_mid']),
      durationSeconds: _parseInt(json['duration']),
      pubDateText: formatPubDate(json['view_at']),
      tagText: (json['tag_name'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/v3/fav/resource/list`.
  factory OmniVideoItem.fromFavResourceJson(Map<String, dynamic> json) {
    final upper = json['upper'];
    final upperMap = upper is Map<String, dynamic> ? upper : const {};
    final cntInfo = json['cnt_info'];
    final cntMap = cntInfo is Map<String, dynamic> ? cntInfo : const {};

    return OmniVideoItem(
      bvid: (json['bvid'] ?? '').toString(),
      aid: _parseInt(json['id']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['cover']?.toString()),
      authorName: (upperMap['name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(upperMap['face']?.toString()),
      authorMid: _parseInt(upperMap['mid']),
      durationSeconds: _parseInt(json['duration']),
      viewCount: _parseInt(cntMap['play']),
      danmakuCount: _parseInt(cntMap['danmaku']),
      replyCount: _parseInt(cntMap['reply']),
      pubDateText: formatPubDate(json['pubtime'] ?? json['ctime']),
    );
  }

  /// Parses an entry from `/x/web-interface/wbi/search/type?search_type=video`.
  factory OmniVideoItem.fromSearchVideoJson(Map<String, dynamic> json) {
    return OmniVideoItem(
      bvid: (json['bvid'] ?? '').toString(),
      aid: _parseInt(json['aid']),
      title: stripHtmlTags((json['title'] ?? '').toString()),
      coverUrl: normalizeCoverUrl(json['pic']?.toString()),
      authorName: (json['author'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(json['upic']?.toString()),
      authorMid: _parseInt(json['mid']),
      durationSeconds: _parseDurationText(json['duration']),
      viewCount: _parseInt(json['play']),
      danmakuCount: _parseInt(json['video_review']),
      replyCount: _parseInt(json['review']),
      pubDateText: formatPubDate(json['pubdate']),
      tagText: (json['typename'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/web-interface/archive/related`.
  factory OmniVideoItem.fromRelatedJson(Map<String, dynamic> json) {
    final owner = json['owner'];
    final ownerMap = owner is Map<String, dynamic> ? owner : const {};
    final stat = json['stat'];
    final statMap = stat is Map<String, dynamic> ? stat : const {};

    return OmniVideoItem(
      bvid: (json['bvid'] ?? '').toString(),
      aid: _parseInt(json['aid']),
      cid: _parseInt(json['cid']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['pic']?.toString()),
      authorName: (ownerMap['name'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(ownerMap['face']?.toString()),
      authorMid: _parseInt(ownerMap['mid']),
      durationSeconds: _parseInt(json['duration']),
      viewCount: _parseInt(statMap['view']),
      danmakuCount: _parseInt(statMap['danmaku']),
      replyCount: _parseInt(statMap['reply']),
      pubDateText: formatPubDate(json['pubdate']),
      tagText: (json['tname'] ?? '').toString().trim(),
    );
  }

  /// Parses an entry from `/x/space/wbi/arc/search` (`data.list.vlist`).
  factory OmniVideoItem.fromSpaceArchiveJson(Map<String, dynamic> json) {
    return OmniVideoItem(
      bvid: (json['bvid'] ?? '').toString(),
      aid: _parseInt(json['aid']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: normalizeCoverUrl(json['pic']?.toString()),
      authorName: (json['author'] ?? '').toString().trim(),
      authorFace: normalizeCoverUrl(json['upic']?.toString()),
      authorMid: _parseInt(json['mid']),
      durationSeconds: _parseDurationText(json['length']),
      viewCount: _parseStatText(json['play']),
      danmakuCount: _parseInt(json['video_review']),
      replyCount: _parseInt(json['comment']),
      pubDateText: formatPubDate(json['created']),
    );
  }
}
