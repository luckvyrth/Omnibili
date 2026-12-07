import 'dart:async';

import '../models/video_detail.dart';
import '../plugin_api/danmaku_filter.dart';

/// Base class for all strongly-typed events flowing through [OmniEventBus].
abstract class OmniEvent {
  const OmniEvent();
}

/// Emitted when a video is loaded into the player.
class VideoLoadedEvent extends OmniEvent {
  final String bvid;
  final int cid;
  final int aid;
  final String title;
  final Duration duration;

  const VideoLoadedEvent({
    required this.bvid,
    required this.cid,
    this.aid = 0,
    required this.title,
    required this.duration,
  });
}

/// Emitted when raw danmaku items for the active video finish loading.
class VideoDanmakuLoadedEvent extends OmniEvent {
  final String bvid;
  final int cid;
  final List<DanmakuItem> items;

  const VideoDanmakuLoadedEvent({
    required this.bvid,
    required this.cid,
    required this.items,
  });
}

/// Emitted when UP video chapters for the active video finish loading.
class VideoChaptersLoadedEvent extends OmniEvent {
  final String bvid;
  final int cid;
  final List<OmniVideoChapter> chapters;

  const VideoChaptersLoadedEvent({
    required this.bvid,
    required this.cid,
    required this.chapters,
  });
}

/// Emitted periodically as playback position updates.
class PlaybackPositionEvent extends OmniEvent {
  final Duration position;
  final Duration duration;

  const PlaybackPositionEvent({
    required this.position,
    required this.duration,
  });
}

/// Emitted when a module is enabled or disabled via ModuleRegistry.
class ModuleStateChangedEvent extends OmniEvent {
  final String moduleId;
  final bool enabled;

  const ModuleStateChangedEvent({
    required this.moduleId,
    required this.enabled,
  });
}

/// Global strongly-typed broadcast event bus for core <-> module communication.
class OmniEventBus {
  final StreamController<OmniEvent> _controller =
      StreamController<OmniEvent>.broadcast();

  /// Broadcasts an [event] to all matching subscribers.
  void emit(OmniEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  /// Subscribes to events of type [T].
  Stream<T> on<T extends OmniEvent>() {
    return _controller.stream.where((event) => event is T).cast<T>();
  }

  /// Closes the underlying stream controller.
  Future<void> dispose() async {
    await _controller.close();
  }
}
