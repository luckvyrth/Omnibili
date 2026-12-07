import 'video_item.dart';

/// Preferred Bilibili DASH audio quality tiers.
enum OmniAudioQuality {
  hires('Hi-Res 无损', 'hires', 30251),
  dolby('杜比全景声', 'dolby', 30250),
  high192k('192K 高品质', '192k', 30280),
  standard132k('132K 标准', '132k', 30232),
  saver64k('64K 省流', '64k', 30216);

  final String label;
  final String storageValue;
  final int streamId;

  const OmniAudioQuality(this.label, this.storageValue, this.streamId);

  static OmniAudioQuality fromStorage(String? raw) {
    for (final q in values) {
      if (q.storageValue == raw) return q;
    }
    return OmniAudioQuality.hires;
  }

  static String labelForStreamId(int id) {
    for (final q in values) {
      if (q.streamId == id) return q.label;
    }
    return id > 0 ? '${id}kbps' : '标准音频';
  }
}

/// Single page (part) of a Bilibili video.
class OmniVideoPage {
  final int cid;
  final int page;
  final String partTitle;
  final int durationSeconds;

  const OmniVideoPage({
    required this.cid,
    required this.page,
    required this.partTitle,
    required this.durationSeconds,
  });

  factory OmniVideoPage.fromJson(Map<String, dynamic> json) {
    return OmniVideoPage(
      cid: (json['cid'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? 1,
      partTitle: (json['part'] ?? '').toString().trim(),
      durationSeconds: (json['duration'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Single episode inside a Bilibili UGC Season (`ugc_season`).
class OmniUgcEpisode {
  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final int durationSeconds;
  final String coverUrl;
  final int index;

  const OmniUgcEpisode({
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.title,
    required this.durationSeconds,
    this.coverUrl = '',
    this.index = 0,
  });

  factory OmniUgcEpisode.fromJson(Map<String, dynamic> json, {int index = 0}) {
    final arc = json['arc'] as Map<String, dynamic>? ?? const {};
    final page = json['page'] as Map<String, dynamic>? ?? const {};
    final duration = (arc['duration'] as num?)?.toInt() ??
        (page['duration'] as num?)?.toInt() ??
        0;
    return OmniUgcEpisode(
      bvid: (json['bvid'] ?? '').toString(),
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      cid: (json['cid'] as num?)?.toInt() ??
          (page['cid'] as num?)?.toInt() ??
          0,
      title: (json['title'] ?? page['part'] ?? '').toString().trim(),
      durationSeconds: duration,
      coverUrl: OmniVideoItem.normalizeCoverUrl(arc['pic']?.toString()),
      index: index,
    );
  }

  OmniVideoItem toVideoItem({
    String authorName = '',
    int authorMid = 0,
  }) {
    return OmniVideoItem(
      bvid: bvid,
      aid: aid,
      cid: cid,
      title: title,
      coverUrl: coverUrl,
      authorName: authorName,
      authorMid: authorMid,
      durationSeconds: durationSeconds,
    );
  }
}

/// A section inside a Bilibili UGC Season (`ugc_season.sections[]`).
class OmniUgcSection {
  final int id;
  final String title;
  final List<OmniUgcEpisode> episodes;

  const OmniUgcSection({
    required this.id,
    required this.title,
    required this.episodes,
  });

  factory OmniUgcSection.fromJson(Map<String, dynamic> json) {
    final rawEps = json['episodes'] as List<dynamic>? ?? const [];
    final episodes = <OmniUgcEpisode>[];
    for (var i = 0; i < rawEps.length; i++) {
      final raw = rawEps[i];
      if (raw is Map<String, dynamic>) {
        final ep = OmniUgcEpisode.fromJson(raw, index: i);
        if (ep.bvid.isNotEmpty) {
          episodes.add(ep);
        }
      }
    }
    return OmniUgcSection(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '合集').toString().trim(),
      episodes: episodes,
    );
  }
}

/// Video collection (`ugc_season`) metadata from `/x/web-interface/wbi/view`.
class OmniUgcSeason {
  final int id;
  final String title;
  final String coverUrl;
  final int mid;
  final int epCount;
  final List<OmniUgcSection> sections;

  const OmniUgcSeason({
    required this.id,
    required this.title,
    this.coverUrl = '',
    this.mid = 0,
    this.epCount = 0,
    required this.sections,
  });

  List<OmniUgcEpisode> get allEpisodes => sections
      .expand((section) => section.episodes)
      .toList(growable: false);

  factory OmniUgcSeason.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'] as List<dynamic>? ?? const [];
    final sections = rawSections
        .whereType<Map<String, dynamic>>()
        .map(OmniUgcSection.fromJson)
        .where((s) => s.episodes.isNotEmpty)
        .toList(growable: false);
    final totalFromSections =
        sections.fold<int>(0, (sum, s) => sum + s.episodes.length);
    return OmniUgcSeason(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['cover']?.toString()),
      mid: (json['mid'] as num?)?.toInt() ?? 0,
      epCount: (json['ep_count'] as num?)?.toInt() ?? totalFromSections,
      sections: sections,
    );
  }
}

/// Detailed metadata for a Bilibili video (`/x/web-interface/wbi/view`).
class OmniVideoDetail {
  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final String description;
  final String coverUrl;
  final String authorName;
  final int authorMid;
  final String authorFace;
  final int viewCount;
  final int danmakuCount;
  final int likeCount;
  final int coinCount;
  final int favoriteCount;
  final int replyCount;
  final int pubDate;
  final List<OmniVideoPage> pages;
  final OmniUgcSeason? ugcSeason;

  const OmniVideoDetail({
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.title,
    required this.description,
    required this.coverUrl,
    required this.authorName,
    required this.authorMid,
    required this.authorFace,
    required this.viewCount,
    required this.danmakuCount,
    required this.likeCount,
    required this.coinCount,
    required this.favoriteCount,
    this.replyCount = 0,
    this.pubDate = 0,
    required this.pages,
    this.ugcSeason,
  });

  factory OmniVideoDetail.fromViewJson(Map<String, dynamic> json) {
    final owner = json['owner'] as Map<String, dynamic>? ?? const {};
    final stat = json['stat'] as Map<String, dynamic>? ?? const {};
    final rawPages = json['pages'] as List<dynamic>? ?? const [];
    final pages = rawPages
        .whereType<Map<String, dynamic>>()
        .map(OmniVideoPage.fromJson)
        .where((p) => p.cid > 0)
        .toList(growable: false);

    final defaultCid =
        (json['cid'] as num?)?.toInt() ?? (pages.isNotEmpty ? pages.first.cid : 0);

    final rawSeason = json['ugc_season'];
    OmniUgcSeason? ugcSeason;
    if (rawSeason is Map<String, dynamic>) {
      final parsed = OmniUgcSeason.fromJson(rawSeason);
      if (parsed.allEpisodes.isNotEmpty) {
        ugcSeason = parsed;
      }
    }

    return OmniVideoDetail(
      bvid: (json['bvid'] ?? '').toString(),
      aid: (json['aid'] as num?)?.toInt() ?? 0,
      cid: defaultCid,
      title: (json['title'] ?? '').toString().trim(),
      description: (json['desc'] ?? '').toString().trim(),
      coverUrl: OmniVideoItem.normalizeCoverUrl(json['pic']?.toString()),
      authorName: (owner['name'] ?? '').toString().trim(),
      authorMid: (owner['mid'] as num?)?.toInt() ?? 0,
      authorFace: OmniVideoItem.normalizeCoverUrl(owner['face']?.toString()),
      viewCount: (stat['view'] as num?)?.toInt() ?? 0,
      danmakuCount: (stat['danmaku'] as num?)?.toInt() ?? 0,
      likeCount: (stat['like'] as num?)?.toInt() ?? 0,
      coinCount: (stat['coin'] as num?)?.toInt() ?? 0,
      favoriteCount: (stat['favorite'] as num?)?.toInt() ?? 0,
      replyCount: (stat['reply'] as num?)?.toInt() ?? 0,
      pubDate: (json['pubdate'] as num?)?.toInt() ?? 0,
      pages: pages,
      ugcSeason: ugcSeason,
    );
  }
}

/// Single DASH video or audio stream from `/x/player/wbi/playurl`.
class DashMediaStream {
  final int id;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final String codecs;
  final int width;
  final int height;
  final String frameRate;

  const DashMediaStream({
    required this.id,
    required this.baseUrl,
    required this.backupUrls,
    required this.bandwidth,
    required this.codecs,
    this.width = 0,
    this.height = 0,
    this.frameRate = '',
  });

  factory DashMediaStream.fromJson(Map<String, dynamic> json) {
    final rawBackups = json['backupUrl'] as List<dynamic>? ??
        json['backup_url'] as List<dynamic>? ??
        const [];
    return DashMediaStream(
      id: (json['id'] as num?)?.toInt() ?? 0,
      baseUrl: (json['baseUrl'] ?? json['base_url'] ?? '').toString().trim(),
      backupUrls: rawBackups
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      bandwidth: (json['bandwidth'] as num?)?.toInt() ?? 0,
      codecs: (json['codecs'] ?? '').toString().trim(),
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      frameRate: (json['frameRate'] ?? json['frame_rate'] ?? '').toString(),
    );
  }
}

/// Parsed DASH / fallback play URL payload.
class OmniPlayUrlData {
  final int quality;
  final List<int> acceptQuality;
  final List<String> acceptDescription;
  final List<DashMediaStream> videoStreams;
  final List<DashMediaStream> audioStreams;
  final String durlFallbackUrl;

  const OmniPlayUrlData({
    required this.quality,
    required this.acceptQuality,
    required this.acceptDescription,
    required this.videoStreams,
    required this.audioStreams,
    this.durlFallbackUrl = '',
  });

  factory OmniPlayUrlData.fromJson(Map<String, dynamic> json) {
    final dash = json['dash'] as Map<String, dynamic>?;
    final rawVideos = dash?['video'] as List<dynamic>? ?? const [];
    final rawAudios = <dynamic>[
      ...(dash?['audio'] as List<dynamic>? ?? const []),
    ];
    final flacAudio = (dash?['flac'] as Map<String, dynamic>?)?['audio'];
    if (flacAudio is Map<String, dynamic>) {
      rawAudios.add(flacAudio);
    }
    final dolbyAudio = (dash?['dolby'] as Map<String, dynamic>?)?['audio'];
    if (dolbyAudio is List<dynamic>) {
      rawAudios.addAll(dolbyAudio);
    } else if (dolbyAudio is Map<String, dynamic>) {
      rawAudios.add(dolbyAudio);
    }
    final rawDurl = json['durl'] as List<dynamic>? ?? const [];

    final seenAudioKeys = <String>{};
    final parsedAudios = <DashMediaStream>[];
    for (final raw in rawAudios) {
      if (raw is! Map<String, dynamic>) continue;
      final stream = DashMediaStream.fromJson(raw);
      if (stream.baseUrl.isEmpty) continue;
      final dedupKey = '${stream.id}|${stream.baseUrl}';
      if (seenAudioKeys.add(dedupKey)) {
        parsedAudios.add(stream);
      }
    }

    String durlFallback = '';
    if (rawDurl.isNotEmpty && rawDurl.first is Map<String, dynamic>) {
      durlFallback =
          ((rawDurl.first as Map<String, dynamic>)['url'] ?? '').toString();
    }

    final acceptQ = (json['accept_quality'] as List<dynamic>? ?? const [])
        .map((e) => (e as num?)?.toInt() ?? 0)
        .where((e) => e > 0)
        .toList(growable: false);
    final acceptDesc =
        (json['accept_description'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(growable: false);

    return OmniPlayUrlData(
      quality: (json['quality'] as num?)?.toInt() ?? 0,
      acceptQuality: acceptQ,
      acceptDescription: acceptDesc,
      videoStreams: rawVideos
          .whereType<Map<String, dynamic>>()
          .map(DashMediaStream.fromJson)
          .where((s) => s.baseUrl.isNotEmpty)
          .toList(growable: false),
      audioStreams: parsedAudios,
      durlFallbackUrl: durlFallback,
    );
  }

  String qualityLabelFor(int qn) {
    final idx = acceptQuality.indexOf(qn);
    if (idx >= 0 && idx < acceptDescription.length) {
      return acceptDescription[idx];
    }
    return switch (qn) {
      127 => '8K 超高清',
      126 => '杜比视界',
      125 => 'HDR 真彩',
      120 => '4K 超清',
      116 => '1080P60 高帧率',
      112 => '1080P+ 高码率',
      80 => '1080P 高清',
      64 => '720P 高清',
      32 => '480P 清晰',
      16 => '360P 流畅',
      _ => '${qn}P',
    };
  }

  /// Picks the best matching video stream for [targetQn], honoring
  /// [preferredCodec] (`hevc`, `av1`, `avc`) or falling back to the highest
  /// available quality.
  DashMediaStream? pickVideoStream(
    int? targetQn, {
    String preferredCodec = 'hevc',
  }) {
    if (videoStreams.isEmpty) return null;
    final desiredQn = targetQn ?? quality;
    var candidates = videoStreams.where((s) => s.id == desiredQn).toList();
    if (candidates.isEmpty) {
      final sorted = List<DashMediaStream>.from(videoStreams)
        ..sort((a, b) => b.id.compareTo(a.id));
      final topId = sorted.first.id;
      candidates = sorted.where((s) => s.id == topId).toList();
    }

    int codecRank(String codecs) {
      final lower = codecs.toLowerCase();
      final isHevc = lower.startsWith('hev') || lower.startsWith('hvc');
      final isAvc = lower.startsWith('avc');
      final isAv1 = lower.startsWith('av01');
      switch (preferredCodec) {
        case 'av1':
          if (isAv1) return 3;
          if (isHevc) return 2;
          if (isAvc) return 1;
          return 0;
        case 'avc':
          if (isAvc) return 3;
          if (isHevc) return 2;
          if (isAv1) return 1;
          return 0;
        case 'hevc':
        default:
          if (isHevc) return 3;
          if (isAvc) return 2;
          if (isAv1) return 1;
          return 0;
      }
    }

    candidates.sort((a, b) {
      final rankCmp = codecRank(b.codecs).compareTo(codecRank(a.codecs));
      if (rankCmp != 0) return rankCmp;
      return b.bandwidth.compareTo(a.bandwidth);
    });
    return candidates.first;
  }

  /// Picks the audio stream matching [preferred], falling back to the highest
  /// tier at or below [preferred] (or highest bandwidth overall).
  DashMediaStream? pickAudioStream({
    OmniAudioQuality preferred = OmniAudioQuality.hires,
  }) {
    if (audioStreams.isEmpty) return null;
    const tierOrder = <int>[30251, 30250, 30280, 30232, 30216];
    int tierRank(int id) {
      final idx = tierOrder.indexOf(id);
      return idx >= 0 ? (tierOrder.length - idx) : 0;
    }

    final exact = audioStreams.where((s) => s.id == preferred.streamId).toList();
    if (exact.isNotEmpty) {
      exact.sort((a, b) => b.bandwidth.compareTo(a.bandwidth));
      return exact.first;
    }

    final preferredRank = tierRank(preferred.streamId);
    final atOrBelow = audioStreams
        .where((s) => tierRank(s.id) <= preferredRank)
        .toList();
    final pool = atOrBelow.isNotEmpty
        ? atOrBelow
        : List<DashMediaStream>.from(audioStreams);

    pool.sort((a, b) {
      final rankCmp = tierRank(b.id).compareTo(tierRank(a.id));
      if (rankCmp != 0) return rankCmp;
      return b.bandwidth.compareTo(a.bandwidth);
    });
    return pool.first;
  }

  /// Picks the highest-bandwidth audio stream.
  DashMediaStream? pickBestAudioStream() =>
      pickAudioStream(preferred: OmniAudioQuality.hires);
}

/// Single CC subtitle cue from `/x/player/wbi/v2`.
class SubtitleCue {
  final double fromSeconds;
  final double toSeconds;
  final String content;

  const SubtitleCue({
    required this.fromSeconds,
    required this.toSeconds,
    required this.content,
  });
}

/// CC subtitle track metadata from `/x/player/wbi/v2`.
class OmniSubtitleTrack {
  final int id;
  final String lan;
  final String lanDoc;
  final String subtitleUrl;
  final bool isAi;

  const OmniSubtitleTrack({
    required this.id,
    required this.lan,
    required this.lanDoc,
    required this.subtitleUrl,
    this.isAi = false,
  });

  factory OmniSubtitleTrack.fromJson(Map<String, dynamic> json) {
    final lan = (json['lan'] ?? '').toString().trim();
    return OmniSubtitleTrack(
      id: (json['id'] as num?)?.toInt() ?? 0,
      lan: lan,
      lanDoc: (json['lan_doc'] ?? lan).toString().trim(),
      subtitleUrl: OmniVideoItem.normalizeCoverUrl(
        json['subtitle_url']?.toString(),
      ),
      isAi: (json['ai_status'] as num?)?.toInt() == 2 ||
          lan.startsWith('ai-'),
    );
  }
}

/// Video chapter marker parsed from `/x/player/wbi/v2` (`view_points`).
class OmniVideoChapter {
  final int fromSeconds;
  final int toSeconds;
  final String title;
  final String imgUrl;

  const OmniVideoChapter({
    required this.fromSeconds,
    required this.toSeconds,
    required this.title,
    this.imgUrl = '',
  });

  factory OmniVideoChapter.fromJson(Map<String, dynamic> json) {
    return OmniVideoChapter(
      fromSeconds: (json['from'] as num?)?.toInt() ?? 0,
      toSeconds: (json['to'] as num?)?.toInt() ?? 0,
      title: (json['content'] ?? '').toString().trim(),
      imgUrl: OmniVideoItem.normalizeCoverUrl(json['imgUrl']?.toString()),
    );
  }
}

/// Video TAG metadata from `/x/web-interface/view/detail/tag`.
class OmniVideoTag {
  final int tagId;
  final String tagName;

  const OmniVideoTag({
    required this.tagId,
    required this.tagName,
  });

  factory OmniVideoTag.fromJson(Map<String, dynamic> json) {
    return OmniVideoTag(
      tagId: (json['tag_id'] as num?)?.toInt() ?? 0,
      tagName: (json['tag_name'] ?? '').toString().trim(),
    );
  }
}

/// Aggregated player metadata from `/x/player/wbi/v2` (subtitles + resume + chapters).
class OmniPlayerInfoData {
  final List<OmniSubtitleTrack> subtitles;
  final List<OmniVideoChapter> chapters;
  final int lastPlayTimeMs;
  final int lastPlayCid;

  const OmniPlayerInfoData({
    this.subtitles = const <OmniSubtitleTrack>[],
    this.chapters = const <OmniVideoChapter>[],
    this.lastPlayTimeMs = 0,
    this.lastPlayCid = 0,
  });

  factory OmniPlayerInfoData.fromJson(Map<String, dynamic> json) {
    final subMap = json['subtitle'] as Map<String, dynamic>? ?? const {};
    final rawSubs = subMap['subtitles'] as List<dynamic>? ?? const [];
    final tracks = rawSubs
        .whereType<Map<String, dynamic>>()
        .map(OmniSubtitleTrack.fromJson)
        .where((t) => t.subtitleUrl.isNotEmpty)
        .toList(growable: false);

    final rawViewPoints = json['view_points'] as List<dynamic>? ?? const [];
    final chapters = rawViewPoints
        .whereType<Map<String, dynamic>>()
        .map(OmniVideoChapter.fromJson)
        .where((c) => c.toSeconds > c.fromSeconds && c.title.isNotEmpty)
        .toList(growable: false)
      ..sort((a, b) => a.fromSeconds.compareTo(b.fromSeconds));

    return OmniPlayerInfoData(
      subtitles: tracks,
      chapters: chapters,
      lastPlayTimeMs: (json['last_play_time'] as num?)?.toInt() ?? 0,
      lastPlayCid: (json['last_play_cid'] as num?)?.toInt() ?? 0,
    );
  }
}

/// High-energy curve (`pbp`) data for scrubbing visualization.
class OmniHighEnergyData {
  final double stepSeconds;
  final List<double> events;

  const OmniHighEnergyData({
    required this.stepSeconds,
    required this.events,
  });

  factory OmniHighEnergyData.fromJson(Map<String, dynamic> json) {
    final step = (json['step_sec'] as num?)?.toDouble() ?? 1.0;
    final evMap = json['events'] as Map<String, dynamic>? ?? const {};
    final rawDefault = evMap['default'] as List<dynamic>? ?? const [];
    final events = rawDefault
        .whereType<num>()
        .map((n) => n.toDouble())
        .toList(growable: false);
    return OmniHighEnergyData(
      stepSeconds: step > 0 ? step : 1.0,
      events: events,
    );
  }

  /// Normalizes raw event amplitudes into `0.0..1.0` for smooth rendering.
  List<double> normalizedSamples() {
    if (events.isEmpty) return const <double>[];
    var maxVal = 0.0;
    for (final v in events) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) {
      return List<double>.filled(events.length, 0.0);
    }
    return events
        .map((v) => (v / maxVal).clamp(0.0, 1.0))
        .toList(growable: false);
  }
}

/// Sprite-sheet preview metadata from `/x/player/videoshot`.
class OmniVideoShotData {
  final int imgXLen;
  final int imgYLen;
  final int imgXSize;
  final int imgYSize;
  final List<String> images;
  final List<int> indexSeconds;

  const OmniVideoShotData({
    required this.imgXLen,
    required this.imgYLen,
    required this.imgXSize,
    required this.imgYSize,
    required this.images,
    required this.indexSeconds,
  });

  factory OmniVideoShotData.fromJson(Map<String, dynamic> json) {
    final rawImages = json['image'] as List<dynamic>? ?? const [];
    final rawIndex = json['index'] as List<dynamic>? ?? const [];
    return OmniVideoShotData(
      imgXLen: ((json['img_x_len'] as num?)?.toInt() ?? 10).clamp(1, 50),
      imgYLen: ((json['img_y_len'] as num?)?.toInt() ?? 10).clamp(1, 50),
      imgXSize: ((json['img_x_size'] as num?)?.toInt() ?? 160).clamp(16, 640),
      imgYSize: ((json['img_y_size'] as num?)?.toInt() ?? 90).clamp(16, 360),
      images: rawImages
          .map((e) => OmniVideoItem.normalizeCoverUrl(e?.toString()))
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
      indexSeconds: rawIndex
          .whereType<num>()
          .map((n) => n.toInt())
          .toList(growable: false),
    );
  }

  /// Resolves the sprite-sheet URL and `(col, row)` tile for [seconds].
  ({String imageUrl, int col, int row})? frameForSecond(int seconds) {
    if (images.isEmpty || indexSeconds.isEmpty) return null;
    final perSheet = imgXLen * imgYLen;
    if (perSheet <= 0) return null;

    var low = 0;
    var high = indexSeconds.length - 1;
    var best = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (indexSeconds[mid] <= seconds) {
        best = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }

    final sheetIndex = best ~/ perSheet;
    if (sheetIndex < 0 || sheetIndex >= images.length) return null;
    final offset = best % perSheet;
    return (
      imageUrl: images[sheetIndex],
      col: offset % imgXLen,
      row: offset ~/ imgXLen,
    );
  }
}
