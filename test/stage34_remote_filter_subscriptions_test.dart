import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/filter/content_filter_engine.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/ui/pages/plugin_center_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';

class _Stage34FakeApi implements BiliApiService {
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
  group('Stage 34 - 远程过滤规则订阅与自动更新', () {
    test(
      'OmniFilterRuleParser supports text/AdBlock, JSON, URL normalization, and rejects HTML/oversized payloads',
      () {
        expect(
          OmniFilterRuleParser.validateSubscriptionUrl('file:///etc/passwd'),
          isNull,
        );
        expect(
          OmniFilterRuleParser.validateSubscriptionUrl('javascript:alert(1)'),
          isNull,
        );
        expect(OmniFilterRuleParser.validateSubscriptionUrl(''), isNull);

        final ghUri = OmniFilterRuleParser.validateSubscriptionUrl(
          'https://github.com/LuLuck/rules/blob/main/bili.txt',
        );
        expect(
          ghUri?.toString(),
          'https://raw.githubusercontent.com/LuLuck/rules/main/bili.txt',
        );

        final parsedText = OmniFilterRuleParser.parse('''
! Title: 社区净化规则
# 注释行
uid:12345
up=67890
bvid:BV1abcdefghij
BV1zyxwvutsrq
/标题党.*/i
/[unclosed/
拼多多
拼多多
''');
        expect(parsedText.detectedTitle, '社区净化规则');
        expect(parsedText.blockedUpMids, <int>[12345, 67890]);
        expect(
          parsedText.blockedBvids,
          <String>['BV1abcdefghij', 'BV1zyxwvutsrq'],
        );
        expect(
          parsedText.keywords,
          <String>['/标题党.*/i', '/[unclosed/', '拼多多'],
        );

        final parsedJson = OmniFilterRuleParser.parse(
          jsonEncode(<String, dynamic>{
            'name': 'JSON 规则集',
            'blockedKeywords': <String>['带货', '推广'],
            'blockedUpMids': <dynamic>[111, '222'],
            'blockedBvids': <String>['BV1111111111'],
          }),
        );
        expect(parsedJson.isStructuredJson, isTrue);
        expect(parsedJson.detectedTitle, 'JSON 规则集');
        expect(parsedJson.keywords, <String>['带货', '推广']);
        expect(parsedJson.blockedUpMids, <int>[111, 222]);
        expect(parsedJson.blockedBvids, <String>['BV1111111111']);

        expect(
          () => OmniFilterRuleParser.parse('<!DOCTYPE html><html></html>'),
          throwsFormatException,
        );
        final huge = 'a' * (OmniFilterRuleParser.maxPayloadBytes + 10);
        expect(
          () => OmniFilterRuleParser.parse(huge),
          throwsFormatException,
        );
      },
    );

    test(
      'ContentFilterEngine merges remote subscriptions non-destructively, supports ETag 304, offline fallback, due-only parallel refresh, and persistence',
      () async {
        final storage = MemoryKeyValueStorage();
        var now = DateTime.utc(2026, 12, 6, 10, 0);
        final requestLog = <String>[];
        var shouldFailSubA = false;
        var return304SubA = false;

        Future<OmniSubscriptionFetchResult> fakeFetcher(
          Uri uri, {
          String? etag,
        }) async {
          requestLog.add('${uri.toString()}|etag=${etag ?? ""}');
          if (uri.path.contains('sub-a')) {
            if (shouldFailSubA) {
              throw const FormatException('服务器维护中');
            }
            if (return304SubA && etag == '"v1"') {
              return const OmniSubscriptionFetchResult(
                statusCode: 304,
                etag: '"v1"',
              );
            }
            return const OmniSubscriptionFetchResult(
              statusCode: 200,
              etag: '"v1"',
              body: '''
! Title: 社区去广告
uid:99001
bvid:BV1remote0001
/[broken/
远程热词
''',
            );
          }
          if (uri.path.contains('sub-b')) {
            return OmniSubscriptionFetchResult(
              statusCode: 200,
              body: jsonEncode(<String, dynamic>{
                'keywords': <String>['抽奖转发'],
                'upMids': <int>[99002],
              }),
            );
          }
          return const OmniSubscriptionFetchResult(statusCode: 404);
        }

        final engine = ContentFilterEngine(
          storage: storage,
          subscriptionFetcher: fakeFetcher,
          clock: () => now,
        );
        await engine.init();

        // Add local rules first
        await engine.addKeyword('本地词');
        final upRec = await engine.blockUp(777, name: '本地屏蔽UP');
        await engine.dismissVideo(
          const OmniVideoItem(
            bvid: 'BV1local00001',
            aid: 1,
            title: '本地屏蔽视频',
            coverUrl: '',
            authorName: 'A',
          ),
        );

        const localVideo = OmniVideoItem(
          bvid: 'BV1keep000001',
          aid: 2,
          title: '包含本地词的普通视频',
          coverUrl: '',
          authorName: 'UP',
          authorMid: 1,
        );
        const remoteKeywordVideo = OmniVideoItem(
          bvid: 'BV1keep000002',
          aid: 3,
          title: '包含远程热词的视频',
          coverUrl: '',
          authorName: 'UP',
          authorMid: 2,
        );
        const remoteUpVideo = OmniVideoItem(
          bvid: 'BV1keep000003',
          aid: 4,
          title: '正常标题',
          coverUrl: '',
          authorName: '广告号',
          authorMid: 99001,
        );
        const remoteBvidVideo = OmniVideoItem(
          bvid: 'BV1remote0001',
          aid: 5,
          title: '正常标题',
          coverUrl: '',
          authorName: 'UP',
          authorMid: 3,
        );

        expect(engine.shouldHideVideo(localVideo), isTrue);
        expect(engine.shouldHideVideo(remoteKeywordVideo), isFalse);

        // Add invalid/duplicate subscription checks
        expect(
          await engine.addSubscription(url: 'ftp://invalid.example/a.txt'),
          isNull,
        );
        final subA = await engine.addSubscription(
          url: 'https://rules.example.com/sub-a.txt',
          autoUpdateHours: 24,
        );
        expect(subA, isNotNull);
        expect(
          await engine.addSubscription(
            url: 'https://rules.example.com/sub-a.txt',
          ),
          isNull,
        );
        final subB = await engine.addSubscription(
          url: 'https://rules.example.com/sub-b.json',
          name: '手动列表',
          autoUpdateHours: 0,
        );
        expect(subB, isNotNull);

        // refreshDueSubscriptions only refreshes subA (24h, never updated), skips manual subB (0h)
        final dueOutcomes = await engine.refreshDueSubscriptions();
        expect(dueOutcomes.length, 1);
        expect(dueOutcomes.first.success, isTrue);
        expect(dueOutcomes.first.ruleCount, 4);
        expect(
          engine.rules.subscriptions.firstWhere((s) => s.id == subA!.id).name,
          '社区去广告',
        );

        // Remote rules are active + local rules still intact
        expect(engine.shouldHideVideo(localVideo), isTrue);
        expect(engine.shouldHideVideo(remoteKeywordVideo), isTrue);
        expect(engine.shouldHideVideo(remoteUpVideo), isTrue);
        expect(engine.shouldHideVideo(remoteBvidVideo), isTrue);

        // ETag 304 Not Modified preserves cached rules
        return304SubA = true;
        now = now.add(const Duration(hours: 25));
        final due304 = await engine.refreshDueSubscriptions();
        expect(due304.length, 1);
        expect(due304.first.notModified, isTrue);
        expect(requestLog.last, contains('etag="v1"'));
        expect(engine.shouldHideVideo(remoteKeywordVideo), isTrue);

        // Offline/error resilience keeps cached rules while recording lastError
        shouldFailSubA = true;
        final failOutcome = await engine.refreshSubscription(subA!.id);
        expect(failOutcome.success, isFalse);
        expect(failOutcome.error, '服务器维护中');
        expect(engine.shouldHideVideo(remoteKeywordVideo), isTrue);
        expect(
          engine.rules.subscriptions
              .firstWhere((s) => s.id == subA.id)
              .lastError,
          '服务器维护中',
        );

        // Toggling off stops remote filtering without touching local rules
        await engine.setSubscriptionEnabled(subA.id, false);
        expect(engine.shouldHideVideo(remoteKeywordVideo), isFalse);
        expect(engine.shouldHideVideo(localVideo), isTrue);

        await engine.setSubscriptionEnabled(subA.id, true);
        expect(engine.shouldHideVideo(remoteKeywordVideo), isTrue);

        // Undo local UP block still works with effective sets
        expect(
          engine.shouldHideVideo(
            const OmniVideoItem(
              bvid: 'BV1up777',
              aid: 6,
              title: 't',
              coverUrl: '',
              authorName: 'u',
              authorMid: 777,
            ),
          ),
          isTrue,
        );
        await engine.undoRecord(upRec);
        expect(
          engine.shouldHideVideo(
            const OmniVideoItem(
              bvid: 'BV1up777',
              aid: 6,
              title: 't',
              coverUrl: '',
              authorName: 'u',
              authorMid: 777,
            ),
          ),
          isFalse,
        );

        // Persistence round-trip on fresh engine + legacy JSON backward compatibility
        final engine2 = ContentFilterEngine(
          storage: storage,
          subscriptionFetcher: fakeFetcher,
          clock: () => now,
        );
        await engine2.init();
        expect(engine2.rules.subscriptions.length, 2);
        expect(engine2.shouldHideVideo(remoteKeywordVideo), isTrue);

        expect(
          await engine2.importJson(
            jsonEncode(<String, dynamic>{
              'enabled': true,
              'blockedKeywords': <String>['旧版词'],
            }),
          ),
          isTrue,
        );
        expect(engine2.rules.subscriptions, isEmpty);
        expect(engine2.rules.blockedKeywords, <String>['旧版词']);

        // Remove subscription cleanly
        await engine.removeSubscription(subA.id);
        expect(engine.shouldHideVideo(remoteKeywordVideo), isFalse);
        expect(engine.shouldHideVideo(localVideo), isTrue);

        engine.dispose();
        engine2.dispose();
      },
    );

    testWidgets(
      'PluginCenterPage manages remote subscriptions (add, toggle, refresh, delete) with zero overflow on 1280x800 and 640x420',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = MemoryKeyValueStorage();
        final api = _Stage34FakeApi();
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

        final filter = ContentFilterEngine(
          storage: storage,
          subscriptionFetcher: (uri, {etag}) async {
            return const OmniSubscriptionFetchResult(
              statusCode: 200,
              body: '! Title: 测试订阅列表\nuid:123456\n测试拦截词',
            );
          },
        );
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

        // Switch to rules tab (tab 1) and open Add Subscription dialog
        await tester.tap(
          find.descendant(
            of: find.byKey(const Key('plugin_center_tabs')),
            matching: find.text('内容过滤规则'),
          ),
        );
        await tester.pumpAndSettle();

        final addBtn = find.byKey(const Key('filter_sub_add_btn'));
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        // Invalid URL validation
        await tester.enterText(
          find.byKey(const Key('filter_sub_url_input')),
          'not-a-url',
        );
        await tester.tap(find.byKey(const Key('filter_sub_submit_btn')));
        await tester.pump();
        expect(find.text('请输入有效的 http:// 或 https:// 订阅地址'), findsOneWidget);

        // Valid URL submission + automatic fetch
        await tester.enterText(
          find.byKey(const Key('filter_sub_url_input')),
          'https://example.com/very/long/path/community-filter-rules-list.txt',
        );
        await tester.tap(find.byKey(const Key('filter_sub_submit_btn')));
        await tester.pumpAndSettle();

        expect(filter.rules.subscriptions.length, 1);
        final subId = filter.rules.subscriptions.first.id;
        final subItem = find.byKey(Key('filter_sub_item_$subId'));
        await tester.ensureVisible(subItem);
        await tester.pump();
        expect(subItem, findsOneWidget);
        expect(find.text('测试订阅列表'), findsOneWidget);
        expect(find.text('2 条规则'), findsOneWidget);

        // Verify compact 640x420 layout with populated subscription has zero overflow
        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Toggle subscription off, manual refresh, and delete
        tester.view.physicalSize = const Size(1280, 800);
        await tester.pump();

        final toggle = find.byKey(Key('filter_sub_toggle_$subId'));
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pump();
        expect(filter.rules.subscriptions.first.enabled, isFalse);

        final refreshBtn = find.byKey(Key('filter_sub_refresh_$subId'));
        await tester.tap(refreshBtn);
        await tester.pumpAndSettle();

        final deleteBtn = find.byKey(Key('filter_sub_delete_$subId'));
        await tester.tap(deleteBtn);
        await tester.pump();
        expect(filter.rules.subscriptions, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
