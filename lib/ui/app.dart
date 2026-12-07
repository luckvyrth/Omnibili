import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/bus/omni_event_bus.dart';
import '../core/desktop/player_window_slot_manager.dart';
import '../core/desktop/window_tray_coordinator.dart';
import '../core/network/bili_api_service.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import 'shell/desktop_shell.dart';
import 'theme/omni_theme.dart';
import 'widgets/omni_back_detector.dart';

/// Root Material 3 desktop application for Omnibili.
class OmnibiliApp extends StatefulWidget {
  final AppController appController;
  final BiliApiService apiService;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final Future<void> Function()? onExitCleanup;
  final List<String> initialLinkArgs;
  final PlayerWindowSlotManager? playerWindowManager;
  final WindowTrayCoordinator? trayCoordinator;

  const OmnibiliApp({
    super.key,
    required this.appController,
    required this.apiService,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    this.onExitCleanup,
    this.initialLinkArgs = const <String>[],
    this.playerWindowManager,
    this.trayCoordinator,
  });

  @override
  State<OmnibiliApp> createState() => _OmnibiliAppState();
}

class _OmnibiliAppState extends State<OmnibiliApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _lifecycleListener;
  bool _cleanupDone = false;

  late ThemeMode _themeMode;
  late int _accentColorValue;
  late String _fontFamilyId;
  late double _fontScale;
  late bool _liquidGlassEnabled;
  late OmniGlassStrength _glassStrength;
  late double _glassOpacity;
  late double _glassRefraction;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onExitRequested: _handleExitRequested,
    );
    _captureThemeSnapshot();
    _rebuildThemes();
    widget.appController.addListener(_onAppControllerChanged);
  }

  void _captureThemeSnapshot() {
    final app = widget.appController;
    _themeMode = app.themeMode;
    _accentColorValue = app.accentColorValue;
    _fontFamilyId = app.fontFamilyId;
    _fontScale = app.fontScale;
    _liquidGlassEnabled = app.liquidGlassEnabled;
    _glassStrength = app.glassStrength;
    _glassOpacity = app.glassOpacity;
    _glassRefraction = app.glassRefraction;
  }

  void _rebuildThemes() {
    final accent = Color(_accentColorValue);
    final fontFamily = OmniThemeTokens.resolveFontFamily(_fontFamilyId);
    _lightTheme = OmniTheme.light(
      accentColor: accent,
      fontFamily: fontFamily,
      liquidGlassEnabled: _liquidGlassEnabled,
      glassStrength: _glassStrength,
      glassOpacity: _glassOpacity,
      glassRefraction: _glassRefraction,
    );
    _darkTheme = OmniTheme.dark(
      accentColor: accent,
      fontFamily: fontFamily,
      liquidGlassEnabled: _liquidGlassEnabled,
      glassStrength: _glassStrength,
      glassOpacity: _glassOpacity,
      glassRefraction: _glassRefraction,
    );
  }

  void _onAppControllerChanged() {
    if (!mounted) return;
    final app = widget.appController;
    final themeChanged = _accentColorValue != app.accentColorValue ||
        _fontFamilyId != app.fontFamilyId ||
        _liquidGlassEnabled != app.liquidGlassEnabled ||
        _glassStrength != app.glassStrength ||
        _glassOpacity != app.glassOpacity ||
        _glassRefraction != app.glassRefraction;
    final shellVisualChanged = themeChanged ||
        _themeMode != app.themeMode ||
        _fontScale != app.fontScale;
    if (!shellVisualChanged) return;
    setState(() {
      _captureThemeSnapshot();
      if (themeChanged) {
        _rebuildThemes();
      }
    });
  }

  Future<AppExitResponse> _handleExitRequested() async {
    if (!_cleanupDone) {
      _cleanupDone = true;
      await widget.onExitCleanup?.call();
    }
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    widget.appController.removeListener(_onAppControllerChanged);
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Omnibili',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const OmniDesktopScrollBehavior(),
      themeMode: _themeMode,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return OmniBackDetector(
          onBack: () {
            _navigatorKey.currentState?.maybePop();
          },
          child: MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(_fontScale),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      theme: _lightTheme,
      darkTheme: _darkTheme,
      home: SelectionArea(
        child: DesktopShell(
          appController: widget.appController,
          apiService: widget.apiService,
          eventBus: widget.eventBus,
          moduleContext: widget.moduleContext,
          registry: widget.registry,
          playerControllerFactory: widget.playerControllerFactory,
          enableNativeFullscreen: widget.enableNativeFullscreen,
          initialLinkArgs: widget.initialLinkArgs,
          playerWindowManager: widget.playerWindowManager,
          trayCoordinator: widget.trayCoordinator,
        ),
      ),
    );
  }
}
