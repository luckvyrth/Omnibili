import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_module.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_block_service.dart';
import 'package:omnibili/modules/sponsor_block/sponsor_segment.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';
import 'package:omnibili/ui/widgets/omni_window_chrome.dart';
import 'package:omnibili/ui/widgets/player/omni_cinema_control_bar.dart';
import 'package:omnibili/ui/widgets/search/omni_search_popover.dart';

class _Stage43StubSponsorService extends SponsorBlockService {
  _Stage43StubSponsorService() : super(dio: null);

  @override
  Future<List<SponsorSegment>> fetchSegments({
    required String bvid,
    required int cid,
    String serverUrl = SponsorBlockService.defaultServerUrl,
  }) async =>
      const <SponsorSegment>[];
}

class _Stage43FakeApi implements BiliApiService {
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
          keyword: '热搜词${i + 1}',
          showName: '热搜显示词${i + 1}',
          position: i + 1,
          isHot: i < 2,
        ),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 43 - Hot Search A, Leftward Search Expansion & OmniBackButton',
      () {
    testWidgets('OmniSearchPopover renders 2-column Hot Search A without ActionChips',
        (tester) async {
      final storage = MemoryKeyValueStorage();
      final app = AppController(storage: storage, apiService: _Stage43FakeApi());
      await app.init();
      await app.addSearchHistory('空降助手');
      addTearDown(app.dispose);

      final hotWords = List<OmniHotSearchWord>.generate(
        10,
        (i) => OmniHotSearchWord(
          keyword: 'kw_$i',
          showName: '热搜条目 ${i + 1}',
          position: i + 1,
          isHot: i == 0,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.dark(),
          home: Scaffold(
            body: Center(
              child: OmniSearchPopover(
                appController: app,
                hotWords: hotWords,
                width: 480,
                onSelectKeyword: (_) {},
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ActionChip), findsNothing);
      expect(find.byType(InputChip), findsNothing);
      expect(find.byKey(const Key('search_history_chip_空降助手')), findsOneWidget);
      expect(find.byKey(const Key('hot_word_0')), findsOneWidget);
      expect(find.byKey(const Key('hot_word_9')), findsOneWidget);

      // Left column item 0 and right column item 5 should share roughly the same Y.
      final y0 = tester.getTopLeft(find.byKey(const Key('hot_word_0'))).dy;
      final y5 = tester.getTopLeft(find.byKey(const Key('hot_word_5'))).dy;
      expect((y0 - y5).abs(), lessThan(2.0));

      // Compact fallback (<380px) stacks vertically without overflow.
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.dark(),
          home: Scaffold(
            body: OmniSearchPopover(
              appController: app,
              hotWords: hotWords,
              width: 320,
              onSelectKeyword: (_) {},
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final y0Compact =
          tester.getTopLeft(find.byKey(const Key('hot_word_0'))).dy;
      final y5Compact =
          tester.getTopLeft(find.byKey(const Key('hot_word_5'))).dy;
      expect(y5Compact, greaterThan(y0Compact + 100));
    });

    testWidgets('DesktopShell search bar expands leftward on focus and closes on Escape',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final storage = MemoryKeyValueStorage();
      final api = _Stage43FakeApi();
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

      final capsuleFinder = find.byKey(const Key('top_search_capsule'));
      final beforeRect = tester.getRect(capsuleFinder);
      expect(beforeRect.width, closeTo(240.0, 2.0));

      await tester.tap(find.byKey(const Key('top_search_field')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final afterRect = tester.getRect(capsuleFinder);
      expect(afterRect.width, greaterThan(420.0));
      // Right edge stays anchored while expanding to the left.
      expect((afterRect.right - beforeRect.right).abs(), lessThan(4.0));
      expect(afterRect.left, lessThan(beforeRect.left - 150.0));
      expect(find.byKey(const Key('omni_search_popover_card')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('omni_search_popover_card')), findsNothing);
    });

    testWidgets('OmniBackButton renders official arrow_left_line icon',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: Scaffold(
            body: OmniBackButton(onPressed: () => tapped = true),
          ),
        ),
      );

      final svg = tester.widget<BiliSvg>(find.byType(BiliSvg));
      expect(svg.name, 'ui/arrow_left_line');
      await tester.tap(find.byType(OmniBackButton));
      expect(tapped, isTrue);
    });
  });

  group('Stage 43 - Cinema Sponsor Bar Cache, Segment Colors, Settings & Toast',
      () {
    testWidgets(
      'OmniCinemaControlBar keeps cached sponsor overlay visible during slide-down exit',
      (tester) async {
        final dc = TextEditingController();
        final df = FocusNode();
        addTearDown(() {
          dc.dispose();
          df.dispose();
        });

        Widget buildBar({required bool visible, Widget? overlay}) {
          return MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: OmniCinemaControlBar(
                  progressBar: const SizedBox(height: 12),
                  leftControls: const <Widget>[SizedBox(width: 96, height: 30)],
                  rightControls: const <Widget>[SizedBox(width: 140, height: 30)],
                  fullscreenButton: const SizedBox(width: 32, height: 32),
                  danmakuController: dc,
                  danmakuFocusNode: df,
                  danmakuMode: 1,
                  danmakuColor: 0xFFFFFF,
                  sendingDanmaku: false,
                  onDanmakuModeChanged: (_) {},
                  onDanmakuColorChanged: (_) {},
                  onSendDanmaku: () {},
                  sponsorBarVisible: visible,
                  sponsorBarOverlay: overlay,
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(
          buildBar(
            visible: true,
            overlay: const SizedBox(
              key: Key('cached_sponsor_child'),
              height: 34,
              child: Text('已跳过恰饭'),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('cached_sponsor_child')), findsOneWidget);

        // Hide with null overlay -> cached child stays mounted mid-exit!
        await tester.pumpWidget(buildBar(visible: false, overlay: null));
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.byKey(const Key('cached_sponsor_child')), findsOneWidget);

        // After exit animation finishes, cache clears cleanly.
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.byKey(const Key('cached_sponsor_child')), findsNothing);
      },
    );

    test('SponsorSegment colors and OmniTheme SnackBarTheme match Stage 43 spec',
        () {
      expect(
        SponsorSegment.colorForCategory('sponsor'),
        const Color(0xFF22C55E),
      );
      expect(
        SponsorSegment.colorForCategory('outro'),
        const Color(0xFF818CF8),
      );

      for (final theme in <ThemeData>[OmniTheme.light(), OmniTheme.dark()]) {
        expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
        expect(theme.snackBarTheme.width, 340);
      }
    });

    testWidgets('SponsorBlock settings page auto-saves on toggle', (tester) async {
      final storage = MemoryKeyValueStorage();
      final bus = OmniEventBus();
      final player = NoopPlayerController();
      final ctx = OmniModuleContext(
        eventBus: bus,
        playerController: player,
        storage: storage,
      );
      final module = SponsorBlockModule(service: _Stage43StubSponsorService());
      await module.onInit(ctx);
      addTearDown(() async {
        await module.onDispose();
        await player.dispose();
        await bus.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: Builder(
            builder: (context) => module.buildSettingsPage(context)!,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(module.autoSkipSuspect, isFalse);
      await tester.tap(find.text('疑似推广也自动跳过'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(module.autoSkipSuspect, isTrue);
    });
  });
}
