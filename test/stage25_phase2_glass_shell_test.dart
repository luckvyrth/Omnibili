import 'package:flutter/material.dart';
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
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/glass/omni_glass.dart';
import 'package:omnibili/ui/widgets/search/omni_search_popover.dart';

class _Phase2FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = true;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    return const ApiSuccess<OmniUserProfile>(
      OmniUserProfile(mid: 1, uname: 'LuLuck', faceUrl: '', isLogin: true),
    );
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  Future<ApiResult<List<OmniHotSearchWord>>> fetchHotSearchWords() async {
    return const ApiSuccess<List<OmniHotSearchWord>>(<OmniHotSearchWord>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  Future<ApiResult<List<OmniVideoItem>>> searchVideosFiltered({
    required String keyword,
    int page = 1,
    OmniSearchOrder order = OmniSearchOrder.totalrank,
    OmniSearchDuration duration = OmniSearchDuration.all,
  }) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    return const ApiSuccess<List<OmniUserSearchItem>>(<OmniUserSearchItem>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Phase2FakePlayer implements OmniPlayerController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 25 Phase 2 - Floating Frosted Shell & Glass Chrome', () {
    Future<({AppController app, OmniEventBus bus, ModuleRegistry reg, _Phase2FakeApi api})>
        createEnv({bool glassEnabled = true}) async {
      final storage = MemoryKeyValueStorage();
      final api = _Phase2FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init(skipNetworkAuthRefresh: true);
      await app.setLiquidGlassEnabled(glassEnabled);
      await app.setSidebarSectionVisible('recommend', true);
      final bus = OmniEventBus();
      final reg = ModuleRegistry(
        moduleContext: OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: _Phase2FakePlayer(),
          storage: storage,
        ),
      );
      return (app: app, bus: bus, reg: reg, api: api);
    }

    testWidgets(
      'DesktopShell renders frosted sidebar and search capsule with BackdropFilter toggle',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final env = await createEnv(glassEnabled: true);
        addTearDown(env.bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(
              liquidGlassEnabled: env.app.liquidGlassEnabled,
              glassStrength: env.app.glassStrength,
            ),
            home: DesktopShell(
              appController: env.app,
              apiService: env.api,
              eventBus: env.bus,
              moduleContext: OmniModuleContext(
                apiService: env.api,
                eventBus: env.bus,
                playerController: _Phase2FakePlayer(),
              ),
              registry: env.reg,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('frosted_sidebar')), findsOneWidget);
        expect(find.byKey(const Key('top_search_capsule')), findsOneWidget);
        expect(find.byType(BackdropFilter), findsWidgets);

        await env.app.setLiquidGlassEnabled(false);
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(
              liquidGlassEnabled: env.app.liquidGlassEnabled,
              glassStrength: env.app.glassStrength,
            ),
            home: DesktopShell(
              appController: env.app,
              apiService: env.api,
              eventBus: env.bus,
              moduleContext: OmniModuleContext(
                apiService: env.api,
                eventBus: env.bus,
                playerController: _Phase2FakePlayer(),
              ),
              registry: env.reg,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'DesktopShell uses OmniGlassCapsuleBar for Discovery and Search tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final env = await createEnv(glassEnabled: true);
        addTearDown(env.bus.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: DesktopShell(
              appController: env.app,
              apiService: env.api,
              eventBus: env.bus,
              moduleContext: OmniModuleContext(
                apiService: env.api,
                eventBus: env.bus,
                playerController: _Phase2FakePlayer(),
              ),
              registry: env.reg,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('nav_section_recommend')));
        await tester.pumpAndSettle();
        expect(find.byType(OmniGlassCapsuleBar<int>), findsOneWidget);
        expect(find.byKey(const Key('discovery_tab_hot')), findsOneWidget);

        await tester.enterText(find.byKey(const Key('top_search_field')), 'Flutter');
        await tester.tap(find.byKey(const Key('top_search_submit')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byKey(const Key('search_tab_video')), findsOneWidget);
        expect(find.byKey(const Key('search_tab_article')), findsOneWidget);
        await tester.tap(find.byKey(const Key('search_tab_user')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      },
    );

    testWidgets(
      'DesktopShell renders cleanly in compact 640x420 window in light and dark modes',
      (tester) async {
        tester.view.physicalSize = const Size(640, 420);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final env = await createEnv(glassEnabled: true);
        addTearDown(env.bus.dispose);

        for (final theme in [OmniTheme.light(), OmniTheme.dark()]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: DesktopShell(
                appController: env.app,
                apiService: env.api,
                eventBus: env.bus,
                moduleContext: OmniModuleContext(
                  apiService: env.api,
                  eventBus: env.bus,
                  playerController: _Phase2FakePlayer(),
                ),
                registry: env.reg,
                enableNativeFullscreen: false,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('frosted_sidebar')), findsOneWidget);
        }
      },
    );

    testWidgets(
      'OmniSearchPopover renders inside OmniGlassSurface and clears history',
      (tester) async {
        final env = await createEnv(glassEnabled: true);
        addTearDown(env.bus.dispose);
        await env.app.addSearchHistory('BiliPai');

        String? tappedKeyword;
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: env.app,
                builder: (context, _) => OmniSearchPopover(
                  appController: env.app,
                  hotWords: const <OmniHotSearchWord>[
                    OmniHotSearchWord(keyword: '热门词', showName: '热门词'),
                  ],
                  onSelectKeyword: (kw) => tappedKeyword = kw,
                  onClose: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OmniGlassSurface), findsOneWidget);
        expect(find.byKey(const Key('search_history_chip_BiliPai')), findsOneWidget);

        await tester.tap(find.byKey(const Key('search_history_chip_BiliPai')));
        expect(tappedKeyword, 'BiliPai');

        await tester.tap(find.byKey(const Key('search_history_clear_btn')));
        await tester.pumpAndSettle();
        expect(env.app.searchHistory, isEmpty);
      },
    );
  });
}
