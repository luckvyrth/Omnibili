import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/desktop/window_focus_bridge.dart';
import '../../core/filter/content_filter_engine.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import '../pages/player_page.dart';
import '../theme/omni_theme.dart';
import '../widgets/omni_card_action_scope.dart';

/// Standalone root application for `--player-window` subprocesses.
///
/// Hosts a full [PlayerPage] (video, danmaku, info, triple/fav, comments,
/// Mini-PiP) while communicating with the main window over [PlayerWindowIpcClient].
class PlayerWindowShell extends StatefulWidget {
  final AppController appController;
  final BiliApiService apiService;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final PlayerWindowIpcClient ipcClient;
  final Future<void> Function()? onExitCleanup;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;

  const PlayerWindowShell({
    super.key,
    required this.appController,
    required this.apiService,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    required this.ipcClient,
    this.onExitCleanup,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
  });

  @override
  State<PlayerWindowShell> createState() => _PlayerWindowShellState();
}

class _PlayerWindowShellState extends State<PlayerWindowShell> {
  final PlayerWindowCommandBridge _commandBridge = PlayerWindowCommandBridge();
  late final ContentFilterEngine _contentFilter = ContentFilterEngine(
    storage: widget.appController.storage,
  );
  OmniPlayerWindowLaunchPayload? _initialPayload;
  OmniPlayerController? _playerController;
  StreamSubscription<PlayerWindowIpcMessage>? _ipcSub;

  ThemeMode? _overrideThemeMode;
  int? _overrideAccentColorValue;
  String? _overrideFontFamilyId;
  double? _overrideFontScale;

  @override
  void initState() {
    super.initState();
    unawaited(_contentFilter.init());
    _ipcSub = widget.ipcClient.incoming.listen(_onIpcMessage);
    for (final buffered in widget.ipcClient.drainBufferedIncoming()) {
      _onIpcMessage(buffered);
    }
    unawaited(widget.ipcClient.connect());
  }

  void _onIpcMessage(PlayerWindowIpcMessage msg) {
    if (!mounted) return;
    switch (msg.type) {
      case 'open':
        final payload = OmniPlayerWindowLaunchPayload.fromJson(msg.data);
        if (_initialPayload == null) {
          final ctrl = widget.playerControllerFactory != null
              ? widget.playerControllerFactory!(widget.eventBus)
              : MediaKitPlayerController(
                  eventBus: widget.eventBus,
                  hwdecMode: widget.appController.hwdecMode,
                );
          setState(() {
            _playerController = ctrl;
            _initialPayload = payload;
          });
        } else {
          _commandBridge.switchPayload(payload);
        }
        _bringToFront();
      case 'focus':
        _bringToFront();
      case 'pause':
        unawaited(_commandBridge.pause());
      case 'theme':
        setState(() {
          _overrideThemeMode = switch (msg.data['themeMode']) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          };
          _overrideAccentColorValue =
              (msg.data['accentColorValue'] as num?)?.toInt();
          _overrideFontFamilyId = msg.data['fontFamilyId']?.toString();
          _overrideFontScale = (msg.data['fontScale'] as num?)?.toDouble();
        });
      case 'close':
        unawaited(_closeSelf());
    }
  }

  Future<void> _bringToFront() async {
    if (!widget.enableNativeFullscreen) return;
    try {
      await OmniWindowFocusBridge.bringToFront();
      if (await windowManager.isMinimized()) {
        await windowManager.restore();
      }
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }

  Future<void> _closeSelf() async {
    if (widget.enableNativeFullscreen) {
      try {
        await windowManager.close();
        return;
      } catch (_) {}
    }
    await widget.onExitCleanup?.call();
    exit(0);
  }

  @override
  void dispose() {
    _ipcSub?.cancel();
    _contentFilter.dispose();
    final ctrl = _playerController;
    _playerController = null;
    if (ctrl != null) {
      unawaited(ctrl.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appController,
      builder: (context, _) {
        final themeMode = _overrideThemeMode ?? widget.appController.themeMode;
        final accent = Color(
          _overrideAccentColorValue ?? widget.appController.accentColorValue,
        );
        final fontFamily = OmniThemeTokens.resolveFontFamily(
          _overrideFontFamilyId ?? widget.appController.fontFamilyId,
        );
        final fontScale = _overrideFontScale ?? widget.appController.fontScale;

        final payload = _initialPayload;
        final playerCtrl = _playerController;

        return MaterialApp(
          title: payload != null
              ? '${payload.item.title} - Omnibili'
              : 'Omnibili Player',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const OmniDesktopScrollBehavior(),
          themeMode: themeMode,
          theme: OmniTheme.light(
            accentColor: accent,
            fontFamily: fontFamily,
            liquidGlassEnabled: widget.appController.liquidGlassEnabled,
            glassStrength: widget.appController.glassStrength,
            glassOpacity: widget.appController.glassOpacity,
            glassRefraction: widget.appController.glassRefraction,
          ),
          darkTheme: OmniTheme.dark(
            accentColor: accent,
            fontFamily: fontFamily,
            liquidGlassEnabled: widget.appController.liquidGlassEnabled,
            glassStrength: widget.appController.glassStrength,
            glassOpacity: widget.appController.glassOpacity,
            glassRefraction: widget.appController.glassRefraction,
          ),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(fontScale)),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: payload == null || playerCtrl == null
              ? const Scaffold(
                  backgroundColor: OmniThemeTokens.canvasDark,
                  body: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white70),
                        SizedBox(height: 14),
                        Text(
                          '正在载入独立播放窗口...',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : OmniCardActionScope(
                  contentFilter: _contentFilter,
                  child: PlayerPage(
                    initialItem: payload.item,
                    apiService: widget.apiService,
                    playerController: playerCtrl,
                    moduleContext: widget.moduleContext,
                    registry: widget.registry,
                    appController: widget.appController,
                    enableNativeFullscreen: widget.enableNativeFullscreen,
                    currentUserMid: payload.currentUserMid > 0
                        ? payload.currentUserMid
                        : widget.appController.currentUser.mid,
                    showEndRecommendations:
                        widget.appController.showEndRecommendations,
                    autoPlayNext: widget.appController.autoPlayNext,
                    initialPlaylist: payload.playlist,
                    initialPgcEpId: payload.initialPgcEpId,
                    pgcSkipWindow: payload.pgcSkipWindow,
                    pgcEpisodeMeta: payload.pgcEpisodeMeta,
                    initialSeekPosition: payload.initialSeekSeconds > 0
                        ? Duration(seconds: payload.initialSeekSeconds)
                        : null,
                    localVideoPath: payload.localVideoPath,
                    localDanmakuPath: payload.localDanmakuPath,
                    windowCommandBridge: _commandBridge,
                    isStandaloneWindow: true,
                    onStandaloneProgress: (bvid, cid, sec, durSec) {
                      widget.ipcClient.sendProgress(bvid, cid, sec);
                    },
                  ),
                ),
        );
      },
    );
  }
}
