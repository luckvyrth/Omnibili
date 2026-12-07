import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bus/omni_event_bus.dart';
import '../desktop/smtc_bridge.dart';
import '../models/user_profile.dart';
import '../models/video_detail.dart';
import '../models/video_interaction.dart';
import '../models/video_item.dart';
import '../network/bili_api_service.dart';
import '../state/app_controller.dart';
import 'media_kit_player_controller.dart';
import 'omni_player_controller.dart';
import 'shutdown_timer_service.dart';

/// Immutable audio queue entry for Phase 5「听视频」沉浸音频模式.
class OmniAudioTrack {
  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final String partTitle;
  final String authorName;
  final int authorMid;
  final String authorFace;
  final String coverUrl;
  final int durationSeconds;
  final int partIndex;
  final int partTotal;
  final bool fromMultiP;

  const OmniAudioTrack({
    required this.bvid,
    this.aid = 0,
    this.cid = 0,
    required this.title,
    this.partTitle = '',
    required this.authorName,
    this.authorMid = 0,
    this.authorFace = '',
    this.coverUrl = '',
    this.durationSeconds = 0,
    this.partIndex = 1,
    this.partTotal = 1,
    this.fromMultiP = false,
  });

  factory OmniAudioTrack.fromVideoItem(
    OmniVideoItem item, {
    String partTitle = '',
    int partIndex = 1,
    int partTotal = 1,
    bool fromMultiP = false,
  }) {
    return OmniAudioTrack(
      bvid: item.bvid,
      aid: item.aid,
      cid: item.cid,
      title: item.title,
      partTitle: partTitle,
      authorName: item.authorName,
      authorMid: item.authorMid,
      authorFace: item.authorFace,
      coverUrl: item.coverUrl,
      durationSeconds: item.durationSeconds,
      partIndex: partIndex,
      partTotal: partTotal,
      fromMultiP: fromMultiP,
    );
  }

  String get displayTitle {
    if (fromMultiP && partTitle.isNotEmpty && partTitle != title) {
      return '$partTitle · $title';
    }
    return title;
  }

  OmniVideoItem toVideoItem() {
    return OmniVideoItem(
      bvid: bvid,
      aid: aid,
      cid: cid,
      title: title,
      coverUrl: coverUrl,
      authorName: authorName,
      authorFace: authorFace,
      authorMid: authorMid,
      durationSeconds: durationSeconds,
    );
  }

  OmniAudioTrack copyWith({
    int? aid,
    int? cid,
    String? title,
    String? partTitle,
    String? authorName,
    int? authorMid,
    String? authorFace,
    String? coverUrl,
    int? durationSeconds,
    int? partIndex,
    int? partTotal,
    bool? fromMultiP,
  }) {
    return OmniAudioTrack(
      bvid: bvid,
      aid: aid ?? this.aid,
      cid: cid ?? this.cid,
      title: title ?? this.title,
      partTitle: partTitle ?? this.partTitle,
      authorName: authorName ?? this.authorName,
      authorMid: authorMid ?? this.authorMid,
      authorFace: authorFace ?? this.authorFace,
      coverUrl: coverUrl ?? this.coverUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      partIndex: partIndex ?? this.partIndex,
      partTotal: partTotal ?? this.partTotal,
      fromMultiP: fromMultiP ?? this.fromMultiP,
    );
  }
}

/// Payload passed when seamlessly handing off playback from [PlayerPage] to
/// [OmniAudioHubController] at the exact current position.
class OmniAudioHandoffPayload {
  final OmniVideoItem item;
  final OmniVideoDetail? detail;
  final int cid;
  final Duration position;
  final List<OmniVideoItem> playlist;
  final List<SubtitleCue> subtitleCues;

  const OmniAudioHandoffPayload({
    required this.item,
    this.detail,
    required this.cid,
    required this.position,
    this.playlist = const <OmniVideoItem>[],
    this.subtitleCues = const <SubtitleCue>[],
  });
}

/// Global background audio hub powering Phase 5「听视频」mode, the bottom-right
/// Liquid Glass mini-player island, playlist/multi-P queue management, and
/// seamless Video <-> Audio position handoff.
class OmniAudioHubController extends ChangeNotifier {
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final Random _random = Random();

  OmniPlayerController? _player;
  StreamSubscription<VideoState>? _stateSub;

  late final ShutdownTimerService _sleepTimer;
  late final OmniSmtcBridge _smtcBridge;

  final List<OmniAudioTrack> _queue = <OmniAudioTrack>[];
  int _currentIndex = -1;
  OmniVideoDetail? _currentDetail;
  OmniVideoRelation _relation = const OmniVideoRelation();
  OmniPlayUrlData? _currentPlayUrlData;

  OmniAudioQuality _selectedQuality = OmniAudioQuality.hires;
  String _activeQualityLabel = OmniAudioQuality.hires.label;
  OmniPlayMode _playMode = OmniPlayMode.sequential;
  static const List<double> speedSteps = <double>[0.75, 1.0, 1.25, 1.5, 2.0];
  double _speed = 1.0;
  double _volume = 0.85;
  bool _isMuted = false;
  bool _isLoading = false;
  String? _error;
  bool _isVinylMode = false;

  List<SubtitleCue> _subtitleCues = const <SubtitleCue>[];
  bool _loadingSubtitles = false;

  int _loadToken = 0;
  int _handledCompletionForToken = -1;
  bool? _lastSmtcPlaying;
  VideoState? _lastNotifiedState;
  bool _disposed = false;

  OmniAudioHubController({
    required this.apiService,
    required this.appController,
    required this.eventBus,
    this.playerControllerFactory,
    bool? enableSmtc,
  }) {
    _selectedQuality = appController.preferredAudioQuality;
    _activeQualityLabel = _selectedQuality.label;
    _playMode = appController.playMode;
    _sleepTimer = ShutdownTimerService(
      onTriggered: (_) {
        if (_disposed) return;
        unawaited(pause());
      },
    )..addListener(_safeNotify);
    _smtcBridge = OmniSmtcBridge(
      enabled: enableSmtc,
      onPlay: () => unawaited(play()),
      onPause: () => unawaited(pause()),
      onStop: () => unawaited(pause()),
      onNext: () => unawaited(next()),
      onPrevious: () => unawaited(previous()),
    );
  }

  List<OmniAudioTrack> get queue => List<OmniAudioTrack>.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  OmniAudioTrack? get currentTrack =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
          ? _queue[_currentIndex]
          : null;
  bool get hasTrack => currentTrack != null;
  OmniVideoDetail? get currentDetail => _currentDetail;
  OmniVideoRelation get relation => _relation;
  OmniAudioQuality get selectedQuality => _selectedQuality;
  String get activeQualityLabel => _activeQualityLabel;
  OmniPlayMode get playMode => _playMode;
  double get speed => _speed;
  double get volume => _volume;
  bool get isMuted => _isMuted;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isVinylMode => _isVinylMode;
  List<SubtitleCue> get subtitleCues =>
      List<SubtitleCue>.unmodifiable(_subtitleCues);
  bool get loadingSubtitles => _loadingSubtitles;
  ShutdownTimerService get sleepTimer => _sleepTimer;

  VideoState get currentState => _player?.currentState ?? VideoState.empty;
  Duration get currentPosition => currentState.position;
  Duration get currentDuration => currentState.duration;
  bool get isPlaying => currentState.isPlaying;

  Stream<VideoState> get videoStateStream =>
      _player?.videoStateStream ?? const Stream<VideoState>.empty();

  Stream<Duration> get positionStream =>
      _player?.positionStream ?? const Stream<Duration>.empty();

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  OmniPlayerController _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = playerControllerFactory?.call(eventBus) ??
        MediaKitPlayerController(
          eventBus: eventBus,
          hwdecMode: appController.hwdecMode,
        );
    _player = created;
    _stateSub = created.videoStateStream.listen(_onVideoState);
    return created;
  }

  bool _hasStructuralVideoStateChange(VideoState next) {
    final prev = _lastNotifiedState;
    if (prev == null) return true;
    return prev.isPlaying != next.isPlaying ||
        prev.isBuffering != next.isBuffering ||
        prev.isCompleted != next.isCompleted ||
        prev.hasVideo != next.hasVideo ||
        prev.duration != next.duration ||
        prev.volume != next.volume ||
        prev.isMuted != next.isMuted ||
        prev.playbackSpeed != next.playbackSpeed ||
        prev.bvid != next.bvid ||
        prev.cid != next.cid ||
        prev.title != next.title;
  }

  /// Re-attaches Windows SMTC media key handling after a foreground PlayerPage
  /// closes while an audio track remains loaded in the hub.
  void reattachSmtc() {
    if (_disposed) return;
    final track = currentTrack;
    if (track == null) return;
    _smtcBridge.reattach();
    unawaited(
      _smtcBridge.updateMetadata(
        title: track.displayTitle,
        artist: track.authorName,
        thumbnailUrl: track.coverUrl,
        canNext: _queue.length > 1,
        canPrev: _queue.length > 1,
      ),
    );
    unawaited(_smtcBridge.updatePlaybackStatus(isPlaying: isPlaying));
  }

  void _onVideoState(VideoState state) {
    if (_disposed) return;
    if (_lastSmtcPlaying != state.isPlaying) {
      _lastSmtcPlaying = state.isPlaying;
      unawaited(_smtcBridge.updatePlaybackStatus(isPlaying: state.isPlaying));
    }
    if (_hasStructuralVideoStateChange(state)) {
      _lastNotifiedState = state;
      _safeNotify();
    }

    final track = currentTrack;
    if (track == null || _isLoading) return;
    final dur = state.duration;
    final reachedEnd = state.isCompleted ||
        (dur.inSeconds > 2 &&
            !state.isPlaying &&
            state.position >= dur - const Duration(milliseconds: 450));
    if (reachedEnd && _handledCompletionForToken != _loadToken) {
      _handledCompletionForToken = _loadToken;
      if (_sleepTimer.notifyEpisodeCompleted()) {
        return;
      }
      unawaited(_handleTrackCompleted());
    }
  }

  Future<void> _handleTrackCompleted() async {
    if (_disposed || _queue.isEmpty) return;
    if (_playMode == OmniPlayMode.singleLoop) {
      await seekTo(Duration.zero);
      await play();
      return;
    }
    await next(fromAutoComplete: true);
  }

  void toggleVinylMode() {
    _isVinylMode = !_isVinylMode;
    _safeNotify();
  }

  /// Plays [item] in background audio mode, optionally splitting multi-P pages
  /// or seeding from [queue].
  Future<void> playVideoItem(
    OmniVideoItem item, {
    Duration startPosition = Duration.zero,
    bool splitMultiP = true,
    List<OmniVideoItem> queue = const <OmniVideoItem>[],
  }) async {
    if (_disposed || item.bvid.isEmpty) return;
    if (queue.isNotEmpty) {
      _queue
        ..clear()
        ..addAll(queue.map(OmniAudioTrack.fromVideoItem));
      final idx = _queue.indexWhere((t) => t.bvid == item.bvid);
      _currentIndex = idx >= 0 ? idx : 0;
      await _openTrackAt(
        _currentIndex,
        startPosition: startPosition,
        allowMultiPSplit: false,
      );
      return;
    }

    _queue
      ..clear()
      ..add(OmniAudioTrack.fromVideoItem(item));
    _currentIndex = 0;
    await _openTrackAt(
      0,
      startPosition: startPosition,
      allowMultiPSplit: splitMultiP,
    );
  }

  /// Seamless handoff from [PlayerPage] preserving current position, playlist,
  /// and already-loaded CC subtitles.
  Future<void> playFromHandoff(OmniAudioHandoffPayload payload) async {
    if (_disposed || payload.item.bvid.isEmpty) return;
    final detail = payload.detail;
    final targetCid = payload.cid > 0
        ? payload.cid
        : (detail?.cid ?? payload.item.cid);

    if (detail != null && detail.pages.length > 1) {
      _queue
        ..clear()
        ..addAll(_buildMultiPTracks(payload.item, detail));
      final idx = _queue.indexWhere((t) => t.cid == targetCid);
      _currentIndex = idx >= 0 ? idx : 0;
    } else if (payload.playlist.isNotEmpty) {
      _queue
        ..clear()
        ..addAll(payload.playlist.map(OmniAudioTrack.fromVideoItem));
      final idx = _queue.indexWhere((t) => t.bvid == payload.item.bvid);
      if (idx >= 0) {
        _currentIndex = idx;
      } else {
        _queue.insert(0, OmniAudioTrack.fromVideoItem(payload.item));
        _currentIndex = 0;
      }
    } else {
      _queue
        ..clear()
        ..add(
          OmniAudioTrack.fromVideoItem(payload.item).copyWith(
            cid: targetCid,
            aid: detail?.aid ?? payload.item.aid,
            title: detail?.title ?? payload.item.title,
            authorName: detail?.authorName ?? payload.item.authorName,
            authorMid: detail?.authorMid ?? payload.item.authorMid,
            authorFace: detail?.authorFace ?? payload.item.authorFace,
            coverUrl: (detail?.coverUrl.isNotEmpty ?? false)
                ? detail!.coverUrl
                : payload.item.coverUrl,
          ),
        );
      _currentIndex = 0;
    }

    _currentDetail = detail;
    _subtitleCues = payload.subtitleCues;
    await _openTrackAt(
      _currentIndex,
      startPosition: payload.position,
      allowMultiPSplit: false,
      prefetchedDetail: detail,
      preserveSubtitles: payload.subtitleCues.isNotEmpty,
    );
  }

  List<OmniAudioTrack> _buildMultiPTracks(
    OmniVideoItem baseItem,
    OmniVideoDetail detail,
  ) {
    final total = detail.pages.length;
    return <OmniAudioTrack>[
      for (var i = 0; i < total; i++)
        OmniAudioTrack(
          bvid: detail.bvid.isNotEmpty ? detail.bvid : baseItem.bvid,
          aid: detail.aid > 0 ? detail.aid : baseItem.aid,
          cid: detail.pages[i].cid,
          title: detail.title.isNotEmpty ? detail.title : baseItem.title,
          partTitle: detail.pages[i].partTitle,
          authorName: detail.authorName.isNotEmpty
              ? detail.authorName
              : baseItem.authorName,
          authorMid: detail.authorMid > 0
              ? detail.authorMid
              : baseItem.authorMid,
          authorFace: detail.authorFace.isNotEmpty
              ? detail.authorFace
              : baseItem.authorFace,
          coverUrl: detail.coverUrl.isNotEmpty
              ? detail.coverUrl
              : baseItem.coverUrl,
          durationSeconds: detail.pages[i].durationSeconds > 0
              ? detail.pages[i].durationSeconds
              : baseItem.durationSeconds,
          partIndex: i + 1,
          partTotal: total,
          fromMultiP: true,
        ),
    ];
  }

  Future<void> playTrackAt(int index) async {
    if (_disposed || index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    await _openTrackAt(index, allowMultiPSplit: false);
  }

  Future<void> _openTrackAt(
    int index, {
    Duration startPosition = Duration.zero,
    bool allowMultiPSplit = false,
    OmniVideoDetail? prefetchedDetail,
    bool preserveSubtitles = false,
  }) async {
    if (_disposed || index < 0 || index >= _queue.length) return;
    final token = ++_loadToken;
    var track = _queue[index];

    _isLoading = true;
    _error = null;
    _currentPlayUrlData = null;
    _relation = const OmniVideoRelation();
    if (!preserveSubtitles) {
      _subtitleCues = const <SubtitleCue>[];
    }
    _safeNotify();

    OmniVideoDetail? detail = prefetchedDetail;
    ApiResult<OmniPlayUrlData>? prePlayRes;

    if (detail == null) {
      if (track.cid > 0) {
        final both = await Future.wait<Object>(<Future<Object>>[
          apiService.fetchVideoDetail(track.bvid),
          apiService.fetchPlayUrl(
            bvid: track.bvid,
            cid: track.cid,
            qn: appController.defaultQualityQn,
          ),
        ]);
        if (_disposed || token != _loadToken) return;
        final detailRes = both[0] as ApiResult<OmniVideoDetail>;
        if (detailRes is ApiSuccess<OmniVideoDetail>) {
          detail = detailRes.data;
        }
        prePlayRes = both[1] as ApiResult<OmniPlayUrlData>;
      } else {
        final detailRes = await apiService.fetchVideoDetail(track.bvid);
        if (_disposed || token != _loadToken) return;
        if (detailRes is ApiSuccess<OmniVideoDetail>) {
          detail = detailRes.data;
        }
      }
    }

    if (allowMultiPSplit && detail != null && detail.pages.length > 1) {
      final split = _buildMultiPTracks(track.toVideoItem(), detail);
      final targetCid = track.cid > 0 ? track.cid : detail.cid;
      final matchedIdx = split.indexWhere((t) => t.cid == targetCid);
      _queue
        ..clear()
        ..addAll(split);
      _currentIndex = matchedIdx >= 0 ? matchedIdx : 0;
      track = _queue[_currentIndex];
    } else if (detail != null) {
      track = track.copyWith(
        aid: detail.aid > 0 ? detail.aid : track.aid,
        cid: track.cid > 0 ? track.cid : detail.cid,
        title: detail.title.isNotEmpty ? detail.title : track.title,
        authorName: detail.authorName.isNotEmpty
            ? detail.authorName
            : track.authorName,
        authorMid: detail.authorMid > 0 ? detail.authorMid : track.authorMid,
        authorFace: detail.authorFace.isNotEmpty
            ? detail.authorFace
            : track.authorFace,
        coverUrl: detail.coverUrl.isNotEmpty ? detail.coverUrl : track.coverUrl,
        durationSeconds: track.durationSeconds > 0
            ? track.durationSeconds
            : (detail.pages.firstOrNull?.durationSeconds ?? 0),
      );
      _queue[_currentIndex] = track;
    }

    _currentDetail = detail;
    final resolvedCid = track.cid > 0 ? track.cid : (detail?.cid ?? 0);
    if (resolvedCid <= 0) {
      _isLoading = false;
      _error = '无法解析音频 CID';
      _safeNotify();
      return;
    }

    final playRes = (prePlayRes != null && resolvedCid == track.cid)
        ? prePlayRes
        : await apiService.fetchPlayUrl(
            bvid: track.bvid,
            cid: resolvedCid,
            qn: appController.defaultQualityQn,
          );
    if (_disposed || token != _loadToken) return;

    if (playRes is! ApiSuccess<OmniPlayUrlData>) {
      _isLoading = false;
      _error = playRes is ApiFailure<OmniPlayUrlData>
          ? playRes.message
          : '无法获取音频流';
      _safeNotify();
      return;
    }

    _currentPlayUrlData = playRes.data;
    final opened = await _openFromPlayUrlData(
      token: token,
      track: track,
      cid: resolvedCid,
      playData: playRes.data,
      seekPos: startPosition,
    );
    if (!opened || _disposed || token != _loadToken) return;

    _isLoading = false;
    _safeNotify();

    _smtcBridge.reattach();
    unawaited(
      _smtcBridge.updateMetadata(
        title: track.displayTitle,
        artist: track.authorName,
        thumbnailUrl: track.coverUrl,
        canNext: _queue.length > 1,
        canPrev: _queue.length > 1,
      ),
    );
    unawaited(_smtcBridge.updatePlaybackStatus(isPlaying: true));

    if (!preserveSubtitles) {
      unawaited(_loadSubtitles(track.bvid, resolvedCid, token));
    }
    if (appController.isLoggedIn) {
      unawaited(_loadRelation(track.bvid, token));
    }
  }

  Future<bool> _openFromPlayUrlData({
    required int token,
    required OmniAudioTrack track,
    required int cid,
    required OmniPlayUrlData playData,
    required Duration seekPos,
  }) async {
    final audioStream = playData.pickAudioStream(preferred: _selectedQuality);
    String rawUrl = audioStream?.baseUrl ?? '';
    List<String> backups = audioStream?.backupUrls ?? const <String>[];
    String qualityLabel;

    if (rawUrl.isNotEmpty && audioStream != null) {
      qualityLabel = OmniAudioQuality.labelForStreamId(audioStream.id);
    } else {
      final fallbackVideo = playData.pickVideoStream(
        appController.defaultQualityQn,
        preferredCodec: appController.preferredCodec,
      );
      rawUrl = fallbackVideo?.baseUrl ?? playData.durlFallbackUrl;
      backups = fallbackVideo?.backupUrls ?? const <String>[];
      qualityLabel = '视频伴音';
    }

    if (rawUrl.isEmpty) {
      _isLoading = false;
      _error = '当前视频暂无可播放音频流';
      _safeNotify();
      return false;
    }

    final bestUrl = await apiService.selectOptimalCdnUrl(
      baseUrl: rawUrl,
      backupUrls: backups,
    );
    if (_disposed || token != _loadToken) return false;

    _activeQualityLabel = qualityLabel;
    final player = _ensurePlayer();
    await player.openStream(
      videoUrl: bestUrl,
      audioUrl: null,
      bvid: track.bvid,
      cid: cid,
      duration: Duration(seconds: track.durationSeconds),
      title: track.displayTitle,
      qualityLabel: qualityLabel,
    );
    if (_disposed || token != _loadToken) return false;

    await player.setVolume(_isMuted ? 0.0 : _volume);
    if ((_speed - 1.0).abs() > 0.01) {
      await player.setSpeed(_speed);
    }
    if (seekPos > Duration.zero) {
      await player.seekTo(seekPos);
    }
    return true;
  }

  Future<void> _loadSubtitles(String bvid, int cid, int token) async {
    if (apiService is! BiliPlayerPlusApi) return;
    _loadingSubtitles = true;
    _safeNotify();
    try {
      final plus = apiService as BiliPlayerPlusApi;
      final infoRes = await plus.fetchPlayerInfo(bvid: bvid, cid: cid);
      if (_disposed || token != _loadToken) return;
      if (infoRes is ApiSuccess<OmniPlayerInfoData> &&
          infoRes.data.subtitles.isNotEmpty) {
        final track = infoRes.data.subtitles.firstWhere(
          (t) => t.lan.contains('zh'),
          orElse: () => infoRes.data.subtitles.first,
        );
        final cuesRes = await plus.fetchSubtitleCues(track.subtitleUrl);
        if (_disposed || token != _loadToken) return;
        if (cuesRes is ApiSuccess<List<SubtitleCue>>) {
          _subtitleCues = cuesRes.data;
        }
      }
    } finally {
      if (!_disposed && token == _loadToken) {
        _loadingSubtitles = false;
        _safeNotify();
      }
    }
  }

  Future<void> _loadRelation(String bvid, int token) async {
    final res = await apiService.fetchVideoRelation(bvid);
    if (_disposed || token != _loadToken) return;
    if (res is ApiSuccess<OmniVideoRelation>) {
      _relation = res.data;
      _safeNotify();
    }
  }

  /// Switches audio quality tier and seamlessly re-opens the current stream at
  /// its current playback position.
  Future<void> switchQuality(OmniAudioQuality quality) async {
    _selectedQuality = quality;
    unawaited(appController.setPreferredAudioQuality(quality));
    final track = currentTrack;
    final playData = _currentPlayUrlData;
    if (track == null || playData == null) {
      _activeQualityLabel = quality.label;
      _safeNotify();
      return;
    }
    final pos = currentPosition;
    final token = ++_loadToken;
    _isLoading = true;
    _safeNotify();
    final opened = await _openFromPlayUrlData(
      token: token,
      track: track,
      cid: track.cid > 0 ? track.cid : (_currentDetail?.cid ?? 0),
      playData: playData,
      seekPos: pos,
    );
    if (opened && !_disposed && token == _loadToken) {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> next({bool fromAutoComplete = false}) async {
    if (_queue.isEmpty) return;
    if (_queue.length == 1) {
      if (_playMode == OmniPlayMode.listLoop || !fromAutoComplete) {
        await seekTo(Duration.zero);
        await play();
      }
      return;
    }
    int nextIdx;
    if (_playMode == OmniPlayMode.shuffle) {
      nextIdx = _random.nextInt(_queue.length);
      if (nextIdx == _currentIndex) {
        nextIdx = (_currentIndex + 1) % _queue.length;
      }
    } else if (_playMode == OmniPlayMode.reverse) {
      if (_currentIndex > 0) {
        nextIdx = _currentIndex - 1;
      } else if (_playMode == OmniPlayMode.listLoop || !fromAutoComplete) {
        nextIdx = _queue.length - 1;
      } else {
        return;
      }
    } else {
      if (_currentIndex + 1 < _queue.length) {
        nextIdx = _currentIndex + 1;
      } else if (_playMode == OmniPlayMode.listLoop || !fromAutoComplete) {
        nextIdx = 0;
      } else {
        return;
      }
    }
    await playTrackAt(nextIdx);
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_queue.length == 1) {
      await seekTo(Duration.zero);
      return;
    }
    final prevIdx = _currentIndex > 0 ? _currentIndex - 1 : _queue.length - 1;
    await playTrackAt(prevIdx);
  }

  Future<void> togglePlayPause() async {
    final player = _player;
    if (player == null) return;
    if (player.currentState.isPlaying) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  Future<void> play() async {
    await _player?.play();
  }

  Future<void> pause() async {
    await _player?.pause();
  }

  Future<void> seekTo(Duration position) async {
    await _player?.seekTo(position);
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    if (_volume > 0.001 && _isMuted) {
      _isMuted = false;
    }
    await _player?.setVolume(_isMuted ? 0.0 : _volume);
    _safeNotify();
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    await _player?.setVolume(_isMuted ? 0.0 : _volume);
    _safeNotify();
  }

  Future<void> setSpeed(double value) async {
    _speed = value.clamp(0.5, 2.0);
    await _player?.setSpeed(_speed);
    _safeNotify();
  }

  Future<void> cycleSpeed() async {
    final idx = speedSteps.indexWhere((s) => (s - _speed).abs() < 0.01);
    final next = speedSteps[(idx + 1) % speedSteps.length];
    await setSpeed(next);
  }

  /// Appends [item] to the audio queue (deduplicated by `bvid`), starting
  /// playback immediately if the queue is currently empty.
  void enqueueVideoItem(OmniVideoItem item) {
    if (_disposed || item.bvid.isEmpty) return;
    if (!hasTrack) {
      unawaited(playVideoItem(item, splitMultiP: false));
      return;
    }
    if (_queue.any((t) => t.bvid == item.bvid)) return;
    _queue.add(OmniAudioTrack.fromVideoItem(item));
    _safeNotify();
  }

  void cyclePlayMode() {
    final values = OmniPlayMode.values;
    _playMode = values[(_playMode.index + 1) % values.length];
    unawaited(appController.setPlayMode(_playMode));
    _safeNotify();
  }

  /// Reorders an item in the playback queue while keeping [_currentIndex]
  /// pointing to the actively playing track.
  void reorderQueue(int oldIndex, int newIndex, {bool adjustIndex = true}) {
    if (_disposed ||
        oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex > _queue.length) {
      return;
    }
    var targetIndex = newIndex;
    if (adjustIndex && oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    if (targetIndex < 0 || targetIndex >= _queue.length) return;
    if (oldIndex == targetIndex) return;
    final moved = _queue.removeAt(oldIndex);
    _queue.insert(targetIndex, moved);
    if (_currentIndex == oldIndex) {
      _currentIndex = targetIndex;
    } else if (oldIndex < _currentIndex && targetIndex >= _currentIndex) {
      _currentIndex -= 1;
    } else if (oldIndex > _currentIndex && targetIndex <= _currentIndex) {
      _currentIndex += 1;
    }
    _safeNotify();
  }

  /// Stops playback and clears all queued tracks and subtitle cues.
  Future<void> clearQueue() => stopAndClear();

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    if (_queue.length == 1) {
      unawaited(stopAndClear());
      return;
    }
    final removingCurrent = index == _currentIndex;
    _queue.removeAt(index);
    if (index < _currentIndex) {
      _currentIndex--;
    } else if (removingCurrent) {
      _currentIndex = _currentIndex.clamp(0, _queue.length - 1);
      unawaited(_openTrackAt(_currentIndex));
    }
    _safeNotify();
  }

  Future<void> stopAndClear() async {
    _loadToken++;
    _sleepTimer.cancel();
    await _player?.pause();
    _queue.clear();
    _currentIndex = -1;
    _currentDetail = null;
    _currentPlayUrlData = null;
    _subtitleCues = const <SubtitleCue>[];
    _error = null;
    _isLoading = false;
    unawaited(_smtcBridge.clear());
    _safeNotify();
  }

  Future<void> toggleLike() async {
    final track = currentTrack;
    if (track == null || !appController.isLoggedIn) return;
    final nextLike = !_relation.liked;
    _relation = _relation.copyWith(liked: nextLike);
    _safeNotify();
    final res = await apiService.likeVideo(bvid: track.bvid, like: nextLike);
    if (!_disposed && res is ApiFailure<bool>) {
      _relation = _relation.copyWith(liked: !nextLike);
      _safeNotify();
    }
  }

  Future<void> toggleFavorite() async {
    final track = currentTrack;
    if (track == null || !appController.isLoggedIn) return;
    final aid = _currentDetail?.aid ?? track.aid;
    if (aid <= 0) return;
    final foldersRes =
        await apiService.fetchFavFolders(appController.currentUser.mid);
    if (_disposed ||
        foldersRes is! ApiSuccess<List<OmniFavFolder>> ||
        foldersRes.data.isEmpty) {
      return;
    }
    final defaultId = foldersRes.data.first.id;
    final nextFav = !_relation.favorited;
    final res = await apiService.dealFavVideo(
      aid: aid,
      addMediaIds: nextFav ? <int>[defaultId] : const <int>[],
      delMediaIds: nextFav ? const <int>[] : <int>[defaultId],
    );
    if (!_disposed && res is ApiSuccess<bool>) {
      _relation = _relation.copyWith(favorited: nextFav);
      _safeNotify();
    }
  }

  Future<bool> loadRecommendPlaylist() async {
    final res = await apiService.fetchRecommend(freshIdx: 1);
    if (_disposed || res is! ApiSuccess<List<OmniVideoItem>>) return false;
    final list = res.data.where((v) => v.bvid.isNotEmpty).toList();
    if (list.isEmpty) return false;
    await playVideoItem(list.first, queue: list, splitMultiP: false);
    return true;
  }

  Future<bool> loadWatchLaterPlaylist() async {
    if (!appController.isLoggedIn) return false;
    final res = await apiService.fetchWatchLater();
    if (_disposed || res is! ApiSuccess<List<OmniVideoItem>>) return false;
    final list = res.data.where((v) => v.bvid.isNotEmpty).toList();
    if (list.isEmpty) return false;
    await playVideoItem(list.first, queue: list, splitMultiP: false);
    return true;
  }

  Future<bool> loadFavFolderPlaylist(int mediaId) async {
    if (!appController.isLoggedIn || mediaId <= 0) return false;
    final res = await apiService.fetchFavResources(mediaId: mediaId);
    if (_disposed || res is! ApiSuccess<List<OmniVideoItem>>) return false;
    final list = res.data.where((v) => v.bvid.isNotEmpty).toList();
    if (list.isEmpty) return false;
    await playVideoItem(list.first, queue: list, splitMultiP: false);
    return true;
  }

  Future<bool> splitCurrentVideoPages() async {
    final detail = _currentDetail;
    final track = currentTrack;
    if (detail == null || track == null || detail.pages.length <= 1) {
      return false;
    }
    final split = _buildMultiPTracks(track.toVideoItem(), detail);
    final idx = split.indexWhere((t) => t.cid == track.cid);
    _queue
      ..clear()
      ..addAll(split);
    _currentIndex = idx >= 0 ? idx : 0;
    _safeNotify();
    return true;
  }

  /// Binary-searches the active subtitle cue index for [position].
  int findActiveSubtitleIndex(Duration position) {
    if (_subtitleCues.isEmpty) return -1;
    final secs = position.inMilliseconds / 1000.0;
    var low = 0;
    var high = _subtitleCues.length - 1;
    var candidate = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final cue = _subtitleCues[mid];
      if (secs >= cue.fromSeconds) {
        if (secs <= cue.toSeconds + 0.25) {
          return mid;
        }
        candidate = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    if (candidate >= 0 && secs <= _subtitleCues[candidate].toSeconds + 0.5) {
      return candidate;
    }
    return -1;
  }

  @override
  void dispose() {
    _disposed = true;
    _loadToken++;
    _stateSub?.cancel();
    _sleepTimer.removeListener(_safeNotify);
    _sleepTimer.dispose();
    unawaited(_smtcBridge.clear());
    _smtcBridge.dispose();
    final player = _player;
    _player = null;
    if (player != null) {
      unawaited(player.dispose());
    }
    super.dispose();
  }
}
