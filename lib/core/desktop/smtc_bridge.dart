import 'dart:io';

import 'package:flutter/services.dart';

/// Bridge to the native Windows `SystemMediaTransportControls` (`omnibili/smtc`)
/// channel registered in `windows/runner/flutter_window.cpp`.
class OmniSmtcBridge {
  static const MethodChannel _channel = MethodChannel('omnibili/smtc');

  final bool _enabled;
  VoidCallback? onPlay;
  VoidCallback? onPause;
  VoidCallback? onNext;
  VoidCallback? onPrevious;
  VoidCallback? onStop;

  OmniSmtcBridge({
    bool? enabled,
    this.onPlay,
    this.onPause,
    this.onNext,
    this.onPrevious,
    this.onStop,
  }) : _enabled = enabled ?? Platform.isWindows {
    if (_enabled) {
      _channel.setMethodCallHandler(_handleNativeCall);
    }
  }

  /// Re-registers the native SMTC method call handler after another route
  /// (e.g. a popped `PlayerPage`) temporarily took over the channel.
  void reattach() {
    if (_enabled) {
      _channel.setMethodCallHandler(_handleNativeCall);
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'onAction') return null;
    final action = call.arguments?.toString() ?? '';
    switch (action) {
      case 'play':
        onPlay?.call();
      case 'pause':
        onPause?.call();
      case 'next':
        onNext?.call();
      case 'previous':
        onPrevious?.call();
      case 'stop':
        onStop?.call();
    }
    return null;
  }

  Future<void> updateMetadata({
    required String title,
    required String artist,
    String thumbnailUrl = '',
    bool canNext = false,
    bool canPrev = false,
  }) async {
    if (!_enabled) return;
    try {
      await _channel.invokeMethod<void>('updateMetadata', <String, Object?>{
        'title': title,
        'artist': artist,
        'thumbnailUrl': thumbnailUrl,
        'canNext': canNext,
        'canPrev': canPrev,
      });
    } on MissingPluginException {
      // Safe no-op in widget tests or non-Windows hosts.
    } on PlatformException {
      // Ignore transient OS SMTC errors.
    }
  }

  Future<void> updatePlaybackStatus({required bool isPlaying}) async {
    if (!_enabled) return;
    try {
      await _channel.invokeMethod<void>(
        'updatePlaybackStatus',
        <String, Object?>{'isPlaying': isPlaying},
      );
    } on MissingPluginException {
      // Safe no-op in widget tests.
    } on PlatformException {
      // Ignore transient OS SMTC errors.
    }
  }

  Future<void> clear() async {
    if (!_enabled) return;
    try {
      await _channel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // Safe no-op in widget tests.
    } on PlatformException {
      // Ignore transient OS SMTC errors.
    }
  }

  void dispose() {
    if (_enabled) {
      _channel.setMethodCallHandler(null);
    }
    onPlay = null;
    onPause = null;
    onNext = null;
    onPrevious = null;
    onStop = null;
  }
}
