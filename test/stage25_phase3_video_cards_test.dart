import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:omnibili/core/models/video_item.dart';
import 'package:omnibili/core/network/bili_api_service.dart';
import 'package:omnibili/core/state/feed_controller.dart';
import 'package:omnibili/ui/pages/video_feed_page.dart';
import 'package:omnibili/ui/theme/omni_theme.dart';
import 'package:omnibili/ui/widgets/omni_video_card.dart';
import 'package:omnibili/ui/widgets/omni_video_grid.dart';

void main() {
  group('Stage 25 Phase 3 - BiliPai Video Cards, Grid & Glass Refresh', () {
    const sampleItem = OmniVideoItem(
      bvid: 'BV1bilipai01',
      aid: 101,
      cid: 202,
      title: 'BiliPai 风格卡片视觉测试：圆角封面、弹幕数、高赞标签与快捷菜单',
      coverUrl: '',
      authorName: '测试UP主',
      durationSeconds: 185,
      viewCount: 128000,
      danmakuCount: 2450,
      pubDateText: '2小时前',
      tagText: '18万点赞',
    );

    testWidgets(
      'OmniVideoCard renders stats, tag pill, RepaintBoundary, and zero BackdropFilter',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 280,
                  height: 240,
                  child: OmniVideoCard(
                    item: sampleItem,
                    onTap: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('12.8万'), findsOneWidget);
        expect(find.text('2450'), findsOneWidget);
        expect(find.text('03:05'), findsOneWidget);
        expect(find.byKey(const Key('card_tag_BV1bilipai01')), findsOneWidget);
        expect(find.text('18万点赞'), findsOneWidget);
        expect(find.text('测试UP主'), findsOneWidget);
        expect(find.text('2小时前'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'OmniVideoCard quick menu triggers onQuickMenuAction without firing card onTap',
      (tester) async {
        var cardTapped = false;
        String? selectedAction;

        await tester.pumpWidget(
          MaterialApp(
            theme: OmniTheme.light(),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 280,
                  height: 240,
                  child: OmniVideoCard(
                    item: sampleItem,
                    onTap: (_) => cardTapped = true,
                    onQuickMenuAction: (action) => selectedAction = action,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('card_more_BV1bilipai01')));
        await tester.pumpAndSettle();

        expect(find.text('复制 BV 号'), findsOneWidget);
        await tester.tap(find.text('复制 BV 号'));
        await tester.pumpAndSettle();

        expect(selectedAction, 'copy_bvid');
        expect(cardTapped, isFalse);
      },
    );

    testWidgets(
      'VideoFeedPage renders glass refresh button toggling BackdropFilter cleanly',
      (tester) async {
        final controller = FeedController(
          (_) async => const ApiSuccess<List<OmniVideoItem>>(<OmniVideoItem>[
            sampleItem,
          ]),
        );
        await controller.refresh();

        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(liquidGlassEnabled: true),
            home: Scaffold(
              body: VideoFeedPage(
                title: '推荐',
                controller: controller,
                onVideoTap: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('feed_refresh_glass')), findsOneWidget);
        expect(find.byKey(const Key('feed_refresh_button')), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: OmniTheme.light(liquidGlassEnabled: false),
            home: Scaffold(
              body: VideoFeedPage(
                title: '推荐',
                controller: controller,
                onVideoTap: (_) {},
                onLoginRequested: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'OmniVideoGrid renders cleanly at 1280x800 and 640x420 without overflow',
      (tester) async {
        final items = List<OmniVideoItem>.generate(
          6,
          (i) => OmniVideoItem(
            bvid: 'BV1grid000$i',
            aid: i + 1,
            cid: i + 10,
            title: '网格测试视频 $i',
            coverUrl: '',
            authorName: 'UP主$i',
            durationSeconds: 120 + i,
            viewCount: 5000 + i * 100,
          ),
        );

        for (final size in const <Size>[Size(1280, 800), Size(640, 420)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MaterialApp(
              theme: OmniTheme.dark(),
              home: Scaffold(
                body: OmniVideoGrid(
                  items: items,
                  hasMore: true,
                  isLoadingMore: false,
                  onVideoTap: (_) {},
                  onLoadMore: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });
}
