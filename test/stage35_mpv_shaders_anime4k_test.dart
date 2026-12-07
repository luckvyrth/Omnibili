import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/mpv_shaders/mpv_shaders_module.dart';
import 'package:omnibili/modules/mpv_shaders/shader_manager.dart';
import 'package:omnibili/ui/pages/plugin_center_page.dart';
import 'package:omnibili/core/filter/content_filter_engine.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';

class _TrackingPlayerController extends NoopPlayerController {
  int setShadersCalls = 0;

  @override
  Future<void> setShaders(List<String> shaderPaths) async {
    setShadersCalls++;
    await super.setShaders(shaderPaths);
  }
}

class _Stage35FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Uint8List> _fakeShaderAssetLoader(String assetPath) async {
  return Uint8List.fromList(utf8.encode('// bundled: $assetPath\n//!HOOK MAIN\n'));
}

void main() {
  group('Stage 35 - MPV 着色器 (Anime4K) 一键导入、预设与前后对比', () {
    test(
      'ShaderManager sanitizes filenames, rejects binaries, deploys 9 Anime4K shaders in parallel, and preserves Windows-safe order',
      () async {
        expect(ShaderManager.sanitizeShaderFileName('../evil.glsl'), isNull);
        expect(ShaderManager.sanitizeShaderFileName('sub/evil.glsl'), isNull);
        expect(ShaderManager.sanitizeShaderFileName('foo;bar.glsl'), isNull);
        expect(ShaderManager.sanitizeShaderFileName('malware.exe'), isNull);
        expect(ShaderManager.sanitizeShaderFileName(''), isNull);
        expect(
          ShaderManager.sanitizeShaderFileName('Anime4K_Clamp_Highlights.glsl'),
          'Anime4K_Clamp_Highlights.glsl',
        );

        final ordered = ShaderManager.sanitizeExecutablePaths(<String>[
          'C:\\shaders\\b.glsl',
          'C:\\shaders\\a.glsl',
          'C:\\shaders\\b.glsl',
          if (Platform.isWindows) 'C:\\shaders\\bad;inject.glsl',
          '',
        ]);
        expect(ordered, <String>['C:\\shaders\\b.glsl', 'C:\\shaders\\a.glsl']);

        final root = await Directory.systemTemp.createTemp('omnibili_s35_mgr_');
        addTearDown(() => root.delete(recursive: true));

        final targetDir = '${root.path}${Platform.pathSeparator}target';
        final srcDir = '${root.path}${Platform.pathSeparator}src';
        await Directory(srcDir).create(recursive: true);

        final validGlsl = File('$srcDir${Platform.pathSeparator}custom_sharpen.glsl');
        await validGlsl.writeAsString('//!HOOK MAIN\nvec4 hook() { return vec4(1.0); }');
        final binaryDisguised =
            File('$srcDir${Platform.pathSeparator}fake_binary.glsl');
        await binaryDisguised.writeAsBytes(<int>[0x4D, 0x5A, 0x00, 0x90]);
        final wrongExt = File('$srcDir${Platform.pathSeparator}notes.txt');
        await wrongExt.writeAsString('hello');

        final manager = ShaderManager();
        final importRes = await manager.importLocalShaders(
          <String>[validGlsl.path, binaryDisguised.path, wrongExt.path],
          targetDir,
        );
        expect(importRes.importedCount, 1);
        expect(importRes.rejectedReasons.length, 2);
        expect(
          await File('$targetDir${Platform.pathSeparator}custom_sharpen.glsl').exists(),
          isTrue,
        );

        // Re-importing already-in-target file does not truncate or corrupt it
        final selfImport = await manager.importLocalShaders(
          <String>['$targetDir${Platform.pathSeparator}custom_sharpen.glsl'],
          targetDir,
        );
        expect(selfImport.importedCount, 1);
        expect(
          await File('$targetDir${Platform.pathSeparator}custom_sharpen.glsl').length(),
          greaterThan(10),
        );

        // Parallel deploy + idempotent skip on second call
        final deploy1 = await manager.deployBundledAnime4K(
          targetDir,
          assetLoader: _fakeShaderAssetLoader,
        );
        expect(deploy1.deployedCount, 9);
        expect(deploy1.skippedCount, 0);

        final deploy2 = await manager.deployBundledAnime4K(
          targetDir,
          assetLoader: _fakeShaderAssetLoader,
        );
        expect(deploy2.deployedCount, 0);
        expect(deploy2.skippedCount, 9);
      },
    );

    test(
      'All 9 bundled MIT Anime4K assets load cleanly via rootBundle and pass text validation',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        for (final fileName in ShaderManager.bundledAnime4KFiles) {
          final bytes = await ShaderManager.defaultAssetLoader(
            '${ShaderManager.bundledAssetPrefix}$fileName',
          );
          expect(
            ShaderManager.isValidShaderTextBytes(bytes),
            isTrue,
            reason: '$fileName should load from assets and be valid UTF-8 GLSL',
          );
        }
      },
    );

    test(
      'MpvShadersModule handles presets, deduplicated player sync, A/B compare, persistence, and enable/disable lifecycle',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('omnibili_s35_mod_');
        addTearDown(() => tempDir.delete(recursive: true));

        final storage = MemoryKeyValueStorage();
        final bus = OmniEventBus();
        final player = _TrackingPlayerController();

        await storage.writeString(
          'module_mpv_shaders_v1',
          jsonEncode(<String, Object?>{'shaderDir': tempDir.path}),
        );

        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final module = MpvShadersModule(assetLoader: _fakeShaderAssetLoader);
        await module.onInit(ctx);

        // Select Quality preset -> auto-deploys & applies exact 6-stage chain
        await module.selectPreset(OmniShaderPreset.anime4kQuality);
        expect(module.activePreset, OmniShaderPreset.anime4kQuality);
        expect(
          module.activeShaders.map(ShaderManager.fileName).toList(),
          OmniShaderPreset.anime4kQuality.shaderFiles,
        );
        expect(
          player.currentState.activeShaders.map(ShaderManager.fileName).toList(),
          OmniShaderPreset.anime4kQuality.shaderFiles,
        );
        final callsAfterQuality = player.setShadersCalls;

        // Deduplication: selecting same preset again does not redundantly call setShaders
        await module.selectPreset(OmniShaderPreset.anime4kQuality);
        expect(player.setShadersCalls, callsAfterQuality);

        // A/B Original Compare temporarily clears player shaders while keeping config
        await module.setOriginalCompare(true);
        expect(module.isComparingOriginal, isTrue);
        expect(player.currentState.activeShaders, isEmpty);
        expect(module.activeShaders.length, 6);

        await module.setOriginalCompare(false);
        expect(module.isComparingOriginal, isFalse);
        expect(player.currentState.activeShaders.length, 6);

        // VideoLoadedEvent resets A/B compare & pushes active shaders
        await module.setOriginalCompare(true);
        bus.emit(
          const VideoLoadedEvent(
            bvid: 'BV1test',
            cid: 1,
            title: 'Test Video',
            duration: Duration(minutes: 3),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(module.isComparingOriginal, isFalse);
        expect(player.currentState.activeShaders.length, 6);

        // Disable & re-enable lifecycle safety
        await module.onDispose();
        expect(player.currentState.activeShaders, isEmpty);
        expect(module.stateListenable, isNull);

        final module2 = MpvShadersModule(assetLoader: _fakeShaderAssetLoader);
        await module2.onInit(ctx);
        expect(module2.activePreset, OmniShaderPreset.anime4kQuality);
        expect(module2.activeShaders.length, 6);

        await module2.onDispose();
        await player.dispose();
        await bus.dispose();
      },
    );

    testWidgets(
      'Settings page, split compare drag, reorder, player quick dialog A/B restore, and PluginCenterPage config navigation render with zero overflow on 1280x800 and 640x420',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync('omnibili_s35_ui_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final storage = MemoryKeyValueStorage();
        await tester.runAsync(
          () => storage.writeString(
            'module_mpv_shaders_v1',
            jsonEncode(<String, Object?>{'shaderDir': tempDir.path}),
          ),
        );

        final bus = OmniEventBus();
        final player = _TrackingPlayerController();
        final ctx = OmniModuleContext(
          apiService: _Stage35FakeApi(),
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final module = MpvShadersModule(assetLoader: _fakeShaderAssetLoader);
        final registry = ModuleRegistry(
          moduleContext: ctx,
          modules: <MpvShadersModule>[module],
        );
        await tester.runAsync(() => registry.initAll());
        final filter = ContentFilterEngine(storage: storage);
        await filter.init();

        addTearDown(() async {
          await tester.runAsync(() => registry.disposeAll());
          registry.dispose();
          filter.dispose();
          await player.dispose();
          await bus.dispose();
        });

        // 1. Open via PluginCenterPage -> 配置 button pushes full settings page cleanly
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: PluginCenterPage(registry: registry, contentFilter: filter),
            ),
          ),
        );
        await tester.pump();

        final configBtn = find.descendant(
          of: find.byKey(const Key('plugin_card_com.omnibili.mpv_shaders')),
          matching: find.text('配置'),
        );
        await tester.tap(configBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('mpv 画质着色器设置'), findsOneWidget);
        expect(find.byKey(const Key('shader_compare_preview')), findsOneWidget);

        // Pre-deploy shaders in real async IO so FakeAsync widget taps don't stall on dart:io
        await tester.runAsync(() => module.deployBundledAnime4K());

        // Select Anime4K Efficiency preset inside settings page
        await tester.tap(
          find.byKey(const Key('shader_preset_card_anime4k_efficiency')),
        );
        for (var i = 0; i < 3; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        await tester.pump();
        expect(find.text('Anime4K 效率档 · 7 阶段'), findsOneWidget);

        // Drag split-screen compare preview handle smoothly
        await tester.drag(
          find.byKey(const Key('shader_compare_preview')),
          const Offset(120, 0),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Reorder first & second shaders -> switches preset to custom
        final moveDown0 = find.byKey(const Key('shader_move_down_0'));
        await tester.ensureVisible(moveDown0);
        await tester.tap(moveDown0);
        await tester.pump();

        // Compact 640x420 responsive check on settings page
        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);

        tester.view.physicalSize = const Size(1280, 800);
        await tester.pump();

        // Save & apply
        await tester.tap(find.byKey(const Key('shader_settings_save_btn')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(module.activePreset, OmniShaderPreset.custom);
        expect(
          ShaderManager.fileName(module.activeShaders[0]),
          'Anime4K_Restore_CNN_M.glsl',
        );
        expect(
          ShaderManager.fileName(module.activeShaders[1]),
          'Anime4K_Clamp_Highlights.glsl',
        );

        // 2. Player quick shader action & dark popover + A/B compare auto-restore
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('stage35_player_app'),
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: Center(
                    child: Builder(
                      builder: (context) =>
                          module.buildPlayerControlAction(
                            context,
                            player.currentState,
                          ) ??
                          const SizedBox.shrink(),
                    ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('player_shader_action_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        await tester.tap(
          find.byKey(const Key('player_shader_preset_anime4k_restore')),
        );
        for (var i = 0; i < 3; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        await tester.pump();
        expect(module.activePreset, OmniShaderPreset.anime4kRestore);
        expect(player.currentState.activeShaders.length, 3);

        // Enable A/B compare
        await tester.tap(find.byKey(const Key('player_shader_ab_compare_btn')));
        await tester.pump();
        expect(module.isComparingOriginal, isTrue);
        expect(player.currentState.activeShaders, isEmpty);

        // Compact 640x420 check on player quick dialog
        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Closing dialog automatically restores shaders (no stuck A/B state)
        await tester.tap(find.text('完成'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        expect(module.isComparingOriginal, isFalse);
        expect(player.currentState.activeShaders.length, 3);
      },
    );
  });
}
