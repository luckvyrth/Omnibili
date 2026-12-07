import 'package:flutter/material.dart';

/// Confidence tier of a detected or fetched skip segment.
enum SponsorConfidence {
  high,
  medium,
}

/// Origin signal that produced a [SponsorSegment].
enum SponsorSegmentSource {
  community,
  danmakuCluster,
  hotComment,
  videoChapter,
}

/// Skip segment produced by community sources or built-in local analyzers.
class SponsorSegment {
  final String uuid;
  final double startSeconds;
  final double endSeconds;
  final String category;
  final String actionType;
  final SponsorConfidence confidence;
  final SponsorSegmentSource source;
  final String sourceDetail;

  const SponsorSegment({
    required this.uuid,
    required this.startSeconds,
    required this.endSeconds,
    required this.category,
    this.actionType = 'skip',
    this.confidence = SponsorConfidence.high,
    this.source = SponsorSegmentSource.community,
    this.sourceDetail = '',
  });

  factory SponsorSegment.fromJson(
    Map<String, dynamic> json, {
    String sourceDetail = '',
  }) {
    final seg = json['segment'] as List<dynamic>? ?? const [];
    final start = seg.isNotEmpty ? (seg[0] as num?)?.toDouble() ?? 0.0 : 0.0;
    final end = seg.length > 1 ? (seg[1] as num?)?.toDouble() ?? start : start;

    return SponsorSegment(
      uuid: (json['UUID'] ?? json['uuid'] ?? '').toString(),
      startSeconds: start,
      endSeconds: end,
      category: (json['category'] ?? 'sponsor').toString(),
      actionType: (json['actionType'] ?? 'skip').toString(),
      confidence: SponsorConfidence.high,
      source: SponsorSegmentSource.community,
      sourceDetail: sourceDetail,
    );
  }

  bool get isSuspect => confidence == SponsorConfidence.medium;

  String get displaySourceLabel => switch (source) {
        SponsorSegmentSource.community => '社区贡献',
        SponsorSegmentSource.danmakuCluster => '弹幕聚类',
        SponsorSegmentSource.hotComment => '热评课代表',
        SponsorSegmentSource.videoChapter => 'UP章节',
      };

  String get compactSourceText {
    final detail = sourceDetail.trim();
    if (detail.isEmpty) return displaySourceLabel;
    return '$displaySourceLabel · $detail';
  }

  bool containsSecond(double seconds) =>
      endSeconds > startSeconds &&
      seconds >= startSeconds &&
      seconds < endSeconds - 0.35;

  static String labelForCategory(String category) {
    return switch (category) {
      'sponsor' => '商业恰饭',
      'selfpromo' => '无偿/自我推广',
      'interaction' => '三连/关注提示',
      'intro' => '片头/过场',
      'outro' => '片尾/鸣谢',
      'preview' => '预告/回顾',
      'filler' => '无聊灌水',
      'music_offtopic' => '非音乐部分',
      _ => category,
    };
  }

  static Color colorForCategory(String category) {
    return switch (category) {
      'sponsor' => const Color(0xFF22C55E),
      'selfpromo' => const Color(0xFFF59E0B),
      'interaction' => const Color(0xFFA855F7),
      'intro' => const Color(0xFF38BDF8),
      'outro' => const Color(0xFF818CF8),
      'preview' => const Color(0xFF0EA5E9),
      'filler' => const Color(0xFF94A3B8),
      _ => const Color(0xFFF97316),
    };
  }

  static Color displayColorForSegment(SponsorSegment segment) {
    if (segment.isSuspect) {
      return const Color(0xFFF59E0B);
    }
    return colorForCategory(segment.category);
  }
}
