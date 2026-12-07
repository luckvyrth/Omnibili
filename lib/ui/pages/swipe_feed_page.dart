import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/models/player_shortcuts.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/video_detail.dart';
import '../../core/models/video_interaction.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/danmaku_pipeline.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_player_controller.dart';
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
import '../widgets/omni_page_transitions.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/player/omni_cinema_control_bar.dart';
import '../widgets/player/omni_danmaku_settings_popover.dart';
import '../widgets/player/omni_pbp_progress_bar.dart';
import '../widgets/player/omni_subtitle_overlay.dart';
import 'user_space_page.dart';

class _PrefetchedSwipeMedia {
  final OmniVideoDetail? detail;
  final OmniPlayUrlData playUrlData;
  final String videoUrl;
  final String? audioUrl;
  final int selectedQn;
  final String qualityLabel;
  final int durationSeconds;
  final OmniHighEnergyData? highEnergyData;
  final OmniVideoShotData? videoShotData;
  final List<OmniVideoChapter> chapters;
  final List<OmniSubtitleTrack> subtitleTracks;

  const _PrefetchedSwipeMedia({
    required this.detail,
    required this.playUrlData,
    required this.videoUrl,
    required this.audioUrl,
    required this.selectedQn,
    required this.qualityLabel,
    required this.durationSeconds,
    this.highEnergyData,
    this.videoShotData,
    this.chapters = const <OmniVideoChapter>[],
    this.subtitleTracks = const <OmniSubtitleTrack>[],
  });
}

/// Bilibili official-style immersive vertical swipe video feed (「刷视频」).
///
/// Shares the exact same Cinema Pro [OmniCinemaControlBar] as [PlayerPage]
/// (full danmaku playback & expandable composer, CC subtitles, quality/speed
/// switchers, hover volume popover, active plugin modules, mirror/aspect/shot/
/// sleep-timer/listen-only/PiP/fullscreen) with silky 3-second auto-hide and a
/// 2px whisper-thin bottom progress hairline during unobstructed playback.
class SwipeFeedPage extends StatefulWidget {
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniModuleContext? moduleContext;
  final ModuleRegistry? registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final ValueChanged<OmniVideoItem> onOpenFullPlayer;
  final VoidCallback onLoginRequested;
  final bool enableNativeFullscreen;

  const SwipeFeedPage({
    super.key,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    this.moduleContext,
    this.registry,
    this.playerControllerFactory,
    required this.onOpenFullPlayer,
    required this.onLoginRequested,
    this.enableNativeFullscreen = true,
  });

  @override
  State<SwipeFeedPage> createState() => _SwipeFeedPageState();
}

class _SwipeFeedPageState extends State<SwipeFeedPage>
    with SingleTickerProviderStateMixin {
  static const List<double> _speedOptions = <double>[
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];
  static const int _maxPrefetchCache = 4;
  static const Duration _autoHideDelay = Duration(seconds: 3);

  late final OmniPlayerController _player;
  late final AnimationController _switchAnimController;
  late final ShutdownTimerService _sleepTimerService;
  final FocusNode _focusNode = FocusNode();

  // Isolated visibility notifier so auto-hide never rebuilds the live video
  // texture or heavy page shell.
  final ValueNotifier<bool> _controlsVisible = ValueNotifier<bool>(true);
  Timer? _hideControlsTimer;
  bool _pointerOverControls = false;
  bool _pointerOverRail = false;
  bool _menuOpen = false;
  bool _wasPlaying = false;

  // Danmaku playback & composer state (full parity with PlayerPage)
  final OmniDanmakuController _danmakuController = OmniDanmakuController();
  final DanmakuPipeline _danmakuPipeline = DanmakuPipeline();
  final TextEditingController _danmakuInputController = TextEditingController();
  final FocusNode _danmakuFocusNode = FocusNode();
  final OmniDanmakuSettingsPopoverController _danmakuPopover =
      OmniDanmakuSettingsPopoverController();
  final GlobalKey _danmakuSettingsBtnAnchorKey = GlobalKey();
  final GlobalKey _stageAnchorKey = GlobalKey();
  List<DanmakuItem> _rawDanmakuItems = const <DanmakuItem>[];
  bool _showDanmaku = true;
  bool _showDanmakuSettings = false;
  late OmniDanmakuSettings _danmakuSettings;
  int _danmakuMode = 1;
  int _danmakuColor = 0xFFFFFF;
  bool _sendingDanmaku = false;
  double _lastDispatchedDanmakuSeconds = -1.0;

  // Subtitles & advanced player states
  List<OmniSubtitleTrack> _subtitleTracks = const <OmniSubtitleTrack>[];
  int _selectedSubtitleIndex = -1;
  List<SubtitleCue> _subtitleCues = const <SubtitleCue>[];
  bool _subtitlesEnabled = false;
  OmniPlayUrlData? _playUrlData;
  int _selectedQn = 80;
  double _playbackSpeed = 1.0;
  double _volume = 0.85;
  bool _isMuted = false;
  bool _singleLoop = false;
  bool _audioOnlyMode = false;
  BoxFit _videoBoxFit = BoxFit.contain;
  bool _mirrorFlip = false;
  bool _isFullscreen = false;
  bool _isMiniPip = false;
  Rect? _prePipBounds;

  // HUD toast
  String? _hudText;
  Timer? _hudTimer;

  // Swipe queue & prefetch cache
  final List<OmniVideoItem> _queue = <OmniVideoItem>[];
  final Map<String, _PrefetchedSwipeMedia> _prefetchCache =
      <String, _PrefetchedSwipeMedia>{};
  final Set<String> _prefetchInFlight = <String>{};

  int _currentIndex = 0;
  int _freshIdx = 1;
  bool _loadingFeed = false;
  String? _feedError;

  OmniVideoDetail? _currentDetail;
  int _currentCid = 0;
  OmniVideoRelation _relation = const OmniVideoRelation();
  OmniHighEnergyData? _highEnergyData;
  OmniVideoShotData? _videoShotData;
  List<OmniVideoChapter> _chapters = const <OmniVideoChapter>[];
  String _qualityLabel = '';

  bool _loadingVideo = false;
  String? _videoError;
  bool _showCommentsDrawer = false;
  int? _liveCommentCount;
  int _switchDirection = 1;
  String? _outgoingCoverUrl;
  DateTime _lastWheelSwitch = DateTime.fromMillisecondsSinceEpoch(0);
  int _loadToken = 0;
  bool _autoAdvancedForCurrent = false;
  bool _disposed = false;
  StreamSubscription<VideoState>? _stateSub;
  StreamSubscription<Duration>? _posSub;

  @override
  void initState() {
    super.initState();
    _danmakuSettings = widget.appController.danmakuSettings;
    widget.appController.addListener(_onAppControllerChanged);
    _selectedQn = widget.appController.defaultQualityQn;
    _playbackSpeed = widget.appController.rememberPlaybackSpeed
        ? widget.appController.lastPlaybackSpeed
        : 1.0;
    _volume = widget.appController.rememberPlaybackSpeed
        ? widget.appController.lastPlayerVolume
        : 0.85;

    _switchAnimController = AnimationController(vsync: this, value: 1.0)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            _outgoingCoverUrl != null &&
            mounted) {
          setState(() => _outgoingCoverUrl = null);
        }
      });

    _player = widget.playerControllerFactory?.call(widget.eventBus) ??
        MediaKitPlayerController(
          eventBus: widget.eventBus,
          hwdecMode: widget.appController.hwdecMode,
        );

    final proxy = widget.moduleContext?.playerController;
    if (proxy is ProxyOmniPlayerController) {
      proxy.attach(_player);
    }

    _sleepTimerService = ShutdownTimerService(
      onTriggered: (_) => unawaited(_player.pause()),
    );

    _stateSub = _player.videoStateStream.listen(_onVideoState);
    _posSub = _player.positionStream.listen(_onPositionUpdate);
    unawaited(_loadMoreAndStart());
  }

  void _onAppControllerChanged() {
    if (_disposed || !mounted) return;
    final latest = widget.appController.danmakuSettings;
    if (latest != _danmakuSettings) {
      setState(() => _danmakuSettings = latest);
      _danmakuPopover.markNeedsBuild();
    }
  }

  bool _shouldKeepControlsVisible(VideoState state) {
    return !state.isPlaying ||
        _pointerOverControls ||
        _menuOpen ||
        _showDanmakuSettings ||
        _danmakuFocusNode.hasFocus ||
        _videoError != null;
  }

  void _revealControls({bool scheduleHide = true}) {
    if (_disposed) return;
    _hideControlsTimer?.cancel();
    if (!_controlsVisible.value) {
      _controlsVisible.value = true;
    }
    if (!scheduleHide) return;
    final state = _player.currentState;
    if (_shouldKeepControlsVisible(state)) return;
    _hideControlsTimer = Timer(_autoHideDelay, () {
      if (_disposed || !mounted) return;
      if (_shouldKeepControlsVisible(_player.currentState)) return;
      _controlsVisible.value = false;
    });
  }

  void _showHud(String message) {
    _hudTimer?.cancel();
    if (!mounted) return;
    setState(() => _hudText = message);
    _hudTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) {
        setState(() => _hudText = null);
      }
    });
  }

  void _onVideoState(VideoState state) {
    if (_disposed || !mounted) return;
    if (_wasPlaying && !state.isPlaying) {
      _revealControls(scheduleHide: false);
    } else if (!_wasPlaying && state.isPlaying) {
      _revealControls();
    }
    _wasPlaying = state.isPlaying;

    if (!_autoAdvancedForCurrent &&
        state.duration.inSeconds > 2 &&
        !state.isPlaying &&
        state.position >= state.duration - const Duration(milliseconds: 400)) {
      _autoAdvancedForCurrent = true;
      if (_sleepTimerService.notifyEpisodeCompleted()) {
        _showHud('定时关闭已触发，已暂停播放');
        return;
      }
      if (_singleLoop) {
        unawaited(() async {
          await _player.seekTo(Duration.zero);
          await _player.play();
          if (mounted) {
            _autoAdvancedForCurrent = false;
          }
        }());
      } else {
        unawaited(_switchToIndex(_currentIndex + 1));
      }
    }
  }

  void _onPositionUpdate(Duration pos) {
    if (_disposed || !_showDanmaku || _audioOnlyMode) return;
    final sec = pos.inMilliseconds / 1000.0;
    if (_lastDispatchedDanmakuSeconds < 0 ||
        (sec - _lastDispatchedDanmakuSeconds).abs() > 1.8) {
      _lastDispatchedDanmakuSeconds = sec - 0.15;
    }
    if (sec <= _lastDispatchedDanmakuSeconds) return;
    final window = _danmakuPipeline.itemsInRange(
      _lastDispatchedDanmakuSeconds,
      sec,
    );
    _lastDispatchedDanmakuSeconds = sec;
    if (window.isNotEmpty) {
      _danmakuController.addItems(window);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    widget.appController.removeListener(_onAppControllerChanged);
    _hideControlsTimer?.cancel();
    _hudTimer?.cancel();
    _stateSub?.cancel();
    _posSub?.cancel();
    if (_isFullscreen && widget.enableNativeFullscreen) {
      unawaited(windowManager.setFullScreen(false).catchError((_) {}));
    }
    if (_isMiniPip && widget.enableNativeFullscreen) {
      unawaited(windowManager.setAlwaysOnTop(false).catchError((_) {}));
      final prev = _prePipBounds;
      if (prev != null) {
        unawaited(windowManager.setBounds(prev).catchError((_) {}));
      }
    }
    final proxy = widget.moduleContext?.playerController;
    if (proxy is ProxyOmniPlayerController) {
      proxy.detach(_player);
    }
    _sleepTimerService.dispose();
    _controlsVisible.dispose();
    _danmakuPopover.dispose();
    _danmakuController.dispose();
    _danmakuInputController.dispose();
    _danmakuFocusNode.dispose();
    _switchAnimController.dispose();
    _focusNode.dispose();
    _prefetchCache.clear();
    _prefetchInFlight.clear();
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _loadMoreAndStart({bool reset = false}) async {
    if (_loadingFeed) return;
    setState(() {
      _loadingFeed = true;
      if (reset) {
        _feedError = null;
      }
    });

    final res = await widget.apiService.fetchRecommend(freshIdx: _freshIdx++);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess<List<OmniVideoItem>>(:final data):
        final filter = OmniCardActionScope.maybeOf(context)?.contentFilter;
        final existingBvids = _queue.map((e) => e.bvid).toSet();
        final filteredData = filter != null ? filter.filterVideos(data) : data;
        final fresh = data
            .where((item) =>
                item.bvid.isNotEmpty && !existingBvids.contains(item.bvid))
            .toList(growable: false);
        final filteredFresh = filteredData
            .where((item) =>
                item.bvid.isNotEmpty && !existingBvids.contains(item.bvid))
            .toList(growable: false);
        setState(() {
          _loadingFeed = false;
          _feedError = null;
          if (reset) {
            _queue
              ..clear()
              ..addAll(filteredData.isNotEmpty ? filteredData : data);
            _prefetchCache.clear();
            _currentIndex = 0;
          } else {
            _queue.addAll(filteredFresh.isNotEmpty ? filteredFresh : fresh);
          }
        });
        if (_queue.isNotEmpty && (_currentDetail == null || reset)) {
          await _playCurrentVideo();
        }
      case ApiFailure<List<OmniVideoItem>>(:final message):
        setState(() {
          _loadingFeed = false;
          if (_queue.isEmpty) {
            _feedError = message;
          }
        });
    }
  }

  Future<void> _switchToIndex(int nextIndex) async {
    _danmakuPopover.hide();
    if (nextIndex < 0) return;
    if (nextIndex >= _queue.length) {
      await _loadMoreAndStart();
      if (!mounted || nextIndex >= _queue.length) return;
    }
    final direction = nextIndex >= _currentIndex ? 1 : -1;
    final prevCover = _currentItem?.coverUrl;
    final style = widget.appController.videoTransitionStyle;
    final durationMs = widget.appController.videoTransitionDurationMs.clamp(
      120,
      480,
    );

    setState(() {
      _switchDirection = direction;
      _outgoingCoverUrl = (style != OmniVideoTransitionStyle.none &&
              prevCover != null &&
              prevCover.isNotEmpty)
          ? prevCover
          : null;
      _currentIndex = nextIndex;
      _autoAdvancedForCurrent = false;
    });
    _revealControls();
    if (style == OmniVideoTransitionStyle.none) {
      _switchAnimController.value = 1.0;
    } else {
      _switchAnimController.duration = Duration(milliseconds: durationMs);
      unawaited(_switchAnimController.forward(from: 0.0));
    }
    if (_queue.length - _currentIndex <= 3 && !_loadingFeed) {
      unawaited(_loadMoreAndStart());
    }
    await _playCurrentVideo();
  }

  void _scheduleLookaheadPrefetch() {
    if (!mounted) return;
    for (var offset = 1; offset <= 2; offset++) {
      final idx = _currentIndex + offset;
      if (idx < _queue.length) {
        unawaited(_prefetchItem(_queue[idx]));
      }
    }
  }

  Future<void> _prefetchItem(OmniVideoItem item) async {
    if (item.bvid.isEmpty ||
        _prefetchCache.containsKey(item.bvid) ||
        _prefetchInFlight.contains(item.bvid)) {
      return;
    }
    _prefetchInFlight.add(item.bvid);
    try {
      if (item.coverUrl.isNotEmpty && mounted) {
        unawaited(
          precacheImage(
            NetworkImage(
              item.coverUrl,
              headers: const <String, String>{
                'referer': BiliEndpoints.biliReferer,
                'user-agent': BiliEndpoints.pcUserAgent,
              },
            ),
            context,
          ).catchError((_) {}),
        );
      }

      final resolved = await _resolveMedia(item);
      if (resolved != null && mounted) {
        if (_prefetchCache.length >= _maxPrefetchCache) {
          _prefetchCache.remove(_prefetchCache.keys.first);
        }
        _prefetchCache[item.bvid] = resolved;
      }
    } finally {
      _prefetchInFlight.remove(item.bvid);
    }
  }

  Future<_PrefetchedSwipeMedia?> _resolveMedia(
    OmniVideoItem item, {
    int? qnOverride,
  }) async {
    final targetQn = qnOverride ?? _selectedQn;
    late final ApiResult<OmniVideoDetail> detailRes;
    ApiResult<OmniPlayUrlData>? prePlayRes;

    if (item.cid > 0) {
      final both = await Future.wait<Object>(<Future<Object>>[
        widget.apiService.fetchVideoDetail(item.bvid),
        widget.apiService.fetchPlayUrl(
          bvid: item.bvid,
          cid: item.cid,
          qn: targetQn,
        ),
      ]);
      detailRes = both[0] as ApiResult<OmniVideoDetail>;
      prePlayRes = both[1] as ApiResult<OmniPlayUrlData>;
    } else {
      detailRes = await widget.apiService.fetchVideoDetail(item.bvid);
    }

    final detail =
        detailRes is ApiSuccess<OmniVideoDetail> ? detailRes.data : null;
    final cid = (detail != null && detail.cid > 0) ? detail.cid : item.cid;
    if (cid <= 0) return null;

    final playRes = (prePlayRes != null && cid == item.cid)
        ? prePlayRes
        : await widget.apiService.fetchPlayUrl(
            bvid: item.bvid,
            cid: cid,
            qn: targetQn,
          );
    if (playRes is! ApiSuccess<OmniPlayUrlData>) return null;

    final data = playRes.data;
    final preferredCodec = widget.appController.preferredCodec;
    final videoStream = data.pickVideoStream(
      targetQn,
      preferredCodec: preferredCodec,
    );
    final audioStream = data.pickBestAudioStream();
    final rawVideoUrl = videoStream?.baseUrl ?? data.durlFallbackUrl;
    if (rawVideoUrl.isEmpty) return null;

    final cdnResults = await Future.wait<String?>(<Future<String?>>[
      widget.apiService.selectOptimalCdnUrl(
        baseUrl: rawVideoUrl,
        backupUrls: videoStream?.backupUrls ?? const <String>[],
      ),
      if (audioStream != null && audioStream.baseUrl.isNotEmpty)
        widget.apiService.selectOptimalCdnUrl(
          baseUrl: audioStream.baseUrl,
          backupUrls: audioStream.backupUrls,
        )
      else
        Future<String?>.value(null),
    ]);

    final bestVideo = cdnResults[0] ?? rawVideoUrl;
    final bestAudio = cdnResults[1];

    OmniHighEnergyData? highEnergy;
    OmniVideoShotData? videoShot;
    List<OmniVideoChapter> chapters = const <OmniVideoChapter>[];
    List<OmniSubtitleTrack> subtitles = const <OmniSubtitleTrack>[];
    if (widget.apiService is BiliPlayerPlusApi) {
      final plus = widget.apiService as BiliPlayerPlusApi;
      final plusRes = await Future.wait<Object?>(<Future<Object?>>[
        plus
            .fetchHighEnergyCurve(cid)
            .then((r) => r is ApiSuccess<OmniHighEnergyData?> ? r.data : null)
            .catchError((_) => null),
        plus
            .fetchVideoShot(bvid: item.bvid, cid: cid)
            .then((r) => r is ApiSuccess<OmniVideoShotData?> ? r.data : null)
            .catchError((_) => null),
        plus
            .fetchPlayerInfo(bvid: item.bvid, cid: cid)
            .then(
              (r) => r is ApiSuccess<OmniPlayerInfoData> ? r.data : null,
            )
            .catchError((_) => null),
      ]);
      highEnergy = plusRes[0] as OmniHighEnergyData?;
      videoShot = plusRes[1] as OmniVideoShotData?;
      final infoData = plusRes[2] as OmniPlayerInfoData?;
      if (infoData != null) {
        chapters = infoData.chapters;
        subtitles = infoData.subtitles;
      }
    }

    final durationSecs = detail?.pages.firstOrNull?.durationSeconds ??
        item.durationSeconds;
    final resolvedQn = videoStream?.id ?? data.quality;
    final qLabel = data.qualityLabelFor(resolvedQn);

    return _PrefetchedSwipeMedia(
      detail: detail,
      playUrlData: data,
      videoUrl: bestVideo,
      audioUrl: bestAudio,
      selectedQn: resolvedQn,
      qualityLabel: qLabel,
      durationSeconds: durationSecs,
      highEnergyData: highEnergy,
      videoShotData: videoShot,
      chapters: chapters,
      subtitleTracks: subtitles,
    );
  }

  Future<void> _loadDanmakuForCid(int cid, int token) async {
    _rawDanmakuItems = const <DanmakuItem>[];
    _danmakuPipeline.clear();
    _danmakuController.clear();
    _lastDispatchedDanmakuSeconds = -1.0;
    if (cid <= 0) return;
    final res = await widget.apiService.fetchDanmaku(cid);
    if (_disposed || !mounted || token != _loadToken || cid != _currentCid) {
      return;
    }
    if (res is ApiSuccess<List<DanmakuItem>>) {
      _rawDanmakuItems = res.data;
      final processed = await DanmakuPipeline.processAsync(
        res.data,
        filters: <DanmakuFilter>[
          ...?widget.moduleContext?.danmakuFilters,
          if (_danmakuSettings.mergeDuplicates) DanmakuDuplicateMergerFilter(),
        ],
      );
      if (_disposed || !mounted || token != _loadToken || cid != _currentCid) {
        return;
      }
      _danmakuPipeline.loadProcessed(processed);
    }
  }

  Future<void> _updateDanmakuSettings(
    OmniDanmakuSettings next, {
    bool persist = true,
  }) async {
    final mergeChanged = next.mergeDuplicates != _danmakuSettings.mergeDuplicates;
    setState(() => _danmakuSettings = next);
    _danmakuPopover.markNeedsBuild();
    if (persist) {
      await widget.appController.setDanmakuSettings(next);
    }
    if (mergeChanged && _rawDanmakuItems.isNotEmpty) {
      final token = _loadToken;
      final cid = _currentCid;
      final processed = await DanmakuPipeline.processAsync(
        _rawDanmakuItems,
        filters: <DanmakuFilter>[
          ...?widget.moduleContext?.danmakuFilters,
          if (_danmakuSettings.mergeDuplicates) DanmakuDuplicateMergerFilter(),
        ],
      );
      if (_disposed || !mounted || token != _loadToken || cid != _currentCid) {
        return;
      }
      _danmakuPipeline.loadProcessed(processed);
    }
  }

  void _toggleDanmakuSettingsPopover() {
    _danmakuPopover.toggle(
      context: context,
      triggerKey: _danmakuSettingsBtnAnchorKey,
      stageKey: _stageAnchorKey,
      settingsGetter: () => _danmakuSettings,
      onSettingsChanged: (next, {bool persist = true}) {
        unawaited(_updateDanmakuSettings(next, persist: persist));
      },
      onVisibilityChanged: (open) {
        if (_disposed || !mounted) return;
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

  Future<void> _applyResolvedMedia(
    OmniVideoItem item,
    _PrefetchedSwipeMedia resolved,
    int token, {
    Duration? seekToAfterOpen,
  }) async {
    final cid = resolved.detail?.cid ?? item.cid;
    setState(() {
      _currentDetail = resolved.detail;
      _currentCid = cid;
      _playUrlData = resolved.playUrlData;
      _selectedQn = resolved.selectedQn;
      _highEnergyData = resolved.highEnergyData;
      _videoShotData = resolved.videoShotData;
      _chapters = resolved.chapters;
      _subtitleTracks = resolved.subtitleTracks;
      _selectedSubtitleIndex = -1;
      _subtitleCues = const <SubtitleCue>[];
      _subtitlesEnabled = false;
      _qualityLabel = resolved.qualityLabel;
      _relation = const OmniVideoRelation();
      _liveCommentCount = null;
      _loadingVideo = false;
      _videoError = null;
      _autoAdvancedForCurrent = false;
    });

    if (widget.appController.isLoggedIn) {
      unawaited(
        widget.apiService.fetchVideoRelation(item.bvid).then((relRes) {
          if (mounted &&
              token == _loadToken &&
              relRes is ApiSuccess<OmniVideoRelation>) {
            setState(() => _relation = relRes.data);
          }
        }),
      );
    }

    // Emit VideoLoadedEvent so SponsorBlock / Downloader / Shaders activate.
    widget.eventBus.emit(
      VideoLoadedEvent(
        bvid: item.bvid,
        cid: cid,
        title: resolved.detail?.title ?? item.title,
        duration: Duration(seconds: resolved.durationSeconds),
      ),
    );

    unawaited(_loadDanmakuForCid(cid, token));
    if (resolved.subtitleTracks.isNotEmpty) {
      var prefIdx = resolved.subtitleTracks.indexWhere(
        (t) => t.lan.toLowerCase() == 'zh-cn' && !t.isAi,
      );
      if (prefIdx < 0) {
        prefIdx = resolved.subtitleTracks.indexWhere(
          (t) => t.lan.toLowerCase().contains('zh'),
        );
      }
      if (prefIdx < 0) prefIdx = 0;
      unawaited(
        _selectSubtitleTrack(
          prefIdx,
          autoEnable: !resolved.subtitleTracks[prefIdx].isAi,
        ),
      );
    }

    await _player.openStream(
      videoUrl: resolved.videoUrl,
      audioUrl: resolved.audioUrl,
      bvid: item.bvid,
      cid: cid,
      duration: Duration(seconds: resolved.durationSeconds),
      title: resolved.detail?.title ?? item.title,
      qualityLabel: resolved.qualityLabel,
    );
    if (seekToAfterOpen != null && seekToAfterOpen > Duration.zero) {
      await _player.seekTo(seekToAfterOpen);
    }
    await _player.setSpeed(_playbackSpeed);
    await _player.setVolume(_isMuted ? 0.0 : _volume);
    _revealControls();
    _scheduleLookaheadPrefetch();
  }

  Future<void> _playCurrentVideo({
    int? qnOverride,
    Duration? preservePosition,
  }) async {
    if (_currentIndex < 0 || _currentIndex >= _queue.length) return;
    final token = ++_loadToken;
    final item = _queue[_currentIndex];

    if (qnOverride == null) {
      final cached = _prefetchCache.remove(item.bvid);
      if (cached != null) {
        await _applyResolvedMedia(
          item,
          cached,
          token,
          seekToAfterOpen: preservePosition,
        );
        return;
      }
    }

    setState(() {
      _loadingVideo = true;
      _videoError = null;
      if (qnOverride == null) {
        _currentDetail = null;
        _playUrlData = null;
        _highEnergyData = null;
        _videoShotData = null;
        _chapters = const <OmniVideoChapter>[];
        _subtitleTracks = const <OmniSubtitleTrack>[];
        _subtitleCues = const <SubtitleCue>[];
        _subtitlesEnabled = false;
        _qualityLabel = '';
        _relation = const OmniVideoRelation();
        _liveCommentCount = null;
      }
      _autoAdvancedForCurrent = false;
    });

    final resolved = await _resolveMedia(item, qnOverride: qnOverride);
    if (!mounted || token != _loadToken) return;

    if (resolved == null) {
      setState(() {
        _loadingVideo = false;
        _videoError = '无法获取该视频播放地址';
      });
      _revealControls(scheduleHide: false);
      return;
    }

    await _applyResolvedMedia(
      item,
      resolved,
      token,
      seekToAfterOpen: preservePosition,
    );
  }

  Future<void> _sendDanmaku() async {
    final text = _danmakuInputController.text.trim();
    if (text.isEmpty || _sendingDanmaku) return;
    final item = _currentItem;
    if (item == null) return;
    final cid = _currentCid > 0 ? _currentCid : item.cid;
    if (cid <= 0) {
      _showHud('视频弹幕池尚未就绪');
      return;
    }
    final posMs = _player.currentState.position.inMilliseconds;
    setState(() => _sendingDanmaku = true);
    final res = await widget.apiService.sendDanmaku(
      bvid: item.bvid,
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
            timeSeconds: posMs / 1000.0,
            mode: _danmakuMode,
            color: _danmakuColor,
            text: text,
            midHash: 'self',
          ),
        ]);
        _showHud('弹幕发送成功');
      case ApiFailure<bool>(:final message):
        _showHud(message);
    }
  }

  Future<void> _captureScreenshot() async {
    final item = _currentItem;
    if (item == null) return;
    final bytes = await _player.captureScreenshot();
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
        'omnibili_${item.bvid}_$ts.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) _showHud('截图已保存');
    } catch (e) {
      if (mounted) _showHud('保存截图失败: $e');
    }
  }

  Future<void> _toggleFullscreen() async {
    _danmakuPopover.hide();
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (widget.enableNativeFullscreen) {
      try {
        await windowManager.setFullScreen(next);
      } catch (_) {}
    }
    _revealControls();
  }

  Future<void> _toggleMiniPip() async {
    _danmakuPopover.hide();
    final next = !_isMiniPip;
    if (widget.enableNativeFullscreen) {
      try {
        if (next) {
          _prePipBounds = await windowManager.getBounds();
          await windowManager.setAlwaysOnTop(true);
          await windowManager.setSize(const Size(480, 290));
        } else {
          await windowManager.setAlwaysOnTop(false);
          final prev = _prePipBounds;
          if (prev != null) {
            await windowManager.setBounds(prev);
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _isMiniPip = next);
    _showHud(next ? '已进入置顶小窗' : '已退出置顶小窗');
  }

  Future<void> _openSleepTimerDialog() async {
    _menuOpen = true;
    _revealControls(scheduleHide: false);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('定时关闭播放'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final preset in OmniSleepTimerPreset.values)
              ListTile(
                dense: true,
                title: Text(preset.label),
                onTap: () {
                  if (preset == OmniSleepTimerPreset.off) {
                    _sleepTimerService.cancel();
                    _showHud('已取消定时关闭');
                  } else {
                    _sleepTimerService.start(preset);
                    _showHud('定时关闭：${preset.label}');
                  }
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      ),
    );
    _menuOpen = false;
    _revealControls();
  }

  Future<void> _toggleLike() async {
    if (!widget.appController.isLoggedIn) {
      widget.onLoginRequested();
      return;
    }
    final item = _currentItem;
    if (item == null) return;
    final nextLike = !_relation.liked;
    setState(() {
      _relation = _relation.copyWith(liked: nextLike);
    });
    final res = await widget.apiService.likeVideo(
      bvid: item.bvid,
      like: nextLike,
    );
    if (!mounted) return;
    if (res is ApiFailure<bool>) {
      setState(() => _relation = _relation.copyWith(liked: !nextLike));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _coinCurrent() async {
    if (!widget.appController.isLoggedIn) {
      widget.onLoginRequested();
      return;
    }
    final item = _currentItem;
    if (item == null || _relation.coined) return;
    final res = await widget.apiService.coinVideo(bvid: item.bvid, multiply: 1);
    if (!mounted) return;
    if (res is ApiSuccess<int>) {
      setState(
        () => _relation = _relation.copyWith(
          coinCount: _relation.coinCount + res.data,
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已投币 +1')),
      );
    } else if (res is ApiFailure<int>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _toggleFavorite() async {
    if (!widget.appController.isLoggedIn) {
      widget.onLoginRequested();
      return;
    }
    final item = _currentItem;
    if (item == null) return;
    final aid = _currentDetail?.aid ?? item.aid;
    if (aid <= 0) return;

    final foldersRes = await widget.apiService.fetchFavFolders(
      widget.appController.currentUser.mid,
    );
    if (!mounted) return;
    if (foldersRes is ApiSuccess<List<OmniFavFolder>> &&
        foldersRes.data.isNotEmpty) {
      final defaultFolder = foldersRes.data.first;
      final nextFav = !_relation.favorited;
      final res = await widget.apiService.dealFavVideo(
        aid: aid,
        addMediaIds: nextFav ? <int>[defaultFolder.id] : const <int>[],
        delMediaIds: nextFav ? const <int>[] : <int>[defaultFolder.id],
      );
      if (!mounted) return;
      if (res is ApiSuccess<bool>) {
        setState(() => _relation = _relation.copyWith(favorited: nextFav));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nextFav ? '已收藏到「${defaultFolder.title}」' : '已取消收藏',
            ),
          ),
        );
      }
    }
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    unawaited(_player.setVolume(_isMuted ? 0.0 : _volume));
    _revealControls();
  }

  void _toggleDanmaku() {
    setState(() => _showDanmaku = !_showDanmaku);
    if (!_showDanmaku) {
      _danmakuController.clear();
    }
    _showHud(_showDanmaku ? '已开启弹幕' : '已关闭弹幕');
    _revealControls();
  }

  void _openUserSpace(int mid, String uname) {
    if (mid <= 0 && uname.trim().isEmpty) return;
    _danmakuPopover.hide();
    unawaited(_player.pause());
    Navigator.of(context).push(
      buildOmniVideoPageRoute<void>(
        style: widget.appController.videoTransitionStyle,
        durationMs: widget.appController.videoTransitionDurationMs,
        builder: (_) => OmniCardActionScope.wrapIfPresent(
          context,
          child: UserSpacePage(
            apiService: widget.apiService,
            mid: mid,
            uname: uname,
            enableNativeWindowControls: widget.enableNativeFullscreen,
            onLoginRequested: widget.onLoginRequested,
            onVideoTap: (video) {
              Navigator.of(context).pop();
              widget.onOpenFullPlayer(video);
            },
          ),
        ),
      ),
    );
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.scrollDelta.dy.abs() < 12) return;
    final now = DateTime.now();
    if (now.difference(_lastWheelSwitch) < const Duration(milliseconds: 340)) {
      return;
    }
    _lastWheelSwitch = now;
    if (event.scrollDelta.dy > 0) {
      unawaited(_switchToIndex(_currentIndex + 1));
    } else if (_currentIndex > 0) {
      unawaited(_switchToIndex(_currentIndex - 1));
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (OmniPlayerShortcuts.isCapturingShortcut) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    if (primaryContext != null &&
        (primaryContext.widget is EditableText ||
            primaryContext.findAncestorWidgetOfExactType<EditableText>() !=
                null)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_danmakuPopover.isOpen) {
        _danmakuPopover.hide();
        return KeyEventResult.handled;
      }
      if (_isFullscreen) {
        unawaited(_toggleFullscreen());
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(_switchToIndex(_currentIndex + 1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (_currentIndex > 0) {
        unawaited(_switchToIndex(_currentIndex - 1));
      }
      return KeyEventResult.handled;
    }
    final hw = HardwareKeyboard.instance;
    final action = widget.appController.playerShortcuts.matchEvent(
      event,
      ctrlPressed: hw.isControlPressed,
      shiftPressed: hw.isShiftPressed,
      altPressed: hw.isAltPressed,
    );
    switch (action) {
      case OmniPlayerShortcutAction.playPause:
        _revealControls();
        if (_player.currentState.isPlaying) {
          unawaited(_player.pause());
        } else {
          unawaited(_player.play());
        }
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.seekForward:
        _revealControls();
        unawaited(_player.seekBy(const Duration(seconds: 5)));
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.seekBackward:
        _revealControls();
        unawaited(_player.seekBy(const Duration(seconds: -5)));
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleMute:
        _toggleMute();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleDanmaku:
        _toggleDanmaku();
        return KeyEventResult.handled;
      case OmniPlayerShortcutAction.toggleFullscreen:
        unawaited(_toggleFullscreen());
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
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
            color: SponsorSegment.colorForCategory(s.category),
            label: SponsorSegment.labelForCategory(s.category),
          ),
        )
        .toList(growable: false);
  }

  OmniVideoItem? get _currentItem =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
          ? _queue[_currentIndex]
          : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    if (_queue.isEmpty && _loadingFeed) {
      return const OmniStateView.loading(
        title: '正在加载刷视频推荐流...',
        subtitle: '准备就绪后支持滚轮或上下方向键丝滑切换',
      );
    }

    if (_queue.isEmpty && _feedError != null) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '推荐流加载失败',
        subtitle: _feedError!,
        actionLabel: '重新加载',
        onAction: () => unawaited(_loadMoreAndStart(reset: true)),
      );
    }

    final item = _currentItem;
    if (item == null) {
      return OmniStateView(
        biliSvgName: 'ui/video_circle_line',
        title: '暂无可刷视频',
        subtitle: '点击刷新获取最新推荐视频',
        actionLabel: '刷新',
        onAction: () => unawaited(_loadMoreAndStart(reset: true)),
      );
    }

    final detail = _currentDetail;
    final title = detail?.title ?? item.title;
    final authorName = detail?.authorName ?? item.authorName;
    final authorFace = (detail?.authorFace.isNotEmpty ?? false)
        ? detail!.authorFace
        : item.authorFace;
    final likeCount = (detail?.likeCount ?? 0) + (_relation.liked ? 1 : 0);
    final coinCount = (detail?.coinCount ?? 0) + (_relation.coined ? 1 : 0);
    final favCount =
        (detail?.favoriteCount ?? 0) + (_relation.favorited ? 1 : 0);
    final commentCount = _liveCommentCount ??
        ((detail?.replyCount ?? 0) > 0 ? detail!.replyCount : item.replyCount);
    final aid = detail?.aid ?? item.aid;
    final transitionStyle = widget.appController.videoTransitionStyle;
    final activeModules =
        widget.registry?.activeModules ?? const <OmniModule>[];
    final sponsorMod = _findSponsorModule(activeModules);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Padding(
        padding: _isFullscreen
            ? EdgeInsets.zero
            : const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Listener(
                onPointerSignal: _handlePointerSignal,
                onPointerDown: (_) => _revealControls(),
                child: MouseRegion(
                  onHover: (_) => _revealControls(),
                  child: KeyedSubtree(
                    key: _stageAnchorKey,
                    child: ClipRRect(
                      key: const Key('swipe_feed_stage'),
                    borderRadius: BorderRadius.circular(_isFullscreen ? 0 : 20),
                    child: Container(
                      color: const Color(0xFF0C0E14),
                      child: AnimatedBuilder(
                        animation: _switchAnimController,
                        builder: (context, child) {
                          final raw = _switchAnimController.value;
                          if (raw >= 1.0 ||
                              transitionStyle ==
                                  OmniVideoTransitionStyle.none) {
                            return child!;
                          }
                          final curve =
                              transitionStyle == OmniVideoTransitionStyle.fade
                                  ? OmniMotion.standardEase
                                  : OmniMotion.continuity;
                          final t = curve.transform(raw.clamp(0.0, 1.0));
                          final incoming = switch (transitionStyle) {
                            OmniVideoTransitionStyle.smooth => Opacity(
                                opacity: (0.25 + 0.75 * t).clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset(
                                    0,
                                    (1 - t) * 44.0 * _switchDirection,
                                  ),
                                  child: Transform.scale(
                                    scale: 0.95 + 0.05 * t,
                                    child: child,
                                  ),
                                ),
                              ),
                            OmniVideoTransitionStyle.slide => Opacity(
                                opacity: (0.35 + 0.65 * t).clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset(
                                    0,
                                    (1 - t) * 140.0 * _switchDirection,
                                  ),
                                  child: child,
                                ),
                              ),
                            OmniVideoTransitionStyle.fade => Opacity(
                                opacity: t.clamp(0.0, 1.0),
                                child: child,
                              ),
                            OmniVideoTransitionStyle.none => child!,
                          };

                          final outgoingUrl = _outgoingCoverUrl;
                          if (outgoingUrl == null || outgoingUrl.isEmpty) {
                            return incoming;
                          }
                          final outOffset = switch (transitionStyle) {
                            OmniVideoTransitionStyle.smooth =>
                              Offset(0, -t * 28.0 * _switchDirection),
                            OmniVideoTransitionStyle.slide =>
                              Offset(0, -t * 140.0 * _switchDirection),
                            _ => Offset.zero,
                          };
                          final outScale =
                              transitionStyle == OmniVideoTransitionStyle.smooth
                                  ? (1.0 - 0.04 * t)
                                  : 1.0;

                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              IgnorePointer(
                                child: RepaintBoundary(
                                  child: Opacity(
                                    opacity: (1.0 - t).clamp(0.0, 1.0),
                                    child: Transform.translate(
                                      offset: outOffset,
                                      child: Transform.scale(
                                        scale: outScale,
                                        child: Image.network(
                                          outgoingUrl,
                                          fit: BoxFit.contain,
                                          headers: const <String, String>{
                                            'referer':
                                                BiliEndpoints.biliReferer,
                                            'user-agent':
                                                BiliEndpoints.pcUserAgent,
                                          },
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              incoming,
                            ],
                          );
                        },
                        child: StreamBuilder<VideoState>(
                          stream: _player.videoStateStream,
                          initialData: _player.currentState,
                          builder: (context, stateSnap) {
                            final state = stateSnap.data ?? _player.currentState;
                            final showCoverPoster = item.coverUrl.isNotEmpty &&
                                (_loadingVideo ||
                                    (state.position == Duration.zero &&
                                        state.isBuffering));

                            Widget videoLayer = _player
                                    is MediaKitPlayerController
                                ? RepaintBoundary(
                                    child: Video(
                                      controller: _player.videoController,
                                      controls: NoVideoControls,
                                      fit: _videoBoxFit,
                                    ),
                                  )
                                : Center(
                                    child: item.coverUrl.isNotEmpty
                                        ? Image.network(
                                            item.coverUrl,
                                            fit: _videoBoxFit,
                                            headers: const <String, String>{
                                              'referer':
                                                  BiliEndpoints.biliReferer,
                                              'user-agent':
                                                  BiliEndpoints.pcUserAgent,
                                            },
                                            errorBuilder: (_, _, _) =>
                                                const SizedBox.shrink(),
                                          )
                                        : const SizedBox.shrink(),
                                  );

                            if (_mirrorFlip) {
                              videoLayer = Transform.flip(
                                flipX: true,
                                child: videoLayer,
                              );
                            }

                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                // Live video texture (never rebuilt by controls auto-hide!)
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (_danmakuFocusNode.hasFocus) {
                                      _danmakuFocusNode.unfocus();
                                      return;
                                    }
                                    _revealControls();
                                    if (_player.currentState.isPlaying) {
                                      unawaited(_player.pause());
                                    } else {
                                      unawaited(_player.play());
                                    }
                                  },
                                  onDoubleTap: () =>
                                      unawaited(_toggleFullscreen()),
                                  child: _audioOnlyMode
                                      ? _buildAudioOnlySurface(
                                          item,
                                          authorName,
                                          title,
                                          accent,
                                        )
                                      : videoLayer,
                                ),
                                if (!_audioOnlyMode &&
                                    _player is MediaKitPlayerController &&
                                    item.coverUrl.isNotEmpty)
                                  IgnorePointer(
                                    child: AnimatedOpacity(
                                      opacity: showCoverPoster ? 0.92 : 0.0,
                                      duration:
                                          const Duration(milliseconds: 180),
                                      child: Image.network(
                                        item.coverUrl,
                                        fit: _videoBoxFit,
                                        headers: const <String, String>{
                                          'referer': BiliEndpoints.biliReferer,
                                          'user-agent':
                                              BiliEndpoints.pcUserAgent,
                                        },
                                        errorBuilder: (_, _, _) =>
                                            const SizedBox.shrink(),
                                      ),
                                    ),
                                  ),
                                // Danmaku overlay (full parity with PlayerPage)
                                if (!_audioOnlyMode)
                                  IgnorePointer(
                                    child: OmniDanmakuOverlay(
                                      controller: _danmakuController,
                                      enabled: _showDanmaku,
                                      isPlaying: state.isPlaying,
                                      settings: _danmakuSettings,
                                    ),
                                  ),
                                if (_loadingVideo)
                                  const Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white70,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                else if (_videoError != null)
                                  Center(
                                    child: OmniGlassSurface(
                                      darkOverlay: true,
                                      enableBlur: false,
                                      borderRadius: BorderRadius.circular(16),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 14,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _videoError!,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextButton(
                                                onPressed: _playCurrentVideo,
                                                child: const Text('重试'),
                                              ),
                                              const SizedBox(width: 8),
                                              FilledButton(
                                                onPressed: () => unawaited(
                                                  _switchToIndex(
                                                    _currentIndex + 1,
                                                  ),
                                                ),
                                                child: const Text('下一个'),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                if (_hudText != null)
                                  Positioned(
                                    top: 20,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xCC11141C),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.14),
                                            ),
                                          ),
                                          child: Text(
                                            _hudText!,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                // Controls visibility scope (isolated ValueListenableBuilder)
                                ValueListenableBuilder<bool>(
                                  valueListenable: _controlsVisible,
                                  builder: (context, visible, _) {
                                    final effectiveVisible = visible ||
                                        _shouldKeepControlsVisible(state);
                                    return Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        // CC Subtitles positioned cleanly above bar
                                        Positioned(
                                          left: 16,
                                          right: 84,
                                          bottom: effectiveVisible ? 116 : 22,
                                          child: StreamBuilder<Duration>(
                                            stream: _player.positionStream,
                                            initialData: state.position,
                                            builder: (context, posSnap) {
                                              return OmniSubtitleOverlay(
                                                cues: _subtitleCues,
                                                position: posSnap.data ??
                                                    state.position,
                                                enabled: _subtitlesEnabled,
                                              );
                                            },
                                          ),
                                        ),
                                        // Right-side vertical interaction rail (softens when idle)
                                        Positioned(
                                          right: 16,
                                          top: 0,
                                          bottom: effectiveVisible ? 102 : 24,
                                          child: MouseRegion(
                                            onEnter: (_) {
                                              setState(
                                                () => _pointerOverRail = true,
                                              );
                                              _revealControls();
                                            },
                                            onExit: (_) => setState(
                                              () => _pointerOverRail = false,
                                            ),
                                            child: AnimatedOpacity(
                                              opacity: (effectiveVisible ||
                                                      _pointerOverRail)
                                                  ? 1.0
                                                  : 0.36,
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              child: Center(
                                                child: SelectionContainer.disabled(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment:
                                                        Alignment.centerRight,
                                                    child: _buildRightRail(
                                                      item: item,
                                                      detail: detail,
                                                      authorName: authorName,
                                                      authorFace: authorFace,
                                                      likeCount: likeCount,
                                                      coinCount: coinCount,
                                                      favCount: favCount,
                                                      commentCount:
                                                          commentCount,
                                                      accent: accent,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        // Edition B 2px whisper-thin progress hairline when auto-hidden
                                        if (!effectiveVisible &&
                                            widget.appController
                                                .progressBarBottomHairline &&
                                            !_isMiniPip)
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            bottom: 0,
                                            child: StreamBuilder<Duration>(
                                              stream: _player.positionStream,
                                              initialData: state.position,
                                              builder: (context, posSnap) {
                                                final pos = posSnap.data ??
                                                    state.position;
                                                final showSegs = widget
                                                    .appController
                                                    .progressBarShowSponsorSegments;
                                                if (sponsorMod == null) {
                                                  return OmniBottomHairlineProgressBar(
                                                    position: pos,
                                                    duration: state.duration,
                                                    accentColor: accent,
                                                    showSponsorSegments:
                                                        showSegs,
                                                  );
                                                }
                                                return ValueListenableBuilder<
                                                    int>(
                                                  valueListenable: sponsorMod
                                                      .segmentsRevision,
                                                  builder: (context, _, _) {
                                                    return OmniBottomHairlineProgressBar(
                                                      position: pos,
                                                      duration: state.duration,
                                                      accentColor: accent,
                                                      showSponsorSegments:
                                                          showSegs,
                                                      highlightSegments:
                                                          _toHighlightSegments(
                                                        sponsorMod,
                                                      ),
                                                    );
                                                  },
                                                );
                                              },
                                            ),
                                          ),
                                        // Bottom metadata + full Cinema Pro control bar (auto-hides!)
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          bottom: 0,
                                          child: MouseRegion(
                                            onEnter: (_) {
                                              _pointerOverControls = true;
                                              _revealControls(
                                                scheduleHide: false,
                                              );
                                            },
                                            onExit: (_) {
                                              _pointerOverControls = false;
                                              _revealControls();
                                            },
                                            child: AnimatedSlide(
                                              offset: effectiveVisible
                                                  ? Offset.zero
                                                  : const Offset(0, 0.14),
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              child: AnimatedOpacity(
                                                key: const Key(
                                                  'swipe_controls_opacity',
                                                ),
                                                opacity: effectiveVisible
                                                    ? 1.0
                                                    : 0.0,
                                                duration: const Duration(
                                                  milliseconds: 200,
                                                ),
                                                curve: Curves.easeOutCubic,
                                                child: IgnorePointer(
                                                  ignoring: !effectiveVisible,
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .fromLTRB(
                                                          18,
                                                          0,
                                                          84,
                                                          2,
                                                        ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              '@$authorName',
                                                              style:
                                                                  const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 14,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                shadows: <Shadow>[
                                                                  Shadow(
                                                                    blurRadius:
                                                                        6,
                                                                    color: Colors
                                                                        .black87,
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                              height: 3,
                                                            ),
                                                            Text(
                                                              title,
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                color: Color(
                                                                  0xF0FFFFFF,
                                                                ),
                                                                fontSize: 13.5,
                                                                height: 1.35,
                                                                shadows: <Shadow>[
                                                                  Shadow(
                                                                    blurRadius:
                                                                        6,
                                                                    color: Colors
                                                                        .black87,
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      _buildControlBar(
                                                        state,
                                                        item,
                                                        accent,
                                                        activeModules,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ),
            ),
            if (_showCommentsDrawer && !_isFullscreen) ...[
              const SizedBox(width: 12),
              SizedBox(
                width: 380,
                child: OmniGlassSurface(
                  key: const Key('swipe_comments_drawer'),
                  enableBlur: false,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                          child: Row(
                            children: [
                              Text(
                                commentCount > 0
                                    ? '评论区 (${OmniVideoItem.formatCount(commentCount)})'
                                    : '评论区',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: '关闭评论',
                                icon: BiliSvg(
                                  'ui/xmark_close_line',
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                onPressed: () => setState(
                                  () => _showCommentsDrawer = false,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: aid > 0
                              ? OmniCommentsPanel(
                                  key: ValueKey<int>(aid),
                                  aid: aid,
                                  videoAuthorMid:
                                      detail?.authorMid ?? item.authorMid,
                                  apiService: widget.apiService,
                                  currentUserMid:
                                      widget.appController.currentUser.mid,
                                  initialTotalCount: commentCount,
                                  onUserTap: _openUserSpace,
                                  onTotalCountChanged: (count) {
                                    if (mounted && _liveCommentCount != count) {
                                      setState(() => _liveCommentCount = count);
                                    }
                                  },
                                )
                              : const OmniStateView(
                                  biliSvgName: 'ui/bubble_comment_line',
                                  title: '暂无评论数据',
                                  subtitle: '该视频评论暂不可用',
                                ),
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
    );
  }

  Widget _buildAudioOnlySurface(
    OmniVideoItem item,
    String authorName,
    String title,
    Color accent,
  ) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF131826), Color(0xFF0A0D14)],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.16),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            alignment: Alignment.center,
            child: BiliSvg(
              'ui/headset_audio_line',
              size: 38,
              color: accent,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '听视频模式 · $authorName',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightRail({
    required OmniVideoItem item,
    required OmniVideoDetail? detail,
    required String authorName,
    required String authorFace,
    required int likeCount,
    required int coinCount,
    required int favCount,
    required int commentCount,
    required Color accent,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: authorName,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: const Key('swipe_up_avatar_btn'),
              onTap: () => _openUserSpace(
                detail?.authorMid ?? item.authorMid,
                authorName,
              ),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.8),
                  color: accent.withValues(alpha: 0.25),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      blurRadius: 10,
                      offset: Offset(0, 2),
                      color: Color(0x66000000),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: authorFace.isNotEmpty
                    ? Image.network(
                        authorFace,
                        fit: BoxFit.cover,
                        cacheWidth: 96,
                        headers: const <String, String>{
                          'referer': BiliEndpoints.biliReferer,
                          'user-agent': BiliEndpoints.pcUserAgent,
                        },
                        errorBuilder: (_, _, _) => Center(
                          child: Text(
                            authorName.isNotEmpty
                                ? authorName.characters.first
                                : 'UP',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          authorName.isNotEmpty
                              ? authorName.characters.first
                              : 'UP',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SwipeActionButton(
          key: const Key('swipe_like_btn'),
          icon: BiliLikeIcon(
            size: 27,
            filled: _relation.liked,
            color: _relation.liked ? accent : Colors.white,
          ),
          label: likeCount > 0 ? OmniVideoItem.formatCount(likeCount) : '点赞',
          active: _relation.liked,
          onTap: () => unawaited(_toggleLike()),
        ),
        const SizedBox(height: 10),
        _SwipeActionButton(
          key: const Key('swipe_coin_btn'),
          icon: BiliCoinIcon(
            size: 27,
            filled: _relation.coined,
            color: _relation.coined ? accent : Colors.white,
          ),
          label: coinCount > 0 ? OmniVideoItem.formatCount(coinCount) : '投币',
          active: _relation.coined,
          onTap: () => unawaited(_coinCurrent()),
        ),
        const SizedBox(height: 10),
        _SwipeActionButton(
          key: const Key('swipe_fav_btn'),
          icon: BiliFavIcon(
            size: 27,
            filled: _relation.favorited,
            color: _relation.favorited ? accent : Colors.white,
          ),
          label: favCount > 0 ? OmniVideoItem.formatCount(favCount) : '收藏',
          active: _relation.favorited,
          onTap: () => unawaited(_toggleFavorite()),
        ),
        const SizedBox(height: 10),
        _SwipeActionButton(
          key: const Key('swipe_comment_btn'),
          icon: BiliSvg(
            'ui/bubble_comment_line',
            size: 26,
            color: _showCommentsDrawer ? accent : Colors.white,
          ),
          label:
              commentCount > 0 ? OmniVideoItem.formatCount(commentCount) : '评论',
          active: _showCommentsDrawer,
          onTap: () => setState(
            () => _showCommentsDrawer = !_showCommentsDrawer,
          ),
        ),
        const SizedBox(height: 10),
        _SwipeActionButton(
          key: const Key('swipe_open_full_btn'),
          icon: const BiliSvg(
            'ui/arrow_expand_fullscreen_double_line',
            size: 24,
            color: Colors.white,
          ),
          label: '详情',
          onTap: () {
            _danmakuPopover.hide();
            unawaited(_player.pause());
            widget.onOpenFullPlayer(item);
          },
        ),
        const SizedBox(height: 14),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SwipeFloatingNavButton(
              key: const Key('swipe_prev_btn'),
              tooltip: '上一个 (↑)',
              enabled: _currentIndex > 0,
              onPressed: _currentIndex > 0
                  ? () => unawaited(_switchToIndex(_currentIndex - 1))
                  : null,
              icon: BiliSvg(
                'ui/arrow_up_narrow_line',
                size: 24,
                color: _currentIndex > 0 ? Colors.white : Colors.white38,
              ),
            ),
            const SizedBox(height: 4),
            _SwipeFloatingNavButton(
              key: const Key('swipe_next_btn'),
              tooltip: '下一个 (↓)',
              enabled: true,
              onPressed: () => unawaited(_switchToIndex(_currentIndex + 1)),
              icon: const BiliSvg(
                'ui/arrow_down_narrow_line',
                size: 24,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildControlBar(
    VideoState state,
    OmniVideoItem item,
    Color accent,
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
          if (state.isPlaying) {
            unawaited(_player.pause());
          } else {
            unawaited(_player.play());
          }
        },
      ),
      const SizedBox(width: 4),
      StreamBuilder<Duration>(
        stream: _player.positionStream,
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
          key: const Key('swipe_danmaku_settings_button'),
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
            const PopupMenuItem<int>(value: -1, child: Text('关闭字幕')),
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
      final compactQuality = _qualityLabel.isEmpty
          ? '画质'
          : _qualityLabel.replaceFirst('高清 ', '').replaceFirst('清晰 ', '');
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
            final pos = _player.currentState.position;
            unawaited(
              _playCurrentVideo(qnOverride: qn, preservePosition: pos),
            );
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
    } else if (_qualityLabel.isNotEmpty) {
      final compactQuality =
          _qualityLabel.replaceFirst('高清 ', '').replaceFirst('清晰 ', '');
      controlSlots['quality'] = <Widget>[
        OmniCinemaBadgeButton(label: compactQuality),
      ];
    }

    controlSlots['speed'] = <Widget>[
      PopupMenuButton<double>(
        tooltip: '倍速',
        initialValue: _playbackSpeed,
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
          setState(() => _playbackSpeed = speed);
          unawaited(_player.setSpeed(speed));
          if (widget.appController.rememberPlaybackSpeed) {
            unawaited(widget.appController.setLastPlaybackSpeed(speed));
          }
          _revealControls();
        },
        itemBuilder: (context) => [
          for (final s in _speedOptions)
            PopupMenuItem<double>(value: s, child: Text('${s}x')),
        ],
        child: OmniCinemaBadgeButton(
          label: '${_playbackSpeed}x',
          active: (_playbackSpeed - 1.0).abs() > 0.01,
        ),
      ),
    ];

    controlSlots['volume'] = <Widget>[
      OmniCinemaVolumeControl(
        volume: _volume,
        isMuted: _isMuted,
        onToggleMute: _toggleMute,
        onVolumeChanged: (v) {
          setState(() {
            _volume = v;
            if (v > 0.01) _isMuted = false;
          });
          unawaited(_player.setVolume(v));
          if (widget.appController.rememberPlaybackSpeed) {
            unawaited(widget.appController.setLastPlayerVolume(v));
          }
          _revealControls();
        },
        onPopoverVisibilityChanged: (open) {
          _menuOpen = open;
          _revealControls(scheduleHide: !open);
        },
      ),
    ];

    controlSlots['play_mode'] = <Widget>[
      OmniCinemaIconButton(
        tooltip: _singleLoop ? '单曲循环（点击切连播）' : '自动连播下一个（点击切单曲循环）',
        active: _singleLoop,
        icon: BiliSvg(
          _singleLoop ? 'ui/arrow_replay_line' : 'ui/list_sort_line',
          size: 18,
          color: _singleLoop ? accent : Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () {
          setState(() => _singleLoop = !_singleLoop);
          _showHud(_singleLoop ? '已切换：单曲循环' : '已切换：自动连播下一个');
          _revealControls();
        },
      ),
    ];

    controlSlots['audio_only'] = <Widget>[
      OmniCinemaIconButton(
        tooltip: _audioOnlyMode ? '恢复视频画面' : '听视频（纯音频）',
        active: _audioOnlyMode,
        icon: BiliSvg(
          'ui/headset_audio_line',
          size: 18,
          color: _audioOnlyMode ? accent : Colors.white.withValues(alpha: 0.92),
        ),
        onPressed: () {
          setState(() => _audioOnlyMode = !_audioOnlyMode);
          _showHud(_audioOnlyMode ? '已开启听视频模式' : '已恢复视频画面');
          _revealControls();
        },
      ),
    ];

    controlSlots['sleep_timer'] = <Widget>[
      ListenableBuilder(
        listenable: _sleepTimerService,
        builder: (context, _) {
          final active = _sleepTimerService.isActive;
          return OmniCinemaIconButton(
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
          _revealControls();
        },
      ),
    ];

    controlSlots['screenshot'] = <Widget>[
      OmniCinemaIconButton(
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

    final controlOrder = widget.appController.playerControlOrder;
    final hiddenControls = widget.appController.hiddenPlayerControlIds;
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
      key: const Key('swipe_fullscreen_button'),
      tooltip: _isFullscreen ? '退出全屏 (F)' : '全屏 (F)',
      size: 32,
      icon: BiliSvg(
        _isFullscreen
            ? 'ui/arrow_fullscreen_windows_exit_line'
            : 'ui/arrow_fullscreen_windows_line',
        size: 18.5,
        color: Colors.white,
      ),
      onPressed: () => unawaited(_toggleFullscreen()),
    );

    final progressBar = StreamBuilder<Duration>(
      stream: _player.positionStream,
      initialData: state.position,
      builder: (context, posSnap) {
        final pos = posSnap.data ?? state.position;
        if (sponsorMod == null) {
          return OmniPbpProgressBar(
            position: pos,
            duration: state.duration,
            highEnergyData: _highEnergyData,
            showHighEnergy: widget.appController.showHighEnergyBar,
            videoShotData: _videoShotData,
            chapters: _chapters,
            extraOverlays: overlays,
            style: widget.appController.progressBarStyle,
            autoHideThumb: widget.appController.progressBarAutoHideThumb,
            showSponsorSegments:
                widget.appController.progressBarShowSponsorSegments,
            onInteract: _revealControls,
            onSeek: (target) {
              unawaited(_player.seekTo(target));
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
              showHighEnergy: widget.appController.showHighEnergyBar,
              videoShotData: _videoShotData,
              chapters: _chapters,
              extraOverlays: overlays,
              style: widget.appController.progressBarStyle,
              autoHideThumb: widget.appController.progressBarAutoHideThumb,
              showSponsorSegments:
                  widget.appController.progressBarShowSponsorSegments,
              highlightSegments: _toHighlightSegments(sponsorMod),
              onInteract: _revealControls,
              onSeek: (target) {
                unawaited(_player.seekTo(target));
              },
            );
          },
        );
      },
    );

    return OmniCinemaControlBar(
      barKey: const Key('swipe_control_bar_glass'),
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
    );
  }
}

class _SwipeActionButton extends StatefulWidget {
  final Widget icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SwipeActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.active = false,
    required this.onTap,
  });

  @override
  State<_SwipeActionButton> createState() => _SwipeActionButtonState();
}

class _SwipeActionButtonState extends State<_SwipeActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hovered ? 1.10 : 1.0,
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: _SwipeIconDropShadow(child: widget.icon),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.active ? accent : Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  shadows: const <Shadow>[
                    Shadow(
                      blurRadius: 4,
                      offset: Offset(0, 1),
                      color: Color(0xB8000000),
                    ),
                    Shadow(
                      blurRadius: 10,
                      color: Color(0x80000000),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwipeFloatingNavButton extends StatefulWidget {
  final String tooltip;
  final bool enabled;
  final VoidCallback? onPressed;
  final Widget icon;

  const _SwipeFloatingNavButton({
    super.key,
    required this.tooltip,
    required this.enabled,
    required this.onPressed,
    required this.icon,
  });

  @override
  State<_SwipeFloatingNavButton> createState() =>
      _SwipeFloatingNavButtonState();
}

class _SwipeFloatingNavButtonState extends State<_SwipeFloatingNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) {
          if (widget.enabled && !_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onPressed : null,
          child: AnimatedScale(
            scale: (widget.enabled && _hovered) ? 1.12 : 1.0,
            duration: OmniMotion.fast,
            curve: OmniMotion.continuity,
            child: RepaintBoundary(
              child: SizedBox(
                width: 44,
                height: 38,
                child: Center(
                  child: _SwipeIconDropShadow(child: widget.icon),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders a crisp dual-layer vector silhouette drop shadow behind a
/// transparent floating icon without any dark circle/pill container or
/// framebuffer-capturing [BackdropFilter].
class _SwipeIconDropShadow extends SingleChildRenderObjectWidget {
  const _SwipeIconDropShadow({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSwipeIconDropShadow();
}

class _RenderSwipeIconDropShadow extends RenderProxyBox {
  static final Paint _softShadowPaint = Paint()
    ..colorFilter = const ColorFilter.mode(
      Color(0x6E000000),
      BlendMode.srcIn,
    )
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 3.5,
      sigmaY: 3.5,
      tileMode: TileMode.decal,
    );

  static final Paint _crispShadowPaint = Paint()
    ..colorFilter = const ColorFilter.mode(
      Color(0x8C000000),
      BlendMode.srcIn,
    );

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    final bounds = (offset & size).inflate(10.0);

    context.canvas.saveLayer(bounds, _softShadowPaint);
    context.paintChild(c, offset + const Offset(0, 2.0));
    context.canvas.restore();

    context.canvas.saveLayer(bounds, _crispShadowPaint);
    context.paintChild(c, offset + const Offset(0, 1.0));
    context.canvas.restore();

    context.paintChild(c, offset);
  }
}
