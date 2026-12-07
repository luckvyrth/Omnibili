/// Stroke rendering styles supported by Omnibili's danmaku overlay.
enum OmniDanmakuStrokeStyle {
  none('无描边', 'none'),
  shadow('柔和阴影', 'shadow'),
  outline('清晰黑边', 'outline'),
  boldOutline('粗黑描边', 'bold_outline');

  final String label;
  final String storageValue;

  const OmniDanmakuStrokeStyle(this.label, this.storageValue);

  static OmniDanmakuStrokeStyle fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageValue == raw) return v;
    }
    return OmniDanmakuStrokeStyle.shadow;
  }
}

/// Curated danmaku visual & anti-clutter presets selectable in Settings and Player.
enum OmniDanmakuStylePreset {
  classic('classic', 'B站经典', '均衡清晰，日常番剧与综合视频通用'),
  cinema('cinema', '影院轻薄', '低干扰半屏轻透，看电影与纪录片不抢画面'),
  highContrast('high_contrast', '清晰描边', '粗黑描边加粗字号，高光浅色画面依然锐利'),
  minimalTop('minimal_top', '顶部防挡', '仅占上方 1/4 屏并屏蔽底部，绝不遮挡字幕与画面主体'),
  carnival('carnival', '满屏狂欢', '全屏弹幕 + 合并重复刷屏，适合直播与名场面'),
  nightSoft('night_soft', '护眼柔光', '柔和透明度与纯白去彩色，夜间观影更护眼');

  final String id;
  final String label;
  final String description;

  const OmniDanmakuStylePreset(this.id, this.label, this.description);

  static OmniDanmakuStylePreset? fromId(String? id) {
    if (id == null) return null;
    for (final p in values) {
      if (p.id == id) return p;
    }
    return null;
  }

  OmniDanmakuSettings toSettings() {
    switch (this) {
      case OmniDanmakuStylePreset.classic:
        return const OmniDanmakuSettings(
          opacity: 0.90,
          fontSize: 18.0,
          displayArea: 0.75,
          speedScale: 1.0,
          strokeStyle: OmniDanmakuStrokeStyle.shadow,
          fontBold: true,
          protectSubtitles: true,
          presetId: 'classic',
        );
      case OmniDanmakuStylePreset.cinema:
        return const OmniDanmakuSettings(
          opacity: 0.62,
          fontSize: 16.0,
          displayArea: 0.50,
          speedScale: 0.9,
          strokeStyle: OmniDanmakuStrokeStyle.shadow,
          fontBold: false,
          protectSubtitles: true,
          presetId: 'cinema',
        );
      case OmniDanmakuStylePreset.highContrast:
        return const OmniDanmakuSettings(
          opacity: 0.96,
          fontSize: 20.0,
          displayArea: 0.75,
          speedScale: 1.0,
          strokeStyle: OmniDanmakuStrokeStyle.boldOutline,
          fontBold: true,
          protectSubtitles: true,
          presetId: 'high_contrast',
        );
      case OmniDanmakuStylePreset.minimalTop:
        return const OmniDanmakuSettings(
          opacity: 0.78,
          fontSize: 17.0,
          displayArea: 0.25,
          speedScale: 1.0,
          blockBottom: true,
          strokeStyle: OmniDanmakuStrokeStyle.outline,
          fontBold: true,
          protectSubtitles: true,
          presetId: 'minimal_top',
        );
      case OmniDanmakuStylePreset.carnival:
        return const OmniDanmakuSettings(
          opacity: 0.92,
          fontSize: 19.0,
          displayArea: 1.0,
          speedScale: 1.15,
          mergeDuplicates: true,
          strokeStyle: OmniDanmakuStrokeStyle.outline,
          fontBold: true,
          protectSubtitles: false,
          presetId: 'carnival',
        );
      case OmniDanmakuStylePreset.nightSoft:
        return const OmniDanmakuSettings(
          opacity: 0.68,
          fontSize: 18.0,
          displayArea: 0.50,
          speedScale: 0.85,
          blockColor: true,
          strokeStyle: OmniDanmakuStrokeStyle.none,
          fontBold: false,
          protectSubtitles: true,
          presetId: 'night_soft',
        );
    }
  }
}

/// Persistent official Bilibili-style danmaku display & filter settings.
class OmniDanmakuSettings {
  final double opacity;
  final double fontSize;
  final double displayArea; // 0.25, 0.5, 0.75, 1.0
  final double speedScale; // 0.5 .. 2.0
  final bool blockScroll;
  final bool blockTop;
  final bool blockBottom;
  final bool blockColor;
  final bool mergeDuplicates;
  final OmniDanmakuStrokeStyle strokeStyle;
  final bool fontBold;
  final bool protectSubtitles;
  final String presetId;

  const OmniDanmakuSettings({
    this.opacity = 0.9,
    this.fontSize = 18.0,
    this.displayArea = 0.75,
    this.speedScale = 1.0,
    this.blockScroll = false,
    this.blockTop = false,
    this.blockBottom = false,
    this.blockColor = false,
    this.mergeDuplicates = false,
    this.strokeStyle = OmniDanmakuStrokeStyle.shadow,
    this.fontBold = true,
    this.protectSubtitles = true,
    this.presetId = 'classic',
  });

  OmniDanmakuSettings copyWith({
    double? opacity,
    double? fontSize,
    double? displayArea,
    double? speedScale,
    bool? blockScroll,
    bool? blockTop,
    bool? blockBottom,
    bool? blockColor,
    bool? mergeDuplicates,
    OmniDanmakuStrokeStyle? strokeStyle,
    bool? fontBold,
    bool? protectSubtitles,
    String? presetId,
  }) {
    final hasAnyFieldChange = opacity != null ||
        fontSize != null ||
        displayArea != null ||
        speedScale != null ||
        blockScroll != null ||
        blockTop != null ||
        blockBottom != null ||
        blockColor != null ||
        mergeDuplicates != null ||
        strokeStyle != null ||
        fontBold != null ||
        protectSubtitles != null;
    return OmniDanmakuSettings(
      opacity: opacity ?? this.opacity,
      fontSize: fontSize ?? this.fontSize,
      displayArea: displayArea ?? this.displayArea,
      speedScale: speedScale ?? this.speedScale,
      blockScroll: blockScroll ?? this.blockScroll,
      blockTop: blockTop ?? this.blockTop,
      blockBottom: blockBottom ?? this.blockBottom,
      blockColor: blockColor ?? this.blockColor,
      mergeDuplicates: mergeDuplicates ?? this.mergeDuplicates,
      strokeStyle: strokeStyle ?? this.strokeStyle,
      fontBold: fontBold ?? this.fontBold,
      protectSubtitles: protectSubtitles ?? this.protectSubtitles,
      presetId: presetId ?? (hasAnyFieldChange ? 'custom' : this.presetId),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'opacity': opacity,
        'fontSize': fontSize,
        'displayArea': displayArea,
        'speedScale': speedScale,
        'blockScroll': blockScroll,
        'blockTop': blockTop,
        'blockBottom': blockBottom,
        'blockColor': blockColor,
        'mergeDuplicates': mergeDuplicates,
        'strokeStyle': strokeStyle.storageValue,
        'fontBold': fontBold,
        'protectSubtitles': protectSubtitles,
        'presetId': presetId,
      };

  factory OmniDanmakuSettings.fromJson(Map<String, dynamic> json) {
    return OmniDanmakuSettings(
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 0.9).clamp(0.2, 1.0),
      fontSize:
          ((json['fontSize'] as num?)?.toDouble() ?? 18.0).clamp(14.0, 28.0),
      displayArea:
          ((json['displayArea'] as num?)?.toDouble() ?? 0.75).clamp(0.25, 1.0),
      speedScale:
          ((json['speedScale'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.0),
      blockScroll: json['blockScroll'] == true,
      blockTop: json['blockTop'] == true,
      blockBottom: json['blockBottom'] == true,
      blockColor: json['blockColor'] == true,
      mergeDuplicates: json['mergeDuplicates'] == true,
      strokeStyle: OmniDanmakuStrokeStyle.fromStorage(
        json['strokeStyle']?.toString(),
      ),
      fontBold: json['fontBold'] is bool ? json['fontBold'] as bool : true,
      protectSubtitles: json['protectSubtitles'] is bool
          ? json['protectSubtitles'] as bool
          : true,
      presetId: (json['presetId']?.toString().trim().isNotEmpty ?? false)
          ? json['presetId'].toString().trim()
          : 'classic',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OmniDanmakuSettings &&
        other.opacity == opacity &&
        other.fontSize == fontSize &&
        other.displayArea == displayArea &&
        other.speedScale == speedScale &&
        other.blockScroll == blockScroll &&
        other.blockTop == blockTop &&
        other.blockBottom == blockBottom &&
        other.blockColor == blockColor &&
        other.mergeDuplicates == mergeDuplicates &&
        other.strokeStyle == strokeStyle &&
        other.fontBold == fontBold &&
        other.protectSubtitles == protectSubtitles &&
        other.presetId == presetId;
  }

  @override
  int get hashCode => Object.hash(
        opacity,
        fontSize,
        displayArea,
        speedScale,
        blockScroll,
        blockTop,
        blockBottom,
        blockColor,
        mergeDuplicates,
        strokeStyle,
        fontBold,
        protectSubtitles,
        presetId,
      );
}
