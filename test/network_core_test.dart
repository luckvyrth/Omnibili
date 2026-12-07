import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/cdn_optimizer.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/network/omni_cookie_store.dart';
import 'package:omnibili/core/network/proxy_router.dart';
import 'package:omnibili/core/network/wbi_signer.dart';
import 'package:omnibili/core/state/feed_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';

void main() {
  group('WbiSigner', () {
    test('permutes mixinKey and computes deterministic w_rid', () async {
      const imgKey = '7cd084941338484aae1ad9425b84077c';
      const subKey = '4932caff0ff746eab6f01bf08b70ac45';
      final mixinKey = WbiSigner.getMixinKey(imgKey + subKey);
      expect(mixinKey.length, 32);

      final signed = WbiSigner.signWithMixinKey(
        <String, Object?>{
          'foo': "114!*'()",
          'bar': '514',
          'ignored': null,
        },
        mixinKey,
        timestampSeconds: 1700000000,
      );

      expect(signed.containsKey('ignored'), isFalse);
      expect(signed['wts'], '1700000000');

      const expectedQuery = 'bar=514&foo=114&wts=1700000000';
      final expectedRid =
          md5.convert(utf8.encode(expectedQuery + mixinKey)).toString();
      expect(signed['w_rid'], expectedRid);
    });

    test('deduplicates concurrent key fetches within same day', () async {
      var fetchCount = 0;
      final signer = WbiSigner(
        fetcher: () async {
          fetchCount++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return (
            imgUrl: 'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png',
            subUrl: 'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png',
          );
        },
        now: () => DateTime(2026, 11, 26, 16, 0),
      );

      await Future.wait(<Future<Map<String, String>>>[
        signer.sign(<String, Object?>{'a': 1}),
        signer.sign(<String, Object?>{'b': 2}),
      ]);
      expect(fetchCount, 1);

      await signer.sign(<String, Object?>{'c': 3});
      expect(fetchCount, 1);
    });
  });

  group('ProxyRouter split-tunneling', () {
    test('routes Bilibili domains DIRECT and overseas APIs through proxy', () {
      final biliUri = Uri.parse('https://api.bilibili.com/x/web-interface/nav');
      final cdnUri =
          Uri.parse('https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/test.m4s');
      final sponsorUri = Uri.parse('https://bsbsb.top/api/skipSegments');
      final openAiUri = Uri.parse('https://api.openai.com/v1/chat/completions');

      const customSplitConfig = NetworkConfig(
        proxyMode: ProxyMode.custom,
        customProxyUrl: 'http://127.0.0.1:7890',
        splitTunnelBiliDirect: true,
      );
      expect(resolveProxyDirective(biliUri, customSplitConfig), 'DIRECT');
      expect(resolveProxyDirective(cdnUri, customSplitConfig), 'DIRECT');
      expect(
        resolveProxyDirective(sponsorUri, customSplitConfig),
        'PROXY 127.0.0.1:7890',
      );
      expect(
        resolveProxyDirective(openAiUri, customSplitConfig),
        'PROXY 127.0.0.1:7890',
      );

      const directConfig = NetworkConfig(proxyMode: ProxyMode.direct);
      expect(resolveProxyDirective(openAiUri, directConfig), 'DIRECT');

      final systemNoSplitConfig = customSplitConfig.copyWith(
        proxyMode: ProxyMode.system,
        splitTunnelBiliDirect: false,
      );
      expect(
        resolveProxyDirective(
          biliUri,
          systemNoSplitConfig,
          environment: const <String, String>{
            'https_proxy': 'http://127.0.0.1:7897',
          },
        ),
        'PROXY 127.0.0.1:7897',
      );
    });

    test('validates custom proxy URLs safely', () {
      expect(isValidProxyUrl('http://127.0.0.1:7890'), isTrue);
      expect(isValidProxyUrl('socks5://127.0.0.1:7891'), isTrue);
      expect(isValidProxyUrl('127.0.0.1:7890'), isTrue);
      expect(isValidProxyUrl('not-a-proxy'), isFalse);
      expect(isValidProxyUrl(''), isFalse);
    });
  });

  group('CdnOptimizer', () {
    test('replaces host immediately in customRegex mode', () async {
      final optimizer = CdnOptimizer(
        prober: (_, _, _) async => fail('Should not probe in customRegex mode'),
      );
      final selected = await optimizer.selectBestUrl(
        baseUrl: 'https://upos-sz-estgoss.bilivideo.com/upgcxcode/video.m4s?os=estg',
        config: const NetworkConfig(
          cdnStrategy: CdnStrategy.customRegex,
          customCdnMirrorHost: 'upos-sz-mirrorcos.bilivideo.com',
        ),
      );
      expect(
        selected,
        'https://upos-sz-mirrorcos.bilivideo.com/upgcxcode/video.m4s?os=estg',
      );
    });

    test('races nodes concurrently, caches winner for 10 min, and falls back on timeout',
        () async {
      var now = DateTime(2026, 11, 26, 16, 0);
      var probeCalls = 0;

      final optimizer = CdnOptimizer(
        now: () => now,
        prober: (uri, timeout, headers) async {
          probeCalls++;
          expect(headers['referer'], isNotEmpty);
          if (uri.host.contains('slow')) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            return true;
          }
          if (uri.host.contains('fast')) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return true;
          }
          return false;
        },
      );

      const config = NetworkConfig(
        cdnStrategy: CdnStrategy.autoRace,
        cdnProbeTimeoutMs: 500,
        cdnCacheTtlMinutes: 10,
      );

      final first = await optimizer.selectBestUrl(
        baseUrl: 'https://slow.bilivideo.com/1.m4s',
        backupUrls: const <String>['https://fast.bilivideo.com/1.m4s'],
        config: config,
      );
      expect(first, 'https://fast.bilivideo.com/1.m4s');
      final callsAfterFirst = probeCalls;

      // Within 10-minute TTL: should reuse cached fast host without probing.
      now = now.add(const Duration(minutes: 5));
      final second = await optimizer.selectBestUrl(
        baseUrl: 'https://slow.bilivideo.com/2.m4s',
        backupUrls: const <String>['https://fast.bilivideo.com/2.m4s'],
        config: config,
      );
      expect(second, 'https://fast.bilivideo.com/2.m4s');
      expect(probeCalls, callsAfterFirst);

      // Timeout / all-fail fallback returns baseUrl.
      final failingOptimizer = CdnOptimizer(
        prober: (_, _, _) async => false,
      );
      final fallback = await failingOptimizer.selectBestUrl(
        baseUrl: 'https://base.bilivideo.com/3.m4s',
        backupUrls: const <String>['https://backup.bilivideo.com/3.m4s'],
        config: config,
      );
      expect(fallback, 'https://base.bilivideo.com/3.m4s');
    });
  });

  group('OmniCookieStore', () {
    test('parses Set-Cookie headers, persists, and clears', () async {
      final storage = MemoryKeyValueStorage();
      final store = OmniCookieStore(storage);

      await store.updateFromSetCookieHeaders(<String>[
        'SESSDATA=abc123; Path=/; HttpOnly',
        'bili_jct=csrf_token; Path=/',
        'DedeUserID=42; Path=/',
      ]);

      expect(store.isLoggedIn, isTrue);
      expect(store.csrf, 'csrf_token');
      expect(store.mid, 42);
      expect(store.buildCookieHeader(), contains('SESSDATA=abc123'));

      final reloaded = OmniCookieStore(storage);
      await reloaded.load();
      expect(reloaded.isLoggedIn, isTrue);
      expect(reloaded.mid, 42);

      await reloaded.clear();
      expect(reloaded.isLoggedIn, isFalse);
      expect(reloaded.buildCookieHeader(), isEmpty);
    });
  });

  group('OmniVideoItem parsers', () {
    test('parses dynamic, recommend, and search JSON with URL & HTML cleanup', () {
      final dyn = OmniVideoItem.tryFromDynamicJson(<String, dynamic>{
        'modules': <String, dynamic>{
          'module_author': <String, dynamic>{
            'name': 'UP主A',
            'mid': 1001,
            'pub_time': '2小时前',
          },
          'module_dynamic': <String, dynamic>{
            'major': <String, dynamic>{
              'type': 'MAJOR_TYPE_ARCHIVE',
              'archive': <String, dynamic>{
                'bvid': 'BV1abc',
                'aid': '999',
                'title': '测试动态视频',
                'cover': 'http://i0.hdslb.com/bfs/archive/test.jpg',
                'duration_text': '05:30',
                'stat': <String, dynamic>{'play': '1.2万', 'danmaku': '300'},
              },
            },
          },
        },
      });
      expect(dyn, isNotNull);
      expect(dyn!.coverUrl, 'https://i0.hdslb.com/bfs/archive/test.jpg');
      expect(dyn.durationSeconds, 330);
      expect(dyn.viewCount, 12000);

      final search = OmniVideoItem.fromSearchVideoJson(<String, dynamic>{
        'bvid': 'BV1search',
        'aid': 888,
        'title': '<em class="keyword">Flutter</em> 桌面端 &amp; 教程',
        'pic': '//i1.hdslb.com/bfs/archive/search.jpg',
        'author': 'UP主B',
        'mid': 2002,
        'duration': '12:05',
        'play': 5400,
        'video_review': 80,
      });
      expect(search.title, 'Flutter 桌面端 & 教程');
      expect(search.coverUrl, 'https://i1.hdslb.com/bfs/archive/search.jpg');
      expect(search.durationSeconds, 725);
    });
  });

  group('FeedController', () {
    test('discards stale responses and supports loadMore pagination', () async {
      final slowCompleter = Completer<ApiResult<List<OmniVideoItem>>>();
      var callIndex = 0;

      final controller = FeedController((cursor) {
        callIndex++;
        if (callIndex == 1) {
          return slowCompleter.future;
        }
        if (cursor == null) {
          return Future<ApiResult<List<OmniVideoItem>>>.value(
            const ApiSuccess<List<OmniVideoItem>>(
              <OmniVideoItem>[
                OmniVideoItem(
                  bvid: 'BV1fresh',
                  title: 'Fresh Video',
                  coverUrl: '',
                  authorName: 'Author',
                ),
              ],
              nextCursor: 'page2',
              hasMore: true,
            ),
          );
        }
        return Future<ApiResult<List<OmniVideoItem>>>.value(
          const ApiSuccess<List<OmniVideoItem>>(
            <OmniVideoItem>[
              OmniVideoItem(
                bvid: 'BV2more',
                title: 'Page 2 Video',
                coverUrl: '',
                authorName: 'Author',
              ),
            ],
            hasMore: false,
          ),
        );
      });

      final firstRefresh = controller.refresh();
      final secondRefresh = controller.refresh();
      await secondRefresh;

      // Complete stale first request; it must NOT overwrite the second refresh.
      slowCompleter.complete(
        const ApiSuccess<List<OmniVideoItem>>(
          <OmniVideoItem>[
            OmniVideoItem(
              bvid: 'BV0stale',
              title: 'Stale Video',
              coverUrl: '',
              authorName: 'Old',
            ),
          ],
        ),
      );
      await firstRefresh;

      expect(controller.items.length, 1);
      expect(controller.items.first.bvid, 'BV1fresh');

      await controller.loadMore();
      expect(controller.items.length, 2);
      expect(controller.items.last.bvid, 'BV2more');
      expect(controller.hasMore, isFalse);

      controller.dispose();
    });
  });
}
