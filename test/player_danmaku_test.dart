import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/network/danmaku_parser.dart';
import 'package:omnibili/core/player/danmaku_pipeline.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';

class _KeywordBlockFilter extends DanmakuFilter {
  @override
  String get id => 'test.block';

  @override
  List<DanmakuItem> apply(List<DanmakuItem> items) {
    return items.where((i) => !i.text.contains('spam')).toList();
  }
}

class _ThrowingFilter extends DanmakuFilter {
  @override
  String get id => 'test.throwing';

  @override
  List<DanmakuItem> apply(List<DanmakuItem> items) {
    throw StateError('Simulated filter crash');
  }
}

void main() {
  group('DanmakuParser', () {
    test('parses raw-deflate compressed XML, unescapes entities, and sorts', () {
      const xml = '''
<i>
  <d p="12.5,1,25,16777215,1700000001,0,abc,101">later &amp; &lt;cool&gt;</d>
  <d p="bad,attr">ignored</d>
  <d p="3.2,5,25,16711680,1700000000,0,def,102">first</d>
</i>
''';
      final compressed =
          Uint8List.fromList(ZLibEncoder(raw: true).convert(utf8.encode(xml)));
      final items = DanmakuParser.parseBytes(compressed);

      expect(items.length, 2);
      expect(items[0].timeSeconds, 3.2);
      expect(items[0].mode, 5);
      expect(items[0].text, 'first');
      expect(items[1].timeSeconds, 12.5);
      expect(items[1].text, 'later & <cool>');
    });
  });

  group('DanmakuPipeline', () {
    test('chains filters, isolates throwing filters, and queries O(log N) range',
        () {
      final pipeline = DanmakuPipeline();
      pipeline.load(
        const <DanmakuItem>[
          DanmakuItem(text: 'a', timeSeconds: 1.0, color: 0xFFFFFF, mode: 1, midHash: '1'),
          DanmakuItem(text: 'spam msg', timeSeconds: 2.0, color: 0xFFFFFF, mode: 1, midHash: '2'),
          DanmakuItem(text: 'b', timeSeconds: 5.0, color: 0xFFFFFF, mode: 1, midHash: '3'),
          DanmakuItem(text: 'c', timeSeconds: 8.5, color: 0xFFFFFF, mode: 1, midHash: '4'),
        ],
        filters: <DanmakuFilter>[
          _ThrowingFilter(),
          _KeywordBlockFilter(),
        ],
      );

      expect(pipeline.items.length, 3);
      final slice = pipeline.itemsInRange(1.0, 5.0);
      expect(slice.length, 1);
      expect(slice.first.text, 'b');
    });
  });

  group('OmniVideoDetail & OmniPlayUrlData', () {
    test('parses multi-P detail and picks matching DASH video & best audio', () {
      final detail = OmniVideoDetail.fromViewJson(<String, dynamic>{
        'bvid': 'BV1test',
        'aid': 123,
        'cid': 1001,
        'title': '测试视频',
        'desc': '简介内容',
        'pic': '//i0.hdslb.com/bfs/archive/pic.jpg',
        'owner': <String, dynamic>{'name': 'UP主', 'mid': 99},
        'stat': <String, dynamic>{'view': 1000, 'like': 50},
        'pages': <Map<String, dynamic>>[
          <String, dynamic>{'cid': 1001, 'page': 1, 'part': 'P1', 'duration': 120},
          <String, dynamic>{'cid': 1002, 'page': 2, 'part': 'P2', 'duration': 240},
        ],
      });
      expect(detail.pages.length, 2);
      expect(detail.coverUrl, 'https://i0.hdslb.com/bfs/archive/pic.jpg');

      final playUrl = OmniPlayUrlData.fromJson(<String, dynamic>{
        'quality': 80,
        'accept_quality': <int>[80, 64],
        'accept_description': <String>['1080P 高清', '720P 高清'],
        'dash': <String, dynamic>{
          'video': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 80,
              'baseUrl': 'https://cdn.example.com/1080_avc.m4s',
              'bandwidth': 1500000,
              'codecs': 'avc1.640032',
            },
            <String, dynamic>{
              'id': 80,
              'baseUrl': 'https://cdn.example.com/1080_hevc.m4s',
              'bandwidth': 1200000,
              'codecs': 'hev1.1.6.L120.90',
            },
          ],
          'audio': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 30216,
              'baseUrl': 'https://cdn.example.com/audio_low.m4s',
              'bandwidth': 64000,
              'codecs': 'mp4a.40.2',
            },
            <String, dynamic>{
              'id': 30280,
              'baseUrl': 'https://cdn.example.com/audio_high.m4s',
              'bandwidth': 192000,
              'codecs': 'mp4a.40.2',
            },
          ],
        },
      });

      expect(playUrl.pickVideoStream(80)?.codecs, startsWith('hev'));
      expect(playUrl.pickBestAudioStream()?.id, 30280);
      expect(playUrl.qualityLabelFor(80), '1080P 高清');
    });
  });

  group('NoopPlayerController', () {
    test('supports openStream, seekBy clamping, volume/mute, speed, and shaders',
        () async {
      final player = NoopPlayerController();
      await player.openStream(
        videoUrl: 'https://v.example.com/1.m4s',
        bvid: 'BV1x',
        cid: 1,
        title: 'Title',
        duration: const Duration(seconds: 60),
        qualityLabel: '1080P',
      );
      expect(player.currentState.isPlaying, isTrue);

      await player.togglePlayPause();
      expect(player.currentState.isPlaying, isFalse);

      await player.seekBy(const Duration(seconds: 100));
      expect(player.currentState.position, const Duration(seconds: 60));

      await player.seekBy(const Duration(seconds: -120));
      expect(player.currentState.position, Duration.zero);

      await player.setVolume(0.75);
      await player.toggleMute();
      expect(player.currentState.isMuted, isTrue);
      await player.toggleMute();
      expect(player.currentState.volume, 0.75);

      await player.setSpeed(1.5);
      expect(player.currentState.playbackSpeed, 1.5);

      await player.setShaders(const <String>['Anime4K.glsl']);
      expect(player.currentState.activeShaders, const <String>['Anime4K.glsl']);

      await player.dispose();
    });
  });

  group('ProxyOmniPlayerController', () {
    test('forwards calls to attached delegate and disposes active player',
        () async {
      final proxy = ProxyOmniPlayerController();
      final inner = NoopPlayerController();
      await inner.openStream(
        videoUrl: 'https://v.example.com/2.m4s',
        bvid: 'BV1proxy',
        cid: 2,
        title: 'Proxy Test',
        duration: const Duration(seconds: 90),
      );

      proxy.attach(inner);
      expect(proxy.currentState.bvid, 'BV1proxy');

      await proxy.seekTo(const Duration(seconds: 15));
      expect(inner.currentState.position, const Duration(seconds: 15));

      await proxy.setShaders(const <String>['FSR.glsl']);
      expect(inner.currentState.activeShaders, const <String>['FSR.glsl']);

      await proxy.disposeActive();
      expect(proxy.currentState.hasVideo, isFalse);

      await proxy.dispose();
    });
  });
}
