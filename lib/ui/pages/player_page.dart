import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/desktop/smtc_bridge.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/player_shortcuts.dart';
import '../../core/models/video_detail.dart';
import '../../core/models/video_interaction.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/offline/offline_cache_manager.dart';
import '../../core/player/danmaku_block_filter.dart';
import '../../core/player/danmaku_pipeline.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_audio_hub_controller.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/player/playback_heartbeat_tracker.dart';
import '../../core/player/playlist_scheduler.dart';
import '../../core/player/shutdown_timer_service.dart';
import '../../core/plugin_api/danmaku_filter.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import '../../modules/sponsor_block/sponsor_block_module.dart';
import '../../modules/sponsor_block/sponsor_segment.dart';
import '../theme/omni_glass_theme.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_card_action_scope.dart';
import '../widgets/omni_comments_panel.dart';
import '../widgets/omni_danmaku_overlay.dart';
import '../widgets/omni_video_action_bar.dart';
import '../widgets/omni_window_chrome.dart';
import '../widgets/player/omni_cinema_control_bar.dart';
import '../widgets/player/omni_danmaku_block_dialog.dart';
import '../widgets/player/omni_danmaku_list_panel.dart';
import '../widgets/player/omni_danmaku_settings_popover.dart';
import '../widgets/player/omni_mini_pip_overlay.dart';
import '../widgets/player/omni_pbp_progress_bar.dart';
import '../widgets/player/omni_player_overlays.dart';
import '../widgets/player/omni_resume_toast.dart';
import '../widgets/player/omni_subtitle_overlay.dart';
import '../widgets/player/omni_ugc_season_panel.dart';
import '../widgets/settings/omni_shortcuts_settings_card.dart';
import 'user_space_page.dart';

/// Bridge allowing a standalone player window shell to switch videos or pause
/// an active [PlayerPage] via IPC commands.
class PlayerWindowCommandBridge {
  void Function(OmniPlayerWindowLaunchPayload payload)? _onSwitchPayload;
  Future<void> Function()? _onPause;

  void _attach({
    required void Function(OmniPlayerWindowLaunchPayload payload) onSwitchPayload,
    required Future<void> Function() onPause,
  }) {
    _onSwitchPayload = onSwitchPayload;
    _onPause = onPause;
  }

  void _detach() {
    _onSwitchPayload = null;
    _onPause = null;
  }

  void switchPayload(OmniPlayerWindowLaunchPayload payload) {
    _onSwitchPayload?.call(payload);
  }

  Future<void> pause() async {
    await _onPause?.call();
  }
}

/// Desktop video player page featuring D3D11VA hardware decoding, danmaku
/// pipeline, dynamic `OmniModule` extension slots, comments, interactions,
/// playback heartbeat sync, auto-hiding controls, and `wiliwili`-style
/// keyboard shortcuts.
class PlayerPage extends StatefulWidget {
  final OmniVideoItem initialItem;
  final BiliApiService apiService;
  final OmniPlayerController playerController;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final bool enableNativeFullscreen;
  final int currentUserMid;
  final Duration controlsAutoHideDelay;
  final Duration heartbeatInterval;
  final bool showEndRecommendations;
  final bool autoPlayNext;
  final AppController? appController;
  final List<OmniVideoItem> initialPlaylist;
  final int? initialPgcEpId;
  final ({int opStart, int opEnd, int edStart, int edEnd})? pgcSkipWindow;
  final Map<String, OmniPgcEpisodeMeta> pgcEpisodeMeta;
  final String? localVideoPath;
  final String? localDanmakuPath;
  final OfflineCacheManager? offlineCacheManager;
  final PlayerWindowCommandBridge? windowCommandBridge;
  final bool isStandaloneWindow;
  final void Function(String bvid, int cid, int positionSec, int durationSec)?
      onStandaloneProgress;
  final ValueChanged<String>? onSearchTag;
  final VoidCallback? onSleepExitRequested;
  final Duration? initialSeekPosition;
  final void Function(OmniAudioHandoffPayload payload)? onSwitchToGlobalAudio;

  const PlayerPage({
    super.key,
    required this.initialItem,
    required this.apiService,
    required this.playerController,
    required this.moduleContext,
    required this.registry,
    this.enableNativeFullscreen = true,
    this.currentUserMid = 0,
    this.controlsAutoHideDelay = const Duration(seconds: 3),
    this.heartbeatInterval = const Duration(seconds: 15),
    this.showEndRecommendations = true,
    this.autoPlayNext = false,
    this.appController,
    this.initialPlaylist = const <OmniVideoItem>[],
    this.initialPgcEpId,
    this.pgcSkipWindow,
    this.pgcEpisodeMeta = const <String, OmniPgcEpisodeMeta>{},
    this.localVideoPath,
    this.localDanmakuPath,
    this.offlineCacheManager,
    this.windowCommandBridge,
    this.isStandaloneWindow = false,
    this.onStandaloneProgress,
    this.onSearchTag,
    this.onSleepExitRequested,
    this.initialSeekPosition,
    this.onSwitchToGlobalAudio,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage>
    with SingleTickerProviderStateMixin {
  static const List<double> _speedOptions = <double>[
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];

  final DanmakuPipeline _danmakuPipeline = DanmakuPipeline();
  final OmniDanmakuBlockFilter _danmakuBlockFilter = OmniDanmakuBlockFilter();
  final OmniDanmakuController _danmakuController = OmniDanmakuController();
  static const String _danmakuBlockRulesKey = 'player_danmaku_block_rules_v1';
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _danmakuInputController = TextEditingController();
  final FocusNode _danmakuFocusNode = FocusNode();
  final OmniDanmakuSettingsPopoverController _danmakuPopover =
      OmniDanmakuSettingsPopoverController();
  final GlobalKey _danmakuSettingsBtnAnchorKey = GlobalKey();
  final GlobalKey _videoStageAnchorKey = GlobalKey();

  late final PlaybackHeartbeatTracker _heartbeatTracker;

  late OmniVideoItem _currentItem;
  late List<OmniVideoItem> _playlist;
  int? _currentPgcEpId;
  late Map<String, OmniPgcEpisodeMeta> _pgcEpisodeMeta;
  ({int opStart, int opEnd, int edStart, int edEnd})? _pgcSkipWindow;
  bool _didSkipOpForCurrent = false;
  bool _didSkipEdForCurrent = false;
  String? _localVideoPath;
  String? _localDanmakuPath;
  OmniVideoDetail? _detail;
  OmniAuthorCard? _authorCard;
  List<OmniVideoItem> _relatedVideos = const <OmniVideoItem>[];
  bool _descExpanded = false;
  bool _followBusy = false;
  OmniPlayUrlData? _playUrlData;
  int _currentCid = 0;
  int _selectedQn = 80;
  bool _isLoadingMedia = true;
  String? _errorMessage;
  bool _showDanmaku = true;
  bool _isFullscreen = false;
  int _danmakuColor = 0xFFFFFF;
  int _danmakuMode = 1;
  bool _sendingDanmaku = false;
  bool _showDanmakuSettings = false;
  int _sideTabIndex = 0;
  OmniDanmakuSettings _danmakuSettings = const OmniDanmakuSettings();
  static const String _danmakuSettingsKey = 'player_danmaku_settings_v1';

  bool _showStatsOverlay = false;
  double _brightness = 0;
  double _contrast = 0;
  double _saturation = 0;
  double _gamma = 0;
  double _hue = 0;
  String _audioPresetLabel = '标准原声';

  OmniVideoRelation _relation = const OmniVideoRelation();
  int _likeCount = 0;
  int _coinCount = 0;
  int _favoriteCount = 0;
  int? _commentTotalCount;
  bool _actionBusy = false;
  late final AnimationController _switchAnimController;

  bool _controlsVisible = true;
  bool _pointerOverControls = false;
  bool _menuOpen = false;
  Timer? _controlsHideTimer;

  double _lastDispatchedDanmakuSeconds = -1.0;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<VideoState>? _stateSub;
  bool _wasPlaying = false;
  bool _wasCompleted = false;
  Timer? _autoPlayTimer;
  int? _autoPlayCountdown;
  Timer? _hudTimer;
  String? _hudMessage;
  double? _hudVolume;
  int _loadToken = 0;
  bool _disposed = false;
  Duration? _pendingInitialSeek;

  // Stage 18 P0-A: CC Subtitles, PBP High-Energy, Videoshot, & Resume Playback
  List<OmniSubtitleTrack> _subtitleTracks = const <OmniSubtitleTrack>[];
  int _selectedSubtitleIndex = -1;
  List<SubtitleCue> _subtitleCues = const <SubtitleCue>[];
  bool _subtitlesEnabled = false;
  double _subtitleFontSize = 18.0;
  OmniHighEnergyData? _highEnergyData;
  OmniVideoShotData? _videoShotData;
  int? _resumeToastSeconds;
  Timer? _resumeToastTimer;
  int _lastSavedProgressSec = -1;

  // Stage 20 P1: Desktop Mini-PiP, Mirror Flip, Aspect/Fit, & Screenshot
  bool _isMiniPip = false;
  bool _wasMaximizedBeforePip = false;
  bool _miniPipBusy = false;
  Rect? _savedNormalBounds;
  bool _mirrorFlip = false;
  BoxFit _videoBoxFit = BoxFit.contain;

  // Stage 24: Chapters, TAGs, PlayMode, Audio-Only, Sleep Timer, SMTC & Danmaku+
  List<OmniVideoChapter> _chapters = const <OmniVideoChapter>[];
  List<OmniVideoTag> _tags = const <OmniVideoTag>[];
  OmniPlayMode _playMode = OmniPlayMode.sequential;
  bool _audioOnlyMode = false;
  String _resolvedVideoUrl = '';
  String? _resolvedAudioUrl;
  int _resolvedDurationSecs = 0;
  String _resolvedQualityLabel = '';
  bool? _lastSmtcPlaying;
  late final ShutdownTimerService _sleepTimerService;
  late final OmniSmtcBridge _smtcBridge;
  List<DanmakuItem> _rawDanmakuItems = const <DanmakuItem>[];
  List<DanmakuItem> _panelDanmakuItems = const <DanmakuItem>[];
  SponsorBlockModule? _attachedSponsorModule;
  DateTime? _lastSponsorNoticeAt;
  bool _wasSponsorBarVisible = false;

  @override
  void initState() {
    super.initState();
    _switchAnimController = AnimationController(vsync: this, value: 1.0);
    _currentItem = widget.initialItem;
    _playlist = widget.initialPlaylist;
    _currentPgcEpId = widget.initialPgcEpId;
    _pgcEpisodeMeta = widget.pgcEpisodeMeta;
    _pgcSkipWindow = widget.pgcSkipWindow;
    _pendingInitialSeek = widget.initialSeekPosition;
    _localVideoPath = widget.localVideoPath;
    _localDanmakuPath = widget.localDanmakuPath;
    _currentCid = _currentItem.cid;
    _playMode = widget.appController?.playMode ?? OmniPlayMode.sequential;
    _sleepTimerService = ShutdownTimerService(
      onTriggered: _handleSleepTimerTriggered,
    );
    _smtcBridge = OmniSmtcBridge(
      onPlay: () => unawaited(widget.playerController.play()),
      onPause: () => unawaited(widget.playerController.pause()),
      onStop: () => unawaited(widget.playerController.pause()),
      onNext: () => unawaited(_playNextItem()),
      onPrevious: () => unawaited(_playPreviousItem()),
    );
    widget.windowCommandBridge?._attach(
      onSwitchPayload: _handleExternalSwitchPayload,
      onPause: () => widget.playerController.pause(),
    );
    final app = widget.appController;
    if (app != null) {
      _danmakuSettings = app.danmakuSettings;
      _selectedQn = app.defaultQualityQn;
      _subtitleFontSize = app.subtitleFontSize;
      if (app.rememberPlaybackSpeed) {
        if ((app.lastPlaybackSpeed - 1.0).abs() > 0.01) {
          unawaited(widget.playerController.setSpeed(app.lastPlaybackSpeed));
        }
        if ((app.lastPlayerVolume - 1.0).abs() > 0.01) {
          unawaited(widget.playerController.setVolume(app.lastPlayerVolume));
        }
      }
    }
    _heartbeatTracker = PlaybackHeartbeatTracker(
      reporter: widget.apiService.reportPlaybackHeartbeat,
      interval: widget.heartbeatInterval,
    );

    final proxy = widget.moduleContext.playerController;
    if (proxy is ProxyOmniPlayerController) {
      proxy.attach(widget.playerController);
    }

    _wasPlaying = widget.playerController.currentState.isPlaying;
    _positionSub =
        widget.playerController.positionStream.listen(_onPositionUpdate);
    _stateSub =
        widget.playerController.videoStateStream.listen(_onVideoStateUpdate);
    _attachedSponsorModule =
        _findSponsorModule(widget.registry.activeModules);
    _attachedSponsorModule?.segmentsRevision
        .addListener(_onSponsorModuleRevisionChanged);

    _loadDanmakuSettings();
    unawaited(_loadDanmakuBlockRules());
    _loadVideo(
      cidOverride: _currentItem.cid > 0 ? _currentItem.cid : null,
    );
  }

  Future<void> _loadDanmakuSettings() async {
    final app = widget.appController;
    if (app != null) {
      if (mounted && _danmakuSettings != app.danmakuSettings) {
        setState(() => _danmakuSettings = app.danmakuSettings);
      }
      return;
    }
    final raw = await widget.moduleContext.storage?.readString(
      _danmakuSettingsKey,
    );
    if (raw == null || raw.isEmpty || !mounted) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        setState(() {
          _danmakuSettings = OmniDanmakuSettings.fromJson(decoded);
        });
      }
    } catch (_) {}
  }

  Future<void> _updateDanmakuSettings(
    OmniDanmakuSettings next, {
    bool persist = true,
  }) async {
    final mergeChanged = next.mergeDuplicates != _danmakuSettings.mergeDuplicates;
    setState(() => _danmakuSettings = next);
    _danmakuPopover.markNeedsBuild();
    if (persist) {
      final app = widget.appController;
      if (app != null) {
        await app.setDanmakuSettings(next);
      } else {
        await widget.moduleContext.storage?.writeString(
          _danmakuSettingsKey,
          jsonEncode(next.toJson()),
        );
      }
    }
    if (mergeChanged) {
      await _reprocessDanmaku();
    }
  }

  Future<void> _loadDanmakuBlockRules() async {
    final merged = <OmniDanmakuBlockRule>[];
    final raw = await widget.moduleContext.storage?.readString(
      _danmakuBlockRulesKey,
    );
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final rule = OmniDanmakuBlockRule.fromJson(item);
              if (rule.filter.isNotEmpty && !merged.contains(rule)) {
                merged.add(rule);
              }
            }
          }
        }
      } catch (_) {}
    }

    final cloudRes = await widget.apiService.fetchDanmakuBlockRules();
    if (cloudRes is ApiSuccess<List<OmniDanmakuBlockRule>>) {
      for (final rule in cloudRes.data) {
        final existingIdx = merged.indexOf(rule);
        if (existingIdx >= 0) {
          merged[existingIdx] = rule;
        } else {
          merged.add(rule);
        }
      }
    }
    if (!mounted || _disposed) return;
    _danmakuBlockFilter.updateRules(merged);
    await _saveDanmakuBlockRules(merged);
  }

  Future<void> _saveDanmakuBlockRules(List<OmniDanmakuBlockRule> rules) async {
    await widget.moduleContext.storage?.writeString(
      _danmakuBlockRulesKey,
      jsonEncode(rules.map((r) => r.toJson()).toList(growable: false)),
    );
  }

  Future<void> _openDanmakuBlockDialog() async {
    _menuOpen = true;
    _revealControls(scheduleHide: false);
    await OmniDanmakuBlockDialog.show(
      context,
      initialRules: _danmakuBlockFilter.rules,
      onAddRule: (type, filter) async {
        var added = OmniDanmakuBlockRule(type: type, filter: filter);
        if (widget.apiService.isLoggedIn) {
          final res = await widget.apiService.addDanmakuBlockRule(
            type: type,
            filter: filter,
          );
          if (res is ApiSuccess<OmniDanmakuBlockRule>) {
            added = res.data;
          }
        }
        final next = List<OmniDanmakuBlockRule>.from(_danmakuBlockFilter.rules);
        if (!next.contains(added)) next.add(added);
        _danmakuBlockFilter.updateRules(next);
        await _saveDanmakuBlockRules(next);
        return next;
      },
      onDeleteRule: (rule) async {
        if (rule.id > 0 && widget.apiService.isLoggedIn) {
          await widget.apiService.deleteDanmakuBlockRule(rule.id);
        }
        final next = _danmakuBlockFilter.rules
            .where((r) => r != rule)
            .toList(growable: false);
        _danmakuBlockFilter.updateRules(next);
        await _saveDanmakuBlockRules(next);
        return next;
      },
      onSyncCloud: widget.apiService.isLoggedIn
          ? () async {
              await _loadDanmakuBlockRules();
              return _danmakuBlockFilter.rules;
            }
          : null,
    );
    _menuOpen = false;
    _revealControls();
  }

  void _openUserSpace(int mid, String uname) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OmniCardActionScope.wrapIfPresent(
          context,
          child: UserSpacePage(
            apiService: widget.apiService,
            mid: mid,
            uname: uname,
            enableNativeWindowControls: widget.enableNativeFullscreen,
            onLoginRequested: () => _showSnack('请先在首页左下角扫码登录'),
            onVideoTap: (item) {
              Navigator.of(context).pop();
              _switchVideo(item);
            },
          ),
        ),
      ),
    );
  }

  void _triggerVideoSwitchTransition() {
    final app = widget.appController;
    final style = app?.videoTransitionStyle ?? OmniVideoTransitionStyle.smooth;
    if (style == OmniVideoTransitionStyle.none) {
      _switchAnimController.value = 1.0;
      return;
    }
    final durationMs = (app?.videoTransitionDurationMs ?? 260).clamp(120, 480);
    _switchAnimController.duration = Duration(milliseconds: durationMs);
    unawaited(_switchAnimController.forward(from: 0.0));
  }

  void _handleExternalSwitchPayload(OmniPlayerWindowLaunchPayload payload) {
    if (_disposed || !mounted) return;
    _triggerVideoSwitchTransition();
    setState(() {
      _playlist = payload.playlist;
      _pgcEpisodeMeta = payload.pgcEpisodeMeta;
      _currentPgcEpId =
          payload.initialPgcEpId ?? payload.pgcEpisodeMeta[payload.item.bvid]?.epId;
      _pgcSkipWindow = payload.pgcSkipWindow;
      _didSkipOpForCurrent = false;
      _didSkipEdForCurrent = false;
      _pendingInitialSeek = payload.initialSeekSeconds > 0
          ? Duration(seconds: payload.initialSeekSeconds)
          : null;
      _localVideoPath = payload.localVideoPath;
      _localDanmakuPath = payload.localDanmakuPath;
      _lastSavedProgressSec = -1;
      _currentItem = payload.item;
      _currentCid = payload.item.cid;
      _detail = null;
      _authorCard = null;
      _relatedVideos = const <OmniVideoItem>[];
      _descExpanded = false;
      _relation = const OmniVideoRelation();
      _likeCount = 0;
      _coinCount = 0;
      _favoriteCount = 0;
      _commentTotalCount = null;
    });
    _loadVideo(cidOverride: payload.item.cid > 0 ? payload.item.cid : null);
  }

  void _switchVideo(OmniVideoItem next) {
    if (_disposed || next.bvid.isEmpty) return;
    _triggerVideoSwitchTransition();
    final meta = _pgcEpisodeMeta[next.bvid];
    setState(() {
      _localVideoPath = null;
      _localDanmakuPath = null;
      _currentItem = next;
      _currentCid = next.cid;
      if (meta != null) {
        _currentPgcEpId = meta.epId > 0 ? meta.epId : null;
        _pgcSkipWindow = (meta.opEnd > meta.opStart ||
                meta.edEnd > meta.edStart ||
                meta.edStart > 0)
            ? (
                opStart: meta.opStart,
                opEnd: meta.opEnd,
                edStart: meta.edStart,
                edEnd: meta.edEnd,
              )
            : null;
      } else if (_pgcEpisodeMeta.isNotEmpty) {
        _currentPgcEpId = null;
        _pgcSkipWindow = null;
      }
      _didSkipOpForCurrent = false;
      _didSkipEdForCurrent = false;
      _pendingInitialSeek = null;
      _detail = null;
      _authorCard = null;
      _relatedVideos = const <OmniVideoItem>[];
      _descExpanded = false;
      _relation = const OmniVideoRelation();
      _likeCount = 0;
      _coinCount = 0;
      _favoriteCount = 0;
      _commentTotalCount = null;
    });
    _loadVideo(cidOverride: next.cid > 0 ? next.cid : null);
  }

  Future<void> _loadVideo({int? cidOverride, int? qnOverride}) async {
    if (_disposed) return;
    _cancelAutoPlay();
    _wasCompleted = false;
    final token = ++_loadToken;
    final bvid = _currentItem.bvid;
    _didSkipOpForCurrent = false;
    _didSkipEdForCurrent = false;
    setState(() {
      _isLoadingMedia = true;
      _commentTotalCount = null;
      _errorMessage = null;
      if (qnOverride != null) {
        _selectedQn = qnOverride;
      }
    });
    _revealControls(scheduleHide: false);

    final localPath = _localVideoPath;
    if (localPath != null && localPath.isNotEmpty) {
      await widget.playerController.openStream(
        videoUrl: localPath,
        bvid: bvid,
        cid: _currentItem.cid,
        title: _currentItem.title,
        duration: Duration(seconds: _currentItem.durationSeconds),
        qualityLabel: '本地离线',
      );
      if (!_disposed && mounted && token == _loadToken && bvid.isNotEmpty) {
        widget.moduleContext.eventBus.emit(
          VideoLoadedEvent(
            bvid: bvid,
            cid: _currentItem.cid,
            aid: _detail?.aid ?? _currentItem.aid,
            title: _currentItem.title,
            duration: Duration(seconds: _currentItem.durationSeconds),
          ),
        );
      }
      final localDm = _localDanmakuPath;
      if (localDm != null && localDm.isNotEmpty) {
        final items = await OfflineCacheManager.loadLocalDanmakuXml(localDm);
        if (!_disposed && mounted && token == _loadToken) {
          _danmakuPipeline.load(items);
        }
      }
      if (!_disposed && mounted && token == _loadToken) {
        setState(() => _isLoadingMedia = false);
      }
      return;
    }

    unawaited(_loadRelatedVideos(token, bvid));

    final initialCid = cidOverride ?? _currentItem.cid;
    late final ApiResult<OmniVideoDetail> detailResult;
    ApiResult<OmniPlayUrlData>? preloadedPlayResult;

    if (initialCid > 0) {
      final results = await Future.wait<Object>(<Future<Object>>[
        widget.apiService.fetchVideoDetail(bvid),
        widget.apiService.fetchPlayUrl(
          bvid: bvid,
          cid: initialCid,
          qn: _selectedQn,
        ),
      ]);
      detailResult = results[0] as ApiResult<OmniVideoDetail>;
      preloadedPlayResult = results[1] as ApiResult<OmniPlayUrlData>;
    } else {
      detailResult = await widget.apiService.fetchVideoDetail(bvid);
    }
    if (_disposed || !mounted || token != _loadToken) return;

    OmniVideoDetail? detail;
    if (detailResult is ApiSuccess<OmniVideoDetail>) {
      detail = detailResult.data;
    }

    final authorMid = detail?.authorMid ?? _currentItem.authorMid;
    if (authorMid > 0) {
      unawaited(_loadAuthorCard(token, authorMid));
    }

    final targetCid = cidOverride ??
        (detail != null && detail.cid > 0 ? detail.cid : _currentItem.cid);

    if (targetCid <= 0) {
      setState(() {
        _isLoadingMedia = false;
        _errorMessage = detailResult is ApiFailure<OmniVideoDetail>
            ? detailResult.message
            : '未能解析视频分P信息 (cid)';
      });
      return;
    }

    _currentCid = targetCid;
    unawaited(
      _heartbeatTracker.switchVideo(
        bvid: bvid,
        cid: targetCid,
      ),
    );
    unawaited(_loadRelation(token));

    var playResult = (preloadedPlayResult != null && targetCid == initialCid)
        ? preloadedPlayResult
        : await widget.apiService.fetchPlayUrl(
            bvid: bvid,
            cid: targetCid,
            qn: _selectedQn,
          );
    final pgcEpId = _currentPgcEpId ?? _pgcEpisodeMeta[bvid]?.epId;
    if (playResult is ApiFailure<OmniPlayUrlData> && pgcEpId != null && pgcEpId > 0) {
      playResult = await widget.apiService.fetchPgcPlayUrl(
        epId: pgcEpId,
        cid: targetCid,
        qn: _selectedQn,
      );
    }
    if (_disposed || !mounted || token != _loadToken) return;

    switch (playResult) {
      case ApiFailure<OmniPlayUrlData>(:final message):
        setState(() {
          _detail = detail;
          if (detail != null) {
            _likeCount = detail.likeCount;
            _coinCount = detail.coinCount;
            _favoriteCount = detail.favoriteCount;
          }
          _isLoadingMedia = false;
          _errorMessage = message;
        });
        return;
      case ApiSuccess<OmniPlayUrlData>(:final data):
        _playUrlData = data;
        final preferredCodec = widget.appController?.preferredCodec ?? 'hevc';
        final videoStream = data.pickVideoStream(
          _selectedQn,
          preferredCodec: preferredCodec,
        );
        final audioStream = data.pickBestAudioStream();

        String resolvedVideoUrl = data.durlFallbackUrl;
        String? resolvedAudioUrl;
        final cdnFutures = await Future.wait<String?>(<Future<String?>>[
          if (videoStream != null)
            widget.apiService.selectOptimalCdnUrl(
              baseUrl: videoStream.baseUrl,
              backupUrls: videoStream.backupUrls,
            )
          else
            Future<String?>.value(data.durlFallbackUrl),
          if (audioStream != null)
            widget.apiService.selectOptimalCdnUrl(
              baseUrl: audioStream.baseUrl,
              backupUrls: audioStream.backupUrls,
            )
          else
            Future<String?>.value(null),
        ]);
        resolvedVideoUrl = cdnFutures[0] ?? data.durlFallbackUrl;
        resolvedAudioUrl = cdnFutures[1];

        if (_disposed || !mounted || token != _loadToken) return;
        if (resolvedVideoUrl.isEmpty) {
          setState(() {
            _detail = detail;
            _isLoadingMedia = false;
            _errorMessage = '未获取到可用的视频流地址';
          });
          return;
        }

        final durationSecs = detail?.pages
                .where((p) => p.cid == targetCid)
                .map((p) => p.durationSeconds)
                .firstOrNull ??
            _currentItem.durationSeconds;

        final qLabel = data.qualityLabelFor(videoStream?.id ?? data.quality);
        _resolvedVideoUrl = resolvedVideoUrl;
        _resolvedAudioUrl = resolvedAudioUrl;
        _resolvedDurationSecs = durationSecs;
        _resolvedQualityLabel = qLabel;

        final useAudioOnly =
            _audioOnlyMode && resolvedAudioUrl != null && resolvedAudioUrl.isNotEmpty;

        await widget.playerController.openStream(
          videoUrl: useAudioOnly ? resolvedAudioUrl : resolvedVideoUrl,
          audioUrl: useAudioOnly ? null : resolvedAudioUrl,
          bvid: bvid,
          cid: targetCid,
          title: detail?.title ?? _currentItem.title,
          duration: Duration(seconds: durationSecs),
          qualityLabel: useAudioOnly ? '纯音频' : qLabel,
        );
        if (_disposed || !mounted || token != _loadToken) return;

        widget.moduleContext.eventBus.emit(
          VideoLoadedEvent(
            bvid: bvid,
            cid: targetCid,
            aid: detail?.aid ?? _currentItem.aid,
            title: detail?.title ?? _currentItem.title,
            duration: Duration(seconds: durationSecs),
          ),
        );

        final pendingSeek = _pendingInitialSeek;
        _pendingInitialSeek = null;
        if (pendingSeek != null && pendingSeek > Duration.zero) {
          await widget.playerController.seekTo(pendingSeek);
        }

        unawaited(
          _smtcBridge.updateMetadata(
            title: detail?.title ?? _currentItem.title,
            artist: detail?.authorName ?? _currentItem.authorName,
            thumbnailUrl: detail?.coverUrl ?? _currentItem.coverUrl,
            canNext: _effectiveQueue(detail: detail).length > 1 ||
                (detail?.pages.length ?? 0) > 1,
            canPrev: _effectiveQueue(detail: detail).length > 1 ||
                (detail?.pages.length ?? 0) > 1,
          ),
        );

        final skipWin = _pgcSkipWindow;
        final initialSeekSec = pendingSeek?.inSeconds ?? 0;
        if (widget.appController?.autoSkipPgcOpEd == true &&
            !_didSkipOpForCurrent &&
            skipWin != null &&
            skipWin.opEnd > skipWin.opStart &&
            skipWin.opEnd > 0 &&
            initialSeekSec < skipWin.opEnd) {
          _didSkipOpForCurrent = true;
          await widget.playerController
              .seekTo(Duration(seconds: skipWin.opEnd));
          if (mounted) {
            _showHud('已自动跳过片头');
          }
        }

        unawaited(_loadDanmakuForCid(targetCid));
        unawaited(
          _loadPlayerPlusMetadata(
            token: token,
            bvid: bvid,
            cid: targetCid,
            durationSeconds: durationSecs,
          ),
        );

        if (!mounted || _disposed) return;
        setState(() {
          _detail = detail;
          if (detail != null) {
            _likeCount = detail.likeCount;
            _coinCount = detail.coinCount;
            _favoriteCount = detail.favoriteCount;
          }
          _isLoadingMedia = false;
        });
        _revealControls();
    }
  }

  Future<void> _loadRelatedVideos(int token, String bvid) async {
    final res = await widget.apiService.fetchRelatedVideos(bvid);
    if (_disposed || !mounted || token != _loadToken) return;
    if (res is ApiSuccess<List<OmniVideoItem>>) {
      setState(() => _relatedVideos = res.data);
    }
  }

  Future<void> _loadAuthorCard(int token, int mid) async {
    final res = await widget.apiService.fetchAuthorCard(mid);
    if (_disposed || !mounted || token != _loadToken) return;
    if (res is ApiSuccess<OmniAuthorCard>) {
      setState(() => _authorCard = res.data);
    }
  }

  Future<void> _toggleFollowAuthor() async {
    final mid = _detail?.authorMid ?? _authorCard?.mid ?? _currentItem.authorMid;
    if (mid <= 0 || _followBusy) return;
    final nextFollow = !(_authorCard?.isFollowing ?? false);
    setState(() => _followBusy = true);
    final res = await widget.apiService.modifyRelation(
      fid: mid,
      follow: nextFollow,
    );
    if (!mounted || _disposed) return;
    setState(() {
      _followBusy = false;
      switch (res) {
        case ApiSuccess<bool>(:final data):
          if (_authorCard != null) {
            final delta = data == _authorCard!.isFollowing ? 0 : (data ? 1 : -1);
            _authorCard = _authorCard!.copyWith(
              isFollowing: data,
              fans: (_authorCard!.fans + delta).clamp(0, 1 << 30),
            );
          } else {
            _authorCard = OmniAuthorCard(
              mid: mid,
              name: _detail?.authorName ?? _currentItem.authorName,
              faceUrl: _detail?.authorFace ?? '',
              isFollowing: data,
            );
          }
          _showHud(data ? '已关注 UP 主' : '已取消关注');
        case ApiFailure<bool>(:final message):
          _showSnack(message);
      }
    });
  }

  Future<void> _loadRelation(int token) async {
    final res = await widget.apiService.fetchVideoRelation(_currentItem.bvid);
    if (_disposed || !mounted || token != _loadToken) return;
    if (res is ApiSuccess<OmniVideoRelation>) {
      setState(() => _relation = res.data);
    }
  }

  Future<void> _loadDanmakuForCid(int cid) async {
    _rawDanmakuItems = const <DanmakuItem>[];
    _danmakuPipeline.clear();
    _danmakuController.clear();
    _lastDispatchedDanmakuSeconds = -1.0;
    if (mounted && !_disposed) {
      setState(() => _panelDanmakuItems = const <DanmakuItem>[]);
    }

    final res = await widget.apiService.fetchDanmaku(cid);
    if (_disposed || !mounted || cid != _currentCid) return;
    if (res is ApiSuccess<List<DanmakuItem>>) {
      _rawDanmakuItems = res.data;
      if (_currentItem.bvid.isNotEmpty) {
        widget.moduleContext.eventBus.emit(
          VideoDanmakuLoadedEvent(
            bvid: _currentItem.bvid,
            cid: cid,
            items: res.data,
          ),
        );
      }
      await _reprocessDanmaku();
    }
  }

  Future<void> _reprocessDanmaku() async {
    final cid = _currentCid;
    final processed = await DanmakuPipeline.processAsync(
      _rawDanmakuItems,
      filters: <DanmakuFilter>[
        ...widget.moduleContext.danmakuFilters,
        _danmakuBlockFilter,
        if (_danmakuSettings.mergeDuplicates)
          DanmakuDuplicateMergerFilter(),
      ],
    );
    if (_disposed || !mounted || cid != _currentCid) return;
    _danmakuPipeline.loadProcessed(processed);
    setState(() => _panelDanmakuItems = processed);
  }

  void _onVideoStateUpdate(VideoState state) {
    if (_disposed) return;
    if (_lastSmtcPlaying != state.isPlaying) {
      _lastSmtcPlaying = state.isPlaying;
      unawaited(_smtcBridge.updatePlaybackStatus(isPlaying: state.isPlaying));
    }
    if (_wasPlaying && !state.isPlaying) {
      unawaited(_heartbeatTracker.flush());
      _revealControls(scheduleHide: false);
    } else if (!_wasPlaying && state.isPlaying) {
      _revealControls();
    }
    _wasPlaying = state.isPlaying;

    // Auto-skip PGC ending credits once per episode when enabled.
    final skipWin = _pgcSkipWindow;
    if (widget.appController?.autoSkipPgcOpEd == true &&
        !_didSkipEdForCurrent &&
        state.isPlaying &&
        !state.isCompleted &&
        skipWin != null &&
        skipWin.edStart > 0 &&
        state.position.inSeconds >= skipWin.edStart) {
      _didSkipEdForCurrent = true;
      final durationSec = state.duration.inSeconds;
      if (skipWin.edEnd > skipWin.edStart &&
          (durationSec <= 0 || skipWin.edEnd < durationSec - 2)) {
        unawaited(
          widget.playerController.seekTo(Duration(seconds: skipWin.edEnd)),
        );
        _showHud('已自动跳过片尾');
      } else {
        final nextStep = PlaylistScheduler.resolveNext(
          mode: _playMode,
          queue: _effectiveQueue(),
          currentBvid: _currentItem.bvid,
          currentCid: _currentCid,
          pages: _detail?.pages ?? const <OmniVideoPage>[],
        );
        if (nextStep != null &&
            (widget.autoPlayNext || _playlist.isNotEmpty)) {
          _showHud('已跳过片尾，连播下一集');
          unawaited(_executePlayStep(nextStep));
          return;
        }
        if (skipWin.edEnd > skipWin.edStart) {
          unawaited(
            widget.playerController.seekTo(Duration(seconds: skipWin.edEnd)),
          );
          _showHud('已自动跳过片尾');
        }
      }
    }

    if (!_wasCompleted && state.isCompleted) {
      _wasCompleted = true;
      _revealControls(scheduleHide: false);
      if (_sleepTimerService.notifyEpisodeCompleted()) {
        return;
      }
      final step = PlaylistScheduler.resolveNext(
        mode: _playMode,
        queue: _effectiveQueue(),
        currentBvid: _currentItem.bvid,
        currentCid: _currentCid,
        pages: _detail?.pages ?? const <OmniVideoPage>[],
      );
      final shouldAutoAdvance = step != null &&
          (_playMode != OmniPlayMode.sequential ||
              (widget.autoPlayNext &&
                  (step.targetPageCid != null ||
                      _playlist.isNotEmpty ||
                      _detail?.ugcSeason != null)));
      if (shouldAutoAdvance) {
        unawaited(_executePlayStep(step));
        return;
      }
      if (widget.autoPlayNext &&
          widget.showEndRecommendations &&
          _relatedVideos.isNotEmpty) {
        _startAutoPlayCountdown();
      }
    } else if (_wasCompleted && !state.isCompleted) {
      _wasCompleted = false;
      _cancelAutoPlay();
    }
  }

  Future<void> _loadPlayerPlusMetadata({
    required int token,
    required String bvid,
    required int cid,
    required int durationSeconds,
  }) async {
    _resumeToastTimer?.cancel();
    if (mounted && !_disposed) {
      setState(() {
        _subtitleTracks = const <OmniSubtitleTrack>[];
        _selectedSubtitleIndex = -1;
        _subtitleCues = const <SubtitleCue>[];
        _subtitlesEnabled = false;
        _chapters = const <OmniVideoChapter>[];
        _tags = const <OmniVideoTag>[];
        _highEnergyData = null;
        _videoShotData = null;
        _resumeToastSeconds = null;
      });
    }

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      widget.apiService.fetchPlayerInfo(bvid: bvid, cid: cid),
      widget.apiService.fetchHighEnergyCurve(cid),
      widget.apiService.fetchVideoShot(bvid: bvid, cid: cid),
      widget.apiService.fetchVideoTags(bvid: bvid, aid: _detail?.aid ?? _currentItem.aid),
    ]);
    if (_disposed || !mounted || token != _loadToken) return;

    final infoRes = results[0] as ApiResult<OmniPlayerInfoData>;
    final pbpRes = results[1] as ApiResult<OmniHighEnergyData?>;
    final shotRes = results[2] as ApiResult<OmniVideoShotData?>;
    final tagsRes = results[3] as ApiResult<List<OmniVideoTag>>;

    OmniPlayerInfoData? infoData;
    if (infoRes is ApiSuccess<OmniPlayerInfoData>) {
      infoData = infoRes.data;
    }

    setState(() {
      if (pbpRes is ApiSuccess<OmniHighEnergyData?>) {
        _highEnergyData = pbpRes.data;
      }
      if (shotRes is ApiSuccess<OmniVideoShotData?>) {
        _videoShotData = shotRes.data;
      }
      if (infoData != null) {
        _subtitleTracks = infoData.subtitles;
        _chapters = infoData.chapters;
        if (infoData.chapters.isNotEmpty) {
          widget.moduleContext.eventBus.emit(
            VideoChaptersLoadedEvent(
              bvid: bvid,
              cid: cid,
              chapters: infoData.chapters,
            ),
          );
        }
      }
      if (tagsRes is ApiSuccess<List<OmniVideoTag>>) {
        _tags = tagsRes.data;
      }
    });

    // Auto-load preferred subtitle track (human Chinese > AI Chinese > first).
    if (infoData != null && infoData.subtitles.isNotEmpty) {
      var prefIdx = infoData.subtitles.indexWhere(
        (t) => t.lan.toLowerCase() == 'zh-cn' && !t.isAi,
      );
      if (prefIdx < 0) {
        prefIdx = infoData.subtitles.indexWhere(
          (t) => t.lan.toLowerCase().contains('zh'),
        );
      }
      if (prefIdx < 0) prefIdx = 0;
      await _selectSubtitleTrack(prefIdx, autoEnable: !infoData.subtitles[prefIdx].isAi);
    }

    if (_disposed || !mounted || token != _loadToken) return;

    // Resume playback from local saved progress or server last_play_time.
    final app = widget.appController;
    final resumeEnabled = app?.enableResumePlayback ?? true;
    if (resumeEnabled) {
      final localSec = app?.getSavedProgressSeconds(bvid, cid) ?? 0;
      final serverSec = (infoData != null &&
              (infoData.lastPlayCid == 0 || infoData.lastPlayCid == cid))
          ? infoData.lastPlayTimeMs ~/ 1000
          : 0;
      final resumeSec = localSec > 0 ? localSec : serverSec;
      final validResume = resumeSec >= 5 &&
          (durationSeconds <= 0 || resumeSec < durationSeconds - 5);
      if (validResume) {
        await widget.playerController.seekTo(Duration(seconds: resumeSec));
        if (_disposed || !mounted || token != _loadToken) return;
        setState(() => _resumeToastSeconds = resumeSec);
        _resumeToastTimer?.cancel();
        _resumeToastTimer = Timer(const Duration(seconds: 6), () {
          if (mounted && !_disposed) {
            setState(() => _resumeToastSeconds = null);
          }
        });
      }
    }
  }

  Future<void> _selectSubtitleTrack(
    int index, {
    bool autoEnable = true,
  }) async {
    if (index < 0 || index >= _subtitleTracks.length) {
      setState(() {
        _selectedSubtitleIndex = -1;
        _subtitlesEnabled = false;
      });
      return;
    }
    final track = _subtitleTracks[index];
    final res = await widget.apiService.fetchSubtitleCues(track.subtitleUrl);
    if (_disposed || !mounted) return;
    if (res is ApiSuccess<List<SubtitleCue>>) {
      setState(() {
        _selectedSubtitleIndex = index;
        _subtitleCues = res.data;
        _subtitlesEnabled = autoEnable && res.data.isNotEmpty;
      });
    }
  }

  List<OmniVideoItem> _effectiveQueue({OmniVideoDetail? detail}) {
    if (_playlist.isNotEmpty) return _playlist;
    final season = (detail ?? _detail)?.ugcSeason;
    if (season != null && season.allEpisodes.isNotEmpty) {
      final authorName = (detail ?? _detail)?.authorName ?? _currentItem.authorName;
      final authorMid = (detail ?? _detail)?.authorMid ?? _currentItem.authorMid;
      return season.allEpisodes
          .map((e) => e.toVideoItem(authorName: authorName, authorMid: authorMid))
          .toList(growable: false);
    }
    return _relatedVideos;
  }

  Future<void> _executePlayStep(OmniPlayStep step) async {
    if (step.replayCurrent) {
      await _replayVideo();
      return;
    }
    if (step.targetPageCid != null) {
      await _loadVideo(cidOverride: step.targetPageCid);
      return;
    }
    if (step.targetVideo != null) {
      _switchVideo(step.targetVideo!);
    }
  }

  Future<void> _playNextItem() async {
    final step = PlaylistScheduler.resolveNext(
      mode: _playMode,
      queue: _effectiveQueue(),
      currentBvid: _currentItem.bvid,
      currentCid: _currentCid,
      pages: _detail?.pages ?? const <OmniVideoPage>[],
    );
    if (step != null) {
      await _executePlayStep(step);
    }
  }

  Future<void> _playPreviousItem() async {
    final step = PlaylistScheduler.resolvePrevious(
      mode: _playMode,
      queue: _effectiveQueue(),
      currentBvid: _currentItem.bvid,
      currentCid: _currentCid,
      pages: _detail?.pages ?? const <OmniVideoPage>[],
    );
    if (step != null) {
      await _executePlayStep(step);
    }
  }

  Future<void> _toggleAudioOnlyMode() async {
    if (widget.onSwitchToGlobalAudio != null && !_audioOnlyMode) {
      final currentPos = widget.playerController.currentState.position;
      await widget.playerController.pause();
      widget.onSwitchToGlobalAudio!(
        OmniAudioHandoffPayload(
          item: _currentItem,
          detail: _detail,
          cid: _currentCid,
          position: currentPos,
          playlist: _playlist,
          subtitleCues: _subtitleCues,
        ),
      );
      return;
    }

    final next = !_audioOnlyMode;
    final audioUrl = _resolvedAudioUrl;
    if (next && (audioUrl == null || audioUrl.isEmpty)) {
      _showSnack('当前视频暂无纯音频流');
      return;
    }
    final currentPos = widget.playerController.currentState.position;
    setState(() => _audioOnlyMode = next);
    _showHud(next ? '已切换至听视频模式' : '已恢复视频画面');
    if (_resolvedVideoUrl.isNotEmpty) {
      await widget.playerController.openStream(
        videoUrl: next ? audioUrl! : _resolvedVideoUrl,
        audioUrl: next ? null : audioUrl,
        bvid: _currentItem.bvid,
        cid: _currentCid,
        title: _detail?.title ?? _currentItem.title,
        duration: Duration(seconds: _resolvedDurationSecs),
        qualityLabel: next ? '纯音频' : _resolvedQualityLabel,
      );
      if (currentPos > Duration.zero) {
        await widget.playerController.seekTo(currentPos);
      }
    }
  }

  void _handleSleepTimerTriggered(OmniSleepTimerAction action) {
    if (_disposed) return;
    unawaited(widget.playerController.pause());
    if (action == OmniSleepTimerAction.exitApp) {
      unawaited(_heartbeatTracker.flush());
      if (widget.onSleepExitRequested != null) {
        widget.onSleepExitRequested!();
      } else if (widget.enableNativeFullscreen) {
        unawaited(windowManager.close());
      }
      return;
    }
    if (mounted) {
      _showHud('定时关闭已触发，已暂停播放');
    }
  }

  Future<void> _openSleepTimerDialog() async {
    _menuOpen = true;
    _revealControls(scheduleHide: false);
    var selectedPreset = _sleepTimerService.preset;
    var selectedAction = _sleepTimerService.action;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('定时关闭'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('定时时长', style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in OmniSleepTimerPreset.values)
                      InkWell(
                        key: Key('sleep_preset_${preset.name}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setDlgState(() => selectedPreset = preset),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: selectedPreset == preset
                                ? Theme.of(ctx).colorScheme.primary
                                : OmniThemeTokens.softFillColor(ctx),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            preset.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selectedPreset == preset
                                  ? Colors.white
                                  : Theme.of(ctx).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('到期动作', style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final act in OmniSleepTimerAction.values) ...[
                      Expanded(
                        child: InkWell(
                          key: Key('sleep_action_${act.name}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setDlgState(() => selectedAction = act),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selectedAction == act
                                  ? Theme.of(ctx)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.14)
                                  : OmniThemeTokens.softFillColor(ctx),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selectedAction == act
                                    ? Theme.of(ctx).colorScheme.primary
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              act.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: selectedAction == act
                                    ? Theme.of(ctx).colorScheme.primary
                                    : Theme.of(ctx).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (act == OmniSleepTimerAction.pausePlayback)
                        const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                _sleepTimerService.cancel();
                Navigator.of(ctx).pop();
              },
              child: const Text('取消定时'),
            ),
            FilledButton(
              key: const Key('sleep_timer_confirm_btn'),
              onPressed: () {
                _sleepTimerService.start(selectedPreset, action: selectedAction);
                Navigator.of(ctx).pop();
                _showHud(
                  selectedPreset == OmniSleepTimerPreset.off
                      ? '已关闭定时'
                      : '定时关闭: ${selectedPreset.label}',
                );
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    _menuOpen = false;
    _revealControls();
  }

  Future<void> _addQuickDanmakuBlockRule(int type, String filter) async {
    final trimmed = filter.trim();
    if (trimmed.isEmpty) return;
    var added = OmniDanmakuBlockRule(type: type, filter: trimmed);
    if (widget.apiService.isLoggedIn) {
      final res = await widget.apiService.addDanmakuBlockRule(
        type: type,
        filter: trimmed,
      );
      if (res is ApiSuccess<OmniDanmakuBlockRule>) {
        added = res.data;
      }
    }
    final next = List<OmniDanmakuBlockRule>.from(_danmakuBlockFilter.rules);
    if (!next.contains(added)) next.add(added);
    _danmakuBlockFilter.updateRules(next);
    await _saveDanmakuBlockRules(next);
    await _reprocessDanmaku();
  }

  Future<void> _likeDanmakuItem(DanmakuItem item) async {
    if (item.dmid <= 0 || _currentCid <= 0) {
      _showHud('已记录赞赏');
      return;
    }
    final res = await widget.apiService.likeDanmaku(
      cid: _currentCid,
      dmid: item.dmid,
    );
    if (!mounted) return;
    switch (res) {
      case ApiSuccess<bool>():
        _showHud('弹幕点赞成功');
      case ApiFailure<bool>(:final message):
        _showSnack(message);
    }
  }

  Future<void> _showDanmakuActionMenu(
    DanmakuItem item,
    Offset globalPos,
  ) async {
    _menuOpen = true;
    _revealControls(scheduleHide: false);
    final selected = await showMenu<String>(
      context: context,
      color: const Color(0xEB222225),
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        globalPos.dx + 1,
        globalPos.dy + 1,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          enabled: false,
          child: Text(
            item.displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const PopupMenuDivider(height: 1),
        const PopupMenuItem<String>(
          value: 'copy',
          child: Text('复制弹幕', style: TextStyle(color: Colors.white)),
        ),
        const PopupMenuItem<String>(
          value: 'like',
          child: Text('点赞弹幕', style: TextStyle(color: Colors.white)),
        ),
        const PopupMenuItem<String>(
          value: 'block_word',
          child: Text('屏蔽此词', style: TextStyle(color: Colors.white)),
        ),
        if (item.midHash.isNotEmpty)
          const PopupMenuItem<String>(
            value: 'block_user',
            child: Text('屏蔽此发送者', style: TextStyle(color: Colors.white)),
          ),
      ],
    );
    _menuOpen = false;
    _revealControls();
    if (!mounted || selected == null) return;

    switch (selected) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: item.text));
        if (mounted) _showHud('已复制弹幕');
      case 'like':
        await _likeDanmakuItem(item);
      case 'block_word':
        await _addQuickDanmakuBlockRule(0, item.text);
        if (mounted) _showHud('已屏蔽关键词: ${item.text}');
      case 'block_user':
        await _addQuickDanmakuBlockRule(2, item.midHash);
        if (mounted) _showHud('已屏蔽该用户弹幕');
    }
  }

  OmniVideoItem? _nextPlayableItem() {
    if (_playlist.isNotEmpty) {
      final pIdx = _playlist.indexWhere(
        (e) => e.bvid == _currentItem.bvid,
      );
      if (pIdx >= 0 && pIdx + 1 < _playlist.length) {
        return _playlist[pIdx + 1];
      }
    }
    final season = _detail?.ugcSeason;
    if (season != null) {
      final eps = season.allEpisodes;
      final idx = eps.indexWhere((e) => e.bvid == _currentItem.bvid);
      if (idx >= 0 && idx + 1 < eps.length) {
        final nextEp = eps[idx + 1];
        return nextEp.toVideoItem(
          authorName: _detail?.authorName ?? _currentItem.authorName,
          authorMid: _detail?.authorMid ?? _currentItem.authorMid,
        );
      }
    }
    return _relatedVideos.isNotEmpty ? _relatedVideos.first : null;
  }

  void _startAutoPlayCountdown() {
    _autoPlayTimer?.cancel();
    if (!mounted || _disposed) return;
    setState(() => _autoPlayCountdown = 5);
    _autoPlayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _disposed) {
        timer.cancel();
        return;
      }
      final current = _autoPlayCountdown ?? 0;
      if (current <= 1) {
        timer.cancel();
        setState(() => _autoPlayCountdown = null);
        final next = _nextPlayableItem();
        if (next != null) {
          _switchVideo(next);
        }
      } else {
        setState(() => _autoPlayCountdown = current - 1);
      }
    });
  }

  void _cancelAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = null;
    if (_autoPlayCountdown != null && mounted && !_disposed) {
      setState(() => _autoPlayCountdown = null);
    } else {
      _autoPlayCountdown = null;
    }
  }

  Future<void> _replayVideo() async {
    _cancelAutoPlay();
    _wasCompleted = false;
    _danmakuController.clear();
    _lastDispatchedDanmakuSeconds = -1.0;
    await widget.playerController.seekTo(Duration.zero);
    await widget.playerController.play();
    _revealControls();
  }

  void _onPositionUpdate(Duration pos) {
    if (_disposed) return;

    final app = widget.appController;
    if (app != null && app.enableResumePlayback && _currentCid > 0) {
      final sec = pos.inSeconds;
      if ((sec - _lastSavedProgressSec).abs() >= 10) {
        _lastSavedProgressSec = sec;
        final durSec = widget.playerController.currentState.duration.inSeconds;
        if (widget.onStandaloneProgress != null) {
          widget.onStandaloneProgress!(_currentItem.bvid, _currentCid, sec, durSec);
        } else {
          unawaited(
            app.saveProgressSeconds(
              _currentItem.bvid,
              _currentCid,
              sec,
              durationSeconds: durSec,
            ),
          );
        }
      }
    }

    _heartbeatTracker.onPosition(
      bvid: _currentItem.bvid,
      cid: _currentCid,
      position: pos,
      isPlaying: widget.playerController.currentState.isPlaying,
    );

    if (!_showDanmaku) return;
    final currentSecs = pos.inMilliseconds / 1000.0;
    if (currentSecs < _lastDispatchedDanmakuSeconds) {
      _danmakuController.clear();
      _lastDispatchedDanmakuSeconds = currentSecs - 0.1;
    }
    if (_lastDispatchedDanmakuSeconds < 0) {
      _lastDispatchedDanmakuSeconds = currentSecs - 0.1;
    }
    if (currentSecs - _lastDispatchedDanmakuSeconds > 2.5) {
      _danmakuController.clear();
      _lastDispatchedDanmakuSeconds = currentSecs - 0.1;
    }

    final batch = _danmakuPipeline.itemsInRange(
      _lastDispatchedDanmakuSeconds,
      currentSecs,
    );
    _lastDispatchedDanmakuSeconds = currentSecs;
    if (batch.isNotEmpty) {
      _danmakuController.addItems(batch);
    }
  }

  bool _shouldKeepControlsVisible(VideoState state) {
    return !state.isPlaying ||
        state.isCompleted ||
        _isLoadingMedia ||
        state.isBuffering ||
        _errorMessage != null ||
        _pointerOverControls ||
        _menuOpen ||
        _showDanmakuSettings ||
        _danmakuFocusNode.hasFocus ||
        (_attachedSponsorModule?.hasVisibleBottomBar ?? false);
  }

  void _revealControls({bool scheduleHide = true}) {
    if (_disposed || !mounted) return;
    _controlsHideTimer?.cancel();
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    if (scheduleHide) {
      _controlsHideTimer = Timer(widget.controlsAutoHideDelay, () {
        if (_disposed || !mounted) return;
        if (_shouldKeepControlsVisible(widget.playerController.currentState)) {
          return;
        }
        setState(() => _controlsVisible = false);
      });
    }
  }

  void _handleStageTap() {
    final state = widget.playerController.currentState;
    final effectiveVisible =
        _controlsVisible || _shouldKeepControlsVisible(state);
    if (!effectiveVisible) {
      _revealControls();
      return;
    }
    final wasPlaying = state.isPlaying;
    unawaited(widget.playerController.togglePlayPause());
    _showHud(wasPlaying ? '暂停' : '播放');
    _revealControls();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _handleLike() async {
    if (_actionBusy) return;
    final target = !_relation.liked;
    setState(() => _actionBusy = true);
    final res = await widget.apiService.likeVideo(
      bvid: _currentItem.bvid,
      like: target,
    );
    if (!mounted) return;
    setState(() {
      _actionBusy = false;
      switch (res) {
        case ApiSuccess<bool>(:final data):
          if (data != _relation.liked) {
            _likeCount = (_likeCount + (data ? 1 : -1)).clamp(0, 1 << 30);
          }
          _relation = _relation.copyWith(liked: data);
          _showHud(data ? '已点赞' : '已取消点赞');
        case ApiFailure<bool>(:final message):
          _showSnack(message);
      }
    });
  }

  Future<void> _handleCoin() async {
    if (_actionBusy) return;
    if (_relation.coinCount >= 2) {
      _showSnack('已投满 2 枚硬币');
      return;
    }
    final choice = await showOmniCoinDialog(context);
    if (choice == null || !mounted) return;

    setState(() => _actionBusy = true);
    final res = await widget.apiService.coinVideo(
      bvid: _currentItem.bvid,
      multiply: choice.multiply,
      alsoLike: choice.alsoLike,
    );
    if (!mounted) return;
    setState(() {
      _actionBusy = false;
      switch (res) {
        case ApiSuccess<int>(:final data):
          _coinCount += data;
          var nextLiked = _relation.liked;
          if (choice.alsoLike && !nextLiked) {
            nextLiked = true;
            _likeCount += 1;
          }
          _relation = _relation.copyWith(
            coinCount: (_relation.coinCount + data).clamp(0, 2),
            liked: nextLiked,
          );
          _showHud('投币 +$data');
        case ApiFailure<int>(:final message):
          _showSnack(message);
      }
    });
  }

  Future<void> _handleFavorite() async {
    if (_actionBusy) return;
    final aid = _detail?.aid ?? _currentItem.aid;
    if (aid <= 0) {
      _showSnack('视频元数据尚未加载完成');
      return;
    }

    setState(() => _actionBusy = true);
    final foldersRes = await widget.apiService.fetchFavFolders(
      widget.currentUserMid,
      rid: aid,
    );
    if (!mounted) return;
    setState(() => _actionBusy = false);

    if (foldersRes is ApiFailure<List<OmniFavFolder>>) {
      _showSnack(foldersRes.message);
      return;
    }

    final folders = (foldersRes as ApiSuccess<List<OmniFavFolder>>).data;
    final selection = await showOmniFavFolderDialog(context, folders);
    if (selection == null ||
        (selection.addIds.isEmpty && selection.delIds.isEmpty) ||
        !mounted) {
      return;
    }

    setState(() => _actionBusy = true);
    final dealRes = await widget.apiService.dealFavVideo(
      aid: aid,
      addMediaIds: selection.addIds,
      delMediaIds: selection.delIds,
    );
    if (!mounted) return;
    setState(() {
      _actionBusy = false;
      switch (dealRes) {
        case ApiSuccess<bool>():
          final hadFav = _relation.favorited;
          final nowFav = selection.addIds.isNotEmpty ||
              folders.any(
                (f) => f.favState && !selection.delIds.contains(f.id),
              );
          if (nowFav != hadFav) {
            _favoriteCount =
                (_favoriteCount + (nowFav ? 1 : -1)).clamp(0, 1 << 30);
          }
          _relation = _relation.copyWith(favorited: nowFav);
          _showHud(nowFav ? '已收藏' : '已移出收藏');
        case ApiFailure<bool>(:final message):
          _showSnack(message);
      }
    });
  }

  Future<void> _handleTriple() async {
    if (_actionBusy) return;
    setState(() => _actionBusy = true);
    final res = await widget.apiService.tripleVideo(_currentItem.bvid);
    if (!mounted) return;
    setState(() {
      _actionBusy = false;
      switch (res) {
        case ApiSuccess<OmniTripleResult>(:final data):
          if (data.liked && !_relation.liked) _likeCount += 1;
          if (data.coined && !_relation.coined) {
            _coinCount += data.coinMultiply;
          }
          if (data.favorited && !_relation.favorited) _favoriteCount += 1;
          _relation = OmniVideoRelation(
            liked: _relation.liked || data.liked,
            coinCount: data.coined
                ? data.coinMultiply.clamp(1, 2)
                : _relation.coinCount,
            favorited: _relation.favorited || data.favorited,
          );
          _showHud('一键三连成功！');
        case ApiFailure<OmniTripleResult>(:final message):
          _showSnack(message);
      }
    });
  }

  void _showHud(String message, {double? volume}) {
    _hudTimer?.cancel();
    setState(() {
      _hudMessage = message;
      _hudVolume = volume;
    });
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _disposed) return;
      setState(() {
        _hudMessage = null;
        _hudVolume = null;
      });
    });
  }

  Future<void> _toggleFullscreen() async {
    _danmakuPopover.hide();
    if (_isMiniPip) {
      await _toggleMiniPip();
    }
    final next = !_isFullscreen;
    setState(() {
      _isFullscreen = next;
    });
    if (widget.enableNativeFullscreen) {
      try {
        await windowManager.setFullScreen(next);
      } catch (_) {}
    }
    _showHud(next ? '全屏' : '退出全屏');
    _revealControls();
  }

  Future<void> _toggleMiniPip() async {
    if (_miniPipBusy) return;
    _miniPipBusy = true;
    try {
      _danmakuPopover.hide();
      if (_isFullscreen) {
        await _toggleFullscreen();
      }
      final next = !_isMiniPip;
      if (widget.enableNativeFullscreen) {
        try {
          if (next) {
            _wasMaximizedBeforePip = await windowManager.isMaximized();
            if (_wasMaximizedBeforePip) {
              await windowManager.unmaximize();
            } else {
              _savedNormalBounds = await windowManager.getBounds();
            }
            await windowManager.setMinimumSize(const Size(320, 180));
            await windowManager.setAlwaysOnTop(true);
            await windowManager.setSize(const Size(480, 270));
          } else {
            await windowManager.setAlwaysOnTop(false);
            await windowManager.setMinimumSize(const Size(960, 640));
            if (_wasMaximizedBeforePip) {
              _wasMaximizedBeforePip = false;
              await windowManager.maximize();
            } else {
              final prev = _savedNormalBounds;
              if (prev != null) {
                await windowManager.setBounds(prev);
              } else {
                await windowManager.setSize(const Size(1280, 820));
              }
            }
          }
        } catch (_) {}
      }
      if (!mounted || _disposed) return;
      setState(() => _isMiniPip = next);
      _revealControls();
    } finally {
      _miniPipBusy = false;
    }
  }

  Future<void> _captureScreenshot() async {
    final bytes = await widget.playerController.captureScreenshot();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showHud('截图仅在视频播放时可用');
      return;
    }
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final shotDir = Directory(
        '${docsDir.path}${Platform.pathSeparator}Omnibili'
        '${Platform.pathSeparator}Screenshots',
      );
      if (!shotDir.existsSync()) {
        await shotDir.create(recursive: true);
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final file = File(
        '${shotDir.path}${Platform.pathSeparator}'
        'omnibili_${_currentItem.bvid}_$ts.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      _showSnack('截图已保存至 ${file.path}');
    } catch (e) {
      if (mounted) _showSnack('保存截图失败: $e');
    }
  }

  void _toggleDanmaku() {
    setState(() {
      _showDanmaku = !_showDanmaku;
    });
    if (!_showDanmaku) {
      _danmakuController.clear();
    }
    _showHud(_showDanmaku ? '弹幕: 开' : '弹幕: 关');
  }

  Future<void> _stepSpeed(int direction) async {
    final current = widget.playerController.currentState.playbackSpeed;
    var bestIdx = 2;
    var bestDiff = 999.0;
    for (var i = 0; i < _speedOptions.length; i++) {
      final diff = (_speedOptions[i] - current).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestIdx = i;
      }
    }
    final nextIdx = (bestIdx + direction).clamp(0, _speedOptions.length - 1);
    final nextSpeed = _speedOptions[nextIdx];
    await widget.playerController.setSpeed(nextSpeed);
    _showHud('倍速 ${nextSpeed}x');
  }

  Future<void> _handleEscape() async {
    if (_isMiniPip) {
      await _toggleMiniPip();
    } else if (_isFullscreen) {
      await _toggleFullscreen();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (OmniPlayerShortcuts.isCapturingShortcut) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    if (primaryContext != null &&
        (primaryContext.widget is EditableText ||
            primaryContext.findAncestorWidgetOfExactType<EditableText>() !=
                null)) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      if (_danmakuPopover.isOpen) {
        _danmakuPopover.hide();
        return KeyEventResult.handled;
      }
      final sponsorMod = _findSponsorModule(widget.registry.activeModules);
      if (sponsorMod != null && sponsorMod.hasVisibleBottomBar) {
        sponsorMod.dismissBar();
        return KeyEventResult.handled;
      }
      unawaited(_handleEscape());
      return KeyEventResult.handled;
    }

    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.mediaPlayPause) {
        final wasPlaying = widget.playerController.currentState.isPlaying;
        unawaited(widget.playerController.togglePlayPause());
        _showHud(wasPlaying ? '暂停' : '播放');
        _revealControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPlay) {
        unawaited(widget.playerController.play());
        _showHud('播放');
        _revealControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPause ||
          key == LogicalKeyboardKey.mediaStop) {
        unawaited(widget.playerController.pause());
        _showHud('暂停');
        _revealControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaTrackNext) {
        unawaited(_playNextItem());
        _revealControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaTrackPrevious) {
        unawaited(_playPreviousItem());
        _revealControls();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.audioVolumeMute) {
        final wasMuted = widget.playerController.currentState.isMuted;
        unawaited(widget.playerController.toggleMute());
        _showHud(wasMuted ? '取消静音' : '静音');
        _revealControls();
        return KeyEventResult.handled;
      }
    }

    final app = widget.appController;
    final shortcuts = app?.playerShortcuts ?? const OmniPlayerShortcuts();
    final hw = HardwareKeyboard.instance;
    final action = shortcuts.matchEvent(
      event,
      ctrlPressed: hw.isControlPressed,
      shiftPressed: hw.isShiftPressed,
      altPressed: hw.isAltPressed,
    );
    if (action == null) return KeyEventResult.ignored;

    switch (action) {
      case OmniPlayerShortcutAction.playPause:
        final wasPlaying = widget.playerController.currentState.isPlaying;
        unawaited(widget.playerController.togglePlayPause());
        _showHud(wasPlaying ? '暂停' : '播放');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.seekForward:
        unawaited(widget.playerController.seekBy(const Duration(seconds: 5)));
        _showHud('快进 +5s');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.seekBackward:
        unawaited(widget.playerController.seekBy(const Duration(seconds: -5)));
        _showHud('快退 -5s');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.volumeUp:
        final next =
            (widget.playerController.currentState.volume + 0.05).clamp(0.0, 1.0);
        unawaited(widget.playerController.setVolume(next));
        _showHud('音量 ${(next * 100).round()}%');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.volumeDown:
        final next =
            (widget.playerController.currentState.volume - 0.05).clamp(0.0, 1.0);
        unawaited(widget.playerController.setVolume(next));
        _showHud('音量 ${(next * 100).round()}%');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleMute:
        final wasMuted = widget.playerController.currentState.isMuted;
        unawaited(widget.playerController.toggleMute());
        _showHud(wasMuted ? '取消静音' : '静音');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleFullscreen:
        unawaited(_toggleFullscreen());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleDanmaku:
        _toggleDanmaku();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.speedUp:
        unawaited(_stepSpeed(1));
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.speedDown:
        unawaited(_stepSpeed(-1));
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.speedReset:
        unawaited(widget.playerController.setSpeed(1.0));
        if (app?.rememberPlaybackSpeed == true) {
          unawaited(app!.setLastPlaybackSpeed(1.0));
        }
        _showHud('倍速 1.0x');
        _revealControls();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.likeVideo:
        unawaited(_handleLike());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.coinVideo:
        unawaited(_handleCoin());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.favoriteVideo:
        unawaited(_handleFavorite());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.screenshot:
        unawaited(_captureScreenshot());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.prevPart:
        unawaited(_playPreviousItem());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.nextPart:
        unawaited(_playNextItem());
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.undoSponsorSkip:
        final sponsorMod =
            _findSponsorModule(widget.registry.activeModules);
        if (sponsorMod != null) {
          unawaited(
            sponsorMod.undoLastSkip().then((undone) {
              if (undone && mounted && !_disposed) {
                _showHud('已撤销空降跳过');
                _revealControls();
              }
            }),
          );
        }
        return KeyEventResult.handled;
    }
  }

  void _onSponsorModuleRevisionChanged() {
    if (_disposed || !mounted) return;
    final mod = _attachedSponsorModule;
    if (mod == null) return;
    final notice = mod.activeUndoNotice;
    final visible = mod.hasVisibleBottomBar;
    if (notice != null && notice.createdAt != _lastSponsorNoticeAt) {
      _lastSponsorNoticeAt = notice.createdAt;
      _wasSponsorBarVisible = true;
      _revealControls(scheduleHide: false);
      return;
    }
    if (visible && !_wasSponsorBarVisible) {
      _wasSponsorBarVisible = true;
      _revealControls(scheduleHide: false);
    } else if (!visible && _wasSponsorBarVisible) {
      _wasSponsorBarVisible = false;
      _revealControls();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    widget.windowCommandBridge?._detach();
    _controlsHideTimer?.cancel();
    _autoPlayTimer?.cancel();
    _hudTimer?.cancel();
    _resumeToastTimer?.cancel();
    final app = widget.appController;
    if (app != null && app.enableResumePlayback && _currentCid > 0) {
      final st = widget.playerController.currentState;
      if (widget.onStandaloneProgress != null) {
        widget.onStandaloneProgress!(
          _currentItem.bvid,
          _currentCid,
          st.position.inSeconds,
          st.duration.inSeconds,
        );
      } else {
        unawaited(
          app.saveProgressSeconds(
            _currentItem.bvid,
            _currentCid,
            st.position.inSeconds,
            durationSeconds: st.duration.inSeconds,
          ),
        );
      }
    }
    unawaited(_heartbeatTracker.flush());
    _attachedSponsorModule?.segmentsRevision
        .removeListener(_onSponsorModuleRevisionChanged);
    _attachedSponsorModule = null;
    unawaited(_positionSub?.cancel());
    unawaited(_stateSub?.cancel());
    _danmakuPopover.dispose();
    _danmakuController.dispose();
    _danmakuInputController.dispose();
    _danmakuFocusNode.dispose();
    _focusNode.dispose();
    _switchAnimController.dispose();
    _sleepTimerService.dispose();
    unawaited(_smtcBridge.clear());
    _smtcBridge.dispose();
    final proxy = widget.moduleContext.playerController;
    if (proxy is ProxyOmniPlayerController) {
      proxy.detach(widget.playerController);
    }
    if (_isFullscreen && widget.enableNativeFullscreen) {
      unawaited(windowManager.setFullScreen(false).catchError((Object _) {}));
    }
    if (_isMiniPip && widget.enableNativeFullscreen) {
      unawaited(windowManager.setAlwaysOnTop(false).catchError((Object _) {}));
      unawaited(
        windowManager
            .setMinimumSize(const Size(960, 640))
            .catchError((Object _) {}),
      );
      if (_wasMaximizedBeforePip) {
        unawaited(windowManager.maximize().catchError((Object _) {}));
      } else {
        final prev = _savedNormalBounds;
        if (prev != null) {
          unawaited(windowManager.setBounds(prev).catchError((Object _) {}));
        }
      }
    }
    unawaited(widget.playerController.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
        backgroundColor: Colors.transparent,
        body: OmniAmbientBackdrop(
          subtle: true,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_isFullscreen && !_isMiniPip)
              OmniWindowTitleBar(
                useGlass: true,
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                borderRadius: BorderRadius.circular(20),
                boxShadow: OmniThemeTokens.sidebarShadow(
                  Theme.of(context).brightness,
                ),
                enableNativeWindowControls: widget.enableNativeFullscreen,
                leading: OmniBackButton(
                  key: const Key('player_back_button'),
                  onPressed: () {
                    if (widget.isStandaloneWindow) {
                      if (widget.enableNativeFullscreen) {
                        unawaited(windowManager.close());
                      }
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                ),
                center: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _detail?.title ?? _currentItem.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Tooltip(
                      message: '点击复制 BV 号',
                      waitDuration: const Duration(milliseconds: 250),
                      child: Material(
                        color: OmniThemeTokens.softFillColor(context),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          key: const Key('player_bvid_copy_pill'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: _currentItem.bvid),
                            );
                            if (mounted) {
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '已复制 BV 号: ${_currentItem.bvid}',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _currentItem.bvid,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(width: 4),
                                BiliSvg(
                                  'ui/copy_line',
                                  size: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: (!_isFullscreen && !_isMiniPip)
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 0, 10),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              clipBehavior: Clip.antiAlias,
                              child: SelectionContainer.disabled(
                                child: RepaintBoundary(
                                  child: _buildVideoStage(),
                                ),
                              ),
                            ),
                          )
                        : SelectionContainer.disabled(
                            child: RepaintBoundary(
                              child: _buildVideoStage(),
                            ),
                          ),
                  ),
                  if (!_isFullscreen && !_isMiniPip) ...[
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 0, 10, 10),
                      child: SizedBox(
                        width: 390,
                        child: RepaintBoundary(
                          child: OmniGlassSurface(
                          key: const Key('player_side_panel_glass'),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: OmniThemeTokens.sidebarShadow(
                            Theme.of(context).brightness,
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: _buildSidePanel(),
                          ),
                        ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        ),
      ),
      ),
    );
  }

  Widget _buildVideoStage() {
    final listenables = <Listenable>[
      widget.registry,
      if (widget.appController != null) widget.appController!,
    ];
    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        return StreamBuilder<VideoState>(
          stream: widget.playerController.videoStateStream,
          initialData: widget.playerController.currentState,
          builder: (context, snapshot) {
            final state = snapshot.data ?? widget.playerController.currentState;
            final controller = widget.playerController;
            final activeModules = widget.registry.activeModules;
            final effectiveVisible =
                _controlsVisible || _shouldKeepControlsVisible(state);

            return KeyedSubtree(
              key: _videoStageAnchorKey,
              child: Listener(
                key: const Key('player_video_stage_listener'),
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  final delta = event.scrollDelta.dy;
                  if (delta != 0) {
                    final step = delta < 0 ? 0.05 : -0.05;
                    final next = (widget.playerController.currentState.volume +
                            step)
                        .clamp(0.0, 1.0);
                    unawaited(widget.playerController.setVolume(next));
                    _showHud('音量 ${(next * 100).round()}%', volume: next);
                    _revealControls();
                  }
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onSecondaryTapUp: (details) => _showVideoContextMenu(
                  context,
                  details.globalPosition,
                  state,
                ),
                child: MouseRegion(
                  cursor: (_isFullscreen && !effectiveVisible)
                      ? SystemMouseCursors.none
                      : SystemMouseCursors.basic,
                  onHover: (event) {
                    _revealControls();
                    _danmakuController.updateHover(event.localPosition);
                  },
                  onEnter: (_) => _revealControls(),
                  onExit: (_) => _danmakuController.updateHover(null),
                  child: ColoredBox(
                    color: Colors.black,
                    child: AnimatedBuilder(
                      animation: _switchAnimController,
                      builder: (context, child) {
                        final raw = _switchAnimController.value;
                        final style = widget.appController?.videoTransitionStyle ??
                            OmniVideoTransitionStyle.smooth;
                        if (raw >= 1.0 || style == OmniVideoTransitionStyle.none) {
                          return child!;
                        }
                        final curve = style == OmniVideoTransitionStyle.fade
                            ? OmniMotion.standardEase
                            : OmniMotion.continuity;
                        final t = curve.transform(raw.clamp(0.0, 1.0));
                        return switch (style) {
                          OmniVideoTransitionStyle.smooth => Opacity(
                              opacity: (0.25 + 0.75 * t).clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: 0.96 + 0.04 * t,
                                child: child,
                              ),
                            ),
                          OmniVideoTransitionStyle.slide => Opacity(
                              opacity: (0.35 + 0.65 * t).clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset((1 - t) * 48.0, 0),
                                child: child,
                              ),
                            ),
                          OmniVideoTransitionStyle.fade => Opacity(
                              opacity: t.clamp(0.0, 1.0),
                              child: child,
                            ),
                          OmniVideoTransitionStyle.none => child!,
                        };
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                        if (_audioOnlyMode)
                          const SizedBox.shrink()
                        else if (controller is MediaKitPlayerController)
                          RepaintBoundary(
                            child: Transform.flip(
                              flipX: _mirrorFlip,
                              child: Video(
                                controller: controller.videoController,
                                fit: _videoBoxFit,
                                controls: NoVideoControls,
                              ),
                            ),
                          )
                        else
                          Transform.flip(
                            flipX: _mirrorFlip,
                            child: Center(
                              child: Text(
                                state.title.isEmpty
                                    ? _currentItem.title
                                    : state.title,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                          ),
                        if (!_audioOnlyMode &&
                            controller is MediaKitPlayerController &&
                            (_detail?.coverUrl ?? _currentItem.coverUrl)
                                .isNotEmpty)
                          IgnorePointer(
                            child: AnimatedOpacity(
                              opacity: (state.position > Duration.zero ||
                                      (state.isPlaying &&
                                          !state.isBuffering &&
                                          !_isLoadingMedia))
                                  ? 0.0
                                  : 0.92,
                              duration: const Duration(milliseconds: 220),
                              child: Image.network(
                                _detail?.coverUrl ?? _currentItem.coverUrl,
                                fit: _videoBoxFit,
                                headers: const <String, String>{
                                  'referer': BiliEndpoints.biliReferer,
                                  'user-agent': BiliEndpoints.pcUserAgent,
                                },
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        if (!_audioOnlyMode)
                          OmniDanmakuOverlay(
                            controller: _danmakuController,
                            enabled: _showDanmaku,
                            isPlaying: state.isPlaying,
                            settings: _danmakuSettings,
                          ),
                        if (_showStatsOverlay)
                          Positioned(
                            top: 14,
                            left: 14,
                            child: OmniPlayerStatsOverlay(
                              state: state,
                              bvid: _currentItem.bvid,
                              cid: _currentCid,
                              danmakuCount: _detail?.danmakuCount ??
                                  _currentItem.danmakuCount,
                              onClose: () =>
                                  setState(() => _showStatsOverlay = false),
                            ),
                          ),
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTapUp: (details) {
                            if (!_audioOnlyMode && _showDanmaku) {
                              final hit = _danmakuController.hitTest(
                                details.localPosition,
                              );
                              if (hit != null) {
                                unawaited(
                                  _showDanmakuActionMenu(
                                    hit,
                                    details.globalPosition,
                                  ),
                                );
                                return;
                              }
                            }
                            _handleStageTap();
                          },
                          onDoubleTap: () => unawaited(_toggleFullscreen()),
                        ),
                      ),
                        if (_audioOnlyMode)
                          Positioned.fill(
                            child: _buildAudioOnlyStage(context, state),
                          ),
                        if (_isMiniPip)
                          Positioned.fill(
                            child: AnimatedOpacity(
                              opacity: effectiveVisible ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 180),
                              child: IgnorePointer(
                                ignoring: !effectiveVisible,
                                child: OmniMiniPipOverlay(
                                  badgeLabel: '置顶视频小窗',
                                  isPlaying: state.isPlaying,
                                  isMuted: state.isMuted,
                                  showDanmaku: _showDanmaku,
                                  enableNativeDrag: widget.enableNativeFullscreen,
                                  exitButtonKey:
                                      const Key('player_pip_exit_button'),
                                  restoreButtonKey:
                                      const Key('player_pip_restore_button'),
                                  restoreLabel: '还原窗口',
                                  onHoverChanged: (hovering) {
                                    _pointerOverControls = hovering;
                                    if (hovering) {
                                      _revealControls(scheduleHide: false);
                                    } else {
                                      _revealControls();
                                    }
                                  },
                                  onTogglePlayPause: () {
                                    final wasPlaying = state.isPlaying;
                                    unawaited(
                                      widget.playerController.togglePlayPause(),
                                    );
                                    _showHud(wasPlaying ? '暂停' : '播放');
                                    _revealControls();
                                  },
                                  onToggleMute: () {
                                    final wasMuted = state.isMuted;
                                    unawaited(
                                      widget.playerController.toggleMute(),
                                    );
                                    _showHud(wasMuted ? '取消静音' : '静音');
                                    _revealControls();
                                  },
                                  onToggleDanmaku: _toggleDanmaku,
                                  onExitMiniPip: () =>
                                      unawaited(_toggleMiniPip()),
                                ),
                              ),
                            ),
                          ),
                      if (_isLoadingMedia || state.isBuffering)
                        const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      if (_errorMessage != null)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(
                                OmniThemeTokens.panelRadius,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _errorMessage!,
                                  style: const TextStyle(color: Colors.white),
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: () =>
                                      _loadVideo(cidOverride: _currentCid),
                                  child: const Text('重试加载'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_hudMessage != null)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                key: const Key('player_center_hud'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.76),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: _hudVolume != null
                                    ? Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              BiliVolumeIcon(
                                                size: 26,
                                                color: Colors.white,
                                                volume: _hudVolume!,
                                                muted: _hudVolume! <= 0.001,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                '${(_hudVolume! * 100).round()}%',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: <FontFeature>[
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          SizedBox(
                                            width: 116,
                                            height: 4,
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: LinearProgressIndicator(
                                                value: _hudVolume!
                                                    .clamp(0.0, 1.0),
                                                backgroundColor: Colors.white24,
                                                valueColor:
                                                    AlwaysStoppedAnimation<Color>(
                                                  Theme.of(context)
                                                      .colorScheme
                                                      .primary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Text(
                                        _hudMessage!,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      if (state.isCompleted &&
                          !_isLoadingMedia &&
                          _errorMessage == null)
                        Positioned.fill(
                          child: _buildEndOverlay(context, state),
                        ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: effectiveVisible ? 78 : 24,
                        child: StreamBuilder<Duration>(
                          stream: widget.playerController.positionStream,
                          initialData: state.position,
                          builder: (context, posSnap) {
                            return OmniSubtitleOverlay(
                              cues: _subtitleCues,
                              position: posSnap.data ?? state.position,
                              enabled: _subtitlesEnabled,
                              fontSize: _subtitleFontSize,
                            );
                          },
                        ),
                      ),
                      if (_resumeToastSeconds != null &&
                          !state.isCompleted &&
                          _errorMessage == null)
                        Positioned(
                          left: 16,
                          bottom: effectiveVisible ? 104 : 22,
                          child: OmniResumeToast(
                            resumeSeconds: _resumeToastSeconds!,
                            onRestartFromZero: () {
                              _resumeToastTimer?.cancel();
                              setState(() => _resumeToastSeconds = null);
                              unawaited(
                                widget.playerController.seekTo(Duration.zero),
                              );
                            },
                            onDismiss: () {
                              _resumeToastTimer?.cancel();
                              setState(() => _resumeToastSeconds = null);
                            },
                          ),
                        ),
                      if (!effectiveVisible &&
                          (widget.appController?.progressBarBottomHairline ??
                              true) &&
                          !_isMiniPip)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: StreamBuilder<Duration>(
                            stream: widget.playerController.positionStream,
                            initialData: state.position,
                            builder: (context, posSnap) {
                              final sponsorMod = _findSponsorModule(
                                activeModules,
                              );
                              final showSegs = widget.appController
                                      ?.progressBarShowSponsorSegments ??
                                  true;
                              if (sponsorMod == null) {
                                return OmniBottomHairlineProgressBar(
                                  position: posSnap.data ?? state.position,
                                  duration: state.duration,
                                  accentColor:
                                      Theme.of(context).colorScheme.primary,
                                  showSponsorSegments: showSegs,
                                );
                              }
                              return ValueListenableBuilder<int>(
                                valueListenable: sponsorMod.segmentsRevision,
                                builder: (context, _, _) {
                                  return OmniBottomHairlineProgressBar(
                                    position: posSnap.data ?? state.position,
                                    duration: state.duration,
                                    accentColor:
                                        Theme.of(context).colorScheme.primary,
                                    showSponsorSegments: showSegs,
                                    highlightSegments:
                                        _toHighlightSegments(sponsorMod),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      if (!_isMiniPip)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: MouseRegion(
                          onEnter: (_) {
                            _pointerOverControls = true;
                            _revealControls(scheduleHide: false);
                          },
                          onExit: (_) {
                            _pointerOverControls = false;
                            _revealControls();
                          },
                          child: AnimatedSlide(
                            offset: effectiveVisible
                                ? Offset.zero
                                : const Offset(0, 0.14),
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: AnimatedOpacity(
                              key: const Key('player_controls_opacity'),
                              opacity: effectiveVisible ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              child: IgnorePointer(
                                ignoring: !effectiveVisible,
                                child: _buildControlBar(
                                  context,
                                  state,
                                  activeModules,
                                ),
                              ),
                            ),
                          ),
                          ),
                        ),
                      ],
                    ),
                    ),
                  ),
                ),
              ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleDanmakuSettingsPopover() {
    _danmakuPopover.toggle(
      context: context,
      triggerKey: _danmakuSettingsBtnAnchorKey,
      stageKey: _videoStageAnchorKey,
      settingsGetter: () => _danmakuSettings,
      onSettingsChanged: (next, {bool persist = true}) {
        unawaited(_updateDanmakuSettings(next, persist: persist));
      },
      blockRuleCountGetter: () => _danmakuBlockFilter.rules.length,
      onOpenBlocklist: () => unawaited(_openDanmakuBlockDialog()),
      onVisibilityChanged: (open) {
        if (!mounted || _disposed) return;
        if (_showDanmakuSettings != open) {
          setState(() => _showDanmakuSettings = open);
        }
        _revealControls(scheduleHide: !open);
      },
      onPointerHoverChanged: (hovering) {
        _pointerOverControls = hovering;
        if (!hovering) {
          _revealControls();
        }
      },
    );
  }

  Future<void> _sendDanmaku() async {
    final text = _danmakuInputController.text.trim();
    if (text.isEmpty || _sendingDanmaku) return;
    final cid = _currentCid > 0 ? _currentCid : _currentItem.cid;
    if (cid <= 0) {
      _showSnack('视频弹幕池尚未就绪');
      return;
    }

    setState(() => _sendingDanmaku = true);
    final posMs = widget.playerController.currentState.position.inMilliseconds;
    final res = await widget.apiService.sendDanmaku(
      bvid: _currentItem.bvid,
      cid: cid,
      message: text,
      progressMs: posMs,
      mode: _danmakuMode,
      color: _danmakuColor,
    );
    if (!mounted) return;

    setState(() => _sendingDanmaku = false);
    switch (res) {
      case ApiSuccess<bool>():
        _danmakuInputController.clear();
        _danmakuFocusNode.unfocus();
        _danmakuController.addItems(<DanmakuItem>[
          DanmakuItem(
            text: text,
            timeSeconds: posMs / 1000.0,
            color: _danmakuColor,
            mode: _danmakuMode,
            midHash: 'self',
          ),
        ]);
        _showHud('弹幕已发送');
      case ApiFailure<bool>(:final message):
        _showSnack(message);
    }
  }

  Future<void> _showVideoContextMenu(
    BuildContext context,
    Offset globalPos,
    VideoState state,
  ) async {
    _menuOpen = true;
    _revealControls(scheduleHide: false);
    final selected = await showMenu<String>(
      context: context,
      color: const Color(0xEB222225),
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        globalPos.dx + 1,
        globalPos.dy + 1,
      ),
      items: const <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'copy_url',
          child: Text('复制视频地址（精准空降）', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'color',
          child: Text('视频色彩调整', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: 'audio',
          child: Text('视频音效调节', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: 'shortcuts',
          child: Text('快捷键说明', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuItem<String>(
          value: 'changelog',
          child: Text('更新历史 v1.0.0', style: TextStyle(color: Colors.white)),
        ),
        PopupMenuDivider(height: 1),
        PopupMenuItem<String>(
          value: 'stats',
          child: Text('视频统计信息', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
    _menuOpen = false;
    _revealControls();
    if (!mounted || selected == null) return;

    switch (selected) {
      case 'copy_url':
        final t = state.position.inSeconds;
        final url = 'https://www.bilibili.com/video/${_currentItem.bvid}?t=$t';
        await Clipboard.setData(ClipboardData(text: url));
        if (mounted) _showHud('已复制精准空降地址');
      case 'color':
        await _openColorAdjustDialog();
      case 'audio':
        await _openAudioAdjustDialog();
      case 'shortcuts':
        await _openShortcutsDialog();
      case 'changelog':
        await _openChangelogDialog();
      case 'stats':
        setState(() => _showStatsOverlay = !_showStatsOverlay);
    }
  }

  Future<void> _openColorAdjustDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          void apply() {
            unawaited(
              widget.playerController.setVideoColor(
                brightness: _brightness,
                contrast: _contrast,
                saturation: _saturation,
                gamma: _gamma,
                hue: _hue,
              ),
            );
          }

          Widget sliderRow(
            String label,
            double value,
            ValueChanged<double> onChanged,
          ) {
            return Row(
              children: [
                SizedBox(width: 48, child: Text(label)),
                Expanded(
                  child: Slider(
                    value: value,
                    min: -50,
                    max: 50,
                    onChanged: (v) {
                      setDlgState(() => onChanged(v));
                      apply();
                    },
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text('${value.round()}', textAlign: TextAlign.end),
                ),
              ],
            );
          }

          return AlertDialog(
            title: const Text('视频色彩调整'),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  sliderRow('亮度', _brightness, (v) => _brightness = v),
                  sliderRow('对比度', _contrast, (v) => _contrast = v),
                  sliderRow('饱和度', _saturation, (v) => _saturation = v),
                  sliderRow('伽马', _gamma, (v) => _gamma = v),
                  sliderRow('色相', _hue, (v) => _hue = v),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  setDlgState(() {
                    _brightness = 0;
                    _contrast = 0;
                    _saturation = 0;
                    _gamma = 0;
                    _hue = 0;
                  });
                  apply();
                },
                child: const Text('重置'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('完成'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openAudioAdjustDialog() async {
    const presets = <({String label, String filter})>[
      (label: '标准原声', filter: ''),
      (label: '人声增强', filter: 'equalizer=f=1200:t=q:w=1.0:g=4'),
      (label: '重低音', filter: 'equalizer=f=90:t=q:w=1.0:g=5'),
      (label: '影院环绕', filter: 'extrastereo=m=1.6'),
      (label: '响度均衡', filter: 'dynaudnorm'),
    ];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('视频音效调节'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final p in presets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      setState(() => _audioPresetLabel = p.label);
                      unawaited(widget.playerController.setAudioFilter(p.filter));
                      Navigator.of(ctx).pop();
                      _showHud('音效: ${p.label}');
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _audioPresetLabel == p.label
                            ? Theme.of(ctx)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.12)
                            : OmniThemeTokens.softFillColor(ctx),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: _audioPresetLabel == p.label
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: _audioPresetLabel == p.label
                              ? Theme.of(ctx).colorScheme.primary
                              : Theme.of(ctx).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openShortcutsDialog() async {
    final app = widget.appController;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        Widget buildContent() {
          final shortcuts =
              app?.playerShortcuts ?? const OmniPlayerShortcuts();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (app != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '点击任意条目即可重新录制键位',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              for (final action in OmniPlayerShortcutAction.values)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: app == null
                      ? null
                      : () => unawaited(
                            showOmniShortcutCaptureDialog(
                              ctx,
                              action: action,
                              shortcuts: shortcuts,
                              onChanged: (updated) =>
                                  unawaited(app.setPlayerShortcuts(updated)),
                            ),
                          ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 5,
                      horizontal: 4,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: OmniThemeTokens.softFillColor(ctx),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            shortcuts.bindingFor(action)?.formatLabel() ??
                                '已禁用',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(action.label)),
                      ],
                    ),
                  ),
                ),
              const Divider(height: 16),
              Text(
                '固定操作：Esc 退出全屏或返回 · 滚轮调节音量',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          );
        }

        return AlertDialog(
          key: const Key('player_shortcuts_dialog'),
          scrollable: true,
          title: Row(
            children: [
              BiliSvg(
                'ui/keyboard_line',
                size: 20,
                color: Theme.of(ctx).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Text('快捷键说明'),
            ],
          ),
          content: SizedBox(
            width: (MediaQuery.sizeOf(ctx).width - 80.0).clamp(260.0, 380.0),
            child: app == null
                ? buildContent()
                : ListenableBuilder(
                    listenable: app,
                    builder: (_, _) => buildContent(),
                  ),
          ),
          actions: [
            if (app != null)
              TextButton(
                onPressed: app.playerShortcuts.isDefault
                    ? null
                    : () => unawaited(app.resetPlayerShortcuts()),
                child: const Text('恢复默认'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openChangelogDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('更新历史 v1.0.0'),
        content: const Text(
          '• Apple Music 纯白连续曲率圆角桌面架构\n'
          '• libmpv D3D11VA 硬解 + GLSL 着色器管线\n'
          '• B站原版三连蓄力动效、弹幕发送与楼中楼详情\n'
          '• 高清矢量 SVG 图标与多开源中文字体实时切换',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  SponsorBlockModule? _findSponsorModule(List<OmniModule> activeModules) {
    for (final m in activeModules) {
      if (m is SponsorBlockModule) return m;
    }
    return null;
  }

  List<OmniProgressHighlightSegment> _toHighlightSegments(
    SponsorBlockModule module,
  ) {
    return module.activeVisibleSegments
        .map(
          (s) => OmniProgressHighlightSegment(
            startSeconds: s.startSeconds,
            endSeconds: s.endSeconds,
            color: SponsorSegment.displayColorForSegment(s),
            label: s.isSuspect
                ? '疑似推广'
                : SponsorSegment.labelForCategory(s.category),
          ),
        )
        .toList(growable: false);
  }

  Widget _buildControlBar(
    BuildContext context,
    VideoState state,
    List<OmniModule> activeModules,
  ) {
    final sponsorMod = _findSponsorModule(activeModules);
    final overlays = activeModules
        .where((m) => m is! SponsorBlockModule)
        .map((m) => m.buildProgressBarOverlay(context, state))
        .whereType<Widget>()
        .toList(growable: false);
    final controlSlots = <String, List<Widget>>{};
    final extraModuleActions = <Widget>[];
    for (final module in activeModules) {
      final action = module.buildPlayerControlAction(context, state);
      if (action == null) continue;
      final slotId = switch (module.id) {
        'com.omnibili.sponsor_block' => 'sponsor_block',
        'com.omnibili.downloader' => 'downloader',
        'com.omnibili.mpv_shaders' => 'mpv_shaders',
        _ => null,
      };
      if (slotId != null) {
        controlSlots[slotId] = <Widget>[action];
      } else {
        extraModuleActions.add(action);
      }
    }

    final accent = Theme.of(context).colorScheme.primary;
    final leftControls = <Widget>[
      OmniCinemaIconButton(
        tooltip: state.isPlaying ? '暂停 (Space)' : '播放 (Space)',
        showRestingTile: false,
        size: 32,
        icon: BiliSvg(
          state.isPlaying ? 'ui/pause_fill' : 'ui/play_fill',
          size: 19,
          color: Colors.white,
        ),
        onPressed: () {
          _revealControls();
          unawaited(widget.playerController.togglePlayPause());
        },
      ),
      const SizedBox(width: 4),
      StreamBuilder<Duration>(
        stream: widget.playerController.positionStream,
        initialData: state.position,
        builder: (context, posSnap) {
          final pos = posSnap.data ?? state.position;
          return Text(
            '${OmniVideoItem.formatDuration(pos.inSeconds)} / '
            '${OmniVideoItem.formatDuration(state.duration.inSeconds)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 12,
              fontWeight: FontWeight.w500,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          );
        },
      ),
      const SizedBox(width: 8),
      OmniCinemaIconButton(
        tooltip: '弹幕开关 (D)',
        active: _showDanmaku,
        icon: BiliDanmakuIcon(
          size: 19.5,
          color: _showDanmaku ? accent : Colors.white.withValues(alpha: 0.62),
          enabled: _showDanmaku,
        ),
        onPressed: _toggleDanmaku,
      ),
      const SizedBox(width: 4),
      TapRegion(
        key: _danmakuSettingsBtnAnchorKey,
        groupId: _danmakuPopover.tapRegionGroupId,
        child: OmniCinemaIconButton(
          key: const Key('player_danmaku_settings_button'),
          tooltip: '弹幕设置',
          active: _showDanmakuSettings,
          icon: BiliSvg(
            'ui/brandtv_danmu_setting_line',
            size: 18.5,
            color: _showDanmakuSettings
                ? accent
                : Colors.white.withValues(alpha: 0.92),
          ),
          onPressed: _toggleDanmakuSettingsPopover,
        ),
      ),
    ];

    if (_subtitleTracks.isNotEmpty) {
      controlSlots['subtitle'] = <Widget>[
        PopupMenuButton<int>(
          key: const Key('player_subtitle_button'),
          tooltip: 'CC 字幕',
          initialValue: _subtitlesEnabled ? _selectedSubtitleIndex : -1,
          onOpened: () {
            _menuOpen = true;
            _revealControls(scheduleHide: false);
          },
          onCanceled: () {
            _menuOpen = false;
            _revealControls();
          },
          onSelected: (idx) {
            _menuOpen = false;
            _revealControls();
            if (idx < 0) {
              setState(() => _subtitlesEnabled = false);
            } else {
              unawaited(_selectSubtitleTrack(idx, autoEnable: true));
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem<int>(
              value: -1,
              child: Text('关闭字幕'),
            ),
            for (var i = 0; i < _subtitleTracks.length; i++)
              PopupMenuItem<int>(
                value: i,
                child: Text(
                  _subtitleTracks[i].isAi
                      ? '${_subtitleTracks[i].lanDoc} (AI)'
                      : _subtitleTracks[i].lanDoc,
                ),
              ),
          ],
          child: OmniCinemaIconButton(
            tooltip: '',
            active: _subtitlesEnabled,
            icon: BiliSvg(
              'ui/closed_caption_text_square_line',
              size: 18,
              color: _subtitlesEnabled
                  ? accent
                  : Colors.white.withValues(alpha: 0.88),
            ),
            onPressed: null,
          ),
        ),
      ];
    }
    if (_playUrlData != null && _playUrlData!.acceptQuality.isNotEmpty) {
      final compactQuality = state.qualityLabel.isEmpty
          ? '画质'
          : state.qualityLabel.replaceFirst('高清 ', '').replaceFirst('清晰 ', '');
      controlSlots['quality'] = <Widget>[
        PopupMenuButton<int>(
          tooltip: '清晰度',
          initialValue: _selectedQn,
          onOpened: () {
            _menuOpen = true;
            _revealControls(scheduleHide: false);
          },
          onCanceled: () {
            _menuOpen = false;
            _revealControls();
          },
          onSelected: (qn) {
            _menuOpen = false;
            _loadVideo(cidOverride: _currentCid, qnOverride: qn);
          },
          itemBuilder: (context) => [
            for (final qn in _playUrlData!.acceptQuality)
              PopupMenuItem<int>(
                value: qn,
                child: Text(_playUrlData!.qualityLabelFor(qn)),
              ),
          ],
          child: OmniCinemaBadgeButton(label: compactQuality),
        ),
      ];
    }
    controlSlots['speed'] = <Widget>[
      PopupMenuButton<double>(
        tooltip: '倍速 ([ / ])',
        initialValue: state.playbackSpeed,
        onOpened: () {
          _menuOpen = true;
          _revealControls(scheduleHide: false);
        },
        onCanceled: () {
          _menuOpen = false;
          _revealControls();
        },
        onSelected: (speed) {
          _menuOpen = false;
          _revealControls();
          unawaited(widget.playerController.setSpeed(speed));
          final app = widget.appController;
          if (app != null && app.rememberPlaybackSpeed) {
            unawaited(app.setLastPlaybackSpeed(speed));
          }
        },
        itemBuilder: (context) => [
          for (final s in _speedOptions)
            PopupMenuItem<double>(value: s, child: Text('${s}x')),
        ],
        child: OmniCinemaBadgeButton(
          label: '${state.playbackSpeed}x',
          active: (state.playbackSpeed - 1.0).abs() > 0.01,
        ),
      ),
    ];
    controlSlots['volume'] = <Widget>[
      OmniCinemaVolumeControl(
        volume: state.volume,
        isMuted: state.isMuted,
        onToggleMute: () {
          _revealControls();
          unawaited(widget.playerController.toggleMute());
        },
        onVolumeChanged: (v) {
          _revealControls();
          unawaited(widget.playerController.setVolume(v));
          final app = widget.appController;
          if (app != null && app.rememberPlaybackSpeed) {
            unawaited(app.setLastPlayerVolume(v));
          }
        },
        onPopoverVisibilityChanged: (open) {
          _menuOpen = open;
          _revealControls(scheduleHide: !open);
        },
      ),
    ];
    controlSlots['play_mode'] = <Widget>[
      PopupMenuButton<OmniPlayMode>(
        key: const Key('player_play_mode_button'),
        tooltip: '播单模式: ${_playMode.label}',
        initialValue: _playMode,
        onOpened: () {
          _menuOpen = true;
          _revealControls(scheduleHide: false);
        },
        onCanceled: () {
          _menuOpen = false;
          _revealControls();
        },
        onSelected: (mode) {
          _menuOpen = false;
          setState(() => _playMode = mode);
          unawaited(widget.appController?.setPlayMode(mode));
          _showHud('播单模式: ${mode.label}');
          _revealControls();
        },
        itemBuilder: (_) => [
          for (final mode in OmniPlayMode.values)
            PopupMenuItem<OmniPlayMode>(
              value: mode,
              child: Text(
                mode == _playMode ? '✓ ${mode.label}' : mode.label,
              ),
            ),
        ],
        child: OmniCinemaIconButton(
          tooltip: '',
          active: _playMode != OmniPlayMode.sequential,
          icon: BiliSvg(
            switch (_playMode) {
              OmniPlayMode.shuffle => 'ui/arrow_shuffleplay_line',
              OmniPlayMode.singleLoop ||
              OmniPlayMode.listLoop =>
                'ui/arrow_replay_line',
              _ => 'ui/list_sort_line',
            },
            size: 18,
            color: _playMode == OmniPlayMode.sequential
                ? Colors.white.withValues(alpha: 0.92)
                : accent,
          ),
          onPressed: null,
        ),
      ),
    ];
    controlSlots['audio_only'] = <Widget>[
      OmniCinemaIconButton(
        key: const Key('player_audio_only_button'),
        tooltip: _audioOnlyMode ? '恢复视频画面' : '听视频（纯音频）',
        active: _audioOnlyMode,
        icon: BiliSvg(
          'ui/headset_audio_line',
          size: 18,
          color: _audioOnlyMode ? accent : Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () => unawaited(_toggleAudioOnlyMode()),
      ),
    ];
    controlSlots['sleep_timer'] = <Widget>[
      ListenableBuilder(
        listenable: _sleepTimerService,
        builder: (context, _) {
          final active = _sleepTimerService.isActive;
          return OmniCinemaIconButton(
            key: const Key('player_sleep_timer_button'),
            tooltip: _sleepTimerService.statusLabel,
            active: active,
            icon: BiliSvg(
              'ui/clock_timeoff_line',
              size: 18,
              color: active ? accent : Colors.white.withValues(alpha: 0.92),
            ),
            onPressed: () => unawaited(_openSleepTimerDialog()),
          );
        },
      ),
    ];
    controlSlots['aspect_fit'] = <Widget>[
      PopupMenuButton<BoxFit>(
        tooltip: '画面比例',
        initialValue: _videoBoxFit,
        onOpened: () {
          _menuOpen = true;
          _revealControls(scheduleHide: false);
        },
        onCanceled: () {
          _menuOpen = false;
          _revealControls();
        },
        onSelected: (fit) {
          _menuOpen = false;
          setState(() => _videoBoxFit = fit);
          _revealControls();
        },
        itemBuilder: (_) => const <PopupMenuItem<BoxFit>>[
          PopupMenuItem(value: BoxFit.contain, child: Text('适应画面')),
          PopupMenuItem(value: BoxFit.cover, child: Text('铺满裁剪')),
          PopupMenuItem(value: BoxFit.fill, child: Text('拉伸填充')),
        ],
        child: OmniCinemaBadgeButton(
          label: switch (_videoBoxFit) {
            BoxFit.cover => '铺满',
            BoxFit.fill => '填充',
            _ => '适应',
          },
          active: _videoBoxFit != BoxFit.contain,
        ),
      ),
    ];
    controlSlots['mirror'] = <Widget>[
      OmniCinemaIconButton(
        key: const Key('player_mirror_button'),
        tooltip: _mirrorFlip ? '取消镜像' : '镜像翻转',
        active: _mirrorFlip,
        icon: BiliSvg(
          'ui/flip_line',
          size: 18,
          color: _mirrorFlip ? accent : Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () {
          setState(() => _mirrorFlip = !_mirrorFlip);
          _showHud(_mirrorFlip ? '已开启镜像翻转' : '已关闭镜像翻转');
        },
      ),
    ];
    controlSlots['screenshot'] = <Widget>[
      OmniCinemaIconButton(
        key: const Key('player_screenshot_button'),
        tooltip: '截图',
        icon: BiliSvg(
          'ui/camera_shot_line',
          size: 18,
          color: Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () => unawaited(_captureScreenshot()),
      ),
    ];
    controlSlots['pip'] = <Widget>[
      OmniCinemaIconButton(
        key: const Key('player_pip_button'),
        tooltip: _isMiniPip ? '退出置顶小窗' : '置顶小窗 (PiP)',
        active: _isMiniPip,
        icon: BiliSvg(
          'ui/miniplayer_line',
          size: 18,
          color: _isMiniPip ? accent : Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () => unawaited(_toggleMiniPip()),
      ),
    ];

    final controlOrder = widget.appController?.playerControlOrder ??
        AppController.defaultPlayerControlOrder;
    final hiddenControls =
        widget.appController?.hiddenPlayerControlIds ?? const <String>{};

    // Assemble right controls with clean 5px micro-gaps and subtle hairline
    // dividers separating primary media controls from plugin/view tools.
    const primaryIds = <String>{'subtitle', 'quality', 'speed', 'volume'};
    const viewIds = <String>{'aspect_fit', 'mirror', 'screenshot', 'pip'};
    final rightControls = <Widget>[];
    int? prevGroup;
    for (final id in controlOrder) {
      if (hiddenControls.contains(id) || !controlSlots.containsKey(id)) {
        continue;
      }
      final group = primaryIds.contains(id)
          ? 0
          : (viewIds.contains(id) ? 2 : 1);
      if (prevGroup != null && prevGroup != group) {
        rightControls.add(const OmniCinemaBarDivider());
      } else if (rightControls.isNotEmpty) {
        rightControls.add(const SizedBox(width: 3.5));
      }
      rightControls.addAll(controlSlots[id]!);
      prevGroup = group;
    }
    for (final extra in extraModuleActions) {
      if (rightControls.isNotEmpty) {
        rightControls.add(const SizedBox(width: 3.5));
      }
      rightControls.add(extra);
    }

    final fullscreenButton = OmniCinemaIconButton(
      key: const Key('player_fullscreen_button'),
      tooltip: _isFullscreen ? '退出全屏 (F)' : '全屏 (F)',
      size: 32,
      icon: BiliSvg(
        _isFullscreen
            ? 'ui/arrow_fullscreen_windows_exit_line'
            : 'ui/arrow_fullscreen_windows_line',
        size: 18.5,
        color: Colors.white,
      ),
      onPressed: _toggleFullscreen,
    );

    final progressBar = StreamBuilder<Duration>(
      stream: widget.playerController.positionStream,
      initialData: state.position,
      builder: (context, posSnap) {
        final pos = posSnap.data ?? state.position;
        final app = widget.appController;
        final style = app?.progressBarStyle ?? OmniProgressBarStyle.classic;
        final autoHide = app?.progressBarAutoHideThumb ?? false;
        final showSegs = app?.progressBarShowSponsorSegments ?? true;
        if (sponsorMod == null) {
          return OmniPbpProgressBar(
            position: pos,
            duration: state.duration,
            highEnergyData: _highEnergyData,
            showHighEnergy: app?.showHighEnergyBar ?? true,
            videoShotData: _videoShotData,
            chapters: _chapters,
            extraOverlays: overlays,
            style: style,
            autoHideThumb: autoHide,
            showSponsorSegments: showSegs,
            onInteract: _revealControls,
            onSeek: (target) {
              unawaited(widget.playerController.seekTo(target));
            },
          );
        }
        return ValueListenableBuilder<int>(
          valueListenable: sponsorMod.segmentsRevision,
          builder: (context, _, _) {
            return OmniPbpProgressBar(
              position: pos,
              duration: state.duration,
              highEnergyData: _highEnergyData,
              showHighEnergy: app?.showHighEnergyBar ?? true,
              videoShotData: _videoShotData,
              chapters: _chapters,
              extraOverlays: overlays,
              style: style,
              autoHideThumb: autoHide,
              showSponsorSegments: showSegs,
              highlightSegments: _toHighlightSegments(sponsorMod),
              onInteract: _revealControls,
              onSeek: (target) {
                unawaited(widget.playerController.seekTo(target));
              },
            );
          },
        );
      },
    );

    final undoLabel = (widget.appController?.playerShortcuts ??
            const OmniPlayerShortcuts())
        .bindingFor(OmniPlayerShortcutAction.undoSponsorSkip)
        ?.formatLabel() ??
        'U';

    Widget buildControlBarWidget({
      Widget? sponsorBarOverlay,
      bool sponsorBarVisible = false,
      VoidCallback? onCollapseSponsorBar,
    }) {
      return OmniCinemaControlBar(
        barKey: const Key('player_control_bar_glass'),
        progressBar: progressBar,
        leftControls: leftControls,
        rightControls: rightControls,
        fullscreenButton: fullscreenButton,
        danmakuController: _danmakuInputController,
        danmakuFocusNode: _danmakuFocusNode,
        danmakuMode: _danmakuMode,
        danmakuColor: _danmakuColor,
        sendingDanmaku: _sendingDanmaku,
        onDanmakuModeChanged: (mode) => setState(() => _danmakuMode = mode),
        onDanmakuColorChanged: (hex) => setState(() => _danmakuColor = hex),
        onSendDanmaku: () => unawaited(_sendDanmaku()),
        onDanmakuFocusChanged: (focused) {
          _revealControls(scheduleHide: !focused);
        },
        sponsorBarOverlay: sponsorBarOverlay,
        sponsorBarVisible: sponsorBarVisible,
        onCollapseSponsorBar: onCollapseSponsorBar,
      );
    }

    if (sponsorMod == null) {
      return buildControlBarWidget();
    }

    return ValueListenableBuilder<int>(
      valueListenable: sponsorMod.segmentsRevision,
      builder: (context, _, _) {
        return buildControlBarWidget(
          sponsorBarVisible: sponsorMod.hasVisibleBottomBar,
          sponsorBarOverlay: sponsorMod.buildBottomBarOverlay(
            context,
            undoShortcutLabel: undoLabel,
            onOpenSettings: () {
              final page = sponsorMod.buildSettingsPage(context);
              if (page != null) {
                unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => page),
                  ),
                );
              }
            },
          ),
          onCollapseSponsorBar: sponsorMod.dismissBar,
        );
      },
    );
  }

  Widget _buildEndOverlay(BuildContext context, VideoState state) {
    final accent = Theme.of(context).colorScheme.primary;
    final detail = _detail;
    final authorName =
        detail?.authorName ?? _authorCard?.name ?? _currentItem.authorName;
    final authorFace = detail?.authorFace ?? _authorCard?.faceUrl ?? '';
    final isFollowing = _authorCard?.isFollowing ?? false;
    final fansCount = _authorCard?.fans ?? 0;
    final recs = _relatedVideos.take(4).toList(growable: false);

    Widget quickAction({
      Key? key,
      required Widget icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ColoredBox(
      key: const Key('player_end_overlay'),
      color: const Color(0xDE101114),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 72),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipOval(
                          child: Container(
                            width: 46,
                            height: 46,
                            color: Colors.white12,
                            child: authorFace.isNotEmpty
                                ? Image.network(
                                    authorFace,
                                    width: 46,
                                    height: 46,
                                    fit: BoxFit.cover,
                                    cacheWidth: 96,
                                    isAntiAlias: true,
                                    filterQuality: FilterQuality.medium,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: BiliSvg(
                                        'ui/person_me_line',
                                        size: 22,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  )
                                : const Center(
                                    child: BiliSvg(
                                      'ui/person_me_line',
                                      size: 22,
                                      color: Colors.white70,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              authorName.isEmpty ? 'UP 主' : authorName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            FilledButton(
                              onPressed: _followBusy ? null : _toggleFollowAuthor,
                              style: FilledButton.styleFrom(
                                backgroundColor: isFollowing
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : accent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                minimumSize: const Size(0, 28),
                              ),
                              child: Text(
                                isFollowing
                                    ? '已关注'
                                    : (fansCount > 0
                                        ? '+ 关注 ${OmniVideoItem.formatCount(fansCount)}'
                                        : '+ 关注'),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(width: 1, height: 34, color: Colors.white24),
                    quickAction(
                      key: const Key('player_replay_button'),
                      icon: const BiliSvg(
                        'ui/arrow_replay_line',
                        size: 24,
                        color: Colors.white,
                      ),
                      label: '重播',
                      onTap: () => unawaited(_replayVideo()),
                    ),
                    quickAction(
                      icon: BiliLikeIcon(
                        size: 24,
                        color: _relation.liked ? accent : Colors.white,
                        filled: _relation.liked,
                      ),
                      label: _likeCount > 0
                          ? OmniVideoItem.formatCount(_likeCount)
                          : '点赞',
                      onTap: _handleLike,
                    ),
                    quickAction(
                      icon: BiliCoinIcon(
                        size: 24,
                        color: _relation.coined ? accent : Colors.white,
                        filled: _relation.coined,
                      ),
                      label: _coinCount > 0
                          ? OmniVideoItem.formatCount(_coinCount)
                          : '投币',
                      onTap: _handleCoin,
                    ),
                    quickAction(
                      icon: BiliFavIcon(
                        size: 24,
                        color: _relation.favorited ? accent : Colors.white,
                        filled: _relation.favorited,
                      ),
                      label: _favoriteCount > 0
                          ? OmniVideoItem.formatCount(_favoriteCount)
                          : '收藏',
                      onTap: _handleFavorite,
                    ),
                  ],
                ),
                if (widget.showEndRecommendations && recs.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < recs.length; i++) ...[
                        Expanded(
                          child: InkWell(
                            key: Key('player_end_rec_${recs[i].bvid}'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              _cancelAutoPlay();
                              _switchVideo(recs[i]);
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    clipBehavior: Clip.antiAlias,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        recs[i].coverUrl.isNotEmpty
                                            ? Image.network(
                                                recs[i].coverUrl,
                                                fit: BoxFit.cover,
                                                cacheWidth: 320,
                                                isAntiAlias: true,
                                                filterQuality:
                                                    FilterQuality.medium,
                                                errorBuilder: (_, _, _) =>
                                                    const ColoredBox(
                                                  color: Colors.white12,
                                                  child: Center(
                                                    child: BiliSvg(
                                                      'ui/video_archive_line',
                                                      size: 24,
                                                      color: Colors.white54,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : const ColoredBox(
                                                color: Colors.white12,
                                                child: Center(
                                                  child: BiliSvg(
                                                    'ui/play_fill',
                                                    size: 22,
                                                    color: Colors.white54,
                                                  ),
                                                ),
                                              ),
                                        if (i == 0 &&
                                            _autoPlayCountdown != null)
                                          Positioned(
                                            top: 6,
                                            left: 6,
                                            child: GestureDetector(
                                              key: const Key(
                                                'player_cancel_autoplay_button',
                                              ),
                                              onTap: _cancelAutoPlay,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.72),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  '取消连播 (${_autoPlayCountdown}s)',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (recs[i].durationSeconds > 0)
                                          Positioned(
                                            right: 5,
                                            bottom: 5,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.black
                                                    .withValues(alpha: 0.72),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                OmniVideoItem.formatDuration(
                                                  recs[i].durationSeconds,
                                                ),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  recs[i].title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    const BiliSvg(
                                      'bilibili/view-count',
                                      size: 12,
                                      color: Colors.white54,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      OmniVideoItem.formatCount(
                                        recs[i].viewCount,
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (i < recs.length - 1) const SizedBox(width: 12),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSidePanel() {
    return ListenableBuilder(
      listenable: widget.registry,
      builder: (context, _) {
        final activeModules = widget.registry.activeModules;
        final initialState = widget.playerController.currentState;
        final moduleTabs = <({String label, OmniModule module})>[];

        for (final module in activeModules) {
          final panel = module.buildSidePanelTab(context, initialState);
          if (panel != null) {
            moduleTabs.add((label: module.name, module: module));
          }
        }

        final maxTabIndex = 2 + moduleTabs.length;
        final activeIndex = _sideTabIndex.clamp(0, maxTabIndex);
        final commentCount = _commentTotalCount ??
            ((_detail?.replyCount ?? 0) > 0
                ? _detail!.replyCount
                : _currentItem.replyCount);
        final totalTabs = 3 + moduleTabs.length;

        return Column(
          children: [
            SelectionContainer.disabled(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: LayoutBuilder(
                  builder: (context, tabConstraints) {
                    final shouldExpand =
                        tabConstraints.maxWidth >= totalTabs * 74;
                    final capsuleBar = OmniGlassCapsuleBar<int>(
                      key: const Key('player_side_capsule_tabs'),
                      expand: shouldExpand,
                      compact: !shouldExpand,
                      enableBlur: false,
                      accentPill: true,
                      selectedValue: activeIndex,
                      onChanged: (idx) => setState(() => _sideTabIndex = idx),
                      items: <OmniGlassCapsuleItem<int>>[
                        const OmniGlassCapsuleItem<int>(
                          value: 0,
                          label: '简介',
                        ),
                        OmniGlassCapsuleItem<int>(
                          key: const Key('player_tab_comments'),
                          value: 1,
                          label: '评论',
                          badge: commentCount > 0
                              ? OmniVideoItem.formatCount(commentCount)
                              : null,
                        ),
                        const OmniGlassCapsuleItem<int>(
                          key: Key('player_tab_danmaku'),
                          value: 2,
                          label: '弹幕',
                        ),
                        for (var i = 0; i < moduleTabs.length; i++)
                          OmniGlassCapsuleItem<int>(
                            value: 3 + i,
                            label: moduleTabs[i].label,
                          ),
                      ],
                    );
                    if (shouldExpand) {
                      return SizedBox(
                        width: double.infinity,
                        child: capsuleBar,
                      );
                    }
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: capsuleBar,
                      ),
                    );
                  },
                ),
              ),
            ),
            Expanded(
              child: switch (activeIndex) {
                0 => _buildInfoAndPagesTab(),
                1 => OmniCommentsPanel(
                    key: ValueKey<int>(_detail?.aid ?? _currentItem.aid),
                    aid: _detail?.aid ?? _currentItem.aid,
                    videoAuthorMid: _detail?.authorMid,
                    currentUserMid: widget.currentUserMid,
                    apiService: widget.apiService,
                    initialTotalCount: commentCount,
                    onTotalCountChanged: (count) {
                      if (mounted && _commentTotalCount != count) {
                        setState(() => _commentTotalCount = count);
                      }
                    },
                    onUserTap: _openUserSpace,
                  ),
                2 => OmniDanmakuListPanel(
                    items: _panelDanmakuItems,
                    onSeek: (pos) =>
                        unawaited(widget.playerController.seekTo(pos)),
                    onCopy: (item) async {
                      await Clipboard.setData(
                        ClipboardData(text: item.text),
                      );
                      if (mounted) _showHud('已复制弹幕');
                    },
                    onBlockKeyword: (item) => unawaited(
                      _addQuickDanmakuBlockRule(0, item.text),
                    ),
                    onBlockUser: (item) => unawaited(
                      _addQuickDanmakuBlockRule(2, item.midHash),
                    ),
                    onLike: (item) => unawaited(_likeDanmakuItem(item)),
                  ),
                _ => StreamBuilder<VideoState>(
                    stream: widget.playerController.videoStateStream,
                    initialData: widget.playerController.currentState,
                    builder: (context, snapshot) {
                      final state =
                          snapshot.data ?? widget.playerController.currentState;
                      return moduleTabs[activeIndex - 3]
                              .module
                              .buildSidePanelTab(context, state) ??
                          const SizedBox.shrink();
                    },
                  ),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildInfoAndPagesTab() {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final detail = _detail;
    final pages = detail?.pages ?? const <OmniVideoPage>[];
    final authorName = detail?.authorName.isNotEmpty == true
        ? detail!.authorName
        : _currentItem.authorName;
    final authorFace = detail?.authorFace.isNotEmpty == true
        ? detail!.authorFace
        : (_authorCard?.faceUrl ?? '');
    final isFollowing = _authorCard?.isFollowing ?? false;
    final fansCount = _authorCard?.fans ?? 0;
    final likeTotal = _authorCard?.likeNum ?? 0;

    final exactDate = detail != null && detail.pubDate > 0
        ? OmniVideoItem.formatExactDateTime(detail.pubDate)
        : _currentItem.pubDateText;

    final authorMid =
        detail?.authorMid ?? _authorCard?.mid ?? _currentItem.authorMid;
    final descText = detail?.description.trim() ?? '';
    final isLongDesc = descText.length > 72 ||
        '\n'.allMatches(descText).length >= 2;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        // 1. Official UP Author Row (Avatar + Name + Fans/Likes + Follow button)
        Row(
          key: const Key('player_author_card'),
          children: [
            GestureDetector(
              onTap: authorMid > 0
                  ? () => _openUserSpace(authorMid, authorName)
                  : null,
              child: MouseRegion(
                cursor: authorMid > 0
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                child: ClipOval(
                  child: Container(
                    width: 40,
                    height: 40,
                    color: OmniThemeTokens.softFillColor(context),
                    child: authorFace.isNotEmpty
                        ? Image.network(
                            authorFace,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            cacheWidth: 96,
                            isAntiAlias: true,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => Center(
                              child: BiliSvg(
                                'ui/person_me_line',
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Center(
                            child: BiliSvg(
                              'ui/person_me_line',
                              size: 20,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: authorMid > 0
                    ? () => _openUserSpace(authorMid, authorName)
                    : null,
                child: MouseRegion(
                  cursor: authorMid > 0
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_authorCard != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${OmniVideoItem.formatCount(fansCount)}粉丝'
                          '${likeTotal > 0 ? " · ${OmniVideoItem.formatCount(likeTotal)}点赞" : ""}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SelectionContainer.disabled(
              child: FilledButton(
                key: const Key('player_follow_button'),
              onPressed: _followBusy ? null : _toggleFollowAuthor,
              style: FilledButton.styleFrom(
                backgroundColor: isFollowing
                    ? OmniThemeTokens.softFillColor(context)
                    : theme.colorScheme.primary,
                foregroundColor: isFollowing
                    ? theme.colorScheme.onSurfaceVariant
                    : Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                minimumSize: const Size(74, 30),
                textStyle: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(isFollowing ? '已关注' : '+ 关注'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. Title + Default Expanded Description
        Text(
          detail?.title ?? _currentItem.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),

        // 3. Official Icon-Prefixed Video Metadata Line
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OmniMetaIconText(
              svgName: 'bilibili/view-count',
              text: OmniVideoItem.formatCount(
                detail?.viewCount ?? _currentItem.viewCount,
              ),
            ),
            OmniMetaIconText(
              svgName: 'ui/danmu_count_square_line',
              text: OmniVideoItem.formatCount(
                detail?.danmakuCount ?? _currentItem.danmakuCount,
              ),
            ),
            if (exactDate.isNotEmpty)
              OmniMetaIconText(
                svgName: 'ui/clock_history_line',
                text: exactDate,
              ),
          ],
        ),
        if (descText.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: OmniThemeTokens.softFillColor(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  descText,
                  maxLines: isLongDesc && !_descExpanded ? 3 : null,
                  overflow: isLongDesc && !_descExpanded
                      ? TextOverflow.ellipsis
                      : TextOverflow.visible,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                if (isLongDesc) ...[
                  const SizedBox(height: 4),
                  SelectionContainer.disabled(
                    child: InkWell(
                      key: const Key('player_desc_toggle'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () =>
                          setState(() => _descExpanded = !_descExpanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _descExpanded ? '收起' : '展开全部',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            BiliSvg(
                              _descExpanded
                                  ? 'ui/arrow_up_narrow_line'
                                  : 'ui/arrow_down_narrow_line',
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          SelectionContainer.disabled(
            child: Wrap(
              key: const Key('player_tag_list'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in _tags)
                  InkWell(
                    key: Key('player_tag_${tag.tagName}'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      if (widget.onSearchTag != null) {
                        widget.onSearchTag!(tag.tagName);
                      } else {
                        Clipboard.setData(ClipboardData(text: tag.tagName));
                        _showSnack('已复制标签: ${tag.tagName}');
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: OmniThemeTokens.softFillColor(context),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BiliSvg(
                            'ui/tag_line',
                            size: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tag.tagName,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (_chapters.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            '视频章节 (${_chapters.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SelectionContainer.disabled(
            child: Wrap(
              key: const Key('player_chapters_strip'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final ch in _chapters)
                  InkWell(
                    key: Key('player_chapter_${ch.fromSeconds}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => unawaited(
                      widget.playerController.seekTo(
                        Duration(seconds: ch.fromSeconds),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: OmniThemeTokens.softFillColor(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: hairline),
                      ),
                      child: Text(
                        '${OmniVideoItem.formatDuration(ch.fromSeconds)} ${ch.title}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],

        // 4. Official Borderless Action Row
        if (detail != null) ...[
          const SizedBox(height: 14),
          SelectionContainer.disabled(
            child: OmniVideoActionBar(
              relation: _relation,
              likeCount: _likeCount,
              coinCount: _coinCount,
              favoriteCount: _favoriteCount,
              busy: _actionBusy,
              onLikeTap: _handleLike,
              onCoinTap: _handleCoin,
              onFavTap: _handleFavorite,
              onTripleTap: _handleTriple,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('player_watch_later_btn'),
              icon: BiliSvg(
                'ui/clock_history_line',
                size: 16,
                color: theme.colorScheme.primary,
              ),
              label: const Text('添加到稍后再看'),
              onPressed: () async {
                final res = await widget.apiService.addToWatchLater(
                  aid: detail.aid,
                );
                if (!mounted) return;
                switch (res) {
                  case ApiSuccess<bool>():
                    _showSnack('已添加到稍后再看');
                  case ApiFailure<bool>(:final message):
                    _showSnack(message);
                }
              },
            ),
          ),
          if (widget.offlineCacheManager != null &&
              (_localVideoPath == null || _localVideoPath!.isEmpty))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('player_offline_cache_btn'),
                icon: BiliSvg(
                  'ui/arrow_download_down_line',
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                label: const Text('离线缓存'),
                onPressed: () {
                  unawaited(
                    widget.offlineCacheManager!.enqueue(
                      _currentItem,
                      qn: _selectedQn,
                    ),
                  );
                  _showSnack('已加入离线缓存队列');
                },
              ),
            ),
        ],

        // 5. Compact Multi-P Selector with duration
        if (pages.length > 1) ...[
          Divider(height: 24, color: hairline),
          Text(
            '分P选集 (${pages.length}P · 共 ${OmniVideoItem.formatDuration(pages.fold<int>(0, (sum, p) => sum + p.durationSeconds))})',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          SelectionContainer.disabled(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: ShapeDecoration(
                color: OmniThemeTokens.softFillColor(context),
                shape: OmniThemeTokens.squircle(
                  12,
                  side: BorderSide(color: hairline),
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < pages.length; i++) ...[
                        _buildEpisodePill(context, pages[i]),
                        if (i < pages.length - 1) const SizedBox(height: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],

        // 5b. UGC Season Collection Panel
        if (detail?.ugcSeason != null) ...[
          Divider(height: 24, color: hairline),
          SelectionContainer.disabled(
            child: OmniUgcSeasonPanel(
              season: detail!.ugcSeason!,
              currentBvid: _currentItem.bvid,
              onEpisodeTap: (ep) {
                _switchVideo(
                  ep.toVideoItem(
                    authorName: detail.authorName,
                    authorMid: detail.authorMid,
                  ),
                );
              },
            ),
          ),
        ],

        // 6. Official Related Videos Vertical List
        if (_relatedVideos.isNotEmpty) ...[
          Divider(height: 24, color: hairline),
          Text(
            '接下来播放',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          SelectionContainer.disabled(
            child: Column(
              key: const Key('player_related_list'),
              children: [
                for (final item in _relatedVideos)
                  _buildRelatedVideoCard(context, item),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRelatedVideoCard(BuildContext context, OmniVideoItem item) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: Key('player_related_item_${item.bvid}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => _switchVideo(item),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: 132,
                  height: 76,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      item.coverUrl.isNotEmpty
                          ? Image.network(
                              item.coverUrl,
                              cacheWidth: 320,
                              fit: BoxFit.cover,
                              isAntiAlias: true,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: OmniThemeTokens.softFillColor(context),
                                child: Center(
                                  child: BiliSvg(
                                    'ui/video_archive_line',
                                    size: 24,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            )
                          : ColoredBox(
                              color: OmniThemeTokens.softFillColor(context),
                              child: Center(
                                child: BiliSvg(
                                  'ui/play_fill',
                                  size: 22,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                      if (item.durationSeconds > 0)
                        Positioned(
                          right: 5,
                          bottom: 5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              OmniVideoItem.formatDuration(
                                item.durationSeconds,
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 76,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          BiliSvg(
                            'ui/uploader_name_square_line',
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              item.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          OmniMetaIconText(
                            svgName: 'bilibili/view-count',
                            text: OmniVideoItem.formatCount(item.viewCount),
                            fontSize: 12,
                          ),
                          const SizedBox(width: 10),
                          OmniMetaIconText(
                            svgName: 'ui/danmu_count_square_line',
                            text: OmniVideoItem.formatCount(item.danmakuCount),
                            fontSize: 12,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEpisodePill(BuildContext context, OmniVideoPage page) {
    final selected = page.cid == _currentCid;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final label =
        page.partTitle.isEmpty ? 'P${page.page}' : 'P${page.page} ${page.partTitle}';
    final durationText = page.durationSeconds > 0
        ? OmniVideoItem.formatDuration(page.durationSeconds)
        : '';

    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 250),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (!selected) {
            _loadVideo(cidOverride: page.cid);
          }
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.14)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.5)
                  : OmniThemeTokens.hairlineColor(context),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: selected ? accent : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (durationText.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  durationText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: selected
                        ? accent.withValues(alpha: 0.85)
                        : theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAudioOnlyStage(BuildContext context, VideoState state) {
    final cover = _detail?.coverUrl.isNotEmpty == true
        ? _detail!.coverUrl
        : _currentItem.coverUrl;
    final title = _detail?.title ?? _currentItem.title;
    final author = _detail?.authorName ?? _currentItem.authorName;

    return GestureDetector(
      key: const Key('player_audio_only_stage'),
      behavior: HitTestBehavior.opaque,
      onTap: _handleStageTap,
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: <Color>[
              Color(0xFF28202A),
              Color(0xFF121318),
            ],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 148,
                  height: 148,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1D1E24),
                    border: Border.all(color: Colors.white24, width: 3),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x88000000),
                        blurRadius: 28,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: cover.isNotEmpty
                      ? Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Center(
                            child: BiliSvg(
                              'ui/headset_audio_line',
                              size: 48,
                              color: Colors.white70,
                            ),
                          ),
                        )
                      : const Center(
                          child: BiliSvg(
                            'ui/headset_audio_line',
                            size: 48,
                            color: Colors.white70,
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  author.isEmpty ? '听视频模式 · 纯音频播放中' : '$author · 听视频模式',
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: const Key('player_exit_audio_only_button'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white30),
                  ),
                  icon: const BiliSvg(
                    'ui/headset_audio_line',
                    size: 16,
                    color: Colors.white,
                  ),
                  label: const Text('切回视频画面'),
                  onPressed: () => unawaited(_toggleAudioOnlyMode()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
