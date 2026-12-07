import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/player_shortcuts.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/modules/sponsor_block/local_sponsor_analyzer.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_module.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_service.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_segment.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_source_config.dart';
import 'package:omnibili/ui/widgets/player/omni_cinema_control_bar.dart';

class _Stage42StubService extends SponsorBlockService {
  final List<SponsorSegment> stubbed;

  _Stage42StubService(this.stubbed) : super(dio: null);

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
  group('Stage 42 - LocalSponsorAnalyzer', () {
    test('clusters danmaku by midHash, rejects single-user spam, and merges signals', () {
      final danmaku = <DanmakuItem>[
        // Single-user spam -> rejected
        const DanmakuItem(
          text: '空降 00:45',
          timeSeconds: 15,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'spammer',
        ),
        const DanmakuItem(
          text: '空降 00:45',
          timeSeconds: 16,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'spammer',
        ),
        // 3 distinct users pointing to 02:45 with sponsor keyword -> high confidence
        const DanmakuItem(
          text: '恰饭空降 02:45',
          timeSeconds: 80,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u1',
        ),
        const DanmakuItem(
          text: '指挥部 02:45',
          timeSeconds: 81,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u2',
        ),
        const DanmakuItem(
          text: '跳过 02:46',
          timeSeconds: 82,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u3',
        ),
        // 2 distinct users without sponsor keyword -> medium confidence suspect
        const DanmakuItem(
          text: '右滑 05:05',
          timeSeconds: 250,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u4',
        ),
        const DanmakuItem(
          text: '课代表 05:06',
          timeSeconds: 252,
          color: 0xFFFFFF,
          mode: 1,
          midHash: 'u5',
        ),
      ];

      final dmSegs = LocalSponsorAnalyzer.analyzeDanmaku(
        danmaku,
        durationSeconds: 500,
      );
      expect(dmSegs.length, 2);
      expect(dmSegs[0].confidence, SponsorConfidence.high);
      expect(dmSegs[0].category, 'sponsor');
      expect(dmSegs[1].confidence, SponsorConfidence.medium);

      final commentSegs = LocalSponsorAnalyzer.analyzeHotComments(
        const <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 1,
            root: 0,
            parent: 0,
            dialog: 0,
            authorName: '课代表',
            authorMid: 100,
            authorFace: '',
            authorLevel: 5,
            message: '01:20-02:45 恰饭广告\n04:10-05:05 推广环节',
            likeCount: 42,
            isLiked: false,
            replyCount: 0,
            timeDesc: '1小时前',
            location: '',
            isTop: true,
          ),
        ],
        durationSeconds: 500,
      );
      expect(commentSegs.length, 2);
      expect(commentSegs.first.source, SponsorSegmentSource.hotComment);

      final chSegs = LocalSponsorAnalyzer.analyzeChapters(
        const <OmniVideoChapter>[
          OmniVideoChapter(fromSeconds: 0, toSeconds: 20, title: '片头OP'),
          OmniVideoChapter(fromSeconds: 80, toSeconds: 165, title: '好物推荐'),
        ],
        durationSeconds: 500,
      );
      expect(chSegs.length, 2);
      expect(chSegs[0].category, 'intro');
      expect(chSegs[1].category, 'sponsor');

      final merged = LocalSponsorAnalyzer.mergeSegments(<SponsorSegment>[
        ...commentSegs,
        ...dmSegs,
        ...chSegs,
      ]);
      // Overlapping 80..165 should deduplicate preferring videoChapter over danmaku/comment
      final sponsor80 = merged.where((s) => (s.startSeconds - 80).abs() < 5);
      expect(sponsor80.length, 1);
      expect(sponsor80.first.source, SponsorSegmentSource.videoChapter);
    });

    test(
      'detects real-world anti-censorship danmaku from BV1YnyqBzEh2 and BV1SV3Ez1EFY locally',
      () {
        // BV1YnyqBzEh2 real danmaku samples (comma morse + Chinese numerals + welcome back)
        final bv1YnySegs = LocalSponsorAnalyzer.analyzeDanmaku(
          const <DanmakuItem>[
            DanmakuItem(
              text: '莫斯码：07,35,,不谢',
              timeSeconds: 377,
              color: 0xFFFFFF,
              mode: 1,
              midHash: 'a2519d9e',
            ),
            DanmakuItem(
              text: '七分三十五',
              timeSeconds: 382,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '4526718b',
            ),
            DanmakuItem(
              text: '感谢七分三十五侠',
              timeSeconds: 452,
              color: 0xFFFFFF,
              mode: 1,
              midHash: 'd1a89371',
            ),
            DanmakuItem(
              text: '欢迎回来',
              timeSeconds: 454,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '31b49f4a',
            ),
          ],
          durationSeconds: 620,
        );
        expect(bv1YnySegs.length, 1);
        expect(bv1YnySegs.first.confidence, SponsorConfidence.high);
        expect(bv1YnySegs.first.endSeconds, closeTo(455, 2));

        // BV1SV3Ez1EFY real danmaku samples (full-width colon + Chinese numeral + landing)
        final bv1Sv3Segs = LocalSponsorAnalyzer.analyzeDanmaku(
          const <DanmakuItem>[
            DanmakuItem(
              text: '我是五分二十一秒君，你猜我为什么在这',
              timeSeconds: 245,
              color: 0xFFFFFF,
              mode: 1,
              midHash: 'e54a5cea',
            ),
            DanmakuItem(
              text: '我事五分二十一郎',
              timeSeconds: 252,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '1434cb91',
            ),
            DanmakuItem(
              text: '跳伞05:20',
              timeSeconds: 253,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '4856a533',
            ),
            DanmakuItem(
              text: '空降05：20',
              timeSeconds: 255,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '1db8682',
            ),
            DanmakuItem(
              text: '欢迎回来',
              timeSeconds: 320,
              color: 0xFFFFFF,
              mode: 1,
              midHash: '2309550b',
            ),
          ],
          durationSeconds: 630,
        );
        expect(bv1Sv3Segs.length, 1);
        expect(bv1Sv3Segs.first.confidence, SponsorConfidence.high);
        expect(bv1Sv3Segs.first.endSeconds, closeTo(320, 2));
      },
    );
  });

  group('Stage 42 - SponsorSourceConfig, Health & Cookie-less Isolation', () {
    test('parses JSON, share codes, template, and circuit breaker status', () {
      final parsedTemplate = SponsorSourceConfig.parseUserJson(
        SponsorSourceConfig.presetTemplateJson,
      );
      expect(parsedTemplate.error, isNull);
      expect(parsedTemplate.config, isNotNull);
      expect(parsedTemplate.config!.baseUrl, 'https://example-sb.org');

      final shareCode = parsedTemplate.config!.toShareCode();
      expect(shareCode.startsWith(SponsorSourceConfig.sharePrefix), isTrue);
      final fromShare = SponsorSourceConfig.parseUserInput(shareCode);
      expect(fromShare.error, isNull);
      expect(fromShare.config!.baseUrl, 'https://example-sb.org');

      final badJson = SponsorSourceConfig.parseUserJson('{"name": "missing"}');
      expect(badJson.config, isNull);
      expect(badJson.error, isNotNull);

      final health = SponsorSourceHealth();
      final t0 = DateTime(2026, 12, 7, 12, 0);
      expect(health.statusLabel(now: t0), '待检测');
      health.recordFailure(now: t0);
      expect(health.isInCooldown(t0), isFalse);
      health.recordFailure(now: t0);
      expect(health.isInCooldown(t0), isTrue);
      final label = health.statusLabel(now: t0.add(const Duration(minutes: 6)));
      expect(label, contains('暂不可用'));
      expect(label.contains('熔断'), isFalse);

      final cookieless = SponsorBlockService.createCookielessDio();
      expect(cookieless.options.headers.containsKey('cookie'), isFalse);
      expect(
        cookieless.interceptors.where(
          (i) => i.runtimeType.toString() != 'ImplyContentTypeInterceptor',
        ),
        isEmpty,
      );
      cookieless.close(force: true);
    });
  });

  group('Stage 42 - SponsorBlockModule Closed-Loop & Shortcut', () {
    test('high-confidence auto-skips with undo; suspect does not nag by default',
        () async {
      const highSeg = SponsorSegment(
        uuid: 'high-1',
        startSeconds: 80,
        endSeconds: 165,
        category: 'sponsor',
        confidence: SponsorConfidence.high,
        source: SponsorSegmentSource.danmakuCluster,
      );
      const suspectSeg = SponsorSegment(
        uuid: 'suspect-1',
        startSeconds: 250,
        endSeconds: 305,
        category: 'selfpromo',
        confidence: SponsorConfidence.medium,
        source: SponsorSegmentSource.hotComment,
      );

      final bus = OmniEventBus();
      final player = NoopPlayerController();
      await player.openStream(
        videoUrl: 'https://v.example.com/1.m4s',
        bvid: 'BV1stage42',
        cid: 4200,
        title: 'Stage 42 Test',
        duration: const Duration(seconds: 520),
      );
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        storage: MemoryKeyValueStorage(),
      );

      final module = SponsorBlockModule(
        service: _Stage42StubService(<SponsorSegment>[highSeg, suspectSeg]),
      );
      await module.onInit(ctx);
      await module.loadSegmentsFor(bvid: 'BV1stage42', cid: 4200);

      // 1. High-confidence segment auto-skips and shows undo notice
      await module.handlePosition(const Duration(seconds: 82));
      expect(player.currentState.position, const Duration(seconds: 165));
      expect(module.activeUndoNotice, isNotNull);
      expect(module.activeUndoNotice!.segment.uuid, 'high-1');

      // 2. Undo restores exact pre-skip position and prevents re-skip loop
      final undone = await module.undoLastSkip();
      expect(undone, isTrue);
      expect(player.currentState.position, const Duration(seconds: 82));
      expect(module.activeUndoNotice, isNull);
      await module.handlePosition(const Duration(seconds: 85));
      expect(player.currentState.position, const Duration(seconds: 82));

      // 3. Suspect segment does NOT auto-skip or pop up notice by default
      await player.seekTo(const Duration(seconds: 255));
      await module.handlePosition(const Duration(seconds: 255));
      expect(player.currentState.position, const Duration(seconds: 255));
      expect(module.activeUndoNotice, isNull);

      // 4. Disabling segment removes it from activeVisibleSegments
      module.toggleSegmentDisabled('suspect-1');
      expect(
        module.activeVisibleSegments.any((s) => s.uuid == 'suspect-1'),
        isFalse,
      );

      await module.onDispose();
      await player.dispose();
      await bus.dispose();
    });

    test('undoSponsorSkip defaults to U with no preset conflicts', () {
      const shortcuts = OmniPlayerShortcuts();
      expect(
        shortcuts.bindingFor(OmniPlayerShortcutAction.undoSponsorSkip),
        OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyU),
      );
      expect(
        shortcuts.findConflict(
          OmniPlayerShortcutAction.undoSponsorSkip,
          OmniKeyBinding.fromLogical(LogicalKeyboardKey.keyU),
        ),
        isNull,
      );
    });

    test('auto-migrates dead bsbsb.top built-in source to live servers on init',
        () async {
      final storage = MemoryKeyValueStorage();
      await storage.writeString(
        'module_sponsor_block_v2',
        jsonEncode(<String, Object?>{
          'autoSkip': true,
          'sources': <Map<String, Object?>>[
            <String, Object?>{
              'id': 'builtin_bsbsb',
              'name': '默认社区空降源',
              'baseUrl': 'https://bsbsb.top',
              'builtIn': true,
            },
            <String, Object?>{
              'id': 'user_custom',
              'name': '自建镜像',
              'baseUrl': 'https://my-sb.example.com',
              'builtIn': false,
            },
          ],
        }),
      );

      final bus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        storage: storage,
      );
      final module = SponsorBlockModule(
        service: _Stage42StubService(const <SponsorSegment>[]),
      );
      await module.onInit(ctx);

      expect(
        module.sources.any((s) => s.baseUrl.contains('bsbsb.top')),
        isFalse,
      );
      expect(
        module.sources.any((s) => s.baseUrl == SponsorBlockService.defaultServerUrl),
        isTrue,
      );
      expect(
        module.sources.any((s) => s.baseUrl == SponsorBlockService.mirrorServerUrl),
        isTrue,
      );
      expect(
        module.sources.any((s) => s.baseUrl == 'https://my-sb.example.com'),
        isTrue,
      );

      await module.onDispose();
      await player.dispose();
      await bus.dispose();
    });
  });

  group('Stage 42 - Cinema Bar Alignment & Settings JSON Editor UI', () {
    testWidgets(
      'OmniCinemaControlBar aligns 34px sponsorBarOverlay to expanded danmaku dock across viewports',
      (tester) async {
        final danmakuController = TextEditingController();
        final danmakuFocus = FocusNode();
        addTearDown(() {
          danmakuController.dispose();
          danmakuFocus.dispose();
        });

        for (final size in const <Size>[Size(1280, 800), Size(720, 500)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: OmniCinemaControlBar(
                    progressBar: const SizedBox(height: 12),
                    leftControls: const <Widget>[
                      SizedBox(width: 96, height: 30),
                    ],
                    rightControls: const <Widget>[
                      SizedBox(width: 140, height: 30),
                    ],
                    fullscreenButton: const SizedBox(width: 32, height: 32),
                    danmakuController: danmakuController,
                    danmakuFocusNode: danmakuFocus,
                    danmakuMode: 1,
                    danmakuColor: 0xFFFFFF,
                    sendingDanmaku: false,
                    onDanmakuModeChanged: (_) {},
                    onDanmakuColorChanged: (_) {},
                    onSendDanmaku: () {},
                    sponsorBarVisible: true,
                    sponsorBarOverlay: const SizedBox(
                      key: Key('test_sponsor_34_bar'),
                      height: 34,
                      child: ColoredBox(color: Colors.black87),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));

          final barBox =
              tester.renderObject<RenderBox>(find.byKey(const Key('test_sponsor_34_bar')));
          expect(barBox.size.height, 34.0);
          expect(barBox.size.width, greaterThan(200.0));
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'SponsorBlock settings page shows zero v2/jargon and opens JSON editor with preset placeholder',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: player,
          storage: MemoryKeyValueStorage(),
        );
        final module = SponsorBlockModule(
          service: _Stage42StubService(const <SponsorSegment>[]),
        );
        await module.onInit(ctx);
        addTearDown(() async {
          await module.onDispose();
          await player.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => module.buildSettingsPage(context)!,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('空降助手设置'), findsOneWidget);
        expect(find.textContaining('v2'), findsNothing);
        expect(find.textContaining('熔断'), findsNothing);

        await tester.tap(find.byKey(const Key('sponsor_open_json_editor_btn')));
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const Key('sponsor_json_editor_dialog')),
          findsOneWidget,
        );
        final field = tester.widget<TextField>(
          find.byKey(const Key('sponsor_json_editor_input')),
        );
        expect(
          field.decoration?.hintText,
          contains('"baseUrl": "https://example-sb.org"'),
        );

        await tester.tap(
          find.byKey(const Key('sponsor_json_fill_preset_btn')),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.textContaining('校验通过'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('sponsor_json_save_btn')),
        );
        await tester.tap(find.byKey(const Key('sponsor_json_save_btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('sponsor_json_editor_dialog')),
          findsNothing,
        );
        expect(find.text('https://example-sb.org'), findsOneWidget);
      },
    );
  });
}
