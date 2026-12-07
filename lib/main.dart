import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

import 'core/bus/omni_event_bus.dart';
import 'core/desktop/player_window_ipc.dart';
import 'core/desktop/player_window_slot_manager.dart';
import 'core/desktop/window_bounds_store.dart';
import 'core/desktop/window_focus_bridge.dart';
import 'core/desktop/window_tray_coordinator.dart';
import 'core/logging/omni_log_store.dart';
import 'core/network/bili_api_service.dart';
import 'core/network/omni_cookie_store.dart';
import 'core/network/omni_http_client.dart';
import 'core/player/omni_player_controller.dart';
import 'core/plugin_api/module_context.dart';
import 'core/state/app_controller.dart';
import 'core/storage/key_value_storage.dart';
import 'module_registry.dart';
import 'modules/builtin_modules.dart';
import 'ui/app.dart';
import 'ui/shell/player_window_shell.dart';

class _OmnibiliWindowListener with WindowListener {
  final WindowTrayCoordinator coordinator;
  final WindowBoundsStore boundsStore;
  Timer? _saveDebounce;

  _OmnibiliWindowListener({
    required this.coordinator,
    required this.boundsStore,
  });

  void _scheduleSaveBounds() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final isFull = await windowManager.isFullScreen();
        final isAlwaysOnTop = await windowManager.isAlwaysOnTop();
        // Do not overwrite normal window bounds while in fullscreen or Mini-PiP.
        if (isFull || isAlwaysOnTop) return;
        final isMax = await windowManager.isMaximized();
        final bounds = await windowManager.getBounds();
        await boundsStore.save(
          OmniWindowBounds(
            x: bounds.left,
            y: bounds.top,
            width: bounds.width,
            height: bounds.height,
            maximized: isMax,
          ),
        );
      } catch (_) {}
    });
  }

  @override
  void onWindowMoved() => _scheduleSaveBounds();

  @override
  void onWindowResized() => _scheduleSaveBounds();

  @override
  void onWindowMaximize() => _scheduleSaveBounds();

  @override
  void onWindowUnmaximize() => _scheduleSaveBounds();

  @override
  Future<void> onWindowClose() async {
    _saveDebounce?.cancel();
    await coordinator.handleWindowClose();
  }
}

class _PlayerSubWindowListener with WindowListener {
  final WindowBoundsStore boundsStore;
  final Future<void> Function() onClose;
  Timer? _saveDebounce;

  _PlayerSubWindowListener({
    required this.boundsStore,
    required this.onClose,
  });

  void _scheduleSaveBounds() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final isFull = await windowManager.isFullScreen();
        final isAlwaysOnTop = await windowManager.isAlwaysOnTop();
        if (isFull || isAlwaysOnTop) return;
        final isMax = await windowManager.isMaximized();
        final bounds = await windowManager.getBounds();
        await boundsStore.save(
          OmniWindowBounds(
            x: bounds.left,
            y: bounds.top,
            width: bounds.width,
            height: bounds.height,
            maximized: isMax,
          ),
        );
      } catch (_) {}
    });
  }

  @override
  void onWindowMoved() => _scheduleSaveBounds();

  @override
  void onWindowResized() => _scheduleSaveBounds();

  @override
  void onWindowMaximize() => _scheduleSaveBounds();

  @override
  void onWindowUnmaximize() => _scheduleSaveBounds();

  @override
  Future<void> onWindowClose() async {
    _saveDebounce?.cancel();
    await onClose();
  }
}

Future<void> _runPlayerWindowProcess(OmniPlayerWindowArgs playerArgs) async {
  MediaKit.ensureInitialized();

  final storage = FileKeyValueStorage();
  final boundsStorage = FileKeyValueStorage(
    fileName: 'omnibili_slot_${playerArgs.slot}_bounds.json',
  );
  final boundsStore = WindowBoundsStore(
    boundsStorage,
    key: 'desktop_player_window_bounds_slot_${playerArgs.slot}_v1',
  );

  final cookieStore = OmniCookieStore(storage);
  final httpClient = OmniHttpClient(cookieStore: cookieStore);
  final apiService = OmniBiliApiService(httpClient);
  final appController = AppController(
    storage: storage,
    apiService: apiService,
  );
  final ipcClient = PlayerWindowIpcClient(
    port: playerArgs.ipcPort,
    slot: playerArgs.slot,
    token: playerArgs.token,
  );

  late final OmniWindowBounds initialBounds;
  await Future.wait<void>(<Future<void>>[
    windowManager.ensureInitialized(),
    ipcClient.connect(),
    cookieStore.load(),
    appController.init(skipNetworkAuthRefresh: true),
    boundsStore
        .load(fallback: WindowBoundsStore.cascadedDefaults(playerArgs.slot))
        .then((b) => initialBounds = b),
  ]);

  final windowOptions = WindowOptions(
    size: initialBounds.size,
    minimumSize: const Size(860, 560),
    center: initialBounds.rectOrNull == null,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.setPreventClose(true);
    final rect = initialBounds.rectOrNull;
    if (rect != null) {
      await windowManager.setBounds(rect);
    }
    if (initialBounds.maximized) {
      await windowManager.maximize();
    }
    await windowManager.show();
    await windowManager.focus();
    unawaited(OmniWindowFocusBridge.bringToFront());
  });

  PaintingBinding.instance.imageCache.maximumSize = 150;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 120 * 1024 * 1024;

  final eventBus = OmniEventBus();
  final activePlayerProxy = ProxyOmniPlayerController();
  final moduleContext = OmniModuleContext(
    eventBus: eventBus,
    playerController: activePlayerProxy,
    apiService: apiService,
    externalDio: httpClient.dio,
    storage: storage,
  );
  final registry = ModuleRegistry(
    moduleContext: moduleContext,
    modules: createBuiltinModules(),
  );
  await registry.initAll();
  unawaited(httpClient.ensureBuvid());

  var cleanedUp = false;
  Future<void> cleanupAll() async {
    if (cleanedUp) return;
    cleanedUp = true;
    ipcClient.sendClosed();
    await activePlayerProxy.dispose();
    await registry.disposeAll();
    registry.dispose();
    appController.dispose();
    await apiService.dispose();
    await eventBus.dispose();
    await ipcClient.dispose();
  }

  windowManager.addListener(
    _PlayerSubWindowListener(
      boundsStore: boundsStore,
      onClose: () async {
        try {
          await windowManager.hide();
        } catch (_) {}
        await cleanupAll();
        exit(0);
      },
    ),
  );

  runApp(
    PlayerWindowShell(
      appController: appController,
      apiService: apiService,
      eventBus: eventBus,
      moduleContext: moduleContext,
      registry: registry,
      ipcClient: ipcClient,
      onExitCleanup: cleanupAll,
    ),
  );
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    OmniLogStore.instance.error(
      'FlutterError',
      details.exceptionAsString(),
      details: details.stack?.toString() ?? '',
    );
    previousOnError?.call(details);
  };

  final playerArgs = OmniPlayerWindowArgs.tryParse(args);
  if (playerArgs != null) {
    await _runPlayerWindowProcess(playerArgs);
    return;
  }

  MediaKit.ensureInitialized();
  await windowManager.ensureInitialized();

  final storage = FileKeyValueStorage();
  final boundsStore = WindowBoundsStore(storage);
  final initialBounds = await boundsStore.load();

  final windowOptions = WindowOptions(
    size: initialBounds.size,
    minimumSize: const Size(960, 640),
    center: initialBounds.rectOrNull == null,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.setPreventClose(true);
    final rect = initialBounds.rectOrNull;
    if (rect != null) {
      await windowManager.setBounds(rect);
    }
    if (initialBounds.maximized) {
      await windowManager.maximize();
    }
    await windowManager.show();
    await windowManager.focus();
  });

  // High-res image cache for crisp full-resolution covers & avatars on HiDPI.
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 200 * 1024 * 1024;

  final cookieStore = OmniCookieStore(storage);
  final httpClient = OmniHttpClient(cookieStore: cookieStore);
  final apiService = OmniBiliApiService(httpClient);
  final appController = AppController(
    storage: storage,
    apiService: apiService,
  );
  await appController.init();

  final eventBus = OmniEventBus();
  final activePlayerProxy = ProxyOmniPlayerController();
  final moduleContext = OmniModuleContext(
    eventBus: eventBus,
    playerController: activePlayerProxy,
    apiService: apiService,
    externalDio: httpClient.dio,
    storage: storage,
  );
  final registry = ModuleRegistry(
    moduleContext: moduleContext,
    modules: createBuiltinModules(),
  );
  await registry.initAll();

  final slotManager = PlayerWindowSlotManager(
    getWindowLimit: () => appController.playerWindowLimit,
    getPauseOtherWindows: () => appController.pauseOtherWindowsOnOpen,
    onProgress: (bvid, cid, posSec) {
      unawaited(appController.saveProgressSeconds(bvid, cid, posSec));
    },
  );
  await slotManager.start();

  void syncChildThemes() {
    slotManager.broadcastTheme(
      themeModeName: appController.themeMode.name,
      accentColorValue: appController.accentColorValue,
      fontFamilyId: appController.fontFamilyId,
      fontScale: appController.fontScale,
    );
  }

  appController.addListener(syncChildThemes);

  var cleanedUp = false;
  WindowTrayCoordinator? windowTrayCoordinator;
  Future<void> cleanupAll() async {
    if (cleanedUp) return;
    cleanedUp = true;
    appController.removeListener(syncChildThemes);
    await windowTrayCoordinator?.disposeTray();
    await slotManager.closeAll();
    await activePlayerProxy.dispose();
    await registry.disposeAll();
    registry.dispose();
    appController.dispose();
    await apiService.dispose();
    await eventBus.dispose();
  }

  windowTrayCoordinator = WindowTrayCoordinator(
    shouldExitOnClose: () => appController.exitOnWindowClose,
    disposeActivePlayer: activePlayerProxy.disposeActive,
    onDestroyCleanup: cleanupAll,
  );
  unawaited(windowTrayCoordinator.ensureTrayInitialized());
  windowManager.addListener(
    _OmnibiliWindowListener(
      coordinator: windowTrayCoordinator,
      boundsStore: boundsStore,
    ),
  );

  runApp(
    OmnibiliApp(
      appController: appController,
      apiService: apiService,
      eventBus: eventBus,
      moduleContext: moduleContext,
      registry: registry,
      initialLinkArgs: args,
      onExitCleanup: cleanupAll,
      playerWindowManager: slotManager,
      trayCoordinator: windowTrayCoordinator,
    ),
  );
}
