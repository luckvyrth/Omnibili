import 'package:flutter/material.dart';

import '../../core/models/video_item.dart';
import '../../core/state/feed_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_video_grid.dart';

/// Reusable desktop video feed page powered by a [FeedController].
/// Matches the official Bilibili desktop layout with a clean full-bleed grid
/// and a floating bottom-right circular refresh button.
class VideoFeedPage extends StatelessWidget {
  final String title;
  final FeedController controller;
  final ValueChanged<OmniVideoItem> onVideoTap;
  final VoidCallback onLoginRequested;
  final Widget? header;
  final bool showHeader;
  final String emptyTitle;
  final String emptySubtitle;
  final String? cardActionTooltip;
  final String? cardActionSvgName;
  final ValueChanged<OmniVideoItem>? onCardActionTap;

  const VideoFeedPage({
    super.key,
    required this.title,
    required this.controller,
    required this.onVideoTap,
    required this.onLoginRequested,
    this.header,
    this.showHeader = false,
    this.emptyTitle = '暂无内容',
    this.emptySubtitle = '当前列表为空，可以点击右下角刷新重试',
    this.cardActionTooltip,
    this.cardActionSvgName,
    this.onCardActionTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showHeader)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 6),
                    child: Row(
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (controller.items.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: OmniThemeTokens.softFillColor(context),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: hairline),
                            ),
                            child: Text(
                              '${controller.items.length} 条内容',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (controller.isLoading && controller.items.isNotEmpty)
                  const LinearProgressIndicator(minHeight: 2),
                if (controller.errorMessage != null &&
                    controller.items.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                    child: Material(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            BiliSvg(
                              'ui/warning_report_circle_line',
                              size: 16,
                              color: theme.colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                controller.errorMessage!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: controller.refresh,
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ?header,
                Expanded(
                  child: _buildContent(),
                ),
              ],
            ),
            Positioned(
              right: 22,
              bottom: 22,
              child: OmniGlassSurface(
                key: const Key('feed_refresh_glass'),
                width: 44,
                height: 44,
                shape: BoxShape.circle,
                boxShadow: OmniThemeTokens.cardHoverShadow(theme.brightness),
                child: Center(
                  child: IconButton(
                    key: const Key('feed_refresh_button'),
                    tooltip: '刷新',
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 42,
                      height: 42,
                    ),
                    onPressed: controller.isLoading ? null : controller.refresh,
                    icon: controller.isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : BiliSvg(
                            'ui/arrow_refresh_line',
                            size: 20,
                            color: theme.colorScheme.onSurface,
                          ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildContent() {
    if (controller.isLoading && controller.items.isEmpty) {
      return const OmniStateView.loading();
    }

    if (controller.requiresLogin && controller.items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/person_me_line',
        title: '需要登录 B站账号',
        subtitle: controller.errorMessage ?? '登录后即可同步关注动态、稍后再看、历史与收藏',
        actionLabel: '扫码登录',
        onAction: onLoginRequested,
      );
    }

    if (controller.errorMessage != null && controller.items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: controller.errorMessage!,
        actionLabel: '重新加载',
        onAction: controller.refresh,
      );
    }

    if (controller.items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/folder_null_line',
        title: emptyTitle,
        subtitle: emptySubtitle,
        actionLabel: '刷新',
        onAction: controller.refresh,
      );
    }

    return OmniVideoGrid(
      items: controller.items,
      hasMore: controller.hasMore,
      isLoadingMore: controller.isLoadingMore,
      onLoadMore: controller.loadMore,
      onVideoTap: onVideoTap,
      cardActionTooltip: cardActionTooltip,
      cardActionSvgName: cardActionSvgName,
      onCardActionTap: onCardActionTap,
    );
  }
}
