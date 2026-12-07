import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/desktop/window_tray_coordinator.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/network/omni_cookie_store.dart';
import 'package:omnibili/core/network/omni_http_client.dart';
import 'package:omnibili/core/network/proxy_router.dart';
import 'package:omnibili/core/player/danmaku_pipeline.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/ui/shell/desktop_shell.dart';
import 'package:omnibili/ui/widgets/bili_icons.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _FakeWindowAdapter implements DesktopWindowAdapter {
  final List<String> log;
  _FakeWindowAdapter(this.log);

  @override
  Future<void> destroy() async => log.add('window.destroy');

  @override
  Future<void> focus() async => log.add('window.focus');

  @override
  Future<void> hide() async => log.add('window.hide');

  @override
  Future<void> setPreventClose(bool preventClose) async =>
      log.add('window.setPreventClose($preventClose)');

  @override
  Future<void> setSkipTaskbar(bool skip) async =>
      log.add('window.setSkipTaskbar($skip)');

  @override
  Future<void> show() async => log.add('window.show');
}

class _FakeTrayAdapter implements DesktopTrayAdapter {
  final List<String> log;
  _FakeTrayAdapter(this.log);

  @override
  Future<void> destroyTray() async => log.add('tray.destroy');

  @override
  Future<void> initTray({
    required String iconPath,
    required String tooltip,
    required Future<void> Function(String key) onMenuItemClick,
    required Future<void> Function() onLeftClick,
  }) async {
    log.add('tray.init($iconPath,$tooltip)');
  }
}

class _ThrowingAsyncFilter extends DanmakuFilter {
  @override
  String get id => 'test.throwing_async';

  @override
  List<DanmakuItem> apply(List<DanmakuItem> items) => items;

  @override
  Future<List<DanmakuItem>> applyAsync(List<DanmakuItem> items) async {
    throw StateError('Simulated async filter crash');
  }
}

class _SpyEventBus extends OmniEventBus {
  @override
  void emit(OmniEvent event) {}
}

class _SearchEvictionFakeApi implements BiliApiService {
  int searchCalls = 0;

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async {
    return const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async {
    searchCalls++;
    return ApiSuccess<List<OmniVideoItem>>(
      <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1search$searchCalls',
          title: '搜索结果: $keyword',
          coverUrl: '',
          authorName: '测试UP',
          durationSeconds: 120,
        ),
      ],
      hasMore: false,
    );
  }

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async =>
      const ApiSuccess<List<OmniUserSearchItem>>(<OmniUserSearchItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[]);

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async =>
      const ApiSuccess<OmniAuthorCard>(
        OmniAuthorCard(mid: 1, name: '测试UP', faceUrl: ''),
      );

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async =>
      ApiSuccess<bool>(follow);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('ProxyRouter HTTP/2 & SOCKS5 parsing', () {
    test('parses http, https, socks5, socks5h, auth, and rejects invalid schemes',
        () {
      final socks = parseProxyUrl('socks5://user:p%40ss@127.0.0.1:1080');
      expect(socks, isNotNull);
      expect(socks!.scheme, ProxyScheme.socks5);
      expect(socks.isSocks5, isTrue);
      expect(socks.host, '127.0.0.1');
      expect(socks.port, 1080);
      expect(socks.username, 'user');
      expect(socks.password, 'p@ss');

      final socks5h = parseProxyUrl('socks5h://localhost:1081');
      expect(socks5h?.scheme, ProxyScheme.socks5);
      expect(socks5h?.hostPort, 'localhost:1081');

      final bare = parseProxyUrl('127.0.0.1:7890');
      expect(bare?.scheme, ProxyScheme.http);
      expect(bare?.isSocks5, isFalse);

      expect(parseProxyUrl('ftp://127.0.0.1:21'), isNull);
      expect(isValidProxyUrl('socks5://127.0.0.1:1080'), isTrue);
      expect(isValidProxyUrl('ftp://127.0.0.1:21'), isFalse);
    });

    test('resolveEffectiveProxy respects split-tunneling and system ALL_PROXY',
        () {
      final biliUri = Uri.parse('https://api.bilibili.com/x/web-interface/nav');
      final openAiUri = Uri.parse('https://api.openai.com/v1/chat/completions');

      const customSocks = NetworkConfig(
        proxyMode: ProxyMode.custom,
        customProxyUrl: 'socks5://127.0.0.1:1080',
        splitTunnelBiliDirect: true,
      );
      expect(resolveEffectiveProxy(biliUri, customSocks), isNull);
      expect(
        resolveEffectiveProxy(openAiUri, customSocks)?.scheme,
        ProxyScheme.socks5,
      );

      const systemConfig = NetworkConfig(
        proxyMode: ProxyMode.system,
        splitTunnelBiliDirect: true,
      );
      final sysProxy = resolveEffectiveProxy(
        openAiUri,
        systemConfig,
        environment: const <String, String>{
          'ALL_PROXY': 'socks5://127.0.0.1:1088',
        },
      );
      expect(sysProxy?.scheme, ProxyScheme.socks5);
      expect(sysProxy?.port, 1088);
    });
  });

  group('OmniHttpClient decompression & routing', () {
    test('decompresses gzip, deflate, plain, and empty bodies safely', () {
      final jsonBytes = utf8.encode('{"code":0,"message":"ok"}');
      final gzipped = gzip.encode(jsonBytes);
      final deflated = zlib.encode(jsonBytes);

      expect(
        utf8.decode(
          OmniHttpClient.decompressBytes(gzipped, <String, List<String>>{
            'Content-Encoding': <String>['gzip'],
          }),
        ),
        '{"code":0,"message":"ok"}',
      );
      expect(
        utf8.decode(
          OmniHttpClient.decompressBytes(deflated, <String, List<String>>{
            'content-encoding': <String>['deflate'],
          }),
        ),
        '{"code":0,"message":"ok"}',
      );
      expect(
        OmniHttpClient.decompressBytes(
          <int>[],
          <String, List<String>>{'content-encoding': <String>['gzip']},
        ),
        isEmpty,
      );
    });

    test('fetches gzipped JSON via OmniRoutingHttpAdapter and switches configs',
        () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        server.listen((request) async {
          final payload = gzip.encode(utf8.encode('{"code":0,"ok":true}'));
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.set('content-type', 'application/json');
          request.response.headers.set('content-encoding', 'gzip');
          request.response.add(payload);
          await request.response.close();
        });

        final client = OmniHttpClient(
          cookieStore: OmniCookieStore(MemoryKeyValueStorage()),
          initialConfig: const NetworkConfig(proxyMode: ProxyMode.direct),
        );
        addTearDown(client.dispose);

        final res = await client.dio.get<Map<String, dynamic>>(
          'http://127.0.0.1:${server.port}/ping',
        );
        expect(res.data?['ok'], isTrue);

        client.updateConfig(
          const NetworkConfig(
            proxyMode: ProxyMode.custom,
            customProxyUrl: 'socks5://127.0.0.1:1080',
          ),
        );
        expect(client.config.customProxyUrl, 'socks5://127.0.0.1:1080');
      }, _RealHttpOverrides());
    });
  });

  group('Background DanmakuPipeline.processAsync', () {
    test('processes 10,000 danmaku and isolates async errors', () async {
      final raw = <DanmakuItem>[
        for (var i = 0; i < 9995; i++)
          DanmakuItem(
            text: '普通弹幕 $i',
            timeSeconds: (i % 600).toDouble(),
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'u$i',
          ),
        for (var i = 0; i < 5; i++)
          DanmakuItem(
            text: '刷屏666',
            timeSeconds: 20.0 + i * 0.5,
            color: 0xFFFFFF,
            mode: 1,
            midHash: 'spam$i',
          ),
      ];

      final merger = DanmakuDuplicateMergerFilter(windowSeconds: 5.0);

      final pipeline = DanmakuPipeline();
      await pipeline.loadAsync(
        raw,
        filters: <DanmakuFilter>[
          _ThrowingAsyncFilter(),
          merger,
        ],
      );

      expect(pipeline.items.any((e) => e.displayText == '刷屏666 ×5'), isTrue);
      expect(pipeline.items.length, 9996);
    });
  });

  group('WindowTrayCoordinator', () {
    test('hides to tray when exitOnWindowClose is false and restores window',
        () async {
      final log = <String>[];
      int? exitedCode;
      final coordinator = WindowTrayCoordinator(
        shouldExitOnClose: () => false,
        disposeActivePlayer: () async => log.add('player.disposeActive'),
        onDestroyCleanup: () async => log.add('app.cleanup'),
        windowAdapter: _FakeWindowAdapter(log),
        trayAdapter: _FakeTrayAdapter(log),
        exitProcess: (code) => exitedCode = code,
      );

      await coordinator.handleWindowClose();
      expect(exitedCode, isNull);
      expect(coordinator.isTrayInitialized, isTrue);
      expect(log, <String>[
        'tray.init(assets/icons/app_icon.ico,Omnibili)',
        'window.setSkipTaskbar(true)',
        'window.hide',
      ]);

      log.clear();
      await coordinator.handleTrayMenuClick(
        WindowTrayCoordinator.showWindowKey,
      );
      expect(log, <String>[
        'window.setSkipTaskbar(false)',
        'window.show',
        'window.focus',
      ]);

      log.clear();
      await coordinator.handleTrayMenuClick(WindowTrayCoordinator.exitAppKey);
      expect(exitedCode, 0);
      expect(log, <String>[
        'window.hide',
        'tray.destroy',
        'player.disposeActive',
        'app.cleanup',
        'window.setPreventClose(false)',
        'window.destroy',
      ]);
    });

    test('ensureTrayInitialized is idempotent and hideWindowKey hides to tray',
        () async {
      final log = <String>[];
      final coordinator = WindowTrayCoordinator(
        shouldExitOnClose: () => true,
        disposeActivePlayer: () async => log.add('player.disposeActive'),
        onDestroyCleanup: () async => log.add('app.cleanup'),
        windowAdapter: _FakeWindowAdapter(log),
        trayAdapter: _FakeTrayAdapter(log),
        exitProcess: (_) {},
      );

      await Future.wait(<Future<void>>[
        coordinator.ensureTrayInitialized(),
        coordinator.ensureTrayInitialized(),
      ]);
      await coordinator.ensureTrayInitialized();
      expect(coordinator.isTrayInitialized, isTrue);
      expect(log, <String>['tray.init(assets/icons/app_icon.ico,Omnibili)']);

      log.clear();
      await coordinator.handleTrayMenuClick(WindowTrayCoordinator.hideWindowKey);
      expect(log, <String>['window.setSkipTaskbar(true)', 'window.hide']);

      log.clear();
      await coordinator.disposeTray();
      await coordinator.disposeTray();
      expect(coordinator.isTrayInitialized, isFalse);
      expect(log, <String>['tray.destroy']);
    });
  });

  group('DesktopShell Search memory eviction', () {
    testWidgets('clears search results and keyword when navigating away',
        (tester) async {
      final storage = MemoryKeyValueStorage();
      final api = _SearchEvictionFakeApi();
      final appController = AppController(storage: storage, apiService: api);
      final eventBus = _SpyEventBus();
      final moduleContext = OmniModuleContext(
        eventBus: eventBus,
        playerController: NoopPlayerController(),
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: moduleContext,
        modules: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DesktopShell(
            appController: appController,
            apiService: api,
            eventBus: eventBus,
            moduleContext: moduleContext,
            registry: registry,
            enableNativeFullscreen: false,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('top_search_field')),
        'Flutter',
      );
      await tester.tap(find.byKey(const Key('top_search_submit')));
      await tester.pump();
      expect(find.text('搜索结果: Flutter'), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_section_settings')));
      await tester.pump();
      expect(find.text('搜索结果: Flutter'), findsNothing);

      final searchField = tester.widget<TextField>(
        find.byKey(const Key('top_search_field')),
      );
      expect(searchField.controller?.text, isEmpty);
    });

    testWidgets(
      'Official Bilibili SVG assets exist, no SvgPicture.string remains, and multi-color badges keep null colorFilter',
      (WidgetTester tester) async {
        final libDir = Directory('lib');
        final svgNames = <String>{};
        final biliSvgRegex = RegExp(
          r'''BiliSvg\(\s*['"]([a-zA-Z0-9_/-]+)['"]''',
        );
        final stringSvgRegex = RegExp(r'SvgPicture\.string\(');

        for (final entity in libDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final content = entity.readAsStringSync();
          expect(
            stringSvgRegex.hasMatch(content),
            isFalse,
            reason: 'Found hand-written SvgPicture.string in ${entity.path}',
          );
          for (final m in biliSvgRegex.allMatches(content)) {
            svgNames.add(m.group(1)!);
          }
        }

        // Also check dynamic level badges lv0..lv6.
        for (var lv = 0; lv <= 6; lv++) {
          svgNames.add('level/lv$lv');
        }

        expect(svgNames, isNotEmpty);
        for (final name in svgNames) {
          final file = File('assets/icons/bili/$name.svg');
          expect(
            file.existsSync(),
            isTrue,
            reason: 'Missing official Bilibili SVG asset: ${file.path}',
          );
        }

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  BiliLevelBadge(level: 5, height: 16),
                  BiliSvg('brand/badge-big-vip', size: 15),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
        expect(svgs.length, 2);
        expect(
          svgs[0].colorFilter,
          const ColorFilter.mode(Color(0xFFEE672A), BlendMode.srcIn),
        );
        expect(svgs[1].colorFilter, isNull);
      },
    );

    testWidgets(
      'ui/ SVGs use unclipped viewBox loader, BiliWordmark uses brand/bilibili-logo, and sidebar icons are distinct',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  BiliWordmark(),
                  BiliSvg('ui/moon_dark_line', size: 24),
                  BiliSvg('ui/nut_setting_line', size: 24),
                  BiliSvg('ui/house_home_line', size: 24),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final wordmarkSvg = tester.widget<BiliSvg>(
          find.descendant(
            of: find.byType(BiliWordmark),
            matching: find.byType(BiliSvg),
          ),
        );
        expect(wordmarkSvg.name, 'brand/bilibili-logo');

        final svgs =
            tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
        expect(svgs.length, 4);
        // Wordmark uses standard SvgAssetLoader; ui/* icons use Clip.none + custom loader.
        expect(svgs[0].bytesLoader, isA<SvgAssetLoader>());
        for (var i = 1; i < svgs.length; i++) {
          expect(svgs[i].clipBehavior, Clip.none);
          expect(svgs[i].bytesLoader, isA<SvgAssetLoader>());
          expect(
            svgs[i].bytesLoader.runtimeType.toString(),
            '_BiliUiSvgAssetLoader',
          );
        }

        // Verify DesktopShell sidebar sections use 4 distinct SVG icon names.
      },
    );

    testWidgets(
      'DesktopShell sidebar sections use 4 distinct SVG icon names',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final storage = MemoryKeyValueStorage();
        final api = _SearchEvictionFakeApi();
        final appController = AppController(storage: storage, apiService: api);
        await appController.setSidebarSectionVisible('recommend', true);
        final eventBus = _SpyEventBus();
        final moduleContext = OmniModuleContext(
          eventBus: eventBus,
          playerController: NoopPlayerController(),
          storage: storage,
        );
        final registry = ModuleRegistry(
          moduleContext: moduleContext,
          modules: const [],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: DesktopShell(
              appController: appController,
              apiService: api,
              eventBus: eventBus,
              moduleContext: moduleContext,
              registry: registry,
              enableNativeFullscreen: false,
            ),
          ),
        );
        await tester.pump();

        final navIcons = <String>{};
        for (final id in const ['recommend', 'dynamics', 'mine', 'settings']) {
          final sectionFinder = find.byKey(Key('nav_section_$id'));
          expect(sectionFinder, findsOneWidget, reason: 'Missing nav_section_$id');
          final icon = tester.widget<BiliSvg>(
            find.descendant(
              of: sectionFinder,
              matching: find.byType(BiliSvg),
            ),
          );
          navIcons.add(icon.name);
        }
        expect(navIcons, hasLength(4));
        expect(
          navIcons,
          containsAll(<String>[
            'ui/house_home_line',
            'ui/windmill_moments_fill',
            'ui/brandtv_normal_line',
            'ui/nut_setting_line',
          ]),
        );
      },
    );
  });
}
