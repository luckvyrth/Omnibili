import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;

import '../bus/omni_event_bus.dart';
import '../network/bili_endpoints.dart';
import 'omni_player_controller.dart';

/// Production `media_kit` (`libmpv`) player controller configured with Windows
/// D3D11VA hardware decoding and a strict 64MiB demuxer buffer cap.
class MediaKitPlayerController
    implements OmniPlayerController, OmniScreenshotCapable {
  final OmniEventBus eventBus;
  final String hwdecMode;
  final Player player;
  late final VideoController videoController;

  final StreamController<VideoState> _stateController =
      StreamController<VideoState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  VideoState _state = VideoState.empty;
  double _lastNonZeroVolume = 1.0;
  DateTime _lastPositionEventAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastBufferEmitAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void>? _nativeConfigFuture;
  bool _disposed = false;

  MediaKitPlayerController({
    required this.eventBus,
    this.hwdecMode = 'auto-safe',
  })  : player = Player(
          configuration: const PlayerConfiguration(
            bufferSize: 64 * 1024 * 1024,
            logLevel: MPVLogLevel.warn,
          ),
        ) {
    videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: hwdecMode != 'no',
      ),
    );
    _attachStreams();
    _nativeConfigFuture = _configureNativeMpv();
  }

  Future<void> _configureNativeMpv() async {
    if (_disposed) return;
    final platform = player.platform;
    if (platform is NativePlayer) {
      final props = <String, String>{
        'demuxer-max-bytes': '67108864',
        'demuxer-max-back-bytes': '16777216',
        'demuxer-readahead-secs': '12',
        'cache': 'yes',
        'cache-pause-initial': 'no',
        'cache-secs': '12',
        'demuxer-lavf-probesize': '1048576',
        'demuxer-lavf-analyzeduration': '1.0',
        'video-sync': 'audio',
        'hr-seek': 'yes',
        'network-timeout': '10',
        'stream-lavf-o':
            'reconnect=1,reconnect_streamed=1,reconnect_delay_max=2,multiple_requests=1',
        'hwdec': hwdecMode,
        'user-agent': BiliEndpoints.pcUserAgent,
        'referrer': BiliEndpoints.biliReferer,
      };
      await Future.wait(
        props.entries.map((entry) async {
          if (_disposed) return;
          try {
            await platform.setProperty(entry.key, entry.value);
          } catch (_) {}
        }),
      );
    }
  }

  void _attachStreams() {
    _subscriptions.addAll(<StreamSubscription<dynamic>>[
      player.stream.position.listen((pos) {
        _state = _state.copyWith(position: pos);
        if (!_disposed && !_positionController.isClosed) {
          _positionController.add(pos);
        }
        final now = DateTime.now();
        if (now.difference(_lastPositionEventAt) >=
            const Duration(milliseconds: 250)) {
          _lastPositionEventAt = now;
          eventBus.emit(
            PlaybackPositionEvent(
              position: pos,
              duration: _state.duration,
            ),
          );
        }
      }),
      player.stream.duration.listen((dur) {
        if (dur > Duration.zero && dur != _state.duration) {
          _emitState(_state.copyWith(duration: dur));
        }
      }),
      player.stream.buffer.listen((buf) {
        final prevBuf = _state.buffered;
        _state = _state.copyWith(buffered: buf);
        final now = DateTime.now();
        if ((buf - prevBuf).abs() >= const Duration(milliseconds: 500) &&
            now.difference(_lastBufferEmitAt) >=
                const Duration(milliseconds: 500)) {
          _lastBufferEmitAt = now;
          _emitState(_state);
        }
      }),
      player.stream.playing.listen((playing) {
        if (playing != _state.isPlaying) {
          _emitState(_state.copyWith(isPlaying: playing));
        }
      }),
      player.stream.buffering.listen((buffering) {
        if (buffering != _state.isBuffering) {
          _emitState(_state.copyWith(isBuffering: buffering));
        }
      }),
      player.stream.completed.listen((completed) {
        if (completed != _state.isCompleted) {
          _emitState(_state.copyWith(isCompleted: completed));
        }
      }),
      player.stream.rate.listen((rate) {
        if ((rate - _state.playbackSpeed).abs() > 0.001) {
          _emitState(_state.copyWith(playbackSpeed: rate));
        }
      }),
      player.stream.volume.listen((vol) {
        final normalized = (vol / 100.0).clamp(0.0, 1.0);
        if (normalized > 0) {
          _lastNonZeroVolume = normalized;
        }
        final muted = normalized == 0.0;
        if ((normalized - _state.volume).abs() > 0.005 ||
            muted != _state.isMuted) {
          _emitState(
            _state.copyWith(
              volume: normalized,
              isMuted: muted,
            ),
          );
        }
      }),
    ]);
  }

  void _emitState(VideoState next) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(_state);
    }
  }

  @override
  Future<Uint8List?> captureScreenshot() async {
    if (_disposed) return null;
    try {
      return await player.screenshot(format: 'image/png');
    } catch (_) {
      return null;
    }
  }

  @override
  VideoState get currentState => _state;

  @override
  Stream<VideoState> get videoStateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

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
    if (_disposed) return;
    await (_nativeConfigFuture ??= _configureNativeMpv());
    if (_disposed) return;

    _emitState(
      _state.copyWith(
        bvid: bvid,
        cid: cid,
        title: title,
        position: Duration.zero,
        duration: duration,
        isBuffering: true,
        isCompleted: false,
        qualityLabel: qualityLabel,
      ),
    );

    String resource = videoUrl;
    if (audioUrl != null && audioUrl.isNotEmpty) {
      final vLen = utf8.encode(videoUrl).length;
      final aLen = utf8.encode(audioUrl).length;
      resource =
          'edl://!no_chapters;%$vLen%$videoUrl;!new_stream;!no_chapters;%$aLen%$audioUrl';
    }

    await player.open(
      Media(
        resource,
        httpHeaders: const <String, String>{
          'referer': BiliEndpoints.biliReferer,
          'user-agent': BiliEndpoints.pcUserAgent,
        },
      ),
      play: true,
    );
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    _emitState(_state.copyWith(isCompleted: false));
    await player.play();
  }

  @override
  Future<void> pause() async {
    if (_disposed) return;
    await player.pause();
  }

  @override
  Future<void> togglePlayPause() async {
    if (_disposed) return;
    await player.playOrPause();
  }

  @override
  Future<void> seekTo(Duration position) async {
    if (_disposed) return;
    final maxDur = _state.duration;
    var clamped = position;
    if (clamped < Duration.zero) {
      clamped = Duration.zero;
    } else if (maxDur > Duration.zero && clamped > maxDur) {
      clamped = maxDur;
    }
    _emitState(_state.copyWith(position: clamped, isCompleted: false));
    await player.seek(clamped);
  }

  @override
  Future<void> seekBy(Duration delta) => seekTo(_state.position + delta);

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    final clamped = volume.clamp(0.0, 1.0);
    if (clamped > 0) {
      _lastNonZeroVolume = clamped;
    }
    await player.setVolume(clamped * 100.0);
  }

  @override
  Future<void> toggleMute() async {
    if (_disposed) return;
    if (_state.isMuted || _state.volume == 0.0) {
      await setVolume(_lastNonZeroVolume > 0 ? _lastNonZeroVolume : 1.0);
    } else {
      _lastNonZeroVolume = _state.volume;
      await setVolume(0.0);
    }
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_disposed) return;
    final clamped = speed.clamp(0.25, 4.0);
    await player.setRate(clamped);
  }

  @override
  Future<void> setShaders(List<String> shaderPaths) async {
    if (_disposed) return;
    final platform = player.platform;
    if (platform is NativePlayer) {
      if (shaderPaths.isEmpty) {
        await platform.command(const <String>['change-list', 'glsl-shaders', 'clr', '']);
      } else {
        final sep = Platform.isWindows ? ';' : ':';
        await platform.command(<String>[
          'change-list',
          'glsl-shaders',
          'set',
          shaderPaths.join(sep),
        ]);
      }
    }
    _emitState(_state.copyWith(activeShaders: List.unmodifiable(shaderPaths)));
  }

  @override
  Future<void> setVideoColor({
    double brightness = 0,
    double contrast = 0,
    double saturation = 0,
    double gamma = 0,
    double hue = 0,
  }) async {
    if (_disposed) return;
    final platform = player.platform;
    if (platform is NativePlayer) {
      final props = <String, String>{
        'brightness': brightness.clamp(-100, 100).round().toString(),
        'contrast': contrast.clamp(-100, 100).round().toString(),
        'saturation': saturation.clamp(-100, 100).round().toString(),
        'gamma': gamma.clamp(-100, 100).round().toString(),
        'hue': hue.clamp(-100, 100).round().toString(),
      };
      for (final entry in props.entries) {
        try {
          await platform.setProperty(entry.key, entry.value);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> setAudioFilter(String filterGraph) async {
    if (_disposed) return;
    final platform = player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('af', filterGraph);
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    await _stateController.close();
    await _positionController.close();
    try {
      await player
          .stop()
          .timeout(const Duration(milliseconds: 500), onTimeout: () {});
    } catch (_) {}
    try {
      await player
          .dispose()
          .timeout(const Duration(milliseconds: 1200), onTimeout: () {});
    } catch (_) {}
  }
}
