import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/danmaku_settings.dart';
import '../models/player_shortcuts.dart';
import '../models/user_profile.dart';
import '../models/video_detail.dart';
import '../network/bili_api_service.dart';
import '../network/network_config.dart';
import '../storage/key_value_storage.dart';

/// Playlist & multi-P playback order modes.
enum OmniPlayMode {
  sequential('顺序播放', 'sequential'),
  listLoop('列表循环', 'listLoop'),
  singleLoop('单曲循环', 'singleLoop'),
  shuffle('随机播放', 'shuffle'),
  reverse('倒序连播', 'reverse');

  final String label;
  final String storageValue;

  const OmniPlayMode(this.label, this.storageValue);

  static OmniPlayMode fromStorage(String? raw) {
    for (final m in values) {
      if (m.storageValue == raw) return m;
    }
    return OmniPlayMode.sequential;
  }
}

/// Liquid Glass blur strength presets (desktop-tuned Gaussian sigma).
enum OmniGlassStrength {
  subtle('柔和', 'subtle', 7.0),
  standard('标准', 'standard', 12.0),
  strong('浓郁', 'strong', 18.0);

  final String label;
  final String storageValue;
  final double blurSigma;

  const OmniGlassStrength(this.label, this.storageValue, this.blurSigma);

  static OmniGlassStrength fromStorage(String? raw) {
    for (final s in values) {
      if (s.storageValue == raw) return s;
    }
    return OmniGlassStrength.standard;
  }
}

/// Configurable transition animation style when opening or switching videos.
enum OmniVideoTransitionStyle {
  smooth('流畅缩放', 'smooth'),
  slide('滑动切页', 'slide'),
  fade('轻柔淡入', 'fade'),
  none('关闭', 'none');

  final String label;
  final String storageValue;

  const OmniVideoTransitionStyle(this.label, this.storageValue);

  static OmniVideoTransitionStyle fromStorage(String? raw) {
    for (final s in values) {
      if (s.storageValue == raw) return s;
    }
    return OmniVideoTransitionStyle.smooth;
  }
}

/// Selectable video player scrub-bar visual styles configured in Settings.
enum OmniProgressBarStyle {
  classic('经典圆点', 'classic', '3px 细轨悬停加粗，圆点滑块带外圈微光'),
  biliTv('小电视萌标', 'bili_tv', '粉渐变轨道搭配 B 站官方小电视徽标滑块'),
  liquidGlass('液态琉璃', 'liquid_glass', '方案 A 半透磨砂槽与樱花粉到哔哩蓝流光'),
  minimal('苹果极简', 'minimal', '平时 3px 无滑块细线，悬停膨胀成 7px 药丸'),
  segmented('章节分段', 'segmented', '按视频章节分段，悬停哪段独立弹出加粗'),
  pbpGlow('高能一体化', 'pbp_glow', '高能曲线融进进度条本体随播放实时染色'),
  md3Wavy('MD3 静态波浪', 'md3_wavy', 'Google MD3 静态正弦波浪与贴合广告跳过段'),
  md3Gap('MD3 断点把手', 'md3_gap', 'Google MD3 竖向胶囊把手带 4px 断点与停靠圆点'),
  md3Thick('MD3 粗胶囊', 'md3_thick', 'Pixel 厚实粗胶囊轨道，广告跳过段醒目清晰'),
  barEq('声波柱阵', 'bar_eq', 'SoundCloud 风格等距竖柱，片头广告独立染色'),
  auroraGlow('极光光刃', 'aurora_glow', '粉紫青三色极光渐变与彗星光晕播放头'),
  dotMatrix('Nothing 点阵', 'dot_matrix', '等距微粒点阵轨道搭配双环准星滑块');

  final String label;
  final String storageValue;
  final String description;

  const OmniProgressBarStyle(this.label, this.storageValue, this.description);

  static OmniProgressBarStyle fromStorage(String? raw) {
    for (final s in values) {
      if (s.storageValue == raw) return s;
    }
    return OmniProgressBarStyle.classic;
  }
}

/// Configurable video feed grid & card layout density.
enum OmniCardDensity {
  compact('compact', '紧凑', '更多列数与紧凑间距，一屏浏览更多内容'),
  standard('standard', '标准', '均衡留白与信息密度，方案 A 推荐默认'),
  comfortable('comfortable', '宽松', '更大封面画幅与舒展间距，适合宽屏沉浸浏览');

  final String storageValue;
  final String label;
  final String description;

  const OmniCardDensity(this.storageValue, this.label, this.description);

  static OmniCardDensity fromStorage(String? raw) {
    for (final d in values) {
      if (d.storageValue == raw) return d;
    }
    return OmniCardDensity.standard;
  }

  int columnsForWidth(double width) {
    final base = width < 640
        ? 2
        : width < 980
            ? 3
            : width < 1360
                ? 4
                : 5;
    switch (this) {
      case OmniCardDensity.compact:
        return (base + 1).clamp(2, 6);
      case OmniCardDensity.standard:
        return base;
      case OmniCardDensity.comfortable:
        return (base - 1).clamp(1, 4);
    }
  }

  double get crossAxisSpacing => switch (this) {
        OmniCardDensity.compact => 12.0,
        OmniCardDensity.standard => 16.0,
        OmniCardDensity.comfortable => 20.0,
      };

  double get mainAxisSpacing => switch (this) {
        OmniCardDensity.compact => 14.0,
        OmniCardDensity.standard => 18.0,
        OmniCardDensity.comfortable => 22.0,
      };

  double get childAspectRatio => switch (this) {
        OmniCardDensity.compact => 16 / 15.6,
        OmniCardDensity.standard => 16 / 16.0,
        OmniCardDensity.comfortable => 16 / 15.6,
      };

  double get coverInset => switch (this) {
        OmniCardDensity.compact => 6.0,
        OmniCardDensity.standard => 8.0,
        OmniCardDensity.comfortable => 10.0,
      };

  double get bodyPaddingH => switch (this) {
        OmniCardDensity.compact => 8.0,
        OmniCardDensity.standard => 10.0,
        OmniCardDensity.comfortable => 12.0,
      };

  double get bodyPaddingV => switch (this) {
        OmniCardDensity.compact => 7.0,
        OmniCardDensity.standard => 9.0,
        OmniCardDensity.comfortable => 11.0,
      };

  double get avatarSize => switch (this) {
        OmniCardDensity.compact => 22.0,
        OmniCardDensity.standard => 26.0,
        OmniCardDensity.comfortable => 28.0,
      };

  double get titleFontSize => switch (this) {
        OmniCardDensity.compact => 12.5,
        OmniCardDensity.standard => 13.5,
        OmniCardDensity.comfortable => 14.0,
      };
}

/// Application-wide state controller for Pure Mode, ThemeMode, NetworkConfig,
/// and authenticated user session.
class AppController extends ChangeNotifier {
  static const String _pureModeKey = 'app_pure_mode';
  static const String _themeModeKey = 'app_theme_mode';
  static const String _networkConfigKey = 'app_network_config_v1';
  static const String _exitOnCloseKey = 'app_exit_on_close';
  static const String _fontFamilyKey = 'app_font_family_v1';
  static const String _fontScaleKey = 'app_font_scale_v1';
  static const String _accentColorKey = 'app_accent_color_v1';
  static const String _sidebarCollapsedKey = 'app_sidebar_collapsed_v1';
  static const String _sidebarOrderKey = 'app_sidebar_order_v1';
  static const String _hiddenSidebarKey = 'app_sidebar_hidden_v1';
  static const String _showEndRecommendationsKey =
      'app_show_end_recommendations_v1';
  static const String _autoPlayNextKey = 'app_auto_play_next_v1';
  static const String _enableResumePlaybackKey =
      'app_enable_resume_playback_v1';
  static const String _showHighEnergyBarKey = 'app_show_high_energy_bar_v1';
  static const String _progressBarStyleKey = 'app_progress_bar_style_v1';
  static const String _progressBarAutoHideThumbKey =
      'app_progress_bar_auto_hide_thumb_v1';
  static const String _progressBarBottomHairlineKey =
      'app_progress_bar_bottom_hairline_v1';
  static const String _progressBarSponsorSegmentsKey =
      'app_progress_bar_sponsor_segments_v1';
  static const String _defaultQualityQnKey = 'app_default_quality_qn_v1';
  static const String _preferredCodecKey = 'app_preferred_codec_v1';
  static const String _subtitleFontSizeKey = 'app_subtitle_font_size_v1';
  static const String _rememberPlaybackSpeedKey = 'app_remember_speed_v1';
  static const String _lastPlaybackSpeedKey = 'app_last_speed_v1';
  static const String _lastPlayerVolumeKey = 'app_last_volume_v1';
  static const String _playbackProgressKey = 'app_playback_progress_v1';
  static const String _hwdecModeKey = 'app_hwdec_mode_v1';
  static const String _showDiscoveryTabsKey = 'app_show_discovery_tabs_v1';
  static const String _autoSkipPgcOpEdKey = 'app_auto_skip_pgc_oped_v1';
  static const String _playerWindowLimitKey = 'app_player_window_limit_v1';
  static const String _pauseOtherWindowsOnOpenKey =
      'app_pause_other_windows_on_open_v1';
  static const String _playModeKey = 'app_play_mode_v1';
  static const String _liquidGlassEnabledKey = 'app_liquid_glass_enabled_v1';
  static const String _glassStrengthKey = 'app_liquid_glass_strength_v1';
  static const String _glassOpacityKey = 'app_liquid_glass_opacity_v1';
  static const String _glassRefractionKey = 'app_liquid_glass_refraction_v1';
  static const String _videoTransitionStyleKey =
      'app_video_transition_style_v1';
  static const String _videoTransitionDurationMsKey =
      'app_video_transition_duration_ms_v1';
  static const String _preferredAudioQualityKey =
      'app_preferred_audio_quality_v1';
  static const String _playerControlOrderKey = 'app_player_control_order_v1';
  static const String _hiddenPlayerControlsKey =
      'app_player_control_hidden_v1';
  static const String _searchHistoryKey = 'app_search_history_v1';
  static const String _autoCheckUpdatesKey = 'auto_check_updates';
  static const String _dismissedUpdateVersionKey = 'dismissed_update_version';
  static const String danmakuSettingsStorageKey = 'player_danmaku_settings_v1';
  static const String playerShortcutsStorageKey = 'app_player_shortcuts_v1';
  static const String _cardDensityKey = 'app_card_density_v1';
  static const String _cardHoverPreviewKey = 'app_card_hover_preview_v1';
  static const int _maxProgressEntries = 100;
  static const int _maxSearchHistoryEntries = 20;

  static const List<String> defaultPlayerControlOrder = <String>[
    'subtitle',
    'quality',
    'speed',
    'volume',
    'sponsor_block',
    'downloader',
    'mpv_shaders',
    'play_mode',
    'audio_only',
    'sleep_timer',
    'aspect_fit',
    'mirror',
    'screenshot',
    'pip',
  ];

  static const List<String> defaultSidebarOrder = <String>[
    'recommend',
    'dynamics',
    'listen',
    'swipe',
    'plugins',
    'mine',
  ];

  final KeyValueStorage storage;
  final BiliApiService apiService;

  bool _pureMode = true;
  bool _exitOnWindowClose = true;
  bool _showEndRecommendations = true;
  bool _autoPlayNext = false;
  bool _enableResumePlayback = true;
  bool _showHighEnergyBar = true;
  OmniProgressBarStyle _progressBarStyle = OmniProgressBarStyle.classic;
  bool _progressBarAutoHideThumb = false;
  bool _progressBarBottomHairline = true;
  bool _progressBarShowSponsorSegments = true;
  int _defaultQualityQn = 80;
  String _preferredCodec = 'hevc';
  double _subtitleFontSize = 18.0;
  bool _rememberPlaybackSpeed = true;
  double _lastPlaybackSpeed = 1.0;
  double _lastPlayerVolume = 1.0;
  String _hwdecMode = 'auto-safe';
  bool _showDiscoveryTabs = true;
  bool _autoSkipPgcOpEd = false;
  int _playerWindowLimit = 0;
  bool _pauseOtherWindowsOnOpen = true;
  OmniPlayMode _playMode = OmniPlayMode.sequential;
  final List<String> _searchHistory = <String>[];
  final Map<String, int> _playbackProgress = <String, int>{};
  ThemeMode _themeMode = ThemeMode.system;
  bool _liquidGlassEnabled = true;
  OmniGlassStrength _glassStrength = OmniGlassStrength.standard;
  double _glassOpacity = 0.76;
  double _glassRefraction = 0.55;
  OmniVideoTransitionStyle _videoTransitionStyle =
      OmniVideoTransitionStyle.smooth;
  int _videoTransitionDurationMs = 260;
  OmniAudioQuality _preferredAudioQuality = OmniAudioQuality.hires;
  List<String> _playerControlOrder =
      List<String>.from(defaultPlayerControlOrder);
  Set<String> _hiddenPlayerControlIds = <String>{};
  String _fontFamilyId = 'msyh_ui';
  double _fontScale = 1.0;
  int _accentColorValue = 0xFFFA7298;
  bool _sidebarCollapsed = false;
  List<String> _sidebarOrder = List<String>.from(defaultSidebarOrder);
  Set<String> _hiddenSidebarIds = <String>{'recommend'};
  NetworkConfig _networkConfig = const NetworkConfig();
  OmniUserProfile _currentUser = OmniUserProfile.guest;
  bool _isCheckingAuth = false;
  bool _isDisposed = false;
  bool _autoCheckUpdates = true;
  String _dismissedUpdateVersion = '';
  OmniDanmakuSettings _danmakuSettings = const OmniDanmakuSettings();
  OmniPlayerShortcuts _playerShortcuts = const OmniPlayerShortcuts();
  OmniCardDensity _cardDensity = OmniCardDensity.standard;
  bool _cardHoverPreviewEnabled = true;

  AppController({
    required this.storage,
    required this.apiService,
  });

  bool get pureMode => _pureMode;
  bool get exitOnWindowClose => _exitOnWindowClose;
  bool get showEndRecommendations => _showEndRecommendations;
  bool get autoPlayNext => _autoPlayNext;
  bool get enableResumePlayback => _enableResumePlayback;
  bool get showHighEnergyBar => _showHighEnergyBar;
  OmniProgressBarStyle get progressBarStyle => _progressBarStyle;
  bool get progressBarAutoHideThumb => _progressBarAutoHideThumb;
  bool get progressBarBottomHairline => _progressBarBottomHairline;
  bool get progressBarShowSponsorSegments => _progressBarShowSponsorSegments;
  int get defaultQualityQn => _defaultQualityQn;
  String get preferredCodec => _preferredCodec;
  double get subtitleFontSize => _subtitleFontSize;
  bool get rememberPlaybackSpeed => _rememberPlaybackSpeed;
  double get lastPlaybackSpeed => _lastPlaybackSpeed;
  double get lastPlayerVolume => _lastPlayerVolume;
  String get hwdecMode => _hwdecMode;
  bool get showDiscoveryTabs => _showDiscoveryTabs;
  bool get autoSkipPgcOpEd => _autoSkipPgcOpEd;
  int get playerWindowLimit => _playerWindowLimit;
  bool get pauseOtherWindowsOnOpen => _pauseOtherWindowsOnOpen;
  bool get autoCheckUpdates => _autoCheckUpdates;
  String get dismissedUpdateVersion => _dismissedUpdateVersion;
  OmniDanmakuSettings get danmakuSettings => _danmakuSettings;
  OmniPlayerShortcuts get playerShortcuts => _playerShortcuts;
  OmniCardDensity get cardDensity => _cardDensity;
  bool get cardHoverPreviewEnabled => _cardHoverPreviewEnabled;
  OmniPlayMode get playMode => _playMode;
  List<String> get searchHistory => List<String>.unmodifiable(_searchHistory);
  ThemeMode get themeMode => _themeMode;
  bool get liquidGlassEnabled => _liquidGlassEnabled;
  OmniGlassStrength get glassStrength => _glassStrength;
  double get glassOpacity => _glassOpacity;
  double get glassRefraction => _glassRefraction;
  OmniVideoTransitionStyle get videoTransitionStyle => _videoTransitionStyle;
  int get videoTransitionDurationMs => _videoTransitionDurationMs;
  OmniAudioQuality get preferredAudioQuality => _preferredAudioQuality;
  List<String> get playerControlOrder =>
      List<String>.unmodifiable(_playerControlOrder);
  Set<String> get hiddenPlayerControlIds =>
      Set<String>.unmodifiable(_hiddenPlayerControlIds);
  bool isPlayerControlVisible(String id) =>
      !_hiddenPlayerControlIds.contains(id);
  String get fontFamilyId => _fontFamilyId;
  double get fontScale => _fontScale;
  int get accentColorValue => _accentColorValue;
  bool get sidebarCollapsed => _sidebarCollapsed;
  List<String> get sidebarOrder => List<String>.unmodifiable(_sidebarOrder);
  Set<String> get hiddenSidebarIds => Set<String>.unmodifiable(_hiddenSidebarIds);
  List<String> get visibleSidebarIds {
    final visible = _sidebarOrder
        .where((id) => !_hiddenSidebarIds.contains(id))
        .toList(growable: false);
    if (visible.isEmpty) {
      return const <String>['dynamics'];
    }
    return visible;
  }

  NetworkConfig get networkConfig => _networkConfig;
  OmniUserProfile get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser.isLogin;
  bool get isCheckingAuth => _isCheckingAuth;

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Loads persisted settings and initializes the Bilibili API client.
  Future<void> init({bool skipNetworkAuthRefresh = false}) async {
    final pureRaw = await storage.readString(_pureModeKey);
    if (pureRaw == 'false') {
      _pureMode = false;
      _hiddenSidebarIds.remove('recommend');
    }

    final exitRaw = await storage.readString(_exitOnCloseKey);
    if (exitRaw == 'false') {
      _exitOnWindowClose = false;
    }

    final endRecRaw = await storage.readString(_showEndRecommendationsKey);
    if (endRecRaw == 'false') {
      _showEndRecommendations = false;
    }

    final autoPlayRaw = await storage.readString(_autoPlayNextKey);
    if (autoPlayRaw == 'true') {
      _autoPlayNext = true;
    }

    final resumeRaw = await storage.readString(_enableResumePlaybackKey);
    if (resumeRaw == 'false') {
      _enableResumePlayback = false;
    }

    final highEnergyRaw = await storage.readString(_showHighEnergyBarKey);
    if (highEnergyRaw == 'false') {
      _showHighEnergyBar = false;
    }

    _progressBarStyle = OmniProgressBarStyle.fromStorage(
      await storage.readString(_progressBarStyleKey),
    );
    final autoHideThumbRaw = await storage.readString(
      _progressBarAutoHideThumbKey,
    );
    if (autoHideThumbRaw == 'true') {
      _progressBarAutoHideThumb = true;
    }
    final bottomHairlineRaw = await storage.readString(
      _progressBarBottomHairlineKey,
    );
    if (bottomHairlineRaw == 'false') {
      _progressBarBottomHairline = false;
    }
    final sponsorSegmentsRaw = await storage.readString(
      _progressBarSponsorSegmentsKey,
    );
    if (sponsorSegmentsRaw == 'false') {
      _progressBarShowSponsorSegments = false;
    }

    final autoUpdateRaw = await storage.readString(_autoCheckUpdatesKey);
    if (autoUpdateRaw == 'false') {
      _autoCheckUpdates = false;
    }
    final dismissedUpdateRaw =
        await storage.readString(_dismissedUpdateVersionKey);
    if (dismissedUpdateRaw != null) {
      _dismissedUpdateVersion = dismissedUpdateRaw.trim();
    }

    final danmakuRaw = await storage.readString(danmakuSettingsStorageKey);
    if (danmakuRaw != null && danmakuRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(danmakuRaw);
        if (decoded is Map<String, dynamic>) {
          _danmakuSettings = OmniDanmakuSettings.fromJson(decoded);
        }
      } catch (_) {}
    }

    final shortcutsRaw = await storage.readString(playerShortcutsStorageKey);
    if (shortcutsRaw != null && shortcutsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(shortcutsRaw);
        if (decoded is Map<String, dynamic>) {
          _playerShortcuts = OmniPlayerShortcuts.fromJson(decoded);
        }
      } catch (_) {}
    }

    _cardDensity = OmniCardDensity.fromStorage(
      await storage.readString(_cardDensityKey),
    );
    final hoverPreviewRaw = await storage.readString(_cardHoverPreviewKey);
    if (hoverPreviewRaw == 'false') {
      _cardHoverPreviewEnabled = false;
    }

    final qnRaw = int.tryParse(await storage.readString(_defaultQualityQnKey) ?? '');
    if (qnRaw != null && qnRaw > 0) {
      _defaultQualityQn = qnRaw;
    }

    final codecRaw = await storage.readString(_preferredCodecKey);
    if (codecRaw == 'av1' || codecRaw == 'hevc' || codecRaw == 'avc') {
      _preferredCodec = codecRaw!;
    }

    final subFontRaw =
        double.tryParse(await storage.readString(_subtitleFontSizeKey) ?? '');
    if (subFontRaw != null) {
      _subtitleFontSize = subFontRaw.clamp(14.0, 28.0);
    }

    final remSpeedRaw = await storage.readString(_rememberPlaybackSpeedKey);
    if (remSpeedRaw == 'false') {
      _rememberPlaybackSpeed = false;
    }

    final speedRaw =
        double.tryParse(await storage.readString(_lastPlaybackSpeedKey) ?? '');
    if (speedRaw != null) {
      _lastPlaybackSpeed = speedRaw.clamp(0.5, 3.0);
    }

    final volRaw =
        double.tryParse(await storage.readString(_lastPlayerVolumeKey) ?? '');
    if (volRaw != null) {
      _lastPlayerVolume = volRaw.clamp(0.0, 1.0);
    }

    final hwdecRaw = await storage.readString(_hwdecModeKey);
    if (hwdecRaw == 'auto-safe' || hwdecRaw == 'd3d11va' || hwdecRaw == 'no') {
      _hwdecMode = hwdecRaw!;
    }

    final discoveryRaw = await storage.readString(_showDiscoveryTabsKey);
    if (discoveryRaw == 'false') {
      _showDiscoveryTabs = false;
    }

    final skipOpEdRaw = await storage.readString(_autoSkipPgcOpEdKey);
    if (skipOpEdRaw == 'true') {
      _autoSkipPgcOpEd = true;
    }

    final windowLimitRaw =
        int.tryParse(await storage.readString(_playerWindowLimitKey) ?? '');
    if (windowLimitRaw != null) {
      _playerWindowLimit = windowLimitRaw.clamp(0, 5);
    }

    final pauseOthersRaw =
        await storage.readString(_pauseOtherWindowsOnOpenKey);
    if (pauseOthersRaw == 'false') {
      _pauseOtherWindowsOnOpen = false;
    }

    _playMode = OmniPlayMode.fromStorage(await storage.readString(_playModeKey));

    final searchHistRaw = await storage.readString(_searchHistoryKey);
    if (searchHistRaw != null && searchHistRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(searchHistRaw);
        if (decoded is List) {
          _searchHistory
            ..clear()
            ..addAll(
              decoded
                  .map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty)
                  .take(_maxSearchHistoryEntries),
            );
        }
      } catch (_) {}
    }

    final progressRaw = await storage.readString(_playbackProgressKey);
    if (progressRaw != null && progressRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(progressRaw);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            final val = (entry.value as num?)?.toInt();
            if (val != null && val > 0) {
              _playbackProgress[entry.key] = val;
            }
          }
        }
      } catch (_) {}
    }

    final themeRaw = await storage.readString(_themeModeKey);
    _themeMode = switch (themeRaw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final glassRaw = await storage.readString(_liquidGlassEnabledKey);
    if (glassRaw == 'false') {
      _liquidGlassEnabled = false;
    }

    _glassStrength = OmniGlassStrength.fromStorage(
      await storage.readString(_glassStrengthKey),
    );

    final opacityRaw =
        double.tryParse(await storage.readString(_glassOpacityKey) ?? '');
    if (opacityRaw != null) {
      _glassOpacity = opacityRaw.clamp(0.20, 0.95);
    }

    final refractionRaw =
        double.tryParse(await storage.readString(_glassRefractionKey) ?? '');
    if (refractionRaw != null) {
      _glassRefraction = refractionRaw.clamp(0.0, 1.0);
    }

    _videoTransitionStyle = OmniVideoTransitionStyle.fromStorage(
      await storage.readString(_videoTransitionStyleKey),
    );
    final transitionMsRaw = int.tryParse(
      await storage.readString(_videoTransitionDurationMsKey) ?? '',
    );
    if (transitionMsRaw != null) {
      _videoTransitionDurationMs = transitionMsRaw.clamp(120, 480);
    }

    _preferredAudioQuality = OmniAudioQuality.fromStorage(
      await storage.readString(_preferredAudioQualityKey),
    );

    final ctrlOrderRaw = await storage.readString(_playerControlOrderKey);
    if (ctrlOrderRaw != null && ctrlOrderRaw.isNotEmpty) {
      try {
        final decoded = <String>[];
        for (final raw in jsonDecode(ctrlOrderRaw) as List<dynamic>) {
          final id = raw.toString();
          if (defaultPlayerControlOrder.contains(id) && !decoded.contains(id)) {
            decoded.add(id);
          }
        }
        for (final id in defaultPlayerControlOrder) {
          if (!decoded.contains(id)) decoded.add(id);
        }
        if (decoded.isNotEmpty) _playerControlOrder = decoded;
      } catch (_) {}
    }

    final hiddenCtrlRaw = await storage.readString(_hiddenPlayerControlsKey);
    if (hiddenCtrlRaw != null && hiddenCtrlRaw.isNotEmpty) {
      try {
        final decoded = <String>{};
        for (final raw in jsonDecode(hiddenCtrlRaw) as List<dynamic>) {
          final id = raw.toString();
          if (defaultPlayerControlOrder.contains(id)) {
            decoded.add(id);
          }
        }
        _hiddenPlayerControlIds = decoded;
      } catch (_) {}
    }

    final fontRaw = await storage.readString(_fontFamilyKey);
    if (fontRaw != null && fontRaw.isNotEmpty) {
      _fontFamilyId = fontRaw;
    }

    final fontScaleRaw = await storage.readString(_fontScaleKey);
    final parsedScale = double.tryParse(fontScaleRaw ?? '');
    if (parsedScale != null) {
      _fontScale = parsedScale.clamp(0.85, 1.35);
    }

    final accentRaw = await storage.readString(_accentColorKey);
    final accentInt = int.tryParse(accentRaw ?? '');
    if (accentInt != null) {
      _accentColorValue = accentInt;
    }

    final collapsedRaw = await storage.readString(_sidebarCollapsedKey);
    if (collapsedRaw == 'true') {
      _sidebarCollapsed = true;
    }

    final orderRaw = await storage.readString(_sidebarOrderKey);
    if (orderRaw != null && orderRaw.isNotEmpty) {
      try {
        final decoded = <String>[];
        for (final raw in jsonDecode(orderRaw) as List<dynamic>) {
          final id = raw.toString() == 'history' ? 'mine' : raw.toString();
          if (defaultSidebarOrder.contains(id) && !decoded.contains(id)) {
            decoded.add(id);
          }
        }
        for (final id in defaultSidebarOrder) {
          if (!decoded.contains(id)) decoded.add(id);
        }
        if (decoded.isNotEmpty) _sidebarOrder = decoded;
      } catch (_) {}
    }

    final hiddenRaw = await storage.readString(_hiddenSidebarKey);
    if (hiddenRaw != null && hiddenRaw.isNotEmpty) {
      try {
        final decoded = <String>{};
        for (final raw in jsonDecode(hiddenRaw) as List<dynamic>) {
          final id = raw.toString() == 'history' ? 'mine' : raw.toString();
          if (defaultSidebarOrder.contains(id)) {
            decoded.add(id);
          }
        }
        if (_pureMode) {
          decoded.add('recommend');
        } else {
          decoded.remove('recommend');
        }
        if (decoded.length < defaultSidebarOrder.length) {
          _hiddenSidebarIds = decoded;
        }
      } catch (_) {}
    }

    final netRaw = await storage.readString(_networkConfigKey);
    if (netRaw != null && netRaw.isNotEmpty) {
      _networkConfig = _decodeNetworkConfig(netRaw);
    }
    apiService.updateNetworkConfig(_networkConfig);

    if (!skipNetworkAuthRefresh) {
      await apiService.initialize();
      unawaited(apiService.activateBuvid());
      await refreshUser();
    }
    _safeNotify();
  }

  Future<void> refreshUser() async {
    _isCheckingAuth = true;
    _safeNotify();
    try {
      final result = await apiService.fetchUserProfile();
      if (result is ApiSuccess<OmniUserProfile>) {
        _currentUser = result.data;
        if (_currentUser.isLogin && _currentUser.mid > 0) {
          await apiService.saveCurrentAccountToVault(
            mid: _currentUser.mid,
            uname: _currentUser.uname,
            faceUrl: _currentUser.faceUrl,
          );
        }
      }
    } finally {
      _isCheckingAuth = false;
      _safeNotify();
    }
  }

  Future<void> setPureMode(bool value) async {
    if (_pureMode == value) return;
    _pureMode = value;
    if (value) {
      _hiddenSidebarIds.add('recommend');
    } else {
      _hiddenSidebarIds.remove('recommend');
    }
    _safeNotify();
    await storage.writeString(_pureModeKey, value.toString());
    await storage.writeString(
      _hiddenSidebarKey,
      jsonEncode(_hiddenSidebarIds.toList(growable: false)),
    );
  }

  Future<void> setFontFamilyId(String id) async {
    if (_fontFamilyId == id) return;
    _fontFamilyId = id;
    _safeNotify();
    await storage.writeString(_fontFamilyKey, id);
  }

  Future<void> setFontScale(double value) async {
    final clamped = double.parse(value.clamp(0.85, 1.35).toStringAsFixed(2));
    if (_fontScale == clamped) return;
    _fontScale = clamped;
    _safeNotify();
    await storage.writeString(_fontScaleKey, clamped.toString());
  }

  Future<void> setAccentColorValue(int argb) async {
    if (_accentColorValue == argb) return;
    _accentColorValue = argb;
    _safeNotify();
    await storage.writeString(_accentColorKey, argb.toString());
  }

  Future<void> setVideoTransitionStyle(OmniVideoTransitionStyle style) async {
    if (_videoTransitionStyle == style) return;
    _videoTransitionStyle = style;
    _safeNotify();
    await storage.writeString(_videoTransitionStyleKey, style.storageValue);
  }

  Future<void> setVideoTransitionDurationMs(int ms) async {
    final clamped = ms.clamp(120, 480);
    if (_videoTransitionDurationMs == clamped) return;
    _videoTransitionDurationMs = clamped;
    _safeNotify();
    await storage.writeString(_videoTransitionDurationMsKey, clamped.toString());
  }

  Future<void> setPreferredAudioQuality(OmniAudioQuality quality) async {
    if (_preferredAudioQuality == quality) return;
    _preferredAudioQuality = quality;
    _safeNotify();
    await storage.writeString(_preferredAudioQualityKey, quality.storageValue);
  }

  Future<void> setSidebarCollapsed(bool value) async {
    if (_sidebarCollapsed == value) return;
    _sidebarCollapsed = value;
    _safeNotify();
    await storage.writeString(_sidebarCollapsedKey, value.toString());
  }

  Future<void> toggleSidebarCollapsed() =>
      setSidebarCollapsed(!_sidebarCollapsed);

  Future<void> reorderSidebarSection(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _sidebarOrder.length) {
      return;
    }
    var targetIndex = newIndex;
    if (targetIndex > oldIndex && targetIndex == _sidebarOrder.length) {
      targetIndex -= 1;
    } else if (targetIndex > oldIndex &&
        targetIndex < _sidebarOrder.length &&
        oldIndex < targetIndex) {
      // Support both ReorderableListView (newIndex > oldIndex is post-removal+1
      // only when called with target >= length; clamp safely).
    }
    targetIndex = targetIndex.clamp(0, _sidebarOrder.length - 1);
    if (oldIndex == targetIndex) return;
    final moved = _sidebarOrder.removeAt(oldIndex);
    _sidebarOrder.insert(targetIndex, moved);
    _safeNotify();
    await storage.writeString(_sidebarOrderKey, jsonEncode(_sidebarOrder));
  }

  Future<void> setSidebarSectionVisible(String id, bool visible) async {
    if (!defaultSidebarOrder.contains(id)) return;
    if (!visible) {
      final remaining =
          _sidebarOrder.where((s) => s != id && !_hiddenSidebarIds.contains(s));
      if (remaining.isEmpty) return;
      _hiddenSidebarIds.add(id);
    } else {
      _hiddenSidebarIds.remove(id);
    }
    if (id == 'recommend') {
      _pureMode = !visible;
      await storage.writeString(_pureModeKey, _pureMode.toString());
    }
    _safeNotify();
    await storage.writeString(
      _hiddenSidebarKey,
      jsonEncode(_hiddenSidebarIds.toList(growable: false)),
    );
  }

  Future<void> setExitOnWindowClose(bool value) async {
    if (_exitOnWindowClose == value) return;
    _exitOnWindowClose = value;
    _safeNotify();
    await storage.writeString(_exitOnCloseKey, value.toString());
  }

  Future<void> setShowEndRecommendations(bool value) async {
    if (_showEndRecommendations == value) return;
    _showEndRecommendations = value;
    _safeNotify();
    await storage.writeString(_showEndRecommendationsKey, value.toString());
  }

  Future<void> setAutoPlayNext(bool value) async {
    if (_autoPlayNext == value) return;
    _autoPlayNext = value;
    _safeNotify();
    await storage.writeString(_autoPlayNextKey, value.toString());
  }

  Future<void> setEnableResumePlayback(bool value) async {
    if (_enableResumePlayback == value) return;
    _enableResumePlayback = value;
    _safeNotify();
    await storage.writeString(_enableResumePlaybackKey, value.toString());
  }

  Future<void> setShowHighEnergyBar(bool value) async {
    if (_showHighEnergyBar == value) return;
    _showHighEnergyBar = value;
    _safeNotify();
    await storage.writeString(_showHighEnergyBarKey, value.toString());
  }

  Future<void> setProgressBarStyle(OmniProgressBarStyle style) async {
    if (_progressBarStyle == style) return;
    _progressBarStyle = style;
    _safeNotify();
    await storage.writeString(_progressBarStyleKey, style.storageValue);
  }

  Future<void> setProgressBarAutoHideThumb(bool value) async {
    if (_progressBarAutoHideThumb == value) return;
    _progressBarAutoHideThumb = value;
    _safeNotify();
    await storage.writeString(_progressBarAutoHideThumbKey, value.toString());
  }

  Future<void> setProgressBarBottomHairline(bool value) async {
    if (_progressBarBottomHairline == value) return;
    _progressBarBottomHairline = value;
    _safeNotify();
    await storage.writeString(_progressBarBottomHairlineKey, value.toString());
  }

  Future<void> setProgressBarShowSponsorSegments(bool value) async {
    if (_progressBarShowSponsorSegments == value) return;
    _progressBarShowSponsorSegments = value;
    _safeNotify();
    await storage.writeString(_progressBarSponsorSegmentsKey, value.toString());
  }

  Future<void> setAutoCheckUpdates(bool value) async {
    if (_autoCheckUpdates == value) return;
    _autoCheckUpdates = value;
    _safeNotify();
    await storage.writeString(_autoCheckUpdatesKey, value.toString());
  }

  Future<void> setDismissedUpdateVersion(String version) async {
    final trimmed = version.trim();
    if (_dismissedUpdateVersion == trimmed) return;
    _dismissedUpdateVersion = trimmed;
    _safeNotify();
    await storage.writeString(_dismissedUpdateVersionKey, trimmed);
  }

  Future<void> setDanmakuSettings(OmniDanmakuSettings next) async {
    if (_danmakuSettings == next) return;
    _danmakuSettings = next;
    _safeNotify();
    await storage.writeString(
      danmakuSettingsStorageKey,
      jsonEncode(next.toJson()),
    );
  }

  Future<void> applyDanmakuPreset(OmniDanmakuStylePreset preset) =>
      setDanmakuSettings(preset.toSettings());

  Future<void> setPlayerShortcuts(OmniPlayerShortcuts next) async {
    if (_playerShortcuts == next) return;
    _playerShortcuts = next;
    _safeNotify();
    await storage.writeString(
      playerShortcutsStorageKey,
      jsonEncode(next.toJson()),
    );
  }

  Future<void> applyShortcutPreset(OmniShortcutPreset preset) =>
      setPlayerShortcuts(preset.toShortcuts());

  Future<void> resetPlayerShortcuts() =>
      setPlayerShortcuts(const OmniPlayerShortcuts());

  Future<void> setCardDensity(OmniCardDensity value) async {
    if (_cardDensity == value) return;
    _cardDensity = value;
    _safeNotify();
    await storage.writeString(_cardDensityKey, value.storageValue);
  }

  Future<void> setCardHoverPreviewEnabled(bool value) async {
    if (_cardHoverPreviewEnabled == value) return;
    _cardHoverPreviewEnabled = value;
    _safeNotify();
    await storage.writeString(_cardHoverPreviewKey, value.toString());
  }

  Future<void> setDefaultQualityQn(int qn) async {
    if (_defaultQualityQn == qn) return;
    _defaultQualityQn = qn;
    _safeNotify();
    await storage.writeString(_defaultQualityQnKey, qn.toString());
  }

  Future<void> setPreferredCodec(String codec) async {
    if (codec != 'av1' && codec != 'hevc' && codec != 'avc') return;
    if (_preferredCodec == codec) return;
    _preferredCodec = codec;
    _safeNotify();
    await storage.writeString(_preferredCodecKey, codec);
  }

  Future<void> setSubtitleFontSize(double size) async {
    final clamped = double.parse(size.clamp(14.0, 28.0).toStringAsFixed(1));
    if (_subtitleFontSize == clamped) return;
    _subtitleFontSize = clamped;
    _safeNotify();
    await storage.writeString(_subtitleFontSizeKey, clamped.toString());
  }

  Future<void> setRememberPlaybackSpeed(bool value) async {
    if (_rememberPlaybackSpeed == value) return;
    _rememberPlaybackSpeed = value;
    _safeNotify();
    await storage.writeString(_rememberPlaybackSpeedKey, value.toString());
  }

  Future<void> setLastPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 3.0);
    if (_lastPlaybackSpeed == clamped) return;
    _lastPlaybackSpeed = clamped;
    await storage.writeString(_lastPlaybackSpeedKey, clamped.toString());
  }

  Future<void> setLastPlayerVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    if (_lastPlayerVolume == clamped) return;
    _lastPlayerVolume = clamped;
    await storage.writeString(_lastPlayerVolumeKey, clamped.toString());
  }

  Future<void> setHwdecMode(String mode) async {
    if (mode != 'auto-safe' && mode != 'd3d11va' && mode != 'no') return;
    if (_hwdecMode == mode) return;
    _hwdecMode = mode;
    _safeNotify();
    await storage.writeString(_hwdecModeKey, mode);
  }

  int getSavedProgressSeconds(String bvid, int cid) {
    if (bvid.isEmpty || cid <= 0) return 0;
    return _playbackProgress['$bvid:$cid'] ?? 0;
  }

  Future<void> saveProgressSeconds(
    String bvid,
    int cid,
    int seconds, {
    int durationSeconds = 0,
  }) async {
    if (bvid.isEmpty || cid <= 0) return;
    final key = '$bvid:$cid';
    final nearEnd = durationSeconds > 10 && seconds >= durationSeconds - 5;
    if (seconds < 5 || nearEnd) {
      if (_playbackProgress.remove(key) != null) {
        await storage.writeString(
          _playbackProgressKey,
          jsonEncode(_playbackProgress),
        );
      }
      return;
    }
    _playbackProgress.remove(key);
    _playbackProgress[key] = seconds;
    while (_playbackProgress.length > _maxProgressEntries) {
      _playbackProgress.remove(_playbackProgress.keys.first);
    }
    await storage.writeString(
      _playbackProgressKey,
      jsonEncode(_playbackProgress),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _safeNotify();
    await storage.writeString(_themeModeKey, mode.name);
  }

  Future<void> setLiquidGlassEnabled(bool value) async {
    if (_liquidGlassEnabled == value) return;
    _liquidGlassEnabled = value;
    _safeNotify();
    await storage.writeString(_liquidGlassEnabledKey, value.toString());
  }

  Future<void> setGlassStrength(OmniGlassStrength strength) async {
    if (_glassStrength == strength) return;
    _glassStrength = strength;
    _safeNotify();
    await storage.writeString(_glassStrengthKey, strength.storageValue);
  }

  Future<void> setGlassOpacity(double value) async {
    final clamped = double.parse(value.clamp(0.20, 0.95).toStringAsFixed(2));
    if (_glassOpacity == clamped) return;
    _glassOpacity = clamped;
    _safeNotify();
    await storage.writeString(_glassOpacityKey, clamped.toString());
  }

  Future<void> setGlassRefraction(double value) async {
    final clamped = double.parse(value.clamp(0.0, 1.0).toStringAsFixed(2));
    if (_glassRefraction == clamped) return;
    _glassRefraction = clamped;
    _safeNotify();
    await storage.writeString(_glassRefractionKey, clamped.toString());
  }

  Future<void> resetGlassAppearance() async {
    _liquidGlassEnabled = true;
    _glassStrength = OmniGlassStrength.standard;
    _glassOpacity = 0.76;
    _glassRefraction = 0.55;
    _safeNotify();
    await storage.writeString(_liquidGlassEnabledKey, 'true');
    await storage.writeString(
      _glassStrengthKey,
      OmniGlassStrength.standard.storageValue,
    );
    await storage.writeString(_glassOpacityKey, '0.76');
    await storage.writeString(_glassRefractionKey, '0.55');
  }

  Future<void> reorderPlayerControl(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _playerControlOrder.length) return;
    final targetIndex = newIndex.clamp(0, _playerControlOrder.length - 1);
    if (oldIndex == targetIndex) return;
    final moved = _playerControlOrder.removeAt(oldIndex);
    _playerControlOrder.insert(targetIndex, moved);
    _safeNotify();
    await storage.writeString(
      _playerControlOrderKey,
      jsonEncode(_playerControlOrder),
    );
  }

  Future<void> movePlayerControl(String id, int delta) async {
    final idx = _playerControlOrder.indexOf(id);
    if (idx < 0) return;
    final next = (idx + delta).clamp(0, _playerControlOrder.length - 1);
    if (next == idx) return;
    final moved = _playerControlOrder.removeAt(idx);
    _playerControlOrder.insert(next, moved);
    _safeNotify();
    await storage.writeString(
      _playerControlOrderKey,
      jsonEncode(_playerControlOrder),
    );
  }

  Future<void> setPlayerControlVisible(String id, bool visible) async {
    if (!defaultPlayerControlOrder.contains(id)) return;
    final changed = visible
        ? _hiddenPlayerControlIds.remove(id)
        : _hiddenPlayerControlIds.add(id);
    if (!changed) return;
    _safeNotify();
    await storage.writeString(
      _hiddenPlayerControlsKey,
      jsonEncode(_hiddenPlayerControlIds.toList(growable: false)),
    );
  }

  /// Ensures [draggedId] is visible and moves it to [targetId]'s slot.
  Future<void> placePlayerControlAt(String draggedId, String targetId) async {
    if (draggedId == targetId) return;
    if (!defaultPlayerControlOrder.contains(draggedId) ||
        !defaultPlayerControlOrder.contains(targetId)) {
      return;
    }
    final visibilityChanged = _hiddenPlayerControlIds.remove(draggedId);
    final oldIdx = _playerControlOrder.indexOf(draggedId);
    final targetIdx = _playerControlOrder.indexOf(targetId);
    if (oldIdx < 0 || targetIdx < 0) return;

    _playerControlOrder.removeAt(oldIdx);
    final insertIdx = _playerControlOrder.indexOf(targetId);
    final finalIdx = oldIdx < targetIdx ? insertIdx + 1 : insertIdx;
    _playerControlOrder.insert(
      finalIdx.clamp(0, _playerControlOrder.length),
      draggedId,
    );
    _safeNotify();
    await storage.writeString(
      _playerControlOrderKey,
      jsonEncode(_playerControlOrder),
    );
    if (visibilityChanged) {
      await storage.writeString(
        _hiddenPlayerControlsKey,
        jsonEncode(_hiddenPlayerControlIds.toList(growable: false)),
      );
    }
  }

  /// Ensures [id] is visible and appends it after all currently visible controls.
  Future<void> enablePlayerControlAtEnd(String id) async {
    if (!defaultPlayerControlOrder.contains(id)) return;
    final visibilityChanged = _hiddenPlayerControlIds.remove(id);
    final oldIdx = _playerControlOrder.indexOf(id);
    if (oldIdx >= 0) {
      _playerControlOrder.removeAt(oldIdx);
      _playerControlOrder.add(id);
    }
    if (!visibilityChanged && oldIdx == _playerControlOrder.length - 1) return;
    _safeNotify();
    await storage.writeString(
      _playerControlOrderKey,
      jsonEncode(_playerControlOrder),
    );
    if (visibilityChanged) {
      await storage.writeString(
        _hiddenPlayerControlsKey,
        jsonEncode(_hiddenPlayerControlIds.toList(growable: false)),
      );
    }
  }

  Future<void> resetPlayerControls() async {
    _playerControlOrder = List<String>.from(defaultPlayerControlOrder);
    _hiddenPlayerControlIds = <String>{};
    _safeNotify();
    await storage.writeString(
      _playerControlOrderKey,
      jsonEncode(_playerControlOrder),
    );
    await storage.writeString(_hiddenPlayerControlsKey, '[]');
  }

  Future<void> setShowDiscoveryTabs(bool value) async {
    if (_showDiscoveryTabs == value) return;
    _showDiscoveryTabs = value;
    _safeNotify();
    await storage.writeString(_showDiscoveryTabsKey, value.toString());
  }

  Future<void> setAutoSkipPgcOpEd(bool value) async {
    if (_autoSkipPgcOpEd == value) return;
    _autoSkipPgcOpEd = value;
    _safeNotify();
    await storage.writeString(_autoSkipPgcOpEdKey, value.toString());
  }

  Future<void> setPlayerWindowLimit(int value) async {
    final clamped = value.clamp(0, 5);
    if (_playerWindowLimit == clamped) return;
    _playerWindowLimit = clamped;
    _safeNotify();
    await storage.writeString(_playerWindowLimitKey, clamped.toString());
  }

  Future<void> setPauseOtherWindowsOnOpen(bool value) async {
    if (_pauseOtherWindowsOnOpen == value) return;
    _pauseOtherWindowsOnOpen = value;
    _safeNotify();
    await storage.writeString(_pauseOtherWindowsOnOpenKey, value.toString());
  }

  Future<void> setPlayMode(OmniPlayMode mode) async {
    if (_playMode == mode) return;
    _playMode = mode;
    _safeNotify();
    await storage.writeString(_playModeKey, mode.storageValue);
  }

  Future<void> addSearchHistory(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    _searchHistory.remove(trimmed);
    _searchHistory.insert(0, trimmed);
    if (_searchHistory.length > _maxSearchHistoryEntries) {
      _searchHistory.removeRange(
        _maxSearchHistoryEntries,
        _searchHistory.length,
      );
    }
    _safeNotify();
    await storage.writeString(_searchHistoryKey, jsonEncode(_searchHistory));
  }

  Future<void> removeSearchHistory(String keyword) async {
    if (!_searchHistory.remove(keyword)) return;
    _safeNotify();
    await storage.writeString(_searchHistoryKey, jsonEncode(_searchHistory));
  }

  Future<void> clearSearchHistory() async {
    if (_searchHistory.isEmpty) return;
    _searchHistory.clear();
    _safeNotify();
    await storage.writeString(_searchHistoryKey, jsonEncode(_searchHistory));
  }

  Future<void> updateNetworkConfig(NetworkConfig config) async {
    if (_networkConfig == config) return;
    _networkConfig = config;
    apiService.updateNetworkConfig(config);
    _safeNotify();
    await storage.writeString(_networkConfigKey, _encodeNetworkConfig(config));
  }

  Future<void> logout() async {
    await apiService.logout();
    _currentUser = OmniUserProfile.guest;
    _safeNotify();
  }

  static String _encodeNetworkConfig(NetworkConfig config) {
    return jsonEncode(<String, Object?>{
      'proxyMode': config.proxyMode.name,
      'customProxyUrl': config.customProxyUrl,
      'splitTunnelBiliDirect': config.splitTunnelBiliDirect,
      'cdnStrategy': config.cdnStrategy.name,
      'customCdnMirrorHost': config.customCdnMirrorHost,
      'cdnProbeTimeoutMs': config.cdnProbeTimeoutMs,
      'cdnCacheTtlMinutes': config.cdnCacheTtlMinutes,
    });
  }

  static NetworkConfig _decodeNetworkConfig(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const NetworkConfig();
      final proxyMode = switch (decoded['proxyMode']) {
        'direct' => ProxyMode.direct,
        'custom' => ProxyMode.custom,
        _ => ProxyMode.system,
      };
      final cdnStrategy = switch (decoded['cdnStrategy']) {
        'customRegex' => CdnStrategy.customRegex,
        _ => CdnStrategy.autoRace,
      };
      return NetworkConfig(
        proxyMode: proxyMode,
        customProxyUrl:
            (decoded['customProxyUrl'] ?? 'http://127.0.0.1:7890').toString(),
        splitTunnelBiliDirect: decoded['splitTunnelBiliDirect'] != false,
        cdnStrategy: cdnStrategy,
        customCdnMirrorHost:
            (decoded['customCdnMirrorHost'] ?? '').toString(),
        cdnProbeTimeoutMs:
            (decoded['cdnProbeTimeoutMs'] as num?)?.toInt() ?? 1200,
        cdnCacheTtlMinutes:
            (decoded['cdnCacheTtlMinutes'] as num?)?.toInt() ?? 10,
      );
    } catch (_) {
      return const NetworkConfig();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
