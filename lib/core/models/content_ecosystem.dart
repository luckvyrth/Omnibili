import 'video_item.dart';

int _parseInt(Object? raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

double _parseDouble(Object? raw, {double fallback = 0.0}) {
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim()) ?? fallback;
  return fallback;
}

/// Weekly must-watch series metadata (`/x/web-interface/popular/series/list`).
class OmniWeeklySeriesItem {
  final int number;
  final String subject;
  final String name;
  final int status;

  const OmniWeeklySeriesItem({
    required this.number,
    required this.subject,
    required this.name,
    this.status = 0,
  });

  factory OmniWeeklySeriesItem.fromJson(Map<String, dynamic> json) {
    return OmniWeeklySeriesItem(
      number: _parseInt(json['number']),
      subject: (json['subject'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      status: _parseInt(json['status']),
    );
  }
}

/// Video search sort order.
enum OmniSearchOrder {
  totalrank('totalrank', '综合排序'),
  click('click', '最多播放'),
  pubdate('pubdate', '最新发布'),
  dm('dm', '最多弹幕'),
  stow('stow', '最多收藏');

  final String paramValue;
  final String label;
  const OmniSearchOrder(this.paramValue, this.label);
}

/// Video search duration filter.
enum OmniSearchDuration {
  all(0, '全部时长'),
  under10(1, '10分钟以下'),
  min10to30(2, '10-30分钟'),
  min30to60(3, '30-60分钟'),
  over60(4, '60分钟以上');

  final int paramValue;
  final String label;
  const OmniSearchDuration(this.paramValue, this.label);
}

/// Hot search keyword entry.
class OmniHotSearchWord {
  final String keyword;
  final String showName;
  final String iconUrl;
  final int position;
  final bool isHot;

  const OmniHotSearchWord({
    required this.keyword,
    required this.showName,
    this.iconUrl = '',
    this.position = 0,
    this.isHot = false,
  });

  factory OmniHotSearchWord.fromJson(Map<String, dynamic> json) {
    final kw = (json['keyword'] ?? json['show_name'] ?? '').toString().trim();
    final show = (json['show_name'] ?? kw).toString().trim();
    final icon = OmniVideoItem.normalizeCoverUrl(json['icon']?.toString());
    final wordType = _parseInt(json['word_type']);
    return OmniHotSearchWord(
      keyword: kw,
      showName: show,
      iconUrl: icon,
      position: _parseInt(json['pos'] ?? json['position']),
      isHot: wordType == 4 || wordType == 5 || icon.isNotEmpty,
    );
  }
}

/// PGC / Bangumi search result item.
class OmniSearchPgcItem {
  final int seasonId;
  final int mediaId;
  final String title;
  final String coverUrl;
  final String seasonTypeName;
  final String styles;
  final double score;
  final String indexShow;
  final String badge;

  const OmniSearchPgcItem({
    required this.seasonId,
    this.mediaId = 0,
    required this.title,
    this.coverUrl = '',
    this.seasonTypeName = '',
    this.styles = '',
    this.score = 0.0,
    this.indexShow = '',
    this.badge = '',
  });

  factory OmniSearchPgcItem.fromJson(Map<String, dynamic> json) {
    final mediaScore = json['media_score'];
    final score = mediaScore is Map<String, dynamic>
        ? _parseDouble(mediaScore['score'])
        : _parseDouble(json['score']);
    return OmniSearchPgcItem(
      seasonId: _parseInt(json['season_id']),
      mediaId: _parseInt(json['media_id']),
      title: OmniVideoItem.stripHtmlTags((json['title'] ?? '').toString()),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      seasonTypeName: (json['season_type_name'] ?? '').toString().trim(),
      styles: (json['styles'] ?? '').toString().trim(),
      score: score,
      indexShow: (json['index_show'] ?? '').toString().trim(),
      badge: (json['badge'] ?? '').toString().trim(),
    );
  }
}

/// Live room search result item.
class OmniSearchLiveItem {
  final int roomId;
  final int uid;
  final String title;
  final String uname;
  final String coverUrl;
  final String faceUrl;
  final int online;
  final String areaName;
  final bool isLive;

  const OmniSearchLiveItem({
    required this.roomId,
    this.uid = 0,
    required this.title,
    this.uname = '',
    this.coverUrl = '',
    this.faceUrl = '',
    this.online = 0,
    this.areaName = '',
    this.isLive = true,
  });

  factory OmniSearchLiveItem.fromJson(Map<String, dynamic> json) {
    return OmniSearchLiveItem(
      roomId: _parseInt(json['roomid'] ?? json['room_id']),
      uid: _parseInt(json['uid']),
      title: OmniVideoItem.stripHtmlTags((json['title'] ?? '').toString()),
      uname: OmniVideoItem.stripHtmlTags((json['uname'] ?? '').toString()),
      coverUrl: OmniVideoItem.normalizeCoverUrl(
        (json['user_cover'] ?? json['cover'])?.toString(),
      ),
      faceUrl: OmniVideoItem.normalizeCoverUrl(json['uface']?.toString()),
      online: _parseInt(json['online']),
      areaName: (json['cate_name'] ?? json['area_v2_name'] ?? '')
          .toString()
          .trim(),
      isLive: _parseInt(json['live_status'], fallback: 1) == 1,
    );
  }
}

/// Article / Column search result item.
class OmniSearchArticleItem {
  final int id;
  final String title;
  final String desc;
  final String authorName;
  final int mid;
  final List<String> imageUrls;
  final int viewCount;
  final int likeCount;
  final String categoryName;

  const OmniSearchArticleItem({
    required this.id,
    required this.title,
    this.desc = '',
    this.authorName = '',
    this.mid = 0,
    this.imageUrls = const <String>[],
    this.viewCount = 0,
    this.likeCount = 0,
    this.categoryName = '',
  });

  factory OmniSearchArticleItem.fromJson(Map<String, dynamic> json) {
    final rawImages = json['image_urls'] as List<dynamic>? ?? const [];
    final images = rawImages
        .map((e) => OmniVideoItem.normalizeCoverUrl(e?.toString()))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return OmniSearchArticleItem(
      id: _parseInt(json['id']),
      title: OmniVideoItem.stripHtmlTags((json['title'] ?? '').toString()),
      desc: OmniVideoItem.stripHtmlTags((json['desc'] ?? '').toString()),
      authorName: (json['author'] ?? '').toString().trim(),
      mid: _parseInt(json['mid']),
      imageUrls: images,
      viewCount: _parseInt(json['view']),
      likeCount: _parseInt(json['like']),
      categoryName: (json['category_name'] ?? '').toString().trim(),
    );
  }
}

/// Rich dynamic feed card type.
enum OmniDynamicType {
  video,
  draw,
  word,
  forward,
  article,
  live,
  unknown,
}

/// Rich dynamic item parsed from `/x/polymer/web-dynamic/v1/feed/all` or `/detail`.
class OmniDynamicItem {
  final String id;
  final OmniDynamicType type;
  final String commentIdStr;
  final int commentType;
  final int authorMid;
  final String authorName;
  final String authorFace;
  final String pubTimeText;
  final String text;
  final List<String> imageUrls;
  final OmniVideoItem? videoItem;
  final OmniDynamicItem? origDynamic;
  final String articleTitle;
  final int articleId;
  final String voteTitle;
  final List<String> voteOptions;
  final int likeCount;
  final int commentCount;
  final int forwardCount;
  final bool isLiked;

  const OmniDynamicItem({
    required this.id,
    required this.type,
    this.commentIdStr = '',
    this.commentType = 17,
    this.authorMid = 0,
    this.authorName = '',
    this.authorFace = '',
    this.pubTimeText = '',
    this.text = '',
    this.imageUrls = const <String>[],
    this.videoItem,
    this.origDynamic,
    this.articleTitle = '',
    this.articleId = 0,
    this.voteTitle = '',
    this.voteOptions = const <String>[],
    this.likeCount = 0,
    this.commentCount = 0,
    this.forwardCount = 0,
    this.isLiked = false,
  });

  OmniDynamicItem copyWith({
    bool? isLiked,
    int? likeCount,
  }) {
    return OmniDynamicItem(
      id: id,
      type: type,
      commentIdStr: commentIdStr,
      commentType: commentType,
      authorMid: authorMid,
      authorName: authorName,
      authorFace: authorFace,
      pubTimeText: pubTimeText,
      text: text,
      imageUrls: imageUrls,
      videoItem: videoItem,
      origDynamic: origDynamic,
      articleTitle: articleTitle,
      articleId: articleId,
      voteTitle: voteTitle,
      voteOptions: voteOptions,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount,
      forwardCount: forwardCount,
      isLiked: isLiked ?? this.isLiked,
    );
  }

  factory OmniDynamicItem.fromWebJson(
    Map<String, dynamic> json, {
    int depth = 0,
  }) {
    final idStr = (json['id_str'] ?? '').toString().trim();
    final rawType = (json['type'] ?? '').toString();
    final basic = json['basic'] as Map<String, dynamic>? ?? const {};
    final commentIdStr = (basic['comment_id_str'] ?? idStr).toString().trim();
    final commentType = _parseInt(basic['comment_type'], fallback: 17);

    final modules = json['modules'] as Map<String, dynamic>? ?? const {};
    final author = modules['module_author'] as Map<String, dynamic>? ?? const {};
    final dynMod =
        modules['module_dynamic'] as Map<String, dynamic>? ?? const {};
    final stat = modules['module_stat'] as Map<String, dynamic>? ?? const {};

    final authorMid = _parseInt(author['mid']);
    final authorName = (author['name'] ?? '').toString().trim();
    final authorFace =
        OmniVideoItem.normalizeCoverUrl(author['face']?.toString());
    final pubTimeText = (author['pub_time'] ?? '').toString().trim();

    var text =
        (dynMod['desc']?['text'] ?? '').toString().trim();
    final images = <String>[];
    OmniVideoItem? videoItem;
    var articleTitle = '';
    var articleId = 0;

    final major = dynMod['major'] as Map<String, dynamic>?;
    final majorType = (major?['type'] ?? '').toString();

    if (major != null) {
      if (majorType == 'MAJOR_TYPE_ARCHIVE') {
        videoItem = OmniVideoItem.tryFromDynamicJson(json);
      } else if (majorType == 'MAJOR_TYPE_OPUS') {
        final opus = major['opus'] as Map<String, dynamic>? ?? const {};
        final opusTitle = (opus['title'] ?? '').toString().trim();
        final summaryText =
            (opus['summary']?['text'] ?? '').toString().trim();
        if (text.isEmpty) {
          text = summaryText;
        }
        if (opusTitle.isNotEmpty) {
          articleTitle = opusTitle;
        }
        final pics = opus['pics'] as List<dynamic>? ?? const [];
        for (final p in pics) {
          if (p is Map<String, dynamic>) {
            final url = OmniVideoItem.normalizeCoverUrl(p['url']?.toString());
            if (url.isNotEmpty) images.add(url);
          }
        }
      } else if (majorType == 'MAJOR_TYPE_DRAW') {
        final draw = major['draw'] as Map<String, dynamic>? ?? const {};
        final items = draw['items'] as List<dynamic>? ?? const [];
        for (final p in items) {
          if (p is Map<String, dynamic>) {
            final url = OmniVideoItem.normalizeCoverUrl(p['src']?.toString());
            if (url.isNotEmpty) images.add(url);
          }
        }
      } else if (majorType == 'MAJOR_TYPE_ARTICLE') {
        final article = major['article'] as Map<String, dynamic>? ?? const {};
        articleTitle = (article['title'] ?? '').toString().trim();
        articleId = _parseInt(article['id']);
        if (text.isEmpty) {
          text = (article['desc'] ?? '').toString().trim();
        }
        final covers = article['covers'] as List<dynamic>? ?? const [];
        for (final c in covers) {
          final url = OmniVideoItem.normalizeCoverUrl(c?.toString());
          if (url.isNotEmpty) images.add(url);
        }
      } else if (majorType == 'MAJOR_TYPE_LIVE_RCMD') {
        final liveRcmd =
            major['live_rcmd'] as Map<String, dynamic>? ?? const {};
        if (text.isEmpty) {
          text = (liveRcmd['content'] ?? '正在直播').toString();
        }
      }
    }

    var voteTitle = '';
    final voteOptions = <String>[];
    final additional = dynMod['additional'] as Map<String, dynamic>?;
    if (additional != null &&
        additional['type'] == 'ADDITIONAL_TYPE_VOTE') {
      final vote = additional['vote'] as Map<String, dynamic>? ?? const {};
      voteTitle = (vote['desc'] ?? vote['title'] ?? '').toString().trim();
      final items = vote['items'] as List<dynamic>? ?? const [];
      for (final opt in items) {
        if (opt is Map<String, dynamic>) {
          final desc = (opt['desc'] ?? '').toString().trim();
          if (desc.isNotEmpty) voteOptions.add(desc);
        }
      }
    }

    OmniDynamicItem? origDynamic;
    if (depth < 2 && json['orig'] is Map<String, dynamic>) {
      origDynamic = OmniDynamicItem.fromWebJson(
        json['orig'] as Map<String, dynamic>,
        depth: depth + 1,
      );
    }

    final likeMap = stat['like'] as Map<String, dynamic>? ?? const {};
    final commentMap = stat['comment'] as Map<String, dynamic>? ?? const {};
    final forwardMap = stat['forward'] as Map<String, dynamic>? ?? const {};

    final type = switch (rawType) {
      'DYNAMIC_TYPE_AV' => OmniDynamicType.video,
      'DYNAMIC_TYPE_DRAW' => OmniDynamicType.draw,
      'DYNAMIC_TYPE_WORD' => OmniDynamicType.word,
      'DYNAMIC_TYPE_FORWARD' => OmniDynamicType.forward,
      'DYNAMIC_TYPE_ARTICLE' => OmniDynamicType.article,
      'DYNAMIC_TYPE_LIVE_RCMD' => OmniDynamicType.live,
      _ => images.isNotEmpty
          ? OmniDynamicType.draw
          : (videoItem != null
              ? OmniDynamicType.video
              : (origDynamic != null
                  ? OmniDynamicType.forward
                  : (text.isNotEmpty
                      ? OmniDynamicType.word
                      : OmniDynamicType.unknown))),
    };

    return OmniDynamicItem(
      id: idStr,
      type: type,
      commentIdStr: commentIdStr,
      commentType: commentType,
      authorMid: authorMid,
      authorName: authorName,
      authorFace: authorFace,
      pubTimeText: pubTimeText,
      text: text,
      imageUrls: images,
      videoItem: videoItem,
      origDynamic: origDynamic,
      articleTitle: articleTitle,
      articleId: articleId,
      voteTitle: voteTitle,
      voteOptions: voteOptions,
      likeCount: _parseInt(likeMap['count']),
      commentCount: _parseInt(commentMap['count']),
      forwardCount: _parseInt(forwardMap['count']),
      isLiked: likeMap['status'] == true,
    );
  }
}

/// PGC / Bangumi index or follow card.
class OmniPgcCardItem {
  final int seasonId;
  final int mediaId;
  final String title;
  final String coverUrl;
  final String badge;
  final String indexShow;
  final String score;
  final String progress;
  final bool isFollowed;
  final int seasonType;

  const OmniPgcCardItem({
    required this.seasonId,
    this.mediaId = 0,
    required this.title,
    this.coverUrl = '',
    this.badge = '',
    this.indexShow = '',
    this.score = '',
    this.progress = '',
    this.isFollowed = false,
    this.seasonType = 1,
  });

  factory OmniPgcCardItem.fromJson(Map<String, dynamic> json) {
    return OmniPgcCardItem(
      seasonId: _parseInt(json['season_id']),
      mediaId: _parseInt(json['media_id']),
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      badge: (json['badge'] ?? '').toString().trim(),
      indexShow: (json['index_show'] ?? json['new_ep']?['index_show'] ?? '')
          .toString()
          .trim(),
      score: (json['score'] ?? json['rating']?['score'] ?? '')
          .toString()
          .trim(),
      progress: (json['progress'] ?? '').toString().trim(),
      isFollowed: json['is_follow'] == 1 || json['follow_status'] != null,
      seasonType: _parseInt(json['season_type'], fallback: 1),
    );
  }
}

/// Timeline episode entry.
class OmniPgcTimelineEpisode {
  final int seasonId;
  final int epId;
  final String title;
  final String pubIndex;
  final String pubTime;
  final String coverUrl;
  final bool published;

  const OmniPgcTimelineEpisode({
    required this.seasonId,
    required this.epId,
    required this.title,
    this.pubIndex = '',
    this.pubTime = '',
    this.coverUrl = '',
    this.published = true,
  });

  factory OmniPgcTimelineEpisode.fromJson(Map<String, dynamic> json) {
    return OmniPgcTimelineEpisode(
      seasonId: _parseInt(json['season_id']),
      epId: _parseInt(json['episode_id'] ?? json['ep_id']),
      title: (json['title'] ?? '').toString().trim(),
      pubIndex: (json['pub_index'] ?? '').toString().trim(),
      pubTime: (json['pub_time'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(
        (json['square_cover'] ?? json['cover'])?.toString(),
      ),
      published: _parseInt(json['published'], fallback: 1) == 1,
    );
  }
}

/// One day in the 7-day PGC release timeline.
class OmniPgcTimelineDay {
  final String date;
  final int dayOfWeek;
  final bool isToday;
  final List<OmniPgcTimelineEpisode> episodes;

  const OmniPgcTimelineDay({
    required this.date,
    required this.dayOfWeek,
    this.isToday = false,
    this.episodes = const <OmniPgcTimelineEpisode>[],
  });

  factory OmniPgcTimelineDay.fromJson(Map<String, dynamic> json) {
    final rawEps = json['episodes'] as List<dynamic>? ?? const [];
    final eps = rawEps
        .whereType<Map<String, dynamic>>()
        .map(OmniPgcTimelineEpisode.fromJson)
        .where((e) => e.seasonId > 0)
        .toList(growable: false);
    return OmniPgcTimelineDay(
      date: (json['date'] ?? '').toString().trim(),
      dayOfWeek: _parseInt(json['day_of_week']),
      isToday: json['is_today'] == 1 || json['is_today'] == true,
      episodes: eps,
    );
  }
}

/// Playable PGC episode.
class OmniPgcEpisode {
  final int epId;
  final int aid;
  final int cid;
  final String bvid;
  final String title;
  final String longTitle;
  final String coverUrl;
  final String badge;
  final int durationMs;
  final int skipOpStart;
  final int skipOpEnd;
  final int skipEdStart;
  final int skipEdEnd;

  const OmniPgcEpisode({
    required this.epId,
    this.aid = 0,
    this.cid = 0,
    this.bvid = '',
    required this.title,
    this.longTitle = '',
    this.coverUrl = '',
    this.badge = '',
    this.durationMs = 0,
    this.skipOpStart = 0,
    this.skipOpEnd = 0,
    this.skipEdStart = 0,
    this.skipEdEnd = 0,
  });

  factory OmniPgcEpisode.fromJson(Map<String, dynamic> json) {
    final skip = json['skip'] as Map<String, dynamic>? ?? const {};
    final op = skip['op'] as Map<String, dynamic>? ?? const {};
    final ed = skip['ed'] as Map<String, dynamic>? ?? const {};
    return OmniPgcEpisode(
      epId: _parseInt(json['ep_id'] ?? json['id']),
      aid: _parseInt(json['aid']),
      cid: _parseInt(json['cid']),
      bvid: (json['bvid'] ?? '').toString().trim(),
      title: (json['title'] ?? json['show_title'] ?? '').toString().trim(),
      longTitle: (json['long_title'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      badge: (json['badge'] ?? '').toString().trim(),
      durationMs: _parseInt(json['duration']),
      skipOpStart: _parseInt(op['start']),
      skipOpEnd: _parseInt(op['end']),
      skipEdStart: _parseInt(ed['start']),
      skipEdEnd: _parseInt(ed['end']),
    );
  }
}

/// Related season entry in a PGC series (e.g. 第1季 / 第2季 / 剧场版).
class OmniPgcRelatedSeason {
  final int seasonId;
  final String seasonTitle;
  final String coverUrl;
  final String badge;

  const OmniPgcRelatedSeason({
    required this.seasonId,
    required this.seasonTitle,
    this.coverUrl = '',
    this.badge = '',
  });

  factory OmniPgcRelatedSeason.fromJson(Map<String, dynamic> json) {
    return OmniPgcRelatedSeason(
      seasonId: _parseInt(json['season_id']),
      seasonTitle:
          (json['season_title'] ?? json['title'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      badge: (json['badge'] ?? '').toString().trim(),
    );
  }
}

/// Full PGC season detail.
class OmniPgcSeasonDetail {
  final int seasonId;
  final int mediaId;
  final String title;
  final String coverUrl;
  final String evaluate;
  final String score;
  final List<String> styles;
  final List<String> areas;
  final bool isFollowed;
  final List<OmniPgcEpisode> episodes;
  final String totalText;
  final List<OmniPgcRelatedSeason> seasons;
  final int lastEpId;
  final String lastEpIndex;
  final int lastWatchTimeSec;

  const OmniPgcSeasonDetail({
    required this.seasonId,
    this.mediaId = 0,
    required this.title,
    this.coverUrl = '',
    this.evaluate = '',
    this.score = '',
    this.styles = const <String>[],
    this.areas = const <String>[],
    this.isFollowed = false,
    this.episodes = const <OmniPgcEpisode>[],
    this.totalText = '',
    this.seasons = const <OmniPgcRelatedSeason>[],
    this.lastEpId = 0,
    this.lastEpIndex = '',
    this.lastWatchTimeSec = 0,
  });

  OmniPgcSeasonDetail copyWith({bool? isFollowed}) {
    return OmniPgcSeasonDetail(
      seasonId: seasonId,
      mediaId: mediaId,
      title: title,
      coverUrl: coverUrl,
      evaluate: evaluate,
      score: score,
      styles: styles,
      areas: areas,
      isFollowed: isFollowed ?? this.isFollowed,
      episodes: episodes,
      totalText: totalText,
      seasons: seasons,
      lastEpId: lastEpId,
      lastEpIndex: lastEpIndex,
      lastWatchTimeSec: lastWatchTimeSec,
    );
  }

  factory OmniPgcSeasonDetail.fromJson(Map<String, dynamic> json) {
    final rawEps = json['episodes'] as List<dynamic>? ?? const [];
    final eps = rawEps
        .whereType<Map<String, dynamic>>()
        .map(OmniPgcEpisode.fromJson)
        .toList(growable: false);
    final rawSeasons = json['seasons'] as List<dynamic>? ?? const [];
    final seasons = rawSeasons
        .whereType<Map<String, dynamic>>()
        .map(OmniPgcRelatedSeason.fromJson)
        .where((s) => s.seasonId > 0 && s.seasonTitle.isNotEmpty)
        .toList(growable: false);
    final rawStyles = json['styles'] as List<dynamic>? ?? const [];
    final styles = rawStyles
        .map((e) => e is Map ? (e['name'] ?? '').toString() : e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList(growable: false);
    final rawAreas = json['areas'] as List<dynamic>? ?? const [];
    final areas = rawAreas
        .map((e) => e is Map ? (e['name'] ?? '').toString() : e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList(growable: false);
    final userStatus = json['user_status'] as Map<String, dynamic>? ?? const {};
    final progress =
        userStatus['progress'] as Map<String, dynamic>? ?? const {};
    return OmniPgcSeasonDetail(
      seasonId: _parseInt(json['season_id']),
      mediaId: _parseInt(json['media_id']),
      title: (json['season_title'] ?? json['title'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      evaluate: (json['evaluate'] ?? '').toString().trim(),
      score: (json['rating']?['score'] ?? '').toString().trim(),
      styles: styles,
      areas: areas,
      isFollowed: _parseInt(userStatus['follow']) == 1,
      episodes: eps,
      totalText: (json['new_ep']?['desc'] ?? json['total'] ?? '').toString().trim(),
      seasons: seasons,
      lastEpId: _parseInt(progress['last_ep_id']),
      lastEpIndex: (progress['last_ep_index'] ?? '').toString().trim(),
      lastWatchTimeSec: _parseInt(progress['last_time']),
    );
  }
}

/// Live category area.
class OmniLiveArea {
  final int id;
  final int parentId;
  final String name;

  const OmniLiveArea({
    required this.id,
    this.parentId = 0,
    required this.name,
  });

  factory OmniLiveArea.fromJson(Map<String, dynamic> json) {
    return OmniLiveArea(
      id: _parseInt(json['id']),
      parentId: _parseInt(json['parent_id']),
      name: (json['name'] ?? '').toString().trim(),
    );
  }
}

String _firstNonEmpty(List<Object?> candidates) {
  for (final c in candidates) {
    final s = (c ?? '').toString().trim();
    if (s.isNotEmpty) return s;
  }
  return '';
}

/// Live room card shown in Live Hub.
class OmniLiveRoomCard {
  final int roomId;
  final int uid;
  final String title;
  final String uname;
  final String coverUrl;
  final String faceUrl;
  final int online;
  final String watchedText;
  final String areaName;
  final String parentAreaName;
  final bool isLive;

  const OmniLiveRoomCard({
    required this.roomId,
    this.uid = 0,
    required this.title,
    this.uname = '',
    this.coverUrl = '',
    this.faceUrl = '',
    this.online = 0,
    this.watchedText = '',
    this.areaName = '',
    this.parentAreaName = '',
    this.isLive = true,
  });

  factory OmniLiveRoomCard.fromJson(Map<String, dynamic> json) {
    final watched = json['watched_show'] as Map<String, dynamic>? ?? const {};
    return OmniLiveRoomCard(
      roomId: _parseInt(json['roomid'] ?? json['room_id']),
      uid: _parseInt(json['uid']),
      title: (json['title'] ?? '').toString().trim(),
      uname: (json['uname'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(
        _firstNonEmpty(<Object?>[
          json['room_cover'],
          json['cover'],
          json['user_cover'],
          json['system_cover'],
          json['keyframe'],
        ]),
      ),
      faceUrl: OmniVideoItem.normalizeCoverUrl(
        _firstNonEmpty(<Object?>[json['face'], json['uface']]),
      ),
      online: _parseInt(json['online'] ?? watched['num']),
      watchedText: _firstNonEmpty(<Object?>[
        watched['text_small'],
        json['text_small'],
        watched['text_large'],
      ]),
      areaName: _firstNonEmpty(<Object?>[
        json['area_name'],
        json['area_v2_name'],
      ]),
      parentAreaName: _firstNonEmpty(<Object?>[
        json['parent_area_name'],
        json['area_v2_parent_name'],
      ]),
      isLive: _parseInt(json['live_status'], fallback: 1) == 1,
    );
  }
}

/// Detailed live room metadata.
class OmniLiveRoomInfo {
  final int roomId;
  final int shortId;
  final int uid;
  final String title;
  final String uname;
  final String faceUrl;
  final String coverUrl;
  final String appBackground;
  final String areaName;
  final int online;
  final int realOnlineCount;
  final String watchedText;
  final int liveStatus;
  final String description;

  const OmniLiveRoomInfo({
    required this.roomId,
    this.shortId = 0,
    this.uid = 0,
    required this.title,
    this.uname = '',
    this.faceUrl = '',
    this.coverUrl = '',
    this.appBackground = '',
    this.areaName = '',
    this.online = 0,
    this.realOnlineCount = 0,
    this.watchedText = '',
    this.liveStatus = 1,
    this.description = '',
  });

  OmniLiveRoomInfo copyWith({
    int? realOnlineCount,
    String? watchedText,
    int? online,
    int? liveStatus,
    String? title,
  }) {
    return OmniLiveRoomInfo(
      roomId: roomId,
      shortId: shortId,
      uid: uid,
      title: title ?? this.title,
      uname: uname,
      faceUrl: faceUrl,
      coverUrl: coverUrl,
      appBackground: appBackground,
      areaName: areaName,
      online: online ?? this.online,
      realOnlineCount: realOnlineCount ?? this.realOnlineCount,
      watchedText: watchedText ?? this.watchedText,
      liveStatus: liveStatus ?? this.liveStatus,
      description: description,
    );
  }

  factory OmniLiveRoomInfo.fromH5Json(Map<String, dynamic> json) {
    final room = json['room_info'] as Map<String, dynamic>? ?? const {};
    final anchor = json['anchor_info']?['base_info'] as Map<String, dynamic>? ??
        const {};
    final watched = json['watched_show'] as Map<String, dynamic>? ?? const {};
    return OmniLiveRoomInfo(
      roomId: _parseInt(room['room_id']),
      shortId: _parseInt(room['short_id']),
      uid: _parseInt(room['uid']),
      title: (room['title'] ?? '').toString().trim(),
      uname: (anchor['uname'] ?? '').toString().trim(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(anchor['face']?.toString()),
      coverUrl: OmniVideoItem.normalizeCoverUrl(room['cover']?.toString()),
      appBackground: OmniVideoItem.normalizeCoverUrl(
        (room['app_background'] ?? '').toString(),
      ),
      areaName: (room['area_name'] ?? '').toString().trim(),
      online: _parseInt(room['online'] ?? watched['num']),
      watchedText: _firstNonEmpty(<Object?>[
        watched['text_large'],
        watched['text_small'],
      ]),
      liveStatus: _parseInt(room['live_status'], fallback: 1),
      description: OmniVideoItem.stripHtmlTags(
        (room['description'] ?? '').toString(),
      ),
    );
  }
}

/// Live stream URL and quality options.
class OmniLivePlayStream {
  final String streamUrl;
  final int currentQn;
  final List<int> acceptQn;
  final Map<int, String> qnDescMap;

  const OmniLivePlayStream({
    required this.streamUrl,
    this.currentQn = 10000,
    this.acceptQn = const <int>[],
    this.qnDescMap = const <int, String>{},
  });

  factory OmniLivePlayStream.fromPlayInfoJson(Map<String, dynamic> json) {
    final playurlInfo = json['playurl_info'] as Map<String, dynamic>? ?? const {};
    final playurl = playurlInfo['playurl'] as Map<String, dynamic>? ?? const {};
    final qnDescs = playurl['g_qn_desc'] as List<dynamic>? ?? const [];
    final descMap = <int, String>{};
    for (final item in qnDescs) {
      if (item is Map<String, dynamic>) {
        final qn = _parseInt(item['qn']);
        final desc = (item['desc'] ?? '').toString().trim();
        if (qn > 0 && desc.isNotEmpty) {
          descMap[qn] = desc;
        }
      }
    }

    var currentQn = 10000;
    var acceptQn = <int>[];
    var bestUrl = '';

    final streams = playurl['stream'] as List<dynamic>? ?? const [];
    for (final stream in streams) {
      if (stream is! Map<String, dynamic>) continue;
      final formats = stream['format'] as List<dynamic>? ?? const [];
      for (final fmt in formats) {
        if (fmt is! Map<String, dynamic>) continue;
        final codecs = fmt['codec'] as List<dynamic>? ?? const [];
        for (final c in codecs) {
          if (c is! Map<String, dynamic>) continue;
          currentQn = _parseInt(c['current_qn'], fallback: currentQn);
          final rawAccept = c['accept_qn'] as List<dynamic>? ?? const [];
          if (acceptQn.isEmpty && rawAccept.isNotEmpty) {
            acceptQn = rawAccept
                .map((e) => _parseInt(e))
                .where((e) => e > 0)
                .toList(growable: false);
          }
          final baseUrl = (c['base_url'] ?? '').toString();
          final urlInfos = c['url_info'] as List<dynamic>? ?? const [];
          if (bestUrl.isEmpty && baseUrl.isNotEmpty && urlInfos.isNotEmpty) {
            final first = urlInfos.first;
            if (first is Map<String, dynamic>) {
              final host = (first['host'] ?? '').toString();
              final extra = (first['extra'] ?? '').toString();
              if (host.isNotEmpty) {
                bestUrl = '$host$baseUrl$extra';
              }
            }
          }
        }
      }
    }

    return OmniLivePlayStream(
      streamUrl: bestUrl,
      currentQn: currentQn,
      acceptQn: acceptQn,
      qnDescMap: descMap,
    );
  }
}

/// Live danmaku WebSocket token & host list.
class OmniLiveDanmakuToken {
  final String token;
  final List<String> hosts;

  const OmniLiveDanmakuToken({
    required this.token,
    this.hosts = const <String>[],
  });

  factory OmniLiveDanmakuToken.fromJson(Map<String, dynamic> json) {
    final token = (json['token'] ?? '').toString().trim();
    final hostList = json['host_list'] as List<dynamic>? ?? const [];
    final urls = <String>[];
    for (final h in hostList) {
      if (h is Map<String, dynamic>) {
        final host = (h['host'] ?? '').toString().trim();
        final wssPort = _parseInt(h['wss_port'], fallback: 443);
        if (host.isNotEmpty) {
          urls.add('wss://$host:$wssPort/sub');
        }
      }
    }
    return OmniLiveDanmakuToken(token: token, hosts: urls);
  }
}

/// Kind of message displayed inside a live room stream/chat feed.
enum OmniLiveMessageKind {
  chat,
  superChat,
  gift,
  guard,
  system,
}

/// Single live room chat, SuperChat, gift, guard, or system message.
class OmniLiveChatMessage {
  final OmniLiveMessageKind kind;
  final int id;
  final int uid;
  final String uname;
  final String avatarUrl;
  final String text;
  final String medalName;
  final int medalLevel;
  final bool isSuperChat;
  final int scPrice;
  final int scEndTime; // Unix timestamp in seconds (0 = unspecified)
  final int scDuration; // Total duration in seconds
  final String scBgColor;
  final String scBottomColor;
  final String replyUname;
  final String emoteUrl;
  final Map<String, String> inlineEmotes;
  final String giftName;
  final int giftNum;
  final int giftPrice; // In RMB yuan (approx) or gold seeds / 1000
  final int guardLevel; // 1 = 总督, 2 = 提督, 3 = 舰长
  final int color;
  final DateTime timestamp;

  const OmniLiveChatMessage({
    OmniLiveMessageKind? kind,
    this.id = 0,
    this.uid = 0,
    required this.uname,
    this.avatarUrl = '',
    required this.text,
    this.medalName = '',
    this.medalLevel = 0,
    this.isSuperChat = false,
    this.scPrice = 0,
    this.scEndTime = 0,
    this.scDuration = 0,
    this.scBgColor = '',
    this.scBottomColor = '',
    this.replyUname = '',
    this.emoteUrl = '',
    this.inlineEmotes = const <String, String>{},
    this.giftName = '',
    this.giftNum = 0,
    this.giftPrice = 0,
    this.guardLevel = 0,
    this.color = 0xFFFFFFFF,
    required this.timestamp,
  }) : kind = kind ??
            (isSuperChat
                ? OmniLiveMessageKind.superChat
                : OmniLiveMessageKind.chat);

  /// Remaining display seconds for a SuperChat (0 if expired or untimed).
  int remainingSecondsAt(DateTime now) {
    if (scEndTime <= 0) return 0;
    final nowSec = now.millisecondsSinceEpoch ~/ 1000;
    final diff = scEndTime - nowSec;
    return diff > 0 ? diff : 0;
  }

  /// Whether a timed SuperChat has expired.
  bool isExpiredAt(DateTime now) {
    if (scEndTime <= 0) return false;
    return remainingSecondsAt(now) <= 0;
  }

  /// Human-readable guard rank label for `GUARD_BUY` / `USER_TOAST_MSG`.
  String get guardRankLabel => switch (guardLevel) {
        1 => '总督',
        2 => '提督',
        3 => '舰长',
        _ => '大航海',
      };

  static OmniLiveChatMessage? fromSuperChatJson(Map<String, dynamic> data) {
    final text = (data['message'] ?? '').toString().trim();
    if (text.isEmpty) return null;
    final userInfo = data['user_info'] as Map<String, dynamic>? ?? const {};
    final medalInfo = data['medal_info'] as Map<String, dynamic>? ?? const {};
    final uinfo = data['uinfo'] as Map<String, dynamic>? ?? const {};
    final uinfoMedal = uinfo['medal'] as Map<String, dynamic>? ?? const {};

    final medalName = _firstNonEmpty(<Object?>[
      uinfoMedal['name'],
      medalInfo['medal_name'],
    ]);
    final medalLevel = _parseInt(
      uinfoMedal['level'] ?? medalInfo['medal_level'],
    );
    final duration = _parseInt(data['time']);
    final rawEnd = _parseInt(data['end_time']);
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final endTime = rawEnd > 0
        ? rawEnd
        : (duration > 0 ? nowSec + duration : 0);

    return OmniLiveChatMessage(
      kind: OmniLiveMessageKind.superChat,
      id: _parseInt(data['id']),
      uid: _parseInt(data['uid']),
      uname: _firstNonEmpty(<Object?>[
        userInfo['uname'],
        uinfo['base'] is Map ? (uinfo['base'] as Map)['name'] : null,
        'SC 用户',
      ]),
      avatarUrl: OmniVideoItem.normalizeCoverUrl(
        (userInfo['face'] ?? '').toString(),
      ),
      text: text,
      medalName: medalName,
      medalLevel: medalLevel,
      isSuperChat: true,
      scPrice: _parseInt(data['price']),
      scEndTime: endTime,
      scDuration: duration > 0 ? duration : (endTime > nowSec ? endTime - nowSec : 60),
      scBgColor: (data['background_color'] ?? '').toString().trim(),
      scBottomColor: (data['background_bottom_color'] ?? '').toString().trim(),
      timestamp: DateTime.now(),
    );
  }
}

/// Active or recently awarded Anchor Moment (天选时刻) lottery in a live room.
class OmniLiveAnchorLot {
  final int id;
  final int roomId;
  final String awardName;
  final int awardNum;
  final String awardImage;
  final String danmu;
  final String requireText;
  final int requireType;
  final String giftName;
  final int giftNum;
  final int giftPrice;
  final int endTime; // Unix timestamp in seconds
  final int status; // 0 = active, 1 = ended, 2 = awarded
  final List<String> winners;

  const OmniLiveAnchorLot({
    required this.id,
    this.roomId = 0,
    required this.awardName,
    this.awardNum = 1,
    this.awardImage = '',
    this.danmu = '',
    this.requireText = '',
    this.requireType = 0,
    this.giftName = '',
    this.giftNum = 0,
    this.giftPrice = 0,
    this.endTime = 0,
    this.status = 0,
    this.winners = const <String>[],
  });

  /// True when the lottery can be joined freely via sending the keyword danmaku
  /// or free anchor join (no paid gift/battery spend required).
  bool get isFreeJoinable => giftPrice <= 0 && giftNum <= 0;

  bool get isEnded => status != 0;

  int remainingSecondsAt(DateTime now) {
    if (endTime <= 0) return 0;
    final diff = endTime - (now.millisecondsSinceEpoch ~/ 1000);
    return diff > 0 ? diff : 0;
  }

  OmniLiveAnchorLot copyWith({
    int? status,
    List<String>? winners,
    int? endTime,
  }) {
    return OmniLiveAnchorLot(
      id: id,
      roomId: roomId,
      awardName: awardName,
      awardNum: awardNum,
      awardImage: awardImage,
      danmu: danmu,
      requireText: requireText,
      requireType: requireType,
      giftName: giftName,
      giftNum: giftNum,
      giftPrice: giftPrice,
      endTime: endTime ?? this.endTime,
      status: status ?? this.status,
      winners: winners ?? this.winners,
    );
  }

  static OmniLiveAnchorLot? fromJson(Map<String, dynamic> json, {int status = 0}) {
    final id = _parseInt(json['id']);
    final awardName = (json['award_name'] ?? '').toString().trim();
    if (id <= 0 && awardName.isEmpty) return null;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final rawTime = _parseInt(json['time']);
    final rawCurrent = _parseInt(json['current_time']);
    final rawEnd = _parseInt(json['end_time']);
    final int endTime;
    if (rawEnd > 0) {
      endTime = rawEnd;
    } else if (rawTime > 0) {
      endTime = (rawCurrent > 0 ? rawCurrent : nowSec) + rawTime;
    } else {
      endTime = 0;
    }
    final rawUsers = json['award_users'] as List<dynamic>? ?? const [];
    final winners = rawUsers
        .whereType<Map<String, dynamic>>()
        .map((e) => (e['uname'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    return OmniLiveAnchorLot(
      id: id,
      roomId: _parseInt(json['room_id']),
      awardName: awardName.isNotEmpty ? awardName : '天选时刻奖品',
      awardNum: _parseInt(json['award_num'], fallback: 1),
      awardImage: OmniVideoItem.normalizeCoverUrl(
        (json['award_image'] ?? '').toString(),
      ),
      danmu: (json['danmu'] ?? '').toString().trim(),
      requireText: (json['require_text'] ?? '').toString().trim(),
      requireType: _parseInt(json['require_type']),
      giftName: (json['gift_name'] ?? '').toString().trim(),
      giftNum: _parseInt(json['gift_num']),
      giftPrice: _parseInt(json['gift_price']),
      endTime: endTime,
      status: _parseInt(json['status'], fallback: status),
      winners: winners,
    );
  }
}

/// Active Popularity Red Pocket (人气红包) event in a live room.
class OmniLiveRedPocket {
  final int lotId;
  final int senderUid;
  final String senderName;
  final int totalPrice;
  final int endTime; // Unix timestamp in seconds
  final String awardsDesc;
  final bool ended;
  final List<String> winners;

  const OmniLiveRedPocket({
    required this.lotId,
    this.senderUid = 0,
    this.senderName = '',
    this.totalPrice = 0,
    this.endTime = 0,
    this.awardsDesc = '',
    this.ended = false,
    this.winners = const <String>[],
  });

  int remainingSecondsAt(DateTime now) {
    if (endTime <= 0) return 0;
    final diff = endTime - (now.millisecondsSinceEpoch ~/ 1000);
    return diff > 0 ? diff : 0;
  }

  OmniLiveRedPocket copyWith({
    bool? ended,
    List<String>? winners,
  }) {
    return OmniLiveRedPocket(
      lotId: lotId,
      senderUid: senderUid,
      senderName: senderName,
      totalPrice: totalPrice,
      endTime: endTime,
      awardsDesc: awardsDesc,
      ended: ended ?? this.ended,
      winners: winners ?? this.winners,
    );
  }

  static OmniLiveRedPocket? fromJson(Map<String, dynamic> json) {
    final lotId = _parseInt(json['lot_id']);
    if (lotId <= 0) return null;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final rawEnd = _parseInt(json['end_time']);
    final lastTime = _parseInt(json['last_time']);
    final endTime = rawEnd > 0
        ? rawEnd
        : (lastTime > 0 ? nowSec + lastTime : nowSec + 120);
    final rawAwards = json['awards'] as List<dynamic>? ?? const [];
    final awardNames = rawAwards
        .whereType<Map<String, dynamic>>()
        .map((e) => (e['gift_name'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .take(2)
        .join(' / ');
    return OmniLiveRedPocket(
      lotId: lotId,
      senderUid: _parseInt(json['sender_uid']),
      senderName: (json['sender_name'] ?? '老板').toString().trim(),
      totalPrice: _parseInt(json['total_price']),
      endTime: endTime,
      awardsDesc: awardNames,
    );
  }
}

/// Single selectable live room emoticon.
class OmniLiveEmoteItem {
  final String uniqueId;
  final String emoji;
  final String url;
  final bool isBigEmote;

  const OmniLiveEmoteItem({
    required this.uniqueId,
    required this.emoji,
    required this.url,
    this.isBigEmote = false,
  });

  factory OmniLiveEmoteItem.fromJson(
    Map<String, dynamic> json, {
    required bool isBigEmote,
  }) {
    return OmniLiveEmoteItem(
      uniqueId: (json['emoticon_unique'] ?? '').toString().trim(),
      emoji: (json['emoji'] ?? '').toString().trim(),
      url: OmniVideoItem.normalizeCoverUrl((json['url'] ?? '').toString()),
      isBigEmote: isBigEmote,
    );
  }
}

/// Live room emoticon package tab.
class OmniLiveEmotePackage {
  final int pkgId;
  final String pkgName;
  final String coverUrl;
  final List<OmniLiveEmoteItem> emotes;

  const OmniLiveEmotePackage({
    required this.pkgId,
    required this.pkgName,
    this.coverUrl = '',
    this.emotes = const <OmniLiveEmoteItem>[],
  });
}

/// Real-time live room status / interactive notice broadcast via WebSocket.
enum OmniLiveRoomEventType {
  titleChanged,
  liveStarted,
  liveStopped,
  interactiveNotice,
}

class OmniLiveRoomEvent {
  final OmniLiveRoomEventType type;
  final String title;
  final String message;

  const OmniLiveRoomEvent({
    required this.type,
    this.title = '',
    this.message = '',
  });
}

/// Ranked live audience or guard member shown in the Room Stats & Audience sheet.
class OmniLiveAudienceMember {
  final int uid;
  final String uname;
  final String faceUrl;
  final int rank;
  final int score;
  final int guardLevel; // 1: 总督, 2: 提督, 3: 舰长, 0: 普通
  final String medalName;
  final int medalLevel;

  const OmniLiveAudienceMember({
    required this.uid,
    required this.uname,
    this.faceUrl = '',
    this.rank = 0,
    this.score = 0,
    this.guardLevel = 0,
    this.medalName = '',
    this.medalLevel = 0,
  });

  String get guardLabel => switch (guardLevel) {
        1 => '总督',
        2 => '提督',
        3 => '舰长',
        _ => '',
      };

  static int _parseScore(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    final str = raw?.toString().trim() ?? '';
    return int.tryParse(str) ?? 0;
  }

  factory OmniLiveAudienceMember.fromOnlineRankJson(
    Map<String, dynamic> json, {
    int fallbackRank = 0,
  }) {
    final medal = json['medal_info'] as Map<String, dynamic>? ?? const {};
    final rawFace = (json['face'] ?? '').toString().trim();
    return OmniLiveAudienceMember(
      uid: _parseInt(json['uid']),
      uname: (json['name'] ?? json['uname'] ?? '').toString().trim(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(rawFace),
      rank: _parseInt(
        json['userRank'] ?? json['rank'],
        fallback: fallbackRank,
      ),
      score: _parseScore(json['score']),
      guardLevel: _parseInt(json['guard_level']),
      medalName: (medal['medal_name'] ?? '').toString().trim(),
      medalLevel: _parseInt(medal['medal_level']),
    );
  }

  factory OmniLiveAudienceMember.fromGuardJson(
    Map<String, dynamic> json, {
    int fallbackRank = 0,
  }) {
    final medal = json['medal_info'] as Map<String, dynamic>? ?? const {};
    final rawFace = (json['face'] ?? '').toString().trim();
    return OmniLiveAudienceMember(
      uid: _parseInt(json['uid']),
      uname: (json['username'] ?? json['uname'] ?? json['name'] ?? '')
          .toString()
          .trim(),
      faceUrl: OmniVideoItem.normalizeCoverUrl(rawFace),
      rank: _parseInt(json['rank'], fallback: fallbackRank),
      guardLevel: _parseInt(json['guard_level']),
      medalName: (medal['medal_name'] ?? '').toString().trim(),
      medalLevel: _parseInt(medal['medal_level']),
    );
  }
}

/// Paginated response for Bilibili live room high-energy online audience rank.
class OmniLiveOnlineRankPage {
  final int onlineNum;
  final List<OmniLiveAudienceMember> items;
  final bool hasMore;

  const OmniLiveOnlineRankPage({
    required this.onlineNum,
    required this.items,
    this.hasMore = false,
  });
}

/// Paginated response for Bilibili live room guard (大航海) top list.
class OmniLiveGuardListPage {
  final int totalCount;
  final List<OmniLiveAudienceMember> items;
  final bool hasMore;

  const OmniLiveGuardListPage({
    required this.totalCount,
    required this.items,
    this.hasMore = false,
  });
}
