import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/models/video_detail.dart';
import 'package:omnibili/core/models/video_interaction.dart';
import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/network/network_config.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/plugin_api/danmaku_filter.dart';
import 'package:omnibili/core/plugin_api/module_context.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/module_registry.dart';
import 'package:omnibili/modules/builtin_modules.dart';
import 'package:omnibili/ui/app.dart';
import 'package:omnibili/ui/pages/qr_login_dialog.dart';

class _RealHttpOverrides extends HttpOverrides {}

/// Minimal pure-Dart 16:9 gradient PNG generator for crisp local cover artwork.
Uint8List _buildGradientPng({
  required int width,
  required int height,
  required List<int> topRgb,
  required List<int> bottomRgb,
}) {
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filter type 0
    final t = y / (height - 1);
    final r = (topRgb[0] + (bottomRgb[0] - topRgb[0]) * t).round().clamp(0, 255);
    final g = (topRgb[1] + (bottomRgb[1] - topRgb[1]) * t).round().clamp(0, 255);
    final b = (topRgb[2] + (bottomRgb[2] - topRgb[2]) * t).round().clamp(0, 255);
    for (var x = 0; x < width; x++) {
      final accent = ((x / width) * 18).round();
      raw.addByte((r + accent).clamp(0, 255));
      raw.addByte((g + accent).clamp(0, 255));
      raw.addByte((b + accent).clamp(0, 255));
      raw.addByte(255);
    }
  }

  final compressed = zlib.encode(raw.toBytes());
  final out = BytesBuilder(copy: false);
  out.add(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);

  void writeChunk(String type, List<int> data) {
    final typeBytes = type.codeUnits;
    final lenData = ByteData(4)..setUint32(0, data.length);
    out.add(lenData.buffer.asUint8List());
    out.add(typeBytes);
    out.add(data);
    final crc = _crc32(<int>[...typeBytes, ...data]);
    final crcData = ByteData(4)..setUint32(0, crc);
    out.add(crcData.buffer.asUint8List());
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // RGBA
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  writeChunk('IHDR', ihdr.buffer.asUint8List());
  writeChunk('IDAT', compressed);
  writeChunk('IEND', const <int>[]);
  return out.toBytes();
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      if ((crc & 1) != 0) {
        crc = (crc >>> 1) ^ 0xEDB88320;
      } else {
        crc = crc >>> 1;
      }
    }
  }
  return crc ^ 0xFFFFFFFF;
}

class _PreviewApiService implements BiliApiService {
  final String baseCoverUrl;

  _PreviewApiService(this.baseCoverUrl);

  @override
  bool isLoggedIn = true;

  List<OmniVideoItem> get _sampleVideos => <OmniVideoItem>[
        OmniVideoItem(
          bvid: 'BV1apple001',
          aid: 10001,
          cid: 20001,
          title: '【4K 60帧】为什么苹果的连续曲率圆角看起来比普通圆角更丝滑？',
          coverUrl: '$baseCoverUrl/0.png',
          authorName: '极简设计研究所',
          durationSeconds: 638,
          viewCount: 124500,
          pubDateText: '2小时前',
        ),
        OmniVideoItem(
          bvid: 'BV1apple002',
          aid: 10002,
          cid: 20002,
          title: '冬日北海道雪原列车：纯白治愈系 4K HDR 实拍纪录',
          coverUrl: '$baseCoverUrl/1.png',
          authorName: '风物纪行',
          durationSeconds: 980,
          viewCount: 89300,
          pubDateText: '4小时前',
        ),
        OmniVideoItem(
          bvid: 'BV1apple003',
          aid: 10003,
          cid: 20003,
          title: '手把手打造桌面端 60fps 丝滑动画：缓动曲线与微交互指南',
          coverUrl: '$baseCoverUrl/2.png',
          authorName: '前端工坊',
          durationSeconds: 845,
          viewCount: 52100,
          pubDateText: '昨天',
        ),
        OmniVideoItem(
          bvid: 'BV1apple004',
          aid: 10004,
          cid: 20004,
          title: 'Mac Studio 深度体验一周后：它到底改变了什么工作流？',
          coverUrl: '$baseCoverUrl/3.png',
          authorName: '科技美学评测',
          durationSeconds: 1182,
          viewCount: 341200,
          pubDateText: '昨天',
        ),
        OmniVideoItem(
          bvid: 'BV1apple005',
          aid: 10005,
          cid: 20005,
          title: '咖啡馆雨声白噪音 · 2小时沉浸式写代码与阅读伴奏',
          coverUrl: '$baseCoverUrl/4.png',
          authorName: '静谧声景',
          durationSeconds: 7200,
          viewCount: 216000,
          pubDateText: '2天前',
        ),
        OmniVideoItem(
          bvid: 'BV1apple006',
          aid: 10006,
          cid: 20006,
          title: '从零理解现代桌面播放器硬解管线：D3D11VA 与着色器',
          coverUrl: '$baseCoverUrl/5.png',
          authorName: '音视频笔记',
          durationSeconds: 735,
          viewCount: 37400,
          pubDateText: '3天前',
        ),
      ];

  @override
  Future<void> initialize() async {}

  @override
  void updateNetworkConfig(NetworkConfig config) {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async {
    if (!isLoggedIn) {
      return const ApiSuccess<OmniUserProfile>(OmniUserProfile.guest);
    }
    return const ApiSuccess<OmniUserProfile>(
      OmniUserProfile(
        mid: 10086,
        uname: 'LuLuck',
        faceUrl: '',
        isLogin: true,
        level: 6,
        coins: 248.5,
        bcoin: 0,
        dynamicCount: 12,
        followingCount: 139,
        followerCount: 75,
        vipLabel: '年度大会员',
      ),
    );
  }

  @override
  Future<void> logout() async {
    isLoggedIn = false;
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchDynamics({String? offset}) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos);

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRecommend({
    int freshIdx = 1,
    int ps = 20,
  }) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.reversed.toList());

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchWatchLater({
    int page = 1,
    int ps = 20,
  }) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.take(4).toList());

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchHistory({
    int max = 0,
    int viewAt = 0,
    int ps = 20,
  }) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.take(3).toList());

  @override
  Future<ApiResult<List<OmniFavFolder>>> fetchFavFolders(
    int mid, {
    int? rid,
  }) async {
    return const ApiSuccess<List<OmniFavFolder>>(<OmniFavFolder>[
      OmniFavFolder(id: 1, title: '默认收藏夹', mediaCount: 42, favState: true),
      OmniFavFolder(id: 2, title: 'UI 与设计灵感', mediaCount: 18, favState: false),
      OmniFavFolder(id: 3, title: '技术公开课', mediaCount: 27, favState: false),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchFavResources({
    required int mediaId,
    int page = 1,
    int ps = 20,
  }) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.take(4).toList());

  @override
  Future<ApiResult<List<OmniVideoItem>>> searchVideos({
    required String keyword,
    int page = 1,
  }) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.take(3).toList());

  @override
  Future<ApiResult<OmniVideoDetail>> fetchVideoDetail(String bvid) async {
    return ApiSuccess<OmniVideoDetail>(
      OmniVideoDetail(
        bvid: bvid,
        aid: 10001,
        cid: 20001,
        title: '【4K 60帧】为什么苹果的连续曲率圆角看起来比普通圆角更丝滑？',
        description:
            '本期视频深入拆解 Apple HIG 中的连续曲率圆角（Squircle）、纯白实体层次感、以及桌面端高帧率交互细节。',
        coverUrl: '$baseCoverUrl/0.png',
        authorName: '极简设计研究所',
        authorMid: 888,
        authorFace: '',
        viewCount: 124500,
        danmakuCount: 1280,
        likeCount: 8420,
        coinCount: 3120,
        favoriteCount: 5610,
        pubDate: 1761384305,
        pages: const <OmniVideoPage>[
          OmniVideoPage(
            cid: 20001,
            page: 1,
            partTitle: '01 · 连续曲率圆角原理',
            durationSeconds: 320,
          ),
          OmniVideoPage(
            cid: 20002,
            page: 2,
            partTitle: '02 · 字体抗锯齿与层次感',
            durationSeconds: 318,
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<OmniPlayUrlData>> fetchPlayUrl({
    required String bvid,
    required int cid,
    int qn = 80,
  }) async {
    return const ApiSuccess<OmniPlayUrlData>(
      OmniPlayUrlData(
        quality: 120,
        acceptQuality: <int>[120, 80, 64],
        acceptDescription: <String>['4K 超清', '1080P 高清', '720P 高清'],
        videoStreams: <DashMediaStream>[
          DashMediaStream(
            id: 120,
            baseUrl: 'https://cdn.example.com/4k.m4s',
            backupUrls: <String>[],
            bandwidth: 8000000,
            codecs: 'hev1',
          ),
        ],
        audioStreams: <DashMediaStream>[],
      ),
    );
  }

  @override
  Future<String> selectOptimalCdnUrl({
    required String baseUrl,
    List<String> backupUrls = const <String>[],
  }) async =>
      baseUrl;

  @override
  Future<ApiResult<List<DanmakuItem>>> fetchDanmaku(int cid) async =>
      const ApiSuccess<List<DanmakuItem>>(<DanmakuItem>[]);

  @override
  Future<ApiResult<List<SubtitleCue>>> fetchSubtitles({
    required String bvid,
    required int cid,
  }) async =>
      const ApiSuccess<List<SubtitleCue>>(<SubtitleCue>[]);

  @override
  Future<ApiResult<OmniVideoRelation>> fetchVideoRelation(String bvid) async =>
      const ApiSuccess<OmniVideoRelation>(
        OmniVideoRelation(liked: true, coinCount: 2, favorited: false),
      );

  @override
  Future<ApiResult<bool>> sendDanmaku({
    required String bvid,
    required int cid,
    required String message,
    required int progressMs,
    int mode = 1,
    int color = 0xFFFFFF,
    int fontSize = 25,
  }) async =>
      const ApiSuccess<bool>(true);

  @override
  Future<ApiResult<List<OmniEmotePackage>>> fetchEmotePackages() async {
    return ApiSuccess<List<OmniEmotePackage>>(<OmniEmotePackage>[
      OmniEmotePackage(
        id: 1,
        text: '小黄脸',
        url: '$baseCoverUrl/0.png',
        emotes: <OmniCommentEmote>[
          OmniCommentEmote(text: '[滑稽]', url: '$baseCoverUrl/2.png'),
          OmniCommentEmote(text: '[doge]', url: '$baseCoverUrl/1.png'),
        ],
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniCommentPage>> fetchComments({
    required int aid,
    CommentSortMode sort = CommentSortMode.hot,
    String nextOffset = '',
  }) async {
    return ApiSuccess<OmniCommentPage>(
      OmniCommentPage(
        totalCount: 386,
        hasMore: true,
        nextOffset: 'next',
        items: <OmniCommentItem>[
          OmniCommentItem(
            rpid: 1,
            oid: 10001,
            authorMid: 888,
            authorName: '极客小明',
            authorLevel: 6,
            message: '换成纯白 Apple 连续曲率圆角 + 高清矢量图标后，质感直接脱胎换骨！[滑稽]',
            likeCount: 328,
            isLiked: true,
            replyCount: 6,
            timeDesc: OmniCommentItem.formatCommentTime(
              ctimeSeconds: 0,
              rawTimeDesc: '423天前发布',
            ),
            location: '上海',
            isTop: true,
            emotes: <String, OmniCommentEmote>{
              '[滑稽]': OmniCommentEmote(
                text: '[滑稽]',
                url: '$baseCoverUrl/2.png',
              ),
            },
            pictures: <OmniCommentPicture>[
              OmniCommentPicture(
                imgSrc: '$baseCoverUrl/1.png',
                width: 320,
                height: 180,
              ),
            ],
            previewReplies: const <OmniCommentItem>[
              OmniCommentItem(
                rpid: 11,
                oid: 10001,
                root: 1,
                authorName: '设计控',
                authorLevel: 4,
                message: '确实，没有毛玻璃掉帧，纯白卡片反而最耐看。',
                timeDesc: '42分钟前',
              ),
              OmniCommentItem(
                rpid: 12,
                oid: 10001,
                root: 1,
                authorMid: 888,
                authorName: 'Apple设计实验室',
                authorLevel: 6,
                message: '谢谢支持，下一期会继续拆解桌面端交互细节！',
                timeDesc: '15分钟前',
              ),
            ],
          ),
          const OmniCommentItem(
            rpid: 2,
            oid: 10001,
            authorName: '白昼光影',
            authorLevel: 5,
            message: '字体清晰很多，一点毛边感都没有了，卡片悬停的微抬起也很顺滑。',
            likeCount: 109,
            replyCount: 2,
            timeDesc: '3小时前',
            location: '北京',
          ),
          const OmniCommentItem(
            rpid: 3,
            oid: 10001,
            authorName: '音视频工坊',
            authorLevel: 6,
            message: '控制条自动隐藏 + 评论区快捷键隔离这两个细节太实用了。',
            likeCount: 64,
            timeDesc: '5小时前',
            location: '深圳',
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<List<OmniCommentItem>>> fetchSubComments({
    required int aid,
    required int rootRpid,
    int page = 1,
    int pageSize = 20,
  }) async {
    return const ApiSuccess<List<OmniCommentItem>>(<OmniCommentItem>[
      OmniCommentItem(
        rpid: 11,
        oid: 10001,
        root: 1,
        authorName: '设计控',
        authorLevel: 4,
        message: '确实，没有毛玻璃掉帧，纯白卡片反而最耐看。',
        likeCount: 15,
        timeDesc: '3-21',
      ),
      OmniCommentItem(
        rpid: 12,
        oid: 10001,
        root: 1,
        authorMid: 888,
        authorName: '极客小明',
        authorLevel: 6,
        message: '回复 @设计控 : 是的，高清矢量图标 + Apple 圆角质感拉满！',
        likeCount: 28,
        timeDesc: '3-22',
      ),
      OmniCommentItem(
        rpid: 13,
        oid: 10001,
        root: 1,
        authorName: '幻境的人',
        authorLevel: 3,
        message: '回复 @极客小明 : 字体和楼中楼排版看着太舒服了',
        likeCount: 6,
        timeDesc: '3-23',
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniUserSearchItem>>> searchUsers({
    required String keyword,
    int page = 1,
  }) async {
    return const ApiSuccess<List<OmniUserSearchItem>>(<OmniUserSearchItem>[
      OmniUserSearchItem(
        mid: 888,
        uname: '极简设计研究所',
        faceUrl: '',
        usign: '专注 Apple HIG 连续曲率圆角与桌面端交互设计',
        fans: 1094000,
        videos: 128,
        level: 6,
        isLive: true,
      ),
      OmniUserSearchItem(
        mid: 889,
        uname: '音视频笔记',
        faceUrl: '',
        usign: 'libmpv / FFmpeg / D3D11VA 硬解实战教程',
        fans: 342000,
        videos: 64,
        level: 6,
      ),
      OmniUserSearchItem(
        mid: 890,
        uname: '前端工坊',
        faceUrl: '',
        usign: '60fps 丝滑微交互与跨平台原生体验',
        fans: 185000,
        videos: 92,
        level: 5,
      ),
    ]);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchUserSpaceVideos({
    required int mid,
    int page = 1,
    int ps = 20,
    String keyword = '',
  }) async {
    final q = keyword.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _sampleVideos.take(4).toList()
        : _sampleVideos
            .where((v) => v.title.toLowerCase().contains(q))
            .toList();
    return ApiSuccess<List<OmniVideoItem>>(filtered);
  }

  @override
  Future<ApiResult<List<OmniVideoItem>>> fetchRelatedVideos(
    String bvid,
  ) async =>
      ApiSuccess<List<OmniVideoItem>>(_sampleVideos.skip(1).take(5).toList());

  @override
  Future<ApiResult<OmniAuthorCard>> fetchAuthorCard(int mid) async {
    return const ApiSuccess<OmniAuthorCard>(
      OmniAuthorCard(
        mid: 888,
        name: '极简设计研究所',
        faceUrl: '',
        fans: 1094000,
        likeNum: 9548000,
        archiveCount: 128,
        isFollowing: false,
      ),
    );
  }

  @override
  Future<ApiResult<bool>> modifyRelation({
    required int fid,
    required bool follow,
  }) async =>
      ApiSuccess<bool>(follow);

  @override
  Future<ApiResult<QrCodeSession>> generateQrCode() async {
    return const ApiSuccess<QrCodeSession>(
      QrCodeSession(
        url: 'https://passport.bilibili.com/h5-app/passport/login?oauthKey=omnibili_preview',
        qrcodeKey: 'preview_key',
      ),
    );
  }

  @override
  Future<ApiResult<QrPollResult>> pollQrCode(String qrcodeKey) async =>
      const ApiSuccess<QrPollResult>(
        QrPollResult(status: QrPollStatus.waiting, message: '请使用哔哩哔哩手机客户端扫码登录'),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _loadFonts() async {
  ByteData loadFile(String path) {
    final bytes = File(path).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }

  final biliIcons = FontLoader('BiliIcons')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/bili_icons.ttf')));
  await biliIcons.load();

  final omniSans = FontLoader('OmniSans')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/OmniSans-Regular.otf')))
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/OmniSans-Medium.otf')))
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/OmniSans-Bold.otf')));
  await omniSans.load();

  final miSans = FontLoader('MiSans')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/MiSans-Regular.ttf')))
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/MiSans-Bold.ttf')));
  await miSans.load();

  final msyhUi = FontLoader('Microsoft YaHei UI');
  const winMsyh = r'C:\Windows\Fonts\msyh.ttc';
  const winMsyhBd = r'C:\Windows\Fonts\msyhbd.ttc';
  if (File(winMsyh).existsSync()) {
    msyhUi.addFont(Future<ByteData>.value(loadFile(winMsyh)));
    if (File(winMsyhBd).existsSync()) {
      msyhUi.addFont(Future<ByteData>.value(loadFile(winMsyhBd)));
    }
  } else {
    msyhUi
      ..addFont(Future<ByteData>.value(loadFile('assets/fonts/MiSans-Regular.ttf')))
      ..addFont(Future<ByteData>.value(loadFile('assets/fonts/MiSans-Bold.ttf')));
  }
  await msyhUi.load();

  final lxgw = FontLoader('LxgwWenKai')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/LXGWWenKai-Regular.ttf')));
  await lxgw.load();

  final harmony = FontLoader('HarmonyOSSans')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/HarmonyOS_Sans_SC_Regular.ttf')));
  await harmony.load();

  final xihei = FontLoader('LxgwNeoXiHei')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/LXGWNeoXiHeiPlus.ttf')));
  await xihei.load();

  final puhuiti = FontLoader('AlibabaPuHuiTi')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/Alibaba-PuHuiTi-Regular.ttf')));
  await puhuiti.load();

  final notoSerif = FontLoader('NotoSerifSC')
    ..addFont(Future<ByteData>.value(loadFile('assets/fonts/NotoSerifCJKsc-Regular.otf')));
  await notoSerif.load();

  final materialIconsFile = File(
    r'D:\Flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
  );
  if (materialIconsFile.existsSync()) {
    final iconsLoader = FontLoader('MaterialIcons')
      ..addFont(
        Future<ByteData>.value(
          ByteData.sublistView(materialIconsFile.readAsBytesSync()),
        ),
      );
    await iconsLoader.load();
  }
}

Future<void> _captureBoundary(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String outPath,
) async {
  await expectLater(
    find.byKey(boundaryKey),
    matchesGoldenFile(Uri.file(outPath)),
  );
}

Future<void> _settleFrame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 120)),
  );
  await tester.pump();
}

void main() {
  testWidgets('Capture Scheme B full-page screenshots', (tester) async {
    await _loadFonts();

    tester.view.physicalSize = const Size(2880, 1800);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final outDir =
        r'C:\Users\LuLuck\.gemini\antigravity\brain\0e099f03-388b-462d-b8cb-21318ac1cc2d\screenshots';
    Directory(outDir).createSync(recursive: true);

    await HttpOverrides.runWithHttpOverrides(() async {
      final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;
      addTearDown(() => server.close(force: true));

      final covers = <Uint8List>[
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [236, 239, 244],
          bottomRgb: const [188, 198, 214],
        ),
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [224, 238, 255],
          bottomRgb: const [165, 202, 245],
        ),
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [255, 232, 238],
          bottomRgb: const [247, 178, 194],
        ),
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [234, 234, 238],
          bottomRgb: const [196, 196, 206],
        ),
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [255, 243, 218],
          bottomRgb: const [246, 214, 152],
        ),
        _buildGradientPng(
          width: 320,
          height: 180,
          topRgb: const [222, 247, 232],
          bottomRgb: const [160, 224, 186],
        ),
      ];

      server.listen((request) async {
        final name = request.uri.pathSegments.lastOrNull ?? '0.png';
        final idx = int.tryParse(name.split('.').first) ?? 0;
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set('content-type', 'image/png');
        request.response.add(covers[idx % covers.length]);
        await request.response.close();
      });

      final storage = MemoryKeyValueStorage();
      await storage.writeString(
        'module_downloader_v1',
        '{"outputDir":"C:/Temp/Omnibili"}',
      );
      await storage.writeString(
        'module_mpv_shaders_v1',
        '{"shaderDir":"C:/Temp/OmnibiliShaders"}',
      );
      final api = _PreviewApiService('http://127.0.0.1:${server.port}');
      final appController = AppController(storage: storage, apiService: api);
      await appController.init();
      await appController.setPureMode(false);
      await appController.setThemeMode(ThemeMode.light);

      final eventBus = OmniEventBus();
      final playerProxy = ProxyOmniPlayerController();
      final moduleContext = OmniModuleContext(
        eventBus: eventBus,
        playerController: playerProxy,
        apiService: api,
        storage: storage,
      );
      final registry = ModuleRegistry(
        moduleContext: moduleContext,
        modules: createBuiltinModules(),
      );
      await registry.initAll();

      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: OmnibiliApp(
            appController: appController,
            apiService: api,
            eventBus: eventBus,
            moduleContext: moduleContext,
            registry: registry,
            enableNativeFullscreen: false,
            playerControllerFactory: (_) => NoopPlayerController(),
          ),
        ),
      );
      await _settleFrame(tester);
      await _settleFrame(tester);

      // 01: Dynamics feed (expanded sidebar)
      await _captureBoundary(tester, boundaryKey, '$outDir\\01_dynamics_feed.png');

      // 01b: Dynamics feed (collapsed slim icon rail)
      await tester.tap(find.byKey(const Key('sidebar_collapse_toggle')));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\01b_collapsed_rail.png');
      await tester.tap(find.byKey(const Key('sidebar_collapse_toggle')));
      await _settleFrame(tester);

      // 02: Recommend feed
      await tester.tap(find.text('推荐').first);
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\02_recommend_feed.png');

      // 02c: Mine -> History feed (default tab in 我的)
      await tester.tap(find.text('我的').first);
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\02c_history.png');

      // 03: Mine -> Favorites page
      await tester.tap(find.byKey(const Key('mine_tab_favorites')));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\03_favorites_page.png');

      // 02b: Mine -> Watch Later feed
      await tester.tap(find.byKey(const Key('mine_tab_watch_later')));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\02b_watch_later.png');

      // 04: Search page with results (videos + users tab)
      await tester.enterText(find.byKey(const Key('top_search_field')), 'Apple UI');
      await tester.tap(find.byKey(const Key('top_search_submit')));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\04_search_page.png');

      // 04b: Search users tab
      await tester.tap(find.byKey(const Key('search_tab_user')));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\04b_search_users.png');

      // 04c: UP user space page (with in-space search bar)
      await tester.tap(find.text('极简设计研究所'));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\04c_user_space.png');

      // 05: Settings page
      await tester.tap(find.text('设置').first);
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\05_settings_page.png');

      // 06: Player page (info & interactions)
      await tester.tap(find.text('关注').first);
      await _settleFrame(tester);
      await tester.tap(find.text('【4K 60帧】为什么苹果的连续曲率圆角看起来比普通圆角更丝滑？'));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\06_player_info.png');

      // 06b: Player page (official danmaku settings popover)
      await tester.tap(find.byKey(const Key('player_danmaku_settings_button')));
      await _settleFrame(tester);
      await _captureBoundary(
        tester,
        boundaryKey,
        '$outDir\\06b_player_danmaku_settings.png',
      );
      await tester.tap(find.byKey(const Key('player_danmaku_settings_button')));
      await _settleFrame(tester);

      // 07: Player page (comments tab)
      await tester.tap(find.text('评论'));
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\07_player_comments.png');

      // 07b: Player page (official < 详情 reply thread view)
      await tester.tap(find.text('展开 6 条回复'));
      await _settleFrame(tester);
      await _captureBoundary(
        tester,
        boundaryKey,
        '$outDir\\07b_player_comment_detail.png',
      );
      await tester.tap(find.byKey(const Key('comment_thread_back')));
      await _settleFrame(tester);

      // Pop back and capture 08: QR Login Dialog
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settleFrame(tester);
      await appController.logout();
      await _settleFrame(tester);
      final qrBtn = find.text('扫码登录');
      await tester.tap(qrBtn.first);
      await _settleFrame(tester);
      await _captureBoundary(tester, boundaryKey, '$outDir\\08_qr_login_dialog.png');

      // Cleanup
      Navigator.of(tester.element(find.byType(QrLoginDialog))).pop();
      await _settleFrame(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await registry.disposeAll();
      registry.dispose();
      appController.dispose();
    }, _RealHttpOverrides());
  });
}
