import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/filter/content_filter_engine.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/ui/pages/plugin_center_page.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_card_action_scope.dart';
import 'package:omnibili/ui/widgets/omni_video_grid.dart';

class _Phase6FakeApi implements BiliApiService {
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

void main() {
  group('Stage 27 Phase 6 - 去广告增强 & 规则过滤 + 插件中心', () {
    test(
      'ContentFilterEngine filters ads, low quality, UP mids, regex/keywords, comments, and supports undo & JSON round-trip',
      () async {
        final storage = MemoryKeyValueStorage();
        final engine = ContentFilterEngine(storage: storage);
        await engine.init();

        const normal = OmniVideoItem(
          bvid: 'BV1normal',
          aid: 1,
          title: '深度技术解析',
          coverUrl: '',
          authorName: '技术UP',
          authorMid: 100,
          durationSeconds: 300,
          viewCount: 50000,
        );
        const adVideo = OmniVideoItem(
          bvid: 'BV1ad0001',
          aid: 2,
          title: '【好物推荐】百亿补贴数码专场直降',
          coverUrl: '',
          authorName: '带货号',
          authorMid: 200,
          durationSeconds: 60,
          viewCount: 10000,
        );
        const shortVideo = OmniVideoItem(
          bvid: 'BV1short1',
          aid: 3,
          title: '水视频',
          coverUrl: '',
          authorName: '水号',
          authorMid: 300,
          durationSeconds: 8,
          viewCount: 100,
        );

        // Commercial ads hidden by default
        var filtered = engine.filterVideos(
          const <OmniVideoItem>[normal, adVideo, shortVideo],
        );
        expect(filtered.map((e) => e.bvid), <String>['BV1normal', 'BV1short1']);
        expect(engine.rules.filteredCardCount, 1);

        // Enable low quality filter
        await engine.setFilterLowQuality(true);
        filtered = engine.filterVideos(
          const <OmniVideoItem>[normal, adVideo, shortVideo],
        );
        expect(filtered.map((e) => e.bvid), <String>['BV1normal']);

        // Block UP + undo
        final recId = await engine.blockUp(
          100,
          name: '技术UP',
          sourceTitle: normal.title,
        );
        expect(engine.shouldHideVideo(normal), isTrue);
        await engine.undoRecord(recId);
        expect(engine.shouldHideVideo(normal), isFalse);

        // Regex rule + invalid regex safety
        await engine.addKeyword('/深度.*/i');
        expect(engine.shouldHideVideo(normal), isTrue);
        await engine.removeKeyword('/深度.*/i');
        await engine.addKeyword('/[unclosed/');
        expect(engine.shouldHideVideo(normal), isFalse);

        // Comment spam filtering
        final comments = engine.filterComments(const <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 1,
            authorName: '路人',
            message: '讲得真清楚',
          ),
          OmniCommentItem(
            rpid: 2,
            oid: 1,
            authorName: '推广',
            message: '点击下方链接领券下单立减50元',
          ),
        ]);
        expect(comments.length, 1);
        expect(comments.first.rpid, 1);

        // JSON export / import round-trip
        await engine.blockUp(555, name: '测试UP');
        final exported = engine.exportJson();
        final engine2 = ContentFilterEngine(storage: MemoryKeyValueStorage());
        await engine2.init();
        expect(await engine2.importJson('not json'), isFalse);
        expect(await engine2.importJson(exported), isTrue);
        expect(engine2.rules.blockedUpMids, contains(555));
        expect(engine2.rules.blockedUpNames[555], '测试UP');

        engine.dispose();
        engine2.dispose();
      },
    );

    testWidgets(
      'OmniVideoGrid & OmniVideoCard live-filter and support quick-block with undo via OmniCardActionScope',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final filter = ContentFilterEngine(storage: storage);
        await filter.init();
        addTearDown(filter.dispose);

        const items = <OmniVideoItem>[
          OmniVideoItem(
            bvid: 'BV1keep',
            aid: 10,
            title: '保留视频',
            coverUrl: '',
            authorName: '好UP',
            authorMid: 10,
          ),
          OmniVideoItem(
            bvid: 'BV1drop',
            aid: 20,
            title: '待屏蔽视频',
            coverUrl: '',
            authorName: '屏蔽UP',
            authorMid: 20,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: OmniCardActionScope(
                contentFilter: filter,
                onNotInterested: (item) => filter.dismissVideo(item),
                onBlockUp: (item) =>
                    filter.blockUp(item.authorMid, name: item.authorName),
                onBlockKeyword: (_) {},
                child: OmniVideoGrid(
                  items: items,
                  hasMore: false,
                  isLoadingMore: false,
                  onVideoTap: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('保留视频'), findsOneWidget);
        expect(find.text('待屏蔽视频'), findsOneWidget);

        await tester.tap(find.byKey(const Key('card_more_BV1drop')));
        await tester.pumpAndSettle();
        expect(find.text('不感兴趣'), findsOneWidget);
        expect(find.text('屏蔽该 UP 主'), findsOneWidget);

        await tester.tap(find.text('屏蔽该 UP 主'));
        await tester.pumpAndSettle();

        expect(find.text('保留视频'), findsOneWidget);
        expect(find.text('待屏蔽视频'), findsNothing);
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets(
      'PluginCenterPage renders metrics, module cards, filter rules, and zero overflow on 1280x800 and 640x420',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Phase6FakeApi();
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: player,
          storage: storage,
        );
        final reg = ModuleRegistry(
          moduleContext: ctx,
          modules: createBuiltinModules(),
        );
        await tester.runAsync(() => reg.initAll());
        final filter = ContentFilterEngine(storage: storage);
        await filter.init();
        addTearDown(() async {
          await tester.runAsync(() => reg.disposeAll());
          filter.dispose();
          bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: PluginCenterPage(registry: reg, contentFilter: filter),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('plugin_center_topbar')), findsOneWidget);
        expect(find.byKey(const Key('plugin_card_content_filter')), findsOneWidget);
        expect(
          find.byKey(const Key('plugin_card_com.omnibili.sponsor_block')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('filter_keyword_input')),
          '拼多多',
        );
        await tester.tap(find.byKey(const Key('filter_keyword_add_btn')));
        await tester.pump();
        expect(filter.rules.blockedKeywords, contains('拼多多'));
        expect(find.text('拼多多'), findsOneWidget);

        // Manual UP UID input & low-quality threshold sliders
        await tester.enterText(
          find.byKey(const Key('filter_uid_input')),
          '654321',
        );
        await tester.tap(find.byKey(const Key('filter_uid_add_btn')));
        await tester.pump();
        expect(filter.rules.blockedUpMids, contains(654321));

        await tester.tap(find.byKey(const Key('filter_low_quality_switch')));
        await tester.pump();
        expect(
          find.byKey(const Key('filter_min_duration_slider')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('filter_min_views_slider')),
          findsOneWidget,
        );

        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('SettingsPage includes plugins in sidebar ordering and open plugin center shortcut', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Phase6FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init(skipNetworkAuthRefresh: true);
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        apiService: api,
        eventBus: bus,
        playerController: player,
        storage: storage,
      );
      final reg = ModuleRegistry(moduleContext: ctx);
      addTearDown(bus.dispose);

      var openedPluginCenter = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: Scaffold(
            body: SettingsPage(
              appController: app,
              registry: reg,
              onLoginRequested: () {},
              onOpenPluginCenter: () => openedPluginCenter = true,
            ),
          ),
        ),
      );
      await tester.pump();

      final pluginsRow = find.byKey(const ValueKey<String>('sidebar_order_plugins'));
      await tester.ensureVisible(pluginsRow);
      await tester.pump();
      expect(pluginsRow, findsOneWidget);

      final openPluginsBtn = find.byKey(
        const Key('settings_open_plugin_center_btn'),
      );
      await tester.ensureVisible(openPluginsBtn);
      await tester.tap(openPluginsBtn);
      await tester.pump();
      expect(openedPluginCenter, isTrue);
    });
  });
}
