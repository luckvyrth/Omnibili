import 'dart:async';
import 'dart:typed_data';

/// Immutable snapshot of the active player state exposed to modules.
class VideoState {
  final String bvid;
  final int cid;
  final String title;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final bool isPlaying;
  final bool isBuffering;
  final bool isMuted;
  final bool isCompleted;
  final double volume;
  final double playbackSpeed;
  final String qualityLabel;
  final List<String> activeShaders;

  const VideoState({
    required this.bvid,
    required this.cid,
    required this.title,
    required this.position,
    required this.duration,
    this.buffered = Duration.zero,
    required this.isPlaying,
    this.isBuffering = false,
    this.isMuted = false,
    this.isCompleted = false,
    this.volume = 1.0,
    this.playbackSpeed = 1.0,
    this.qualityLabel = '',
    required this.activeShaders,
  });

  static const VideoState empty = VideoState(
    bvid: '',
    cid: 0,
    title: '',
    position: Duration.zero,
    duration: Duration.zero,
    buffered: Duration.zero,
    isPlaying: false,
    isBuffering: false,
    isMuted: false,
    isCompleted: false,
    volume: 1.0,
    playbackSpeed: 1.0,
    qualityLabel: '',
    activeShaders: <String>[],
  );

  bool get hasVideo => bvid.isNotEmpty;

  VideoState copyWith({
    String? bvid,
    int? cid,
    String? title,
    Duration? position,
    Duration? duration,
    Duration? buffered,
    bool? isPlaying,
    bool? isBuffering,
    bool? isMuted,
    bool? isCompleted,
    double? volume,
    double? playbackSpeed,
    String? qualityLabel,
    List<String>? activeShaders,
  }) {
    return VideoState(
      bvid: bvid ?? this.bvid,
      cid: cid ?? this.cid,
      title: title ?? this.title,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffered: buffered ?? this.buffered,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      isMuted: isMuted ?? this.isMuted,
      isCompleted: isCompleted ?? this.isCompleted,
      volume: volume ?? this.volume,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      activeShaders: activeShaders ?? this.activeShaders,
    );
  }
}

/// Controlled player interface exposed to [OmniModule]s via [OmniModuleContext].
///
/// Modules interact with the player strictly through this abstraction rather
/// than accessing underlying libmpv instances directly.
abstract class OmniPlayerController {
  VideoState get currentState;
  Stream<VideoState> get videoStateStream;
  Stream<Duration> get positionStream;

  Future<void> openStream({
    required String videoUrl,
    String? audioUrl,
    required String bvid,
    required int cid,
    required String title,
    required Duration duration,
    String qualityLabel = '',
  });

  Future<void> play();
  Future<void> pause();
  Future<void> togglePlayPause();
  Future<void> seekTo(Duration position);
  Future<void> seekBy(Duration delta);
  Future<void> setVolume(double volume);
  Future<void> toggleMute();
  Future<void> setSpeed(double speed);
  Future<void> setShaders(List<String> shaderPaths);
  Future<void> setVideoColor({
    double brightness = 0,
    double contrast = 0,
    double saturation = 0,
    double gamma = 0,
    double hue = 0,
  }) async {}
  Future<void> setAudioFilter(String filterGraph) async {}
  Future<void> dispose();
}

/// Optional screenshot capability implemented by `libmpv` controllers.
abstract interface class OmniScreenshotCapable {
  Future<Uint8List?> captureScreenshot();
}

extension OmniPlayerScreenshotExt on OmniPlayerController {
  Future<Uint8List?> captureScreenshot() {
    if (this is OmniScreenshotCapable) {
      return (this as OmniScreenshotCapable).captureScreenshot();
    }
    return Future<Uint8List?>.value(null);
  }
}

/// Safe placeholder controller used in unit/widget tests without native libmpv.
class NoopPlayerController implements OmniPlayerController {
  final StreamController<VideoState> _stateController =
      StreamController<VideoState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();

  VideoState _state = VideoState.empty;
  double _lastNonZeroVolume = 1.0;
  bool _disposed = false;

  @override
  VideoState get currentState => _state;

  @override
  Stream<VideoState> get videoStateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  void _emitState(VideoState next) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(_state);
    }
  }

  @override
  Future<void> openStream({
    required String videoUrl,
    String? audioUrl,
    required String bvid,
    required int cid,
    required String title,
    required Duration duration,
    String qualityLabel = '',
  }) async {
    _emitState(
      _state.copyWith(
        bvid: bvid,
        cid: cid,
        title: title,
        position: Duration.zero,
        duration: duration,
        isPlaying: true,
        isCompleted: false,
        qualityLabel: qualityLabel,
      ),
    );
  }

  @override
  Future<void> play() async {
    _emitState(_state.copyWith(isPlaying: true, isCompleted: false));
  }

  @override
  Future<void> pause() async {
    _emitState(_state.copyWith(isPlaying: false));
  }

  /// Marks the current video as completed (used in tests and simulations).
  void markCompleted() {
    _emitState(
      _state.copyWith(
        isPlaying: false,
        isCompleted: true,
        position: _state.duration,
      ),
    );
  }

  @override
  Future<void> togglePlayPause() async {
    if (_state.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> seekTo(Duration position) async {
    final maxDur = _state.duration;
    var clamped = position;
    if (clamped < Duration.zero) {
      clamped = Duration.zero;
    } else if (maxDur > Duration.zero && clamped > maxDur) {
      clamped = maxDur;
    }

    _emitState(_state.copyWith(position: clamped, isCompleted: false));
    if (!_disposed && !_positionController.isClosed) {
      _positionController.add(clamped);
    }
  }

  @override
  Future<void> seekBy(Duration delta) => seekTo(_state.position + delta);

  @override
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    if (clamped > 0) {
      _lastNonZeroVolume = clamped;
    }
    _emitState(
      _state.copyWith(
        volume: clamped,
        isMuted: clamped == 0.0,
      ),
    );
  }

  @override
  Future<void> toggleMute() async {
    if (_state.isMuted || _state.volume == 0.0) {
      final restore = _lastNonZeroVolume > 0 ? _lastNonZeroVolume : 1.0;
      _emitState(_state.copyWith(volume: restore, isMuted: false));
    } else {
      _lastNonZeroVolume = _state.volume;
      _emitState(_state.copyWith(volume: 0.0, isMuted: true));
    }
  }

  @override
  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.25, 4.0);
    _emitState(_state.copyWith(playbackSpeed: clamped));
  }

  @override
  Future<void> setShaders(List<String> shaderPaths) async {
    _emitState(_state.copyWith(activeShaders: List.unmodifiable(shaderPaths)));
  }

  @override
  Future<void> setVideoColor({
    double brightness = 0,
    double contrast = 0,
    double saturation = 0,
    double gamma = 0,
    double hue = 0,
  }) async {}

  @override
  Future<void> setAudioFilter(String filterGraph) async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _stateController.close();
    await _positionController.close();
  }
}

/// Dynamic player proxy bound to [OmniModuleContext.playerController] so both
/// extension modules and app-level window-close cleanup can safely control or
/// terminate whichever [OmniPlayerController] is currently active.
class ProxyOmniPlayerController
    implements OmniPlayerController, OmniScreenshotCapable {
  final StreamController<VideoState> _stateController =
      StreamController<VideoState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();

  OmniPlayerController? _delegate;
  StreamSubscription<VideoState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  bool _disposed = false;

  bool get hasDelegate => _delegate != null;

  @override
  VideoState get currentState => _delegate?.currentState ?? VideoState.empty;

  @override
  Stream<VideoState> get videoStateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  /// Attaches [controller] as the active player delegate.
  void attach(OmniPlayerController controller) {
    if (_disposed || identical(_delegate, controller)) return;
    _clearSubscriptions();
    _delegate = controller;
    _stateSub = controller.videoStateStream.listen((state) {
      if (!_disposed && !_stateController.isClosed) {
        _stateController.add(state);
      }
    });
    _posSub = controller.positionStream.listen((pos) {
      if (!_disposed && !_positionController.isClosed) {
        _positionController.add(pos);
      }
    });
    if (!_stateController.isClosed) {
      _stateController.add(controller.currentState);
    }
  }

  /// Detaches [controller] if it is currently active.
  void detach(OmniPlayerController controller) {
    if (!identical(_delegate, controller)) return;
    _clearSubscriptions();
    _delegate = null;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(VideoState.empty);
    }
  }

  void _clearSubscriptions() {
    unawaited(_stateSub?.cancel());
    unawaited(_posSub?.cancel());
    _stateSub = null;
    _posSub = null;
  }

  /// Stops and disposes the currently attached player, if any.
  Future<void> disposeActive() async {
    final active = _delegate;
    if (active == null) return;
    detach(active);
    try {
      await active.dispose();
    } catch (_) {}
  }

  @override
  Future<void> openStream({
    required String videoUrl,
    String? audioUrl,
    required String bvid,
    required int cid,
    required String title,
    required Duration duration,
    String qualityLabel = '',
  }) async {
    await _delegate?.openStream(
      videoUrl: videoUrl,
      audioUrl: audioUrl,
      bvid: bvid,
      cid: cid,
      title: title,
      duration: duration,
      qualityLabel: qualityLabel,
    );
  }

  @override
  Future<void> play() async => _delegate?.play();

  @override
  Future<void> pause() async => _delegate?.pause();

  @override
  Future<void> togglePlayPause() async => _delegate?.togglePlayPause();

  @override
  Future<void> seekTo(Duration position) async => _delegate?.seekTo(position);

  @override
  Future<void> seekBy(Duration delta) async => _delegate?.seekBy(delta);

  @override
  Future<void> setVolume(double volume) async => _delegate?.setVolume(volume);

  @override
  Future<void> toggleMute() async => _delegate?.toggleMute();

  @override
  Future<void> setSpeed(double speed) async => _delegate?.setSpeed(speed);

  @override
  Future<void> setShaders(List<String> shaderPaths) async =>
      _delegate?.setShaders(shaderPaths);

  @override
  Future<void> setVideoColor({
    double brightness = 0,
    double contrast = 0,
    double saturation = 0,
    double gamma = 0,
    double hue = 0,
  }) async =>
      _delegate?.setVideoColor(
        brightness: brightness,
        contrast: contrast,
        saturation: saturation,
        gamma: gamma,
        hue: hue,
      );

  @override
  Future<void> setAudioFilter(String filterGraph) async =>
      _delegate?.setAudioFilter(filterGraph);

  @override
  Future<Uint8List?> captureScreenshot() async =>
      _delegate?.captureScreenshot();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await disposeActive();
    await _stateController.close();
    await _positionController.close();
  }
}
