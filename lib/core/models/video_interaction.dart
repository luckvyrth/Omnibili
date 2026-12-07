import 'dart:math' as math;

import 'video_item.dart';

/// Current user's interaction status on a video (`/x/web-interface/archive/relation`).
class OmniVideoRelation {
  final bool liked;
  final int coinCount;
  final bool favorited;

  const OmniVideoRelation({
    this.liked = false,
    this.coinCount = 0,
    this.favorited = false,
  });

  bool get coined => coinCount > 0;
  bool get isTripled => liked && coined && favorited;

  OmniVideoRelation copyWith({
    bool? liked,
    int? coinCount,
    bool? favorited,
  }) {
    return OmniVideoRelation(
      liked: liked ?? this.liked,
      coinCount: coinCount ?? this.coinCount,
      favorited: favorited ?? this.favorited,
    );
  }

  factory OmniVideoRelation.fromJson(Map<String, dynamic> json) {
    return OmniVideoRelation(
      liked: json['like'] == true,
      coinCount: (json['coin'] as num?)?.toInt() ?? 0,
      favorited: json['favorite'] == true,
    );
  }
}

/// Result returned by `/x/web-interface/archive/like/triple`.
class OmniTripleResult {
  final bool liked;
  final bool coined;
  final bool favorited;
  final int coinMultiply;

  const OmniTripleResult({
    required this.liked,
    required this.coined,
    required this.favorited,
    this.coinMultiply = 2,
  });

  factory OmniTripleResult.fromJson(Map<String, dynamic> json) {
    return OmniTripleResult(
      liked: json['like'] == true,
      coined: json['coin'] == true,
      favorited: json['fav'] == true,
      coinMultiply: (json['multiply'] as num?)?.toInt() ?? 2,
    );
  }
}

/// Sort mode for Bilibili video comment feeds.
enum CommentSortMode {
  hot,
  latest,
}

/// Inline Bilibili emote metadata attached to a comment or emote package.
class OmniCommentEmote {
  final String text;
  final String url;
  final int size;

  const OmniCommentEmote({
    required this.text,
    required this.url,
    this.size = 1,
  });

  factory OmniCommentEmote.fromJson(Map<String, dynamic> json) {
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return OmniCommentEmote(
      text: (json['text'] ?? '').toString().trim(),
      url: OmniVideoItem.normalizeCoverUrl(json['url']?.toString()),
      size: (meta['size'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Emote package tab returned by `/x/emote/user/panel/web`.
class OmniEmotePackage {
  final int id;
  final String text;
  final String url;
  final List<OmniCommentEmote> emotes;

  const OmniEmotePackage({
    required this.id,
    required this.text,
    required this.url,
    required this.emotes,
  });

  factory OmniEmotePackage.fromJson(Map<String, dynamic> json) {
    final rawEmotes = json['emote'] as List<dynamic>? ?? const [];
    return OmniEmotePackage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      text: (json['text'] ?? '').toString().trim(),
      url: OmniVideoItem.normalizeCoverUrl(json['url']?.toString()),
      emotes: rawEmotes
          .whereType<Map<String, dynamic>>()
          .map(OmniCommentEmote.fromJson)
          .where((e) => e.text.isNotEmpty && e.url.isNotEmpty)
          .toList(growable: false),
    );
  }
}

/// Image attachment attached to a Bilibili comment.
class OmniCommentPicture {
  final String imgSrc;
  final int width;
  final int height;

  const OmniCommentPicture({
    required this.imgSrc,
    this.width = 0,
    this.height = 0,
  });

  factory OmniCommentPicture.fromJson(Map<String, dynamic> json) {
    return OmniCommentPicture(
      imgSrc: OmniVideoItem.normalizeCoverUrl(
        (json['img_src'] ?? json['image_url'])?.toString(),
      ),
      width: (json['img_width'] ?? json['image_width'] as num?)?.toInt() ?? 0,
      height: (json['img_height'] ?? json['image_height'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toUploadJson() => <String, Object?>{
        'img_src': imgSrc,
        'img_width': width,
        'img_height': height,
        'img_size': 0,
      };
}

/// Single Bilibili video comment or sub-reply item.
class OmniCommentItem {
  final int rpid;
  final int oid;
  final int root;
  final int parent;
  final int dialog;
  final String authorName;
  final int authorMid;
  final String authorFace;
  final int authorLevel;
  final String message;
  final int likeCount;
  final bool isLiked;
  final int replyCount;
  final String timeDesc;
  final String location;
  final bool isTop;
  final List<OmniCommentItem> previewReplies;
  final Map<String, OmniCommentEmote> emotes;
  final List<OmniCommentPicture> pictures;
  final Map<String, int> atNameToMid;

  const OmniCommentItem({
    required this.rpid,
    required this.oid,
    this.root = 0,
    this.parent = 0,
    this.dialog = 0,
    required this.authorName,
    this.authorMid = 0,
    this.authorFace = '',
    this.authorLevel = 0,
    required this.message,
    this.likeCount = 0,
    this.isLiked = false,
    this.replyCount = 0,
    this.timeDesc = '',
    this.location = '',
    this.isTop = false,
    this.previewReplies = const <OmniCommentItem>[],
    this.emotes = const <String, OmniCommentEmote>{},
    this.pictures = const <OmniCommentPicture>[],
    this.atNameToMid = const <String, int>{},
  });

  OmniCommentItem copyWith({
    int? likeCount,
    bool? isLiked,
    int? replyCount,
    List<OmniCommentItem>? previewReplies,
    Map<String, OmniCommentEmote>? emotes,
    List<OmniCommentPicture>? pictures,
    Map<String, int>? atNameToMid,
  }) {
    return OmniCommentItem(
      rpid: rpid,
      oid: oid,
      root: root,
      parent: parent,
      dialog: dialog,
      authorName: authorName,
      authorMid: authorMid,
      authorFace: authorFace,
      authorLevel: authorLevel,
      message: message,
      likeCount: likeCount ?? this.likeCount,
      isLiked: isLiked ?? this.isLiked,
      replyCount: replyCount ?? this.replyCount,
      timeDesc: timeDesc,
      location: location,
      isTop: isTop,
      previewReplies: previewReplies ?? this.previewReplies,
      emotes: emotes ?? this.emotes,
      pictures: pictures ?? this.pictures,
      atNameToMid: atNameToMid ?? this.atNameToMid,
    );
  }

  /// Formats comment timestamp:
  /// - `< 1 minute`: `X秒前`
  /// - `1 minute .. < 1 hour`: `X分钟前`
  /// - `1 hour .. < 1 day`: `X小时前`
  /// - `1 day .. 7 days`: `X天前`
  /// - `> 7 days`: `MM-DD` (same year) or `YYYY-MM-DD` (cross-year)
  static String formatCommentTime({
    required int ctimeSeconds,
    String rawTimeDesc = '',
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    String formatDate(DateTime dt) => dt.year == current.year
        ? '${two(dt.month)}-${two(dt.day)}'
        : '${dt.year}-${two(dt.month)}-${two(dt.day)}';

    if (ctimeSeconds > 0) {
      final dt = DateTime.fromMillisecondsSinceEpoch(ctimeSeconds * 1000);
      final diff = current.difference(dt);
      if (diff.isNegative || diff.inSeconds < 60) {
        return '${math.max(1, diff.inSeconds)}秒前';
      }
      if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
      if (diff.inHours < 24) return '${diff.inHours}小时前';
      if (diff.inDays <= 7) return '${diff.inDays}天前';
      return formatDate(dt);
    }

    final trimmed = rawTimeDesc.trim().replaceFirst(RegExp(r'发布$'), '').trim();
    if (trimmed.isEmpty) return '';

    final daysMatch = RegExp(r'^(\d+)\s*天前').firstMatch(trimmed);
    if (daysMatch != null) {
      final days = int.tryParse(daysMatch.group(1) ?? '');
      if (days != null && days > 7) {
        final dt = current.subtract(Duration(days: days));
        return formatDate(dt);
      }
    }

    final currentYearPrefix = '${current.year}-';
    if (trimmed.startsWith(currentYearPrefix)) {
      return trimmed.substring(currentYearPrefix.length);
    }

    return trimmed;
  }

  factory OmniCommentItem.fromJson(
    Map<String, dynamic> json, {
    bool isTop = false,
  }) {
    final member = json['member'] as Map<String, dynamic>? ?? const {};
    final levelInfo = member['level_info'] as Map<String, dynamic>? ?? const {};
    final content = json['content'] as Map<String, dynamic>? ?? const {};
    final replyControl =
        json['reply_control'] as Map<String, dynamic>? ?? const {};
    final rawReplies = json['replies'] as List<dynamic>? ?? const [];

    final rawTimeDesc = (replyControl['time_desc'] ?? '').toString().trim();
    final ctime = (json['ctime'] as num?)?.toInt() ?? 0;
    final rawLocation = (replyControl['location'] ?? '').toString().trim();
    final cleanedLocation = rawLocation.startsWith('IP属地：')
        ? rawLocation.substring('IP属地：'.length).trim()
        : rawLocation;

    final rawEmotes = content['emote'];
    final emotesMap = <String, OmniCommentEmote>{};
    if (rawEmotes is Map<String, dynamic>) {
      for (final entry in rawEmotes.entries) {
        if (entry.value is Map<String, dynamic>) {
          final parsed =
              OmniCommentEmote.fromJson(entry.value as Map<String, dynamic>);
          if (parsed.url.isNotEmpty) {
            emotesMap[entry.key] = parsed;
          }
        }
      }
    }

    final rawPics = content['pictures'] as List<dynamic>? ?? const [];
    final picsList = rawPics
        .whereType<Map<String, dynamic>>()
        .map(OmniCommentPicture.fromJson)
        .where((p) => p.imgSrc.isNotEmpty)
        .toList(growable: false);

    final rawAtMap = content['at_name_to_mid'];
    final atMap = <String, int>{};
    if (rawAtMap is Map<String, dynamic>) {
      for (final entry in rawAtMap.entries) {
        final v = entry.value;
        final mid = v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0;
        if (mid > 0) {
          atMap[entry.key] = mid;
        }
      }
    }

    return OmniCommentItem(
      rpid: (json['rpid'] as num?)?.toInt() ?? 0,
      oid: (json['oid'] as num?)?.toInt() ?? 0,
      root: (json['root'] as num?)?.toInt() ?? 0,
      parent: (json['parent'] as num?)?.toInt() ?? 0,
      dialog: (json['dialog'] as num?)?.toInt() ?? 0,
      authorName: (member['uname'] ?? '匿名用户').toString().trim(),
      authorMid: int.tryParse((member['mid'] ?? '').toString()) ?? 0,
      authorFace: OmniVideoItem.normalizeCoverUrl(member['avatar']?.toString()),
      authorLevel: (levelInfo['current_level'] as num?)?.toInt() ?? 0,
      message: (content['message'] ?? '').toString().trim(),
      likeCount: (json['like'] as num?)?.toInt() ?? 0,
      isLiked: (json['action'] as num?)?.toInt() == 1,
      replyCount: (json['rcount'] as num?)?.toInt() ?? 0,
      timeDesc: formatCommentTime(
        ctimeSeconds: ctime,
        rawTimeDesc: rawTimeDesc,
      ),
      location: cleanedLocation,
      isTop: isTop,
      previewReplies: rawReplies
          .whereType<Map<String, dynamic>>()
          .map(OmniCommentItem.fromJson)
          .where((e) => e.rpid > 0 || e.message.isNotEmpty)
          .toList(growable: false),
      emotes: emotesMap,
      pictures: picsList,
      atNameToMid: atMap,
    );
  }
}

/// Paginated response from `/x/v2/reply/wbi/main`.
class OmniCommentPage {
  final List<OmniCommentItem> items;
  final int totalCount;
  final String nextOffset;
  final bool hasMore;

  const OmniCommentPage({
    required this.items,
    required this.totalCount,
    this.nextOffset = '',
    this.hasMore = false,
  });
}
