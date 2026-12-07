import 'dart:async';

import 'package:flutter/foundation.dart';

/// Sleep timer presets available in the player.
enum OmniSleepTimerPreset {
  off('关闭', null),
  endOfEpisode('播完本集', null),
  minutes15('15 分钟', Duration(minutes: 15)),
  minutes30('30 分钟', Duration(minutes: 30)),
  minutes60('60 分钟', Duration(minutes: 60));

  final String label;
  final Duration? duration;

  const OmniSleepTimerPreset(this.label, this.duration);
}

/// Action executed when the sleep timer completes.
enum OmniSleepTimerAction {
  pausePlayback('暂停播放'),
  exitApp('退出应用');

  final String label;

  const OmniSleepTimerAction(this.label);
}

/// Countdown & end-of-episode sleep timer service for [PlayerPage].
class ShutdownTimerService extends ChangeNotifier {
  final void Function(OmniSleepTimerAction action)? onTriggered;

  OmniSleepTimerPreset _preset = OmniSleepTimerPreset.off;
  OmniSleepTimerAction _action = OmniSleepTimerAction.pausePlayback;
  Duration? _remaining;
  Timer? _timer;
  bool _disposed = false;

  ShutdownTimerService({this.onTriggered});

  OmniSleepTimerPreset get preset => _preset;
  OmniSleepTimerAction get action => _action;
  Duration? get remaining => _remaining;
  bool get isActive => _preset != OmniSleepTimerPreset.off;

  String get statusLabel {
    if (!isActive) return '定时关闭';
    if (_preset == OmniSleepTimerPreset.endOfEpisode) {
      return '播完本集后${_action == OmniSleepTimerAction.exitApp ? "退出" : "暂停"}';
    }
    final rem = _remaining ?? Duration.zero;
    final mins = rem.inMinutes;
    final secs = rem.inSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  void start(
    OmniSleepTimerPreset preset, {
    OmniSleepTimerAction action = OmniSleepTimerAction.pausePlayback,
    Duration? overrideDuration,
  }) {
    _timer?.cancel();
    _timer = null;

    if (preset == OmniSleepTimerPreset.off) {
      _preset = OmniSleepTimerPreset.off;
      _action = action;
      _remaining = null;
      _safeNotify();
      return;
    }

    _preset = preset;
    _action = action;

    if (preset == OmniSleepTimerPreset.endOfEpisode) {
      _remaining = null;
      _safeNotify();
      return;
    }

    final dur = overrideDuration ?? preset.duration ?? const Duration(minutes: 15);
    if (dur <= Duration.zero) {
      _triggerNow();
      return;
    }

    _remaining = dur;
    _safeNotify();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = _remaining ?? Duration.zero;
      final next = current - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        _triggerNow();
      } else {
        _remaining = next;
        _safeNotify();
      }
    });
  }

  /// Called when an episode finishes playing. Returns `true` if the sleep
  /// timer consumed the completion event (e.g. `endOfEpisode`).
  bool notifyEpisodeCompleted() {
    if (_preset != OmniSleepTimerPreset.endOfEpisode) return false;
    _triggerNow();
    return true;
  }

  void cancel() {
    start(OmniSleepTimerPreset.off, action: _action);
  }

  void _triggerNow() {
    _timer?.cancel();
    _timer = null;
    final triggeredAction = _action;
    _preset = OmniSleepTimerPreset.off;
    _remaining = null;
    _safeNotify();
    onTriggered?.call(triggeredAction);
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
