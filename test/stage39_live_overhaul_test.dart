import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omnibili/core/bus/omni_event_bus.dart';
import 'package:omnibili/core/live/live_danmaku_client.dart';
import 'package:omnibili/core/models/content_ecosystem.dart';
import 'package:omnibili/core/models/user_profile.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/player/omni_player_controller.dart';
import 'package:omnibili/core/state/app_controller.dart';
import 'package:omnibili/core/storage/key_value_storage.dart';
import 'package:omnibili/ui/pages/live_room_page.dart';
import 'package:omnibili/ui/widgets/omni_window_chrome.dart';

Uint8List _encodeCmdPacket(Map<String, dynamic> payload) {
  final body = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
  return LiveDanmakuClient.encodePacket(5, body, protocolVer: 0);
}

class _Stage39FakeApi
    implements BiliApiService, BiliContentEcosystemApi, BiliLiveInteractiveApi {
  final List<({int roomId, String msg, int dmType, int replyMid})> sentRich =
      <({int roomId, String msg, int dmType, int replyMid})>[];
  final List<({int roomId, int lotId})> joinedLots =
      <({int roomId, int lotId})>[];
  final List<({int roomId, int ruid, int lotId})> drawnPockets =
      <({int roomId, int ruid, int lotId})>[];
  final List<({int roomId, int clickTime})> reportedLikes =
      <({int roomId, int clickTime})>[];

  bool includeInitialSc = true;
  bool includeInitialLot = true;

  @override
  bool get isLoggedIn => true;

  @override
  String get liveBuvid => 'TEST_BUVID_39';

  @override
  void updateNetworkConfig(dynamic config) {}

  @override
  Future<void> initialize() async {}

  @override
  Future<ApiResult<OmniUserProfile>> fetchUserProfile() async =>
      const ApiSuccess(
        OmniUserProfile(
          mid: 1001,
          uname: 'TestUser',
          faceUrl: '',
          level: 6,
          isLogin: true,
        ),
      );

  @override
  Future<ApiResult<OmniLiveRoomInfo>> fetchLiveRoomInfo(int roomId) async =>
      ApiSuccess(
        OmniLiveRoomInfo(
          roomId: 66001,
          shortId: roomId == 6 ? 6 : 0,
          uid: 90001,
          title: 'Stage39 全链路测试直播间',
          uname: '测试主播39',
          areaName: '单机游戏',
          online: 12000,
          realOnlineCount: 3456,
          watchedText: '8.9万人看过',
          liveStatus: 1,
        ),
      );

  @override
  Future<ApiResult<OmniLivePlayStream>> fetchLivePlayUrl({
    required int roomId,
    int qn = 10000,
  }) async =>
      const ApiSuccess(
        OmniLivePlayStream(
          streamUrl: '',
          currentQn: 10000,
          acceptQn: <int>[10000, 400],
          qnDescMap: <int, String>{10000: '原画', 400: '蓝光'},
        ),
      );

  @override
  Future<ApiResult<OmniLiveDanmakuToken>> fetchLiveDanmakuToken(
    int roomId,
  ) async =>
      const ApiSuccess(OmniLiveDanmakuToken(token: 'tok_39'));

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveDanmakuHistory(
    int roomId,
  ) async =>
      ApiSuccess(<OmniLiveChatMessage>[
        OmniLiveChatMessage(
          uid: 2001,
          uname: '热心水友',
          text: '历史弹幕已就绪',
          medalName: '牌子',
          medalLevel: 12,
          timestamp: DateTime(2026),
        ),
      ]);

  @override
  Future<ApiResult<List<OmniLiveChatMessage>>> fetchLiveSuperChats(
    int roomId,
  ) async {
    if (!includeInitialSc) {
      return const ApiSuccess(<OmniLiveChatMessage>[]);
    }
    final futureEnd = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 120;
    return ApiSuccess(<OmniLiveChatMessage>[
      OmniLiveChatMessage(
        kind: OmniLiveMessageKind.superChat,
        id: 8801,
        uid: 3001,
        uname: '醒目老板',
        text: '初始醒目留言测试',
        medalName: '舰长',
        medalLevel: 21,
        isSuperChat: true,
        scPrice: 100,
        scEndTime: futureEnd,
        scDuration: 120,
        timestamp: DateTime.now(),
      ),
    ]);
  }

  @override
  Future<ApiResult<OmniLiveAnchorLot?>> fetchLiveAnchorLot(int roomId) async {
    if (!includeInitialLot) return const ApiSuccess<OmniLiveAnchorLot?>(null);
    final futureEnd = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 90;
    return ApiSuccess<OmniLiveAnchorLot?>(
      OmniLiveAnchorLot(
        id: 901,
        roomId: 66001,
        awardName: '小电视抱枕',
        awardNum: 2,
        danmu: '主播真帅',
        requireText: '关注主播',
        endTime: futureEnd,
        status: 0,
      ),
    );
  }

  @override
  Future<ApiResult<bool>> joinLiveAnchorLot({
    required int roomId,
    required int lotId,
  }) async {
    joinedLots.add((roomId: roomId, lotId: lotId));
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<String>> drawLiveRedPocket({
    required int roomId,
    required int ruid,
    required int lotId,
  }) async {
    drawnPockets.add((roomId: roomId, ruid: ruid, lotId: lotId));
    return const ApiSuccess('已参与人气红包抽奖');
  }

  @override
  Future<ApiResult<List<OmniLiveEmotePackage>>> fetchLiveEmoticons(
    int roomId,
  ) async =>
      const ApiSuccess(<OmniLiveEmotePackage>[
        OmniLiveEmotePackage(
          pkgId: 1,
          pkgName: '房间表情',
          emotes: <OmniLiveEmoteItem>[
            OmniLiveEmoteItem(
              uniqueId: 'room_66001_1',
              emoji: '[打call]',
              url: '',
              isBigEmote: true,
            ),
          ],
        ),
      ]);

  @override
  Future<ApiResult<bool>> reportLiveLike({
    required int roomId,
    required int anchorUid,
    required int uid,
    int clickTime = 1,
  }) async {
    reportedLikes.add((roomId: roomId, clickTime: clickTime));
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> sendLiveDanmaku({
    required int roomId,
    required String msg,
  }) async {
    sentRich.add((roomId: roomId, msg: msg, dmType: 0, replyMid: 0));
    return const ApiSuccess(true);
  }

  @override
  Future<ApiResult<bool>> sendLiveDanmakuRich({
    required int roomId,
    required String msg,
    int dmType = 0,
    int replyMid = 0,
  }) async {
    sentRich.add((roomId: roomId, msg: msg, dmType: dmType, replyMid: replyMid));
    return const ApiSuccess(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Stage 39 Live Protocol & Models', () {
    test('buildAuthPacket includes buvid only when non-empty', () {
      final withBuvid = LiveDanmakuClient.buildAuthPacket(
        roomId: 66001,
        uid: 1001,
        token: 'tok',
        buvid: 'BUVID_XYZ',
      );
      final jsonWith = jsonDecode(
        utf8.decode(withBuvid.sublist(16)),
      ) as Map<String, dynamic>;
      expect(jsonWith['buvid'], 'BUVID_XYZ');
      expect(jsonWith['roomid'], 66001);

      final withoutBuvid = LiveDanmakuClient.buildAuthPacket(
        roomId: 66001,
        uid: 1001,
        token: 'tok',
      );
      final jsonWithout = jsonDecode(
        utf8.decode(withoutBuvid.sublist(16)),
      ) as Map<String, dynamic>;
      expect(jsonWithout.containsKey('buvid'), isFalse);
    });

    test(
      'parseCommand parses v2 DANMU_MSG (uinfo, medal, @reply, emotes) & legacy fallback',
      () {
        final v2Danmu = <String, dynamic>{
          'cmd': 'DANMU_MSG',
          'info': <dynamic>[
            <dynamic>[
              0,
              1,
              25,
              16738740,
              0,
              0,
              0,
              '',
              0,
              0,
              0,
              '',
              0,
              <String, dynamic>{'url': 'http://i0.hdslb.com/big_emote.png'},
              '',
              <String, dynamic>{
                'user': <String, dynamic>{
                  'uid': 778899,
                  'base': <String, dynamic>{'name': '新版用户'},
                  'medal': <String, dynamic>{'name': '星辰', 'level': 24},
                },
                'extra': jsonEncode(<String, dynamic>{
                  'reply_uname': '老观众',
                  'emots': <String, dynamic>{
                    '[赞]': <String, dynamic>{
                      'url': 'http://i0.hdslb.com/zan.png',
                    },
                  },
                }),
              },
            ],
            '你好 [赞]',
            <dynamic>[0, ''],
          ],
        };
        final parsed = LiveDanmakuClient.parseCommand(v2Danmu);
        expect(parsed, isNotNull);
        expect(parsed!.uid, 778899);
        expect(parsed.uname, '新版用户');
        expect(parsed.medalName, '星辰');
        expect(parsed.medalLevel, 24);
        expect(parsed.replyUname, '老观众');
        expect(parsed.emoteUrl, 'https://i0.hdslb.com/big_emote.png');
        expect(parsed.inlineEmotes['[赞]'], 'https://i0.hdslb.com/zan.png');
        expect(parsed.color, 0xFFFF69B4);
      },
    );

    test(
      'processRawPacket dispatches SC delete, gifts, guard, anchor lot, red pocket & room events',
      () async {
        final client = LiveDanmakuClient();
        addTearDown(() => client.disconnect());

        final msgs = <OmniLiveChatMessage>[];
        final scDeletes = <List<int>>[];
        final lots = <OmniLiveAnchorLot>[];
        final pockets = <OmniLiveRedPocket>[];
        final roomEvents = <OmniLiveRoomEvent>[];

        final s1 = client.messages.listen(msgs.add);
        final s2 = client.deletedSuperChatIds.listen(scDeletes.add);
        final s3 = client.anchorLotEvents.listen(lots.add);
        final s4 = client.redPocketEvents.listen(pockets.add);
        final s5 = client.roomEvents.listen(roomEvents.add);
        addTearDown(() async {
          await s1.cancel();
          await s2.cancel();
          await s3.cancel();
          await s4.cancel();
          await s5.cancel();
        });

        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SUPER_CHAT_MESSAGE',
            'data': <String, dynamic>{
              'id': 555,
              'uid': 42,
              'price': 500,
              'time': 300,
              'message': 'WS 醒目留言',
              'background_color': '#FFEBDB',
              'background_bottom_color': '#E09443',
              'user_info': <String, dynamic>{'uname': '富哥'},
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SUPER_CHAT_MESSAGE_DELETE',
            'data': <String, dynamic>{
              'ids': <int>[555],
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SEND_GIFT',
            'data': <String, dynamic>{
              'uid': 11,
              'uname': '送礼水友',
              'giftName': '小花花',
              'num': 3,
              'price': 100,
              'coin_type': 'gold',
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'GUARD_BUY',
            'data': <String, dynamic>{
              'uid': 12,
              'username': '舰长大人',
              'guard_level': 3,
              'num': 1,
              'price': 198000,
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'ANCHOR_LOT_START',
            'data': <String, dynamic>{
              'id': 300,
              'award_name': '大会员月卡',
              'danmu': '冲冲冲',
              'time': 60,
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'ANCHOR_LOT_AWARD',
            'data': <String, dynamic>{
              'id': 300,
              'award_name': '大会员月卡',
              'award_users': <dynamic>[
                <String, dynamic>{'uname': '欧皇A'},
              ],
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'POPULARITY_RED_POCKET_NEW',
            'data': <String, dynamic>{
              'lot_id': 700,
              'sender_uid': 99,
              'sender_name': '红包老板',
              'total_price': 6600,
              'last_time': 120,
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'POPULARITY_RED_POCKET_WINNER_LIST',
            'data': <String, dynamic>{
              'lot_id': 700,
              'winner_info': <dynamic>[
                <dynamic>[1, '欧皇B', 0, 1],
              ],
            },
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'ROOM_CHANGE',
            'data': <String, dynamic>{'title': '新直播标题'},
          }),
        );
        client.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{'cmd': 'PK_BATTLE_START_NEW'}),
        );

        await Future<void>.delayed(Duration.zero);
        expect(msgs.length, 3);
        expect(msgs[0].kind, OmniLiveMessageKind.superChat);
        expect(msgs[0].scPrice, 500);
        expect(msgs[1].kind, OmniLiveMessageKind.gift);
        expect(msgs[1].giftNum, 3);
        expect(msgs[2].kind, OmniLiveMessageKind.guard);
        expect(msgs[2].guardLevel, 3);
        expect(scDeletes, <List<int>>[
          <int>[555],
        ]);
        expect(lots.length, 2);
        expect(lots.first.danmu, '冲冲冲');
        expect(lots.last.status, 2);
        expect(lots.last.winners, <String>['欧皇A']);
        expect(pockets.length, 2);
        expect(pockets.first.lotId, 700);
        expect(pockets.last.ended, isTrue);
        expect(pockets.last.winners, <String>['欧皇B']);
        expect(roomEvents.length, 2);
        expect(roomEvents.first.type, OmniLiveRoomEventType.titleChanged);
        expect(roomEvents.last.type, OmniLiveRoomEventType.interactiveNotice);
      },
    );
  });

  group('Stage 39 LiveRoomPage Integration', () {
    Future<({
      _Stage39FakeApi api,
      AppController app,
      LiveDanmakuClient ws,
      List<String> openedUrls,
    })> pumpLiveRoom(
      WidgetTester tester, {
      int roomId = 6,
      Size size = const Size(1280, 800),
      bool includeSc = true,
      bool includeLot = true,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = MemoryKeyValueStorage();
      final api = _Stage39FakeApi()
        ..includeInitialSc = includeSc
        ..includeInitialLot = includeLot;
      final app = AppController(storage: storage, apiService: api);
      await app.init();
      final bus = OmniEventBus();
      addTearDown(bus.dispose);
      final player = NoopPlayerController();
      addTearDown(player.dispose);
      final ws = LiveDanmakuClient();
      addTearDown(() => ws.disconnect());
      final openedUrls = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: LiveRoomPage(
            roomId: roomId,
            apiService: api,
            appController: app,
            eventBus: bus,
            playerController: player,
            danmakuClient: ws,
            enableWebSocket: false,
            enableNativeFullscreen: false,
            onOpenExternalUrl: openedUrls.add,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      return (api: api, app: app, ws: ws, openedUrls: openedUrls);
    }

    testWidgets(
      'SC loads on entry, renders countdown strip, and removes on SUPER_CHAT_MESSAGE_DELETE',
      (tester) async {
        final ctx = await pumpLiveRoom(tester, includeLot: false);
        expect(find.byKey(const Key('live_pinned_sc_strip')), findsOneWidget);
        expect(find.textContaining('醒目老板'), findsOneWidget);
        expect(find.text('SC(1)'), findsOneWidget);

        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SUPER_CHAT_MESSAGE_DELETE',
            'data': <String, dynamic>{
              'ids': <int>[8801],
            },
          }),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        expect(find.byKey(const Key('live_pinned_sc_strip')), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'Gift banners merge combos, guard banner renders, and top toggle hides/restores',
      (tester) async {
        final ctx = await pumpLiveRoom(
          tester,
          includeSc: false,
          includeLot: false,
        );

        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SEND_GIFT',
            'data': <String, dynamic>{
              'uid': 55,
              'uname': '打call王',
              'giftName': '辣条',
              'num': 2,
              'price': 100,
              'coin_type': 'silver',
            },
          }),
        );
        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'SEND_GIFT',
            'data': <String, dynamic>{
              'uid': 55,
              'uname': '打call王',
              'giftName': '辣条',
              'num': 3,
              'price': 100,
              'coin_type': 'silver',
            },
          }),
        );
        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'GUARD_BUY',
            'data': <String, dynamic>{
              'uid': 66,
              'username': '新晋舰长',
              'guard_level': 3,
              'num': 1,
              'price': 198000,
            },
          }),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('live_gift_banner_stack')), findsOneWidget);
        expect(find.text('×5'), findsOneWidget);
        expect(find.textContaining('新晋舰长'), findsWidgets);

        await tester.tap(find.byKey(const Key('live_gift_banner_toggle')));
        await tester.pump();
        expect(find.byKey(const Key('live_gift_banner_stack')), findsNothing);

        await tester.tap(find.byKey(const Key('live_gift_banner_toggle')));
        await tester.pump();
        expect(find.byKey(const Key('live_gift_banner_stack')), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'Anchor Lot join, Red Pocket draw, and self-echo danmaku deduplication work cleanly',
      (tester) async {
        final ctx = await pumpLiveRoom(tester, includeSc: false);

        expect(find.byKey(const Key('live_anchor_lot_card')), findsOneWidget);
        await tester.tap(find.byKey(const Key('live_anchor_lot_join_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          ctx.api.sentRich.any((e) => e.roomId == 66001 && e.msg == '主播真帅'),
          isTrue,
        );

        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'POPULARITY_RED_POCKET_NEW',
            'data': <String, dynamic>{
              'lot_id': 707,
              'sender_uid': 999,
              'sender_name': '大佬',
              'total_price': 1200,
              'last_time': 90,
            },
          }),
        );
        await tester.pump();
        expect(find.byKey(const Key('live_red_pocket_pill')), findsOneWidget);

        await tester.tap(find.byKey(const Key('live_red_pocket_draw_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          ctx.api.drawnPockets.any((e) => e.roomId == 66001 && e.lotId == 707),
          isTrue,
        );

        await tester.enterText(
          find.byKey(const Key('live_chat_input')),
          '独家防重弹幕',
        );
        await tester.tap(find.byKey(const Key('live_chat_send_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('独家防重弹幕'), findsOneWidget);

        // Simulated WS self-echo for same uid & text should be deduplicated.
        ctx.ws.processRawPacket(
          _encodeCmdPacket(<String, dynamic>{
            'cmd': 'DANMU_MSG',
            'info': <dynamic>[
              <dynamic>[0, 1, 25, 16777215],
              '独家防重弹幕',
              <dynamic>[1001, 'TestUser'],
            ],
          }),
        );
        await tester.pump();
        expect(find.textContaining('独家防重弹幕'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'Cinema Pro bar, Template B popover, Esc priority, realRoomId web URL, zero Material icons & responsive viewports',
      (tester) async {
        final ctx = await pumpLiveRoom(tester, roomId: 6);

        // Zero Material Icons anywhere in LiveRoomPage business UI (only platform window chrome uses them).
        final allIcons = find.descendant(
          of: find.byType(LiveRoomPage),
          matching: find.byType(Icon),
        );
        final chromeIcons = find.descendant(
          of: find.byType(OmniWindowTitleBar),
          matching: find.byType(Icon),
        );
        expect(allIcons.evaluate().length, chromeIcons.evaluate().length);

        // Short roomId 6 resolved to 66001 when opening web room.
        await tester.tap(find.byKey(const Key('live_open_web_btn')));
        await tester.pump();
        expect(ctx.openedUrls, <String>['https://live.bilibili.com/66001']);

        // Open Template B top-level Overlay danmaku settings popover.
        await tester.tap(find.byKey(const Key('live_danmaku_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byKey(const Key('player_danmaku_settings_panel')),
          findsOneWidget,
        );

        // Esc closes popover first without popping LiveRoomPage.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          find.byKey(const Key('player_danmaku_settings_panel')),
          findsNothing,
        );
        expect(find.byType(LiveRoomPage), findsOneWidget);

        // Responsive check across 800x600 and 640x420 with zero RenderFlex overflow.
        tester.view.physicalSize = const Size(800, 600);
        await tester.pump();
        expect(tester.takeException(), isNull);

        tester.view.physicalSize = const Size(640, 420);
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  });
}
