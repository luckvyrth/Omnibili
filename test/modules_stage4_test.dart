import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/network/danmaku_parser.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/modules/downloader/danmaku_exporter.dart';
import 'package:omnibili/modules/downloader/downloader_service.dart';
import 'package:omnibili/modules/mpv_shaders/mpv_shaders_module.dart';
import 'package:omnibili/modules/mpv_shaders/shader_manager.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_module.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_service.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_segment.dart';

class _StubSponsorService extends SponsorBlockService {
  final List<SponsorSegment> stubbed;

  _StubSponsorService(this.stubbed);

  @override
  Future<List<SponsorSegment>> fetchSegments({
    required String bvid,
    required int cid,
    String serverUrl = SponsorBlockService.defaultServerUrl,
  }) async {
    return stubbed;
  }
}

void main() {
  group('SponsorBlockModule', () {
    test('parses segments, auto-skips once without looping, and supports manual mode',
        () async {
      final seg = SponsorSegment.fromJson(<String, dynamic>{
        'UUID': 'seg-1',
        'segment': <double>[10.0, 25.0],
        'category': 'sponsor',
        'actionType': 'skip',
      });
      expect(seg.startSeconds, 10.0);
      expect(seg.endSeconds, 25.0);
      expect(SponsorSegment.labelForCategory('sponsor'), '商业恰饭');

      final eventBus = OmniEventBus();
      final player = NoopPlayerController();
      await player.openStream(
        videoUrl: 'https://v.example.com/1.m4s',
        bvid: 'BV1sb',
        cid: 100,
        title: 'SB Test',
        duration: const Duration(seconds: 60),
      );
      final ctx = OmniModuleContext(
        eventBus: eventBus,
        playerController: player,
        storage: MemoryKeyValueStorage(),
      );

      final module = SponsorBlockModule(
        service: _StubSponsorService(<SponsorSegment>[seg]),
      );
      await module.onInit(ctx);
      await module.loadSegmentsFor(bvid: 'BV1sb', cid: 100);
      expect(module.currentSegments.length, 1);

      // Inside [10.0, 25.0] -> auto-skips to 25s.
      await module.handlePosition(const Duration(seconds: 12));
      expect(player.currentState.position, const Duration(seconds: 25));

      // Re-entering same segment after manual seek back should NOT loop-skip.
      await player.seekTo(const Duration(seconds: 15));
      await module.handlePosition(const Duration(seconds: 15));
      expect(player.currentState.position, const Duration(seconds: 15));

      await module.onDispose();
      await player.dispose();
      await eventBus.dispose();
    });
  });

  group('DownloaderModule & DanmakuExporter', () {
    test('exports XML round-trip, ASS subtitles, and lossless FFmpeg args', () {
      const items = <DanmakuItem>[
        DanmakuItem(
          text: '测试 & <弹幕>',
          timeSeconds: 3.5,
          color: 0xFF0000,
          mode: 1,
          midHash: 'u1',
        ),
        DanmakuItem(
          text: '顶部{弹幕}',
          timeSeconds: 5.0,
          color: 0x00FF00,
          mode: 5,
          midHash: 'u2',
        ),
      ];

      final xml = DanmakuExporter.toXml(items, cid: 99);
      final reparsed = DanmakuParser.parseXml(xml);
      expect(reparsed.length, 2);
      expect(reparsed[0].text, '测试 & <弹幕>');

      final ass = DanmakuExporter.toAss(items);
      expect(ass, contains('[Script Info]'));
      expect(ass, contains('Dialogue: 0,0:00:03.50,0:00:11.50'));
      expect(ass, contains('&H000000FF'));
      expect(ass, contains('顶部(弹幕)'));

      final args = DownloaderService.buildMuxArgs(
        videoPath: 'v.m4s',
        audioPath: 'a.m4s',
        outputPath: 'out.mp4',
      );
      expect(args, const <String>[
        '-y',
        '-i',
        'v.m4s',
        '-i',
        'a.m4s',
        '-c',
        'copy',
        'out.mp4',
      ]);
    });
  });

  group('MpvShadersModule & ShaderManager', () {
    test('scans .glsl files and applies/clears shaders on player', () async {
      final tempDir = await Directory.systemTemp.createTemp('omnibili_shaders_');
      addTearDown(() => tempDir.delete(recursive: true));

      await File('${tempDir.path}${Platform.pathSeparator}b_fsr.glsl')
          .writeAsString('// fsr');
      await File('${tempDir.path}${Platform.pathSeparator}a_anime4k.glsl')
          .writeAsString('// anime4k');
      await File('${tempDir.path}${Platform.pathSeparator}readme.txt')
          .writeAsString('ignore');

      final manager = ShaderManager();
      final files = await manager.scanShaders(tempDir.path);
      expect(files.length, 2);
      expect(ShaderManager.fileName(files[0].path), 'a_anime4k.glsl');

      final eventBus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        eventBus: eventBus,
        playerController: player,
        storage: MemoryKeyValueStorage(),
      );
      final module = MpvShadersModule();
      await module.onInit(ctx);
      await module.applyShaders(files.map((f) => f.path).toList());
      expect(player.currentState.activeShaders.length, 2);

      await module.onDispose();
      expect(player.currentState.activeShaders, isEmpty);
      await player.dispose();
      await eventBus.dispose();
    });
  });

  group('Builtin modules registry integration', () {
    test('registers and toggles all 3 builtin modules cleanly', () async {
      final eventBus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        eventBus: eventBus,
        playerController: player,
        storage: MemoryKeyValueStorage(),
      );
      final registry = ModuleRegistry(
        moduleContext: ctx,
        modules: createBuiltinModules(),
      );

      await registry.initAll();
      expect(registry.allModules.length, 3);
      expect(registry.activeModules.length, 3);

      for (final m in registry.allModules) {
        expect(m.hasSettingsPage, isTrue);
      }

      await registry.setEnabled('com.omnibili.sponsor_block', false);
      expect(registry.activeModules.length, 2);
      await registry.setEnabled('com.omnibili.sponsor_block', true);
      expect(registry.activeModules.length, 3);

      await registry.disposeAll();
      registry.dispose();
      await player.dispose();
      await eventBus.dispose();
    });
  });
}
