import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_glass_theme.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/glass/omni_glass.dart';

class _Phase1FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    return const ApiSuccess<OmniUserProfile>(OmniUserProfile.guest);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Phase1FakePlayer implements OmniPlayerController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 25 Phase 1 - BiliPai Design System & Liquid Glass', () {
    test('Default accent is BiliPai pink and 25 presets are registered', () {
      expect(OmniThemeTokens.brandAccent.toARGB32(), 0xFFFA7298);
      expect(OmniThemeTokens.accentPresets.length, 25);
      expect(OmniThemeTokens.accentPresets.first.id, 'bili_pink');
      expect(OmniThemeTokens.accentPresets.first.color.toARGB32(), 0xFFFA7298);
      expect(OmniThemeTokens.accentPresets[1].id, 'classic_blue');
      expect(OmniThemeTokens.accentPresets[1].color.toARGB32(), 0xFF007AFF);
    });

    test('OmniTheme registers Proposal A palettes and OmniGlassThemeExtension', () {
      final light = OmniTheme.light();
      expect(light.scaffoldBackgroundColor.toARGB32(), 0xFFF8FAFF);
      final lightGlass = light.extension<OmniGlassThemeExtension>();
      expect(lightGlass, isNotNull);
      expect(lightGlass!.enabled, isTrue);
      expect(lightGlass.strength, OmniGlassStrength.standard);
      expect(lightGlass.effectiveBlurSigma, 12.0);

      final dark = OmniTheme.dark(
        liquidGlassEnabled: false,
        glassStrength: OmniGlassStrength.strong,
      );
      expect(dark.scaffoldBackgroundColor.toARGB32(), 0xFF0F1219);
      final darkGlass = dark.extension<OmniGlassThemeExtension>();
      expect(darkGlass, isNotNull);
      expect(darkGlass!.enabled, isFalse);
      expect(darkGlass.effectiveBlurSigma, 0.0);
    });

    test('AppController defaults and persists Liquid Glass preferences', () async {
      final storage = MemoryKeyValueStorage();
      final controller = AppController(
        storage: storage,
        apiService: _Phase1FakeApi(),
      );
      await controller.init(skipNetworkAuthRefresh: true);

      expect(controller.accentColorValue, 0xFFFA7298);
      expect(controller.liquidGlassEnabled, isTrue);
      expect(controller.glassStrength, OmniGlassStrength.standard);

      await controller.setLiquidGlassEnabled(false);
      await controller.setGlassStrength(OmniGlassStrength.subtle);

      final restored = AppController(
        storage: storage,
        apiService: _Phase1FakeApi(),
      );
      await restored.init(skipNetworkAuthRefresh: true);

      expect(restored.liquidGlassEnabled, isFalse);
      expect(restored.glassStrength, OmniGlassStrength.subtle);
    });

    testWidgets('OmniGlassSurface toggles BackdropFilter cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: OmniTheme.light(liquidGlassEnabled: true),
          home: const Scaffold(
            body: OmniGlassSurface(
              child: Text('Glass On'),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: OmniTheme.light(liquidGlassEnabled: false),
          home: const Scaffold(
            body: OmniGlassSurface(
              child: Text('Glass Off'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('OmniGlassCapsuleBar renders items and invokes onChanged',
        (tester) async {
      var selected = 'recommend';
      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(),
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Center(
                  child: OmniGlassCapsuleBar<String>(
                    selectedValue: selected,
                    items: const <OmniGlassCapsuleItem<String>>[
                      OmniGlassCapsuleItem<String>(
                        value: 'recommend',
                        label: '推荐',
                      ),
                      OmniGlassCapsuleItem<String>(
                        value: 'dynamics',
                        label: '关注',
                      ),
                      OmniGlassCapsuleItem<String>(
                        value: 'hot',
                        label: '热门',
                        badge: '99+',
                      ),
                    ],
                    onChanged: (v) => setState(() => selected = v),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('推荐'), findsOneWidget);
      expect(find.text('关注'), findsOneWidget);
      expect(find.text('热门'), findsOneWidget);

      await tester.tap(find.text('关注'));
      await tester.pumpAndSettle();
      expect(selected, 'dynamics');
    });

    testWidgets('SettingsPage toggles Liquid Glass and strength selector',
        (tester) async {
      final storage = MemoryKeyValueStorage();
      final api = _Phase1FakeApi();
      final app = AppController(storage: storage, apiService: api);
      await app.init(skipNetworkAuthRefresh: true);
      final bus = OmniEventBus();
      final registry = ModuleRegistry(
        moduleContext: OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: _Phase1FakePlayer(),
          storage: storage,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: OmniTheme.light(
            liquidGlassEnabled: app.liquidGlassEnabled,
            glassStrength: app.glassStrength,
          ),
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

      final toggle = find.byKey(const Key('setting_liquid_glass_enabled'));
      final strengthBar = find.byKey(const Key('setting_liquid_glass_strength'));
      expect(toggle, findsOneWidget);
      expect(strengthBar, findsOneWidget);

      await tester.scrollUntilVisible(
        toggle,
        300.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(app.liquidGlassEnabled, isFalse);
      expect(find.byKey(const Key('setting_liquid_glass_strength')), findsNothing);

      bus.dispose();
    });
  });
}
