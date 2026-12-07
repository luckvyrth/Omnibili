import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/player/omni_pbp_progress_bar.dart';

class _Stage29FakeApi implements BiliApiService {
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
  group('Stage 29 - 12 Progress Bar Styles, Sponsor Segments & Settings Preview', () {
    test(
      'AppController persists all 12 progressBarStyle values and detail toggles',
      () async {
        final storage = MemoryKeyValueStorage();
        final app = AppController(storage: storage, apiService: _Stage29FakeApi());
        await app.init(skipNetworkAuthRefresh: true);

        expect(app.progressBarStyle, OmniProgressBarStyle.classic);
        expect(app.progressBarAutoHideThumb, isFalse);
        expect(app.progressBarBottomHairline, isTrue);
        expect(app.progressBarShowSponsorSegments, isTrue);

        for (final s in OmniProgressBarStyle.values) {
          await app.setProgressBarStyle(s);
          expect(app.progressBarStyle, s);
        }
        await app.setProgressBarAutoHideThumb(true);
        await app.setProgressBarBottomHairline(false);
        await app.setProgressBarShowSponsorSegments(false);

        final reloaded = AppController(
          storage: storage,
          apiService: _Stage29FakeApi(),
        );
        await reloaded.init(skipNetworkAuthRefresh: true);
        expect(reloaded.progressBarStyle, OmniProgressBarStyle.dotMatrix);
        expect(reloaded.progressBarAutoHideThumb, isTrue);
        expect(reloaded.progressBarBottomHairline, isFalse);
        expect(reloaded.progressBarShowSponsorSegments, isFalse);
      },
    );

    testWidgets(
      'OmniPbpProgressBar renders all 12 styles, SponsorBlock hover label, and OmniBottomHairlineProgressBar',
      (tester) async {
        const highEnergy = OmniHighEnergyData(
          stepSeconds: 20,
          events: <double>[10, 30, 70, 90, 50, 20],
        );
        const chapters = <OmniVideoChapter>[
          OmniVideoChapter(fromSeconds: 0, toSeconds: 50, title: 'P1'),
          OmniVideoChapter(fromSeconds: 50, toSeconds: 100, title: 'P2'),
        ];
        const segments = <OmniProgressHighlightSegment>[
          OmniProgressHighlightSegment(
            startSeconds: 40,
            endSeconds: 60,
            color: Color(0xFF00D400),
            label: '商业恰饭',
          ),
        ];

        for (final style in OmniProgressBarStyle.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: OmniTheme.dark(),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 600,
                    child: OmniPbpProgressBar(
                      position: const Duration(seconds: 30),
                      duration: const Duration(seconds: 100),
                      highEnergyData: highEnergy,
                      chapters: chapters,
                      style: style,
                      highlightSegments: segments,
                      onInteract: () {},
                      onSeek: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            find.byKey(Key('player_progress_style_${style.storageValue}')),
            findsOneWidget,
          );
          if (style == OmniProgressBarStyle.biliTv) {
            expect(
              find.byKey(const Key('progress_bili_tv_thumb')),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);
        }

        // Hover over SponsorBlock segment at 50% (50s) -> shows sponsor label
        final sliderBox = tester.getRect(find.byType(Slider));
        final gesture = await tester.createGesture();
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();
        await gesture.moveTo(sliderBox.center);
        await tester.pump();
        expect(find.byKey(const Key('player_scrub_preview')), findsOneWidget);
        expect(
          find.byKey(const Key('player_scrub_sponsor_label')),
          findsOneWidget,
        );
        expect(find.text('空降助手 · 商业恰饭'), findsOneWidget);

        // Persistent bottom hairline bar renders cleanly
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: OmniBottomHairlineProgressBar(
                position: Duration(seconds: 35),
                duration: Duration(seconds: 100),
                accentColor: Color(0xFFFB7299),
                highlightSegments: segments,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const Key('player_bottom_hairline_bar')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SettingsPage exposes live progress bar preview, 12 style chips, and detail toggles',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage29FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final ctx = OmniModuleContext(
          apiService: api,
          eventBus: bus,
          playerController: NoopPlayerController(),
          storage: storage,
        );
        final reg = ModuleRegistry(moduleContext: ctx);
        addTearDown(() async {
          app.dispose();
          await bus.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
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

        final preview = find.byKey(const Key('settings_progress_bar_preview'));
        await tester.ensureVisible(preview);
        await tester.pump();
        expect(preview, findsOneWidget);

        final md3WavyChip = find.byKey(const Key('progress_style_md3_wavy'));
        await tester.ensureVisible(md3WavyChip);
        await tester.tap(md3WavyChip);
        await tester.pump();
        expect(app.progressBarStyle, OmniProgressBarStyle.md3Wavy);
        expect(
          find.byKey(const Key('player_progress_style_md3_wavy')),
          findsOneWidget,
        );

        final hairlineToggle = find.byKey(
          const Key('settings_progress_hairline_preview_toggle'),
        );
        await tester.ensureVisible(hairlineToggle);
        await tester.pump();
        await tester.tap(hairlineToggle);
        await tester.pump();
        expect(
          find.byKey(const Key('player_bottom_hairline_bar')),
          findsOneWidget,
        );

        final autoHideSwitch = find.byKey(
          const Key('setting_progress_auto_hide_thumb'),
        );
        await tester.ensureVisible(autoHideSwitch);
        await tester.pump();
        await tester.tap(autoHideSwitch);
        await tester.pump();
        expect(app.progressBarAutoHideThumb, isTrue);
      },
    );
  });
}
