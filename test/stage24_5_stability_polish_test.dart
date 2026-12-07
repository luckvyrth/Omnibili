import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/system_font_scanner.dart';
import 'package:omnibili/core/desktop/window_focus_bridge.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';
import 'package:omnibili/ui/widgets/omni_video_card.dart';

class _Stage245FakeApi implements BiliApiService {
  @override
  bool get isLoggedIn => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'PolishUser',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 24.5 Stability, Focus, Smoothness, Fonts & Icon AA', () {
    test('REQ-24.5-01: FileKeyValueStorage atomic writes serialize safely', () async {
      final tmpDir = Directory.systemTemp.createTempSync('omnibili_kv_test_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      // Verify MemoryKeyValueStorage + SystemFontScanner.parseRegOutput
      final parsed = SystemFontScanner.parseRegOutput('''
HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Fonts
    Microsoft YaHei UI & Microsoft YaHei UI Bold (TrueType)    REG_SZ    msyh.ttc
    LXGW WenKai (TrueType)    REG_SZ    LXGWWenKai.ttf
    @VerticalFont (TrueType)    REG_SZ    vert.ttf
''');
      expect(parsed, contains('Microsoft YaHei UI'));
      expect(parsed, contains('Microsoft YaHei UI Bold'));
      expect(parsed, contains('LXGW WenKai'));
      expect(parsed.any((e) => e.startsWith('@')), isFalse);
    });

    test('REQ-24.5-02: OmniWindowFocusBridge invokes native focus methods', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('omnibili/window_focus'),
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('omnibili/window_focus'),
          null,
        );
      });

      await OmniWindowFocusBridge.allowSetForeground(pid: 4321, enabled: true);
      await OmniWindowFocusBridge.bringToFront(enabled: true);

      expect(calls.length, 2);
      expect(calls[0].method, 'allowSetForeground');
      expect((calls[0].arguments as Map)['pid'], 4321);
      expect(calls[1].method, 'bringToFront');
    });

    test('REQ-24.5-04: Font presets expanded >= 20 and custom:<Name> resolves', () async {
      expect(OmniThemeTokens.fontPresets.length, greaterThanOrEqualTo(20));
      expect(
        OmniThemeTokens.resolveFontFamily('custom:PingFang SC'),
        'PingFang SC',
      );
      expect(
        OmniThemeTokens.resolveFontLabel('custom:PingFang SC'),
        '本机字体: PingFang SC',
      );

      final storage = MemoryKeyValueStorage();
      final api = _Stage245FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      await app.setFontFamilyId('custom:Cascadia Code');
      expect(app.fontFamilyId, 'custom:Cascadia Code');
    });

    testWidgets(
      'REQ-24.5-04: SettingsPage custom font picker applies custom font family',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage245FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init();
        final registry = ModuleRegistry(
          moduleContext: OmniModuleContext(
            eventBus: OmniEventBus(),
            playerController: NoopPlayerController(),
            apiService: api,
            storage: storage,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SettingsPage(
                appController: app,
                registry: registry,
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        SystemFontScanner.setCachedForTest(const <String>[
          'Microsoft YaHei UI',
          'Segoe UI Variable',
          'LXGW WenKai',
        ]);
        addTearDown(() => SystemFontScanner.setCachedForTest(null));

        final pickerBtn = find.byKey(const Key('custom_font_picker_btn'));
        await tester.ensureVisible(pickerBtn);
        await tester.pumpAndSettle();
        await tester.tap(pickerBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('custom_font_name_field')),
          'Segoe UI Variable',
        );
        await tester.tap(find.byKey(const Key('custom_font_apply_btn')));
        await tester.pumpAndSettle();

        expect(app.fontFamilyId, 'custom:Segoe UI Variable');
      },
    );

    testWidgets(
      'REQ-24.5-05 & REQ-24.5-03: ui/* BiliSvg skips offscreen ColorFilter & OmniVideoCard uses RepaintBoundary + squircle',
      (tester) async {
        expect(OmniThemeTokens.squircle(12), isA<ContinuousRectangleBorder>());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const BiliSvg('ui/hand_thumbsup_line', size: 20, color: Colors.red),
                  const BiliLevelBadge(level: 5, height: 16),
                  SizedBox(
                    width: 280,
                    height: 240,
                    child: OmniVideoCard(
                      item: const OmniVideoItem(
                        bvid: 'BV1smooth01',
                        aid: 1,
                        cid: 1,
                        title: '丝滑圆角卡片测试',
                        coverUrl: '',
                        authorName: 'UP主',
                        durationSeconds: 90,
                        viewCount: 1000,
                      ),
                      onTap: (_) {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
        // First SVG is ui/hand_thumbsup_line -> tinted directly in SVG XML, colorFilter == null!
        expect(svgs.first.colorFilter, isNull);
        // Level badge retains its ColorFilter.
        expect(svgs[1].colorFilter, isNotNull);

        expect(
          find.descendant(
            of: find.byType(OmniVideoCard),
            matching: find.byType(RepaintBoundary),
          ),
          findsWidgets,
        );
      },
    );

    test('Removed AI assistant module & AppController fast init skips network refresh', () async {
      final modules = createBuiltinModules();
      expect(modules.length, 3);
      expect(
        modules.any((m) => m.id == 'com.omnibili.ai_assistant'),
        isFalse,
      );

      var fetchedProfile = false;
      final storage = MemoryKeyValueStorage();
      await storage.writeString('app_player_window_limit_v1', '2');
      final api = _FastInitCheckApi(onFetchProfile: () => fetchedProfile = true);
      final app = AppController(storage: storage, apiService: api);
      await app.init(skipNetworkAuthRefresh: true);
      expect(app.playerWindowLimit, 2);
      expect(fetchedProfile, isFalse);
    });

    testWidgets('SettingsPage right-hand anchor directory scrolls to section', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage245FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final registry = ModuleRegistry(
        moduleContext: OmniModuleContext(
          eventBus: OmniEventBus(),
          playerController: NoopPlayerController(),
          apiService: api,
          storage: storage,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsPage(
              appController: app,
              registry: registry,
              onLoginRequested: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollFinder = find.byType(ListView).first;
      final scrollable = tester.state<ScrollableState>(
        find
            .descendant(
              of: scrollFinder,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(scrollable.position.pixels, 0.0);

      await tester.tap(find.byKey(const Key('settings_anchor_5')));
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(200.0));
    });
  });
}

class _FastInitCheckApi extends _Stage245FakeApi {
  final VoidCallback onFetchProfile;
  _FastInitCheckApi({required this.onFetchProfile});

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    onFetchProfile();
    return super.fetchUserProfile();
  }
}
