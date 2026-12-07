import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/player/omni_videoshot_cache.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/pages/settings_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_card_action_scope.dart';
import 'package:omnibili/ui/widgets/omni_video_card.dart';
import 'package:omnibili/ui/widgets/omni_video_grid.dart';

class _Stage33FakeApi implements BiliApiService {
  @override
  bool isLoggedIn = false;

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<void> initialize() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

OmniVideoShotData _sampleShot() => const OmniVideoShotData(
      imgXLen: 2,
      imgYLen: 2,
      imgXSize: 160,
      imgYSize: 90,
      images: <String>['https://i0.hdslb.com/bfs/videoshot/sample.jpg'],
      indexSeconds: <int>[0, 30, 60, 90],
    );

void main() {
  group('Stage 33 - Card Density & Hover Timeline Thumbnail Preview', () {
    test(
      'OmniVideoShotCache bounds LRU entries, coalesces concurrent requests, and caches misses',
      () async {
        final cache = OmniVideoShotCache(maxEntries: 2);
        final completer = Completer<OmniVideoShotData?>();
        var callsA = 0;

        // Coalesce concurrent requests for BV1a.
        final f1 = cache.fetchOrGet(
          bvid: 'BV1a',
          cid: 0,
          fetcher: (_, _) {
            callsA++;
            return completer.future;
          },
        );
        final f2 = cache.fetchOrGet(
          bvid: 'BV1a',
          cid: 0,
          fetcher: (_, _) {
            callsA++;
            return completer.future;
          },
        );
        completer.complete(_sampleShot());
        final results = await Future.wait(<Future<OmniVideoShotData?>>[f1, f2]);
        expect(callsA, 1);
        expect(results[0], isNotNull);
        expect(results[1], isNotNull);

        // Misses (null) are cached and never re-fetched.
        var callsMiss = 0;
        await cache.fetchOrGet(
          bvid: 'BV1miss',
          cid: 0,
          fetcher: (_, _) async {
            callsMiss++;
            return null;
          },
        );
        await cache.fetchOrGet(
          bvid: 'BV1miss',
          cid: 0,
          fetcher: (_, _) async {
            callsMiss++;
            return null;
          },
        );
        expect(callsMiss, 1);
        expect(cache.length, 2);

        // Promote BV1a via peek() before inserting BV1c -> BV1miss is evicted.
        expect(cache.peek('BV1a'), isNotNull);
        await cache.fetchOrGet(
          bvid: 'BV1c',
          cid: 0,
          fetcher: (_, _) async => _sampleShot(),
        );
        expect(cache.length, 2);
        expect(cache.containsKey('BV1a'), isTrue);
        expect(cache.containsKey('BV1c'), isTrue);
        expect(cache.containsKey('BV1miss'), isFalse);
      },
    );

    test(
      'OmniCardDensity computes columns and AppController persists density & hover preview',
      () async {
        expect(OmniCardDensity.compact.columnsForWidth(1440), 6);
        expect(OmniCardDensity.standard.columnsForWidth(1440), 5);
        expect(OmniCardDensity.comfortable.columnsForWidth(1440), 4);
        expect(OmniCardDensity.compact.columnsForWidth(600), 3);
        expect(OmniCardDensity.comfortable.columnsForWidth(600), 1);

        final storage = MemoryKeyValueStorage();
        final api = _Stage33FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        addTearDown(app.dispose);

        expect(app.cardDensity, OmniCardDensity.standard);
        expect(app.cardHoverPreviewEnabled, isTrue);

        await app.setCardDensity(OmniCardDensity.compact);
        await app.setCardHoverPreviewEnabled(false);

        final reloaded = AppController(storage: storage, apiService: api);
        await reloaded.init(skipNetworkAuthRefresh: true);
        addTearDown(reloaded.dispose);
        expect(reloaded.cardDensity, OmniCardDensity.compact);
        expect(reloaded.cardHoverPreviewEnabled, isFalse);
      },
    );

    testWidgets(
      'OmniVideoCard debounces hover preview, scrubs timeline sprite, and respects disabled flag',
      (WidgetTester tester) async {
        final cache = OmniVideoShotCache(maxEntries: 8);
        var resolveCalls = 0;
        const item = OmniVideoItem(
          bvid: 'BV1hover',
          aid: 1,
          cid: 0,
          title: '悬停预览缩略图测试视频',
          coverUrl: '',
          authorName: '测试UP',
          authorMid: 10,
          durationSeconds: 120,
          viewCount: 5000,
        );

        Widget buildCard({required bool previewEnabled}) {
          return MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 300,
                  child: OmniCardActionScope(
                    cardHoverPreviewEnabled: previewEnabled,
                    peekVideoShot: cache.peek,
                    resolveVideoShot: (bvid, cid) => cache.fetchOrGet(
                      bvid: bvid,
                      cid: cid,
                      fetcher: (_, _) async {
                        resolveCalls++;
                        return _sampleShot();
                      },
                    ),
                    child: OmniVideoCard(
                      item: item,
                      hoverPreviewDelay: const Duration(milliseconds: 100),
                      onTap: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildCard(previewEnabled: true));
        final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);

        final cardRect = tester.getRect(find.byType(OmniVideoCard));
        final coverCenter = Offset(cardRect.center.dx, cardRect.top + 80);

        // Quick enter + exit before 100ms delay -> 0 network requests.
        await gesture.moveTo(coverCenter);
        await tester.pump(const Duration(milliseconds: 40));
        await gesture.moveTo(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 120));
        expect(resolveCalls, 0);

        // Hover >= 100ms -> resolves once, shows sprite + scrub bar + live time.
        await gesture.moveTo(coverCenter);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump();
        expect(resolveCalls, 1);
        expect(find.byKey(const Key('card_hover_sprite_BV1hover')), findsOneWidget);
        expect(
          find.byKey(const Key('card_hover_scrub_bar_BV1hover')),
          findsOneWidget,
        );
        expect(find.text('01:00 / 02:00'), findsOneWidget);

        // Exiting hides sprite overlay.
        await gesture.moveTo(const Offset(5, 5));
        await tester.pump();
        expect(find.byKey(const Key('card_hover_sprite_BV1hover')), findsNothing);
        expect(find.text('02:00'), findsOneWidget);

        // Disabled setting suppresses fetch completely.
        cache.clear();
        resolveCalls = 0;
        await tester.pumpWidget(buildCard(previewEnabled: false));
        await gesture.moveTo(coverCenter);
        await tester.pump(const Duration(milliseconds: 150));
        expect(resolveCalls, 0);
        expect(find.byKey(const Key('card_hover_sprite_BV1hover')), findsNothing);
      },
    );

    testWidgets(
      'OmniVideoGrid renders cleanly without overflow across all 3 densities and 640x420 compact viewport',
      (WidgetTester tester) async {
        final items = List.generate(
          6,
          (i) => OmniVideoItem(
            bvid: 'BV1grid0$i',
            aid: i + 1,
            cid: 100 + i,
            title: '密度网格测试视频标题 $i',
            coverUrl: '',
            authorName: 'UP$i',
            authorMid: 100 + i,
            durationSeconds: 95,
            viewCount: 12345,
          ),
        );

        for (final size in const <Size>[Size(1280, 800), Size(640, 420)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          for (final density in OmniCardDensity.values) {
            await tester.pumpWidget(
              MaterialApp(
                theme: OmniTheme.light(),
                home: Scaffold(
                  body: OmniCardActionScope(
                    cardDensity: density,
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
            expect(tester.takeException(), isNull);
          }
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'SettingsPage exposes card density preview, 3 density chips, and hover preview toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final storage = MemoryKeyValueStorage();
        final api = _Stage33FakeApi();
        final app = AppController(storage: storage, apiService: api);
        await app.init(skipNetworkAuthRefresh: true);
        final bus = OmniEventBus();
        final reg = ModuleRegistry(
          moduleContext: OmniModuleContext(
            apiService: api,
            eventBus: bus,
            playerController: NoopPlayerController(),
            storage: storage,
          ),
        );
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

        final preview = find.byKey(const Key('settings_card_density_preview'));
        await tester.ensureVisible(preview);
        await tester.pumpAndSettle();
        expect(preview, findsOneWidget);

        for (final d in OmniCardDensity.values) {
          expect(find.byKey(Key('card_density_${d.storageValue}')), findsOneWidget);
        }

        final compactChip = find.byKey(const Key('card_density_compact'));
        await tester.ensureVisible(compactChip);
        await tester.pumpAndSettle();
        await tester.tap(compactChip);
        await tester.pump();
        expect(app.cardDensity, OmniCardDensity.compact);

        final hoverSwitch = find.byKey(
          const Key('settings_card_hover_preview_switch'),
        );
        await tester.ensureVisible(hoverSwitch);
        await tester.pumpAndSettle();
        await tester.tap(hoverSwitch);
        await tester.pump();
        expect(app.cardHoverPreviewEnabled, isFalse);
      },
    );
  });
}
