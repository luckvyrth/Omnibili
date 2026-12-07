import 'dart:async';
import 'dart:io';

import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart';

import 'window_focus_bridge.dart';

/// Abstraction over window lifecycle operations for unit-testable desktop
/// close/hide/restore behavior.
abstract class DesktopWindowAdapter {
  Future<void> hide();
  Future<void> show();
  Future<void> focus();
  Future<void> setSkipTaskbar(bool skip);
  Future<void> setPreventClose(bool preventClose);
  Future<void> destroy();
}

/// Snapshot of active playback state mirrored into the system tray menu.
class TrayPlaybackStatus {
  final String title;
  final bool isPlaying;
  final bool isMuted;
  final bool hasActiveMedia;
  final bool canNext;

  const TrayPlaybackStatus({
    this.title = '',
    this.isPlaying = false,
    this.isMuted = false,
    this.hasActiveMedia = false,
    this.canNext = false,
  });

  static const TrayPlaybackStatus idle = TrayPlaybackStatus();

  @override
  bool operator ==(Object other) =>
      other is TrayPlaybackStatus &&
      other.title == title &&
      other.isPlaying == isPlaying &&
      other.isMuted == isMuted &&
      other.hasActiveMedia == hasActiveMedia &&
      other.canNext == canNext;

  @override
  int get hashCode =>
      Object.hash(title, isPlaying, isMuted, hasActiveMedia, canNext);
}

/// Optional capability for [DesktopTrayAdapter]s that support updating dynamic
/// playback status and media control labels in the tray context menu.
abstract interface class DesktopTrayMediaMenuAdapter {
  Future<void> updatePlaybackStatus(TrayPlaybackStatus status);
}

/// Abstraction over system tray operations for unit-testable tray initialization,
/// context menu setup, and teardown.
abstract class DesktopTrayAdapter {
  Future<void> initTray({
    required String iconPath,
    required String tooltip,
    required Future<void> Function(String key) onMenuItemClick,
    required Future<void> Function() onLeftClick,
  });

  Future<void> destroyTray();
}

/// Default `window_manager` implementation of [DesktopWindowAdapter].
class WindowManagerDesktopAdapter implements DesktopWindowAdapter {
  const WindowManagerDesktopAdapter();

  @override
  Future<void> hide() => windowManager.hide();

  @override
  Future<void> show() => windowManager.show();

  @override
  Future<void> focus() async {
    await windowManager.focus();
    try {
      await OmniWindowFocusBridge.bringToFront();
    } catch (_) {}
  }

  @override
  Future<void> setSkipTaskbar(bool skip) => windowManager.setSkipTaskbar(skip);

  @override
  Future<void> setPreventClose(bool preventClose) =>
      windowManager.setPreventClose(preventClose);

  @override
  Future<void> destroy() => windowManager.destroy();
}

/// Default `tray_manager` (`nativeapi`) implementation of [DesktopTrayAdapter].
class NativeTrayDesktopAdapter
    implements DesktopTrayAdapter, DesktopTrayMediaMenuAdapter {
  tray.TrayIcon? _trayIcon;
  tray.Image? _icon;
  tray.Menu? _menu;
  tray.MenuItem? _statusItem;
  tray.MenuItem? _playPauseItem;
  tray.MenuItem? _muteItem;
  tray.MenuItem? _nextItem;
  TrayPlaybackStatus? _lastStatus;
  final List<tray.MenuItem> _menuItems = <tray.MenuItem>[];
  final List<(Object, tray.ListenerId)> _listeners =
      <(Object, tray.ListenerId)>[];

  @override
  Future<void> initTray({
    required String iconPath,
    required String tooltip,
    required Future<void> Function(String key) onMenuItemClick,
    required Future<void> Function() onLeftClick,
  }) async {
    if (_trayIcon != null) return;

    final trayIcon = tray.TrayIcon.create();
    if (trayIcon == null) {
      throw StateError('Unable to create Windows system tray icon');
    }

    // Windows nativeapi loads images via GDI+ (Gdiplus::Bitmap::FromFile),
    // which handles PNG reliably while multi-frame PNG-in-ICO can fail.
    tray.Image? icon;
    if (iconPath == WindowTrayCoordinator.trayIconPath) {
      icon = tray.ImageAsset.fromAsset(WindowTrayCoordinator.trayPngIconPath);
    }
    icon ??= tray.ImageAsset.fromAsset(iconPath) ?? tray.Image.fromFile(iconPath);
    if (icon != null) {
      trayIcon.icon = icon;
      _icon = icon;
    }

    trayIcon.setTooltip(tooltip);

    final menu = tray.Menu.create();
    if (menu != null) {
      _statusItem = _addMenuItem(
        menu: menu,
        label: 'Omnibili · 空闲待命',
        key: WindowTrayCoordinator.statusHeaderKey,
        onMenuItemClick: onMenuItemClick,
        enabled: false,
      );
      _playPauseItem = _addMenuItem(
        menu: menu,
        label: '播放 / 暂停',
        key: WindowTrayCoordinator.togglePlayPauseKey,
        onMenuItemClick: onMenuItemClick,
        enabled: false,
      );
      _muteItem = _addMenuItem(
        menu: menu,
        label: '静音 / 取消静音',
        key: WindowTrayCoordinator.toggleMuteKey,
        onMenuItemClick: onMenuItemClick,
        enabled: false,
      );
      _nextItem = _addMenuItem(
        menu: menu,
        label: '下一曲 / 下一集',
        key: WindowTrayCoordinator.playNextKey,
        onMenuItemClick: onMenuItemClick,
        enabled: false,
      );
      menu.addSeparator();
      _addMenuItem(
        menu: menu,
        label: '显示 Omnibili',
        key: WindowTrayCoordinator.showWindowKey,
        onMenuItemClick: onMenuItemClick,
      );
      _addMenuItem(
        menu: menu,
        label: '隐藏到托盘',
        key: WindowTrayCoordinator.hideWindowKey,
        onMenuItemClick: onMenuItemClick,
      );
      menu.addSeparator();
      _addMenuItem(
        menu: menu,
        label: '彻底退出 Omnibili',
        key: WindowTrayCoordinator.exitAppKey,
        onMenuItemClick: onMenuItemClick,
      );
      trayIcon.setContextMenu(menu);
      _menu = menu;
    }

    final trayListenerId = trayIcon.addListener((event) {
      switch (event) {
        case tray.TrayIconClickedEvent():
          unawaited(onLeftClick());
        case tray.TrayIconRightClickedEvent():
          trayIcon.openContextMenu();
        case tray.TrayIconDoubleClickedEvent():
          unawaited(onLeftClick());
      }
    });
    _listeners.add((trayIcon, trayListenerId));

    trayIcon.setVisible(true);
    _trayIcon = trayIcon;
  }

  tray.MenuItem? _addMenuItem({
    required tray.Menu menu,
    required String label,
    required String key,
    required Future<void> Function(String key) onMenuItemClick,
    bool enabled = true,
  }) {
    final item = tray.MenuItem.createWithLabelAndType(
      label,
      tray.MenuItemType.normal,
    );
    if (item == null) return null;
    item.isEnabled = enabled;
    final id = item.addListener((event) {
      if (event is tray.MenuItemClickedEvent) {
        unawaited(onMenuItemClick(key));
      }
    });
    _listeners.add((item, id));
    _menuItems.add(item);
    menu.addItem(item);
    return item;
  }

  static String _truncateTitle(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '正在播放';
    if (clean.length <= 24) return clean;
    return '${clean.substring(0, 23)}…';
  }

  @override
  Future<void> updatePlaybackStatus(TrayPlaybackStatus status) async {
    if (_trayIcon == null || _lastStatus == status) return;
    _lastStatus = status;

    if (!status.hasActiveMedia) {
      _statusItem?.label = 'Omnibili · 空闲待命';
      _playPauseItem?.label = '播放 / 暂停';
      _playPauseItem?.isEnabled = false;
      _muteItem?.label = '静音 / 取消静音';
      _muteItem?.isEnabled = false;
      _nextItem?.isEnabled = false;
      _trayIcon?.setTooltip('Omnibili');
      return;
    }

    final prefix = status.isPlaying ? '正在播放' : '已暂停';
    final shortTitle = _truncateTitle(status.title);
    _statusItem?.label = '$prefix · $shortTitle';
    _playPauseItem?.label = status.isPlaying ? '暂停播放' : '继续播放';
    _playPauseItem?.isEnabled = true;
    _muteItem?.label = status.isMuted ? '取消静音' : '静音';
    _muteItem?.isEnabled = true;
    _nextItem?.isEnabled = status.canNext;
    _trayIcon?.setTooltip('Omnibili - $shortTitle');
  }

  @override
  Future<void> destroyTray() async {
    _statusItem = null;
    _playPauseItem = null;
    _muteItem = null;
    _nextItem = null;
    _lastStatus = null;
    for (final (target, id) in _listeners) {
      if (target is tray.TrayIcon) {
        target.removeListener(id);
      } else if (target is tray.MenuItem) {
        target.removeListener(id);
      }
    }
    _listeners.clear();

    try {
      _trayIcon?.setVisible(false);
    } catch (_) {}

    for (final item in _menuItems) {
      item.dispose();
    }
    _menuItems.clear();

    _menu?.dispose();
    _menu = null;

    _icon?.dispose();
    _icon = null;

    _trayIcon?.dispose();
    _trayIcon = null;
  }
}

/// Coordinates Windows close-button behavior: either hiding to the system tray
/// or performing bounded `libmpv` + tray + app shutdown without hanging.
class WindowTrayCoordinator {
  static const String trayIconPath = 'assets/icons/app_icon.ico';
  static const String trayPngIconPath = 'assets/icons/app_icon_light.png';
  static const String statusHeaderKey = 'media_status';
  static const String togglePlayPauseKey = 'media_toggle_play_pause';
  static const String toggleMuteKey = 'media_toggle_mute';
  static const String playNextKey = 'media_play_next';
  static const String showWindowKey = 'show_window';
  static const String hideWindowKey = 'hide_window';
  static const String exitAppKey = 'exit_app';

  final bool Function() shouldExitOnClose;
  final Future<void> Function() disposeActivePlayer;
  final Future<void> Function() onDestroyCleanup;
  final DesktopWindowAdapter windowAdapter;
  final DesktopTrayAdapter trayAdapter;
  final void Function(int code) exitProcess;

  Future<void> Function()? _onTogglePlayPause;
  Future<void> Function()? _onToggleMute;
  Future<void> Function()? _onPlayNext;
  TrayPlaybackStatus? _pendingStatus;

  bool _isClosing = false;
  bool _trayInitialized = false;
  Future<void>? _trayInitFuture;

  WindowTrayCoordinator({
    required this.shouldExitOnClose,
    required this.disposeActivePlayer,
    required this.onDestroyCleanup,
    DesktopWindowAdapter? windowAdapter,
    DesktopTrayAdapter? trayAdapter,
    void Function(int code)? exitProcess,
  })  : windowAdapter = windowAdapter ?? const WindowManagerDesktopAdapter(),
        trayAdapter = trayAdapter ?? NativeTrayDesktopAdapter(),
        exitProcess = exitProcess ?? exit;

  bool get isClosing => _isClosing;
  bool get isTrayInitialized => _trayInitialized;

  Future<void> handleWindowClose() async {
    if (_isClosing) return;
    if (!shouldExitOnClose()) {
      await hideToTray();
      return;
    }
    await forceExit();
  }

  /// Ensures the Windows system tray icon and context menu are initialized
  /// (safe to call on app startup and idempotent across concurrent calls).
  Future<void> ensureTrayInitialized() async {
    if (_isClosing || _trayInitialized) return;
    final inFlight = _trayInitFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final future = _initTrayInternal();
    _trayInitFuture = future;
    try {
      await future;
    } finally {
      if (identical(_trayInitFuture, future)) {
        _trayInitFuture = null;
      }
    }
  }

  Future<void> _initTrayInternal() async {
    try {
      await trayAdapter.initTray(
        iconPath: trayIconPath,
        tooltip: 'Omnibili',
        onMenuItemClick: handleTrayMenuClick,
        onLeftClick: restoreFromTray,
      );
      if (_isClosing) {
        try {
          await trayAdapter
              .destroyTray()
              .timeout(const Duration(milliseconds: 500), onTimeout: () {});
        } catch (_) {}
        return;
      }
      _trayInitialized = true;
      final pending = _pendingStatus;
      if (pending != null && trayAdapter is DesktopTrayMediaMenuAdapter) {
        try {
          await (trayAdapter as DesktopTrayMediaMenuAdapter)
              .updatePlaybackStatus(pending);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> hideToTray() async {
    if (_isClosing) return;
    await ensureTrayInitialized();
    try {
      await windowAdapter.setSkipTaskbar(true);
    } catch (_) {}
    try {
      await windowAdapter.hide();
    } catch (_) {}
  }

  Future<void> restoreFromTray() async {
    if (_isClosing) return;
    try {
      await windowAdapter.setSkipTaskbar(false);
    } catch (_) {}
    try {
      await windowAdapter.show();
    } catch (_) {}
    try {
      await windowAdapter.focus();
    } catch (_) {}
  }

  Future<void> handleTrayMenuClick(String key) async {
    if (key == togglePlayPauseKey) {
      await _onTogglePlayPause?.call();
    } else if (key == toggleMuteKey) {
      await _onToggleMute?.call();
    } else if (key == playNextKey) {
      await _onPlayNext?.call();
    } else if (key == showWindowKey) {
      await restoreFromTray();
    } else if (key == hideWindowKey) {
      await hideToTray();
    } else if (key == exitAppKey) {
      await forceExit();
    }
  }

  /// Binds or unbinds quick media actions invoked from the system tray menu.
  void bindMediaControls({
    Future<void> Function()? onTogglePlayPause,
    Future<void> Function()? onToggleMute,
    Future<void> Function()? onPlayNext,
  }) {
    _onTogglePlayPause = onTogglePlayPause;
    _onToggleMute = onToggleMute;
    _onPlayNext = onPlayNext;
  }

  /// Pushes the active playback state to the tray menu adapter when supported.
  Future<void> updatePlaybackStatus(TrayPlaybackStatus status) async {
    if (_isClosing) return;
    _pendingStatus = status;
    if (!_trayInitialized) return;
    final adapter = trayAdapter;
    if (adapter is DesktopTrayMediaMenuAdapter) {
      try {
        await (adapter as DesktopTrayMediaMenuAdapter)
            .updatePlaybackStatus(status);
      } catch (_) {}
    }
  }

  /// Tears down the system tray icon idempotently (safe on any exit path).
  Future<void> disposeTray() async {
    if (!_trayInitialized) return;
    _trayInitialized = false;
    try {
      await trayAdapter
          .destroyTray()
          .timeout(const Duration(milliseconds: 500), onTimeout: () {});
    } catch (_) {}
  }

  Future<void> forceExit() async {
    if (_isClosing) return;
    _isClosing = true;

    try {
      await windowAdapter.hide();
    } catch (_) {}

    await disposeTray();

    try {
      await disposeActivePlayer()
          .timeout(const Duration(milliseconds: 1500), onTimeout: () {});
    } catch (_) {}

    try {
      await onDestroyCleanup()
          .timeout(const Duration(milliseconds: 1500), onTimeout: () {});
    } catch (_) {}

    try {
      await windowAdapter.setPreventClose(false);
      await windowAdapter.destroy();
    } catch (_) {}

    exitProcess(0);
  }
}
