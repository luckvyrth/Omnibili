import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_comments_panel.dart';
import 'package:omnibili/ui/widgets/settings/omni_shortcuts_settings_card.dart';

class _Stage44FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiFailure<OmniUserProfile>('guest');

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords({
    int limit = 10,
  }) async {
    return ApiSuccess<List<OmniHotSearchWord>>(
      List<OmniHotSearchWord>.generate(
        10,
        (i) => OmniHotSearchWord(
          keyword: '热搜${i + 1}',
          showName: '热搜词${i + 1}',
          position: i + 1,
          isHot: i < 2,
        ),
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async =>
      const ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[]);

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return const ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 1,
            authorName: '测试用户',
            message: '你好',
            timeDesc: '11-27',
            location: '湖北',
          ),
        ],
        totalCount: 1,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 44 - Wider Search Bar & Pixel-Exact Aligned Hot Search Popover',
      () {
    testWidgets(
      'expanded search bar stretches to >=540px and hot search popover aligns left+right edges',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final storage = MemoryKeyValueStorage();
        final api = _Stage44FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: player,
          apiService: api,
          storage: storage,
        );
        final registry = ModuleRegistry(moduleContext: ctx, modules: const []);
        await registry.initAll();
        addTearDown(() async {
          await registry.disposeAll();
          registry.dispose();
          await player.dispose();
          await bus.dispose();
          app.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: DesktopShell(
              apiService: api,
              appController: app,
              eventBus: bus,
              moduleContext: ctx,
              registry: registry,
              playerControllerFactory: (_) => NoopPlayerController(),
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(find.byKey(const Key('top_search_field')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));

        final searchRect =
            tester.getRect(find.byKey(const Key('top_search_capsule')));
        final popRect =
            tester.getRect(find.byKey(const Key('omni_search_popover_card')));

        expect(searchRect.width, greaterThanOrEqualTo(540.0));
        expect((popRect.width - searchRect.width).abs(), lessThanOrEqualTo(2.0));
        expect((popRect.left - searchRect.left).abs(), lessThanOrEqualTo(2.0));
        expect((popRect.right - searchRect.right).abs(), lessThanOrEqualTo(2.0));
      },
    );
  });

  group('Stage 44 - 5-Tier Comment Timestamps & Spaced IP Location', () {
    test('OmniCommentItem.formatCommentTime handles seconds/mins/hours/days/year',
        () {
      final now = DateTime(2026, 12, 7, 20, 0, 0);
      int secAgo(Duration d) =>
          now.subtract(d).millisecondsSinceEpoch ~/ 1000;

      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: secAgo(const Duration(seconds: 32)),
          now: now,
        ),
        '32秒前',
      );
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: secAgo(const Duration(minutes: 18)),
          now: now,
        ),
        '18分钟前',
      );
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: secAgo(const Duration(hours: 5)),
          now: now,
        ),
        '5小时前',
      );
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: secAgo(const Duration(days: 3)),
          now: now,
        ),
        '3天前',
      );
      // Same year (>7 days) -> omits 2026-
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds: secAgo(const Duration(days: 10)),
          now: now,
        ),
        '11-27',
      );
      // Cross-year -> keeps YYYY-MM-DD
      expect(
        OmniCommentItem.formatCommentTime(
          ctimeSeconds:
              DateTime(2025, 11, 27, 12, 0).millisecondsSinceEpoch ~/ 1000,
          now: now,
        ),
        '2025-11-27',
      );
    });

    testWidgets('OmniCommentsPanel renders time and IP without middle dot',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.dark(),
          home: Scaffold(
            body: OmniCommentsPanel(
              aid: 1,
              apiService: _Stage44FakeApi(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('11-27'), findsOneWidget);
      expect(find.text('湖北'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
    });
  });

  group('Stage 44 - 8-Section Settings & Shortcuts Subpage', () {
    testWidgets(
      'SettingsPage splits Performance/Backup/About and navigates to Shortcuts subpage',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final storage = MemoryKeyValueStorage();
        final api = _Stage44FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final bus = OmniEventBus();
        final player = NoopPlayerController();
        final ctx = OmniModuleContext(
          eventBus: bus,
          playerController: player,
          apiService: api,
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: ctx, modules: const []);
        await reg.initAll();
        addTearDown(() async {
          await reg.disposeAll();
          reg.dispose();
          await player.dispose();
          await bus.dispose();
          app.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.dark(),
            home: Scaffold(
              body: SettingsPage(
                appController: app,
                registry: reg,
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('性能与解码'), findsWidgets);
        expect(find.text('备份与同步'), findsWidgets);
        expect(find.text('关于与更新'), findsWidgets);
        expect(find.text('备份、更新与性能'), findsNothing);
        expect(find.byType(OmniShortcutsSettingsCard), findsNothing);

        final openBtn =
            find.byKey(const Key('settings_open_shortcuts_subpage_btn'));
        await tester.ensureVisible(openBtn);
        await tester.pumpAndSettle();
        await tester.tap(openBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('omni_shortcuts_subpage')), findsOneWidget);
        expect(find.byType(OmniShortcutsSettingsCard), findsOneWidget);

        await tester.tap(find.byKey(const Key('shortcuts_subpage_back_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('omni_shortcuts_subpage')), findsNothing);
      },
    );
  });
}
