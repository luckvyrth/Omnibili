import 'dart:io';

import 'package:flutter/services.dart';

/// Native Win32 foreground focus & `AllowSetForegroundWindow` bridge
/// (`omnibili/window_focus`) registered in `windows/runner/flutter_window.cpp`.
abstract final class OmniWindowFocusBridge {
  static const MethodChannel _channel = MethodChannel('omnibili/window_focus');

  /// Grants foreground-window activation permission to [pid] (or any process
  /// when [pid] is null/<=0).
  static Future<void> allowSetForeground({int? pid, bool? enabled}) async {
    if (!(enabled ?? Platform.isWindows)) return;
    try {
      await _channel.invokeMethod<void>(
        'allowSetForeground',
        <String, Object?>{
          if (pid != null && pid > 0) 'pid': pid,
        },
      );
    } on MissingPluginException {
      // Safe no-op in widget tests or non-Windows hosts.
    } on PlatformException {
      // Ignore transient Win32 focus errors.
    }
  }

  /// Restores, raises, and forces foreground focus onto the current window.
  static Future<void> bringToFront({bool? enabled}) async {
    if (!(enabled ?? Platform.isWindows)) return;
    try {
      await _channel.invokeMethod<void>('bringToFront');
    } on MissingPluginException {
      // Safe no-op in widget tests or non-Windows hosts.
    } on PlatformException {
      // Ignore transient Win32 focus errors.
    }
  }
}
