import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/state/app_controller.dart';
import '../../core/state/feed_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_card_action_scope.dart';
import '../widgets/omni_image_lightbox_dialog.dart';
import '../widgets/omni_segmented_bar.dart';
import '../widgets/omni_state_view.dart';
import 'dynamic_detail_page.dart';
import 'user_space_page.dart';
import 'video_feed_page.dart';

/// Host page for the `关注` section, keeping the default `视频投稿` feed
/// identical while adding `全部动态` and `图文专栏` rich-media modes.
class RichDynamicsHostPage extends StatefulWidget {
  final FeedController videoDynamicsController;
  final BiliApiService apiService;
  final AppController appController;
  final void Function(OmniVideoItem item) onVideoTap;
  final VoidCallback onLoginRequested;
  final bool enableNativeFullscreen;

  const RichDynamicsHostPage({
    super.key,
    required this.videoDynamicsController,
    required this.apiService,
    required this.appController,
    required this.onVideoTap,
    required this.onLoginRequested,
    this.enableNativeFullscreen = true,
  });

  @override
  State<RichDynamicsHostPage> createState() => _RichDynamicsHostPageState();
}

class _RichDynamicsHostPageState extends State<RichDynamicsHostPage> {
  int _mode = 0; // 0:视频投稿 1:全部动态 2:图文专栏
  List<OmniDynamicItem> _items = const <OmniDynamicItem>[];
  String _nextOffset = '';
  bool _hasMore = false;
  bool _loading = false;
  String? _error;

  String get _apiType => _mode == 2 ? 'article' : 'all';

  Future<void> _loadRich({bool reset = true}) async {
    setState(() {
      _loading = true;
      if (reset) _error = null;
    });
    final res = await widget.apiService.fetchRichDynamics(
      type: _apiType,
      offset: reset ? null : _nextOffset,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (res) {
        case ApiSuccess<List<OmniDynamicItem>>(
            :final data,
            :final nextCursor,
            :final hasMore,
          ):
          _items = reset ? data : <OmniDynamicItem>[..._items, ...data];
          _nextOffset = nextCursor ?? '';
          _hasMore = hasMore;
        case ApiFailure<List<OmniDynamicItem>>(:final message):
          _error = message;
      }
    });
  }

  Future<void> _toggleLike(int index) async {
    final item = _items[index];
    final nextLike = !item.isLiked;
    final res = await widget.apiService.thumbDynamic(
      dynamicId: item.id,
      like: nextLike,
    );
    if (!mounted) return;
    if (res is ApiSuccess<bool>) {
      setState(() {
        final copy = List<OmniDynamicItem>.of(_items);
        copy[index] = item.copyWith(
          isLiked: nextLike,
          likeCount: (item.likeCount + (nextLike ? 1 : -1)).clamp(0, 1 << 30),
        );
        _items = copy;
      });
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  void _openUserSpace(int mid, String uname) {
    if (mid <= 0 && uname.trim().isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OmniCardActionScope.wrapIfPresent(
          context,
          child: UserSpacePage(
            apiService: widget.apiService,
            mid: mid,
            uname: uname,
            enableNativeWindowControls: widget.enableNativeFullscreen,
            onLoginRequested: widget.onLoginRequested,
            onVideoTap: (video) {
              Navigator.of(context).pop();
              widget.onVideoTap(video);
            },
          ),
        ),
      ),
    );
  }

  void _openDetail(OmniDynamicItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OmniCardActionScope.wrapIfPresent(
          context,
          child: DynamicDetailPage(
            item: item,
            apiService: widget.apiService,
            currentUserMid: widget.appController.currentUser.mid,
            onVideoTap: widget.onVideoTap,
            enableNativeFullscreen: widget.enableNativeFullscreen,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OmniSegmentedBar<int>(
              items: const <OmniSegmentedItem<int>>[
                OmniSegmentedItem<int>(
                  key: Key('dynamics_mode_video'),
                  value: 0,
                  label: '视频投稿',
                ),
                OmniSegmentedItem<int>(
                  key: Key('dynamics_mode_all'),
                  value: 1,
                  label: '全部动态',
                ),
                OmniSegmentedItem<int>(
                  key: Key('dynamics_mode_draw'),
                  value: 2,
                  label: '图文专栏',
                ),
              ],
              selectedValue: _mode,
              onChanged: (mode) {
                setState(() => _mode = mode);
                if (mode != 0) {
                  _loadRich(reset: true);
                }
              },
            ),
          ),
        ),
        Expanded(
          child: _mode == 0
              ? VideoFeedPage(
                  title: '关注动态',
                  controller: widget.videoDynamicsController,
                  onVideoTap: widget.onVideoTap,
                  onLoginRequested: widget.onLoginRequested,
                  emptyTitle: '暂无关注动态',
                  emptySubtitle: '关注的 UP 主近期暂无新视频投稿',
                )
              : _buildRichFeed(),
        ),
      ],
    );
  }

  Widget _buildRichFeed() {
    if (_loading && _items.isEmpty) {
      return const OmniStateView.loading(title: '正在加载动态...');
    }
    if (_error != null && _items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载动态失败',
        subtitle: _error!,
        actionLabel: '重试',
        onAction: () => _loadRich(reset: true),
      );
    }
    if (_items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/windmill_moments_fill',
        title: '暂无动态',
        subtitle: '关注的 UP 主近期暂无动态内容',
        actionLabel: '刷新',
        onAction: () => _loadRich(reset: true),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return Center(
            child: TextButton(
              onPressed: _loading ? null : () => _loadRich(reset: false),
              child: Text(_loading ? '加载中...' : '加载更多动态'),
            ),
          );
        }
        final item = _items[index];
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: _RichDynamicCard(
              item: item,
              onTapDetail: () => _openDetail(item),
              onTapLike: () => _toggleLike(index),
              onTapAuthor: () => _openUserSpace(item.authorMid, item.authorName),
              onTapImage: (idx) => unawaited(
                showOmniImageLightbox(
                  context,
                  imageUrls: item.imageUrls,
                  initialIndex: idx,
                ),
              ),
              onVideoTap: widget.onVideoTap,
            ),
          ),
        );
      },
    );
  }
}

class _RichDynamicCard extends StatelessWidget {
  final OmniDynamicItem item;
  final VoidCallback onTapDetail;
  final VoidCallback onTapLike;
  final VoidCallback onTapAuthor;
  final ValueChanged<int> onTapImage;
  final void Function(OmniVideoItem video) onVideoTap;

  const _RichDynamicCard({
    required this.item,
    required this.onTapDetail,
    required this.onTapLike,
    required this.onTapAuthor,
    required this.onTapImage,
    required this.onVideoTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
        boxShadow: OmniThemeTokens.cardShadow(theme.brightness),
      ),
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
          side: BorderSide(color: hairline),
        ),
        child: InkWell(
          key: Key('rich_dyn_card_${item.id}'),
          borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
          onTap: onTapDetail,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: Key('dyn_author_${item.id}'),
                borderRadius: BorderRadius.circular(8),
                onTap: onTapAuthor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipOval(
                        child: Container(
                          width: 36,
                          height: 36,
                          color: OmniThemeTokens.softFillColor(context),
                          child: item.authorFace.isNotEmpty
                              ? Image.network(
                                  item.authorFace,
                                  fit: BoxFit.cover,
                                  cacheWidth: 96,
                                  headers: const <String, String>{
                                    'Referer': 'https://www.bilibili.com/',
                                    'User-Agent': BiliEndpoints.pcUserAgent,
                                  },
                                  errorBuilder: (_, _, _) => const Center(
                                    child: BiliSvg('ui/person_me_line', size: 16),
                                  ),
                                )
                              : const Center(
                                  child: BiliSvg('ui/person_me_line', size: 16),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (item.pubTimeText.isNotEmpty)
                              Text(
                                item.pubTimeText,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (item.articleTitle.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  item.articleTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (item.text.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item.text,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
              ],
              if (item.imageUrls.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < item.imageUrls.take(9).length; i++)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          key: Key('dyn_img_${item.id}_$i'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTapImage(i),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              width: 112,
                              height: 112,
                              color: OmniThemeTokens.softFillColor(context),
                              child: Image.network(
                                item.imageUrls[i],
                                width: 112,
                                height: 112,
                                cacheWidth: 320,
                                fit: BoxFit.cover,
                                headers: const <String, String>{
                                  'Referer': 'https://www.bilibili.com/',
                                  'User-Agent': BiliEndpoints.pcUserAgent,
                                },
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (item.videoItem != null) ...[
                const SizedBox(height: 10),
                Material(
                  color: OmniThemeTokens.softFillColor(context),
                  borderRadius: BorderRadius.circular(10),
                  child: ListTile(
                    leading: const BiliSvg('ui/play_fill', size: 18),
                    title: Text(
                      item.videoItem!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(item.videoItem!.authorName),
                    onTap: () => onVideoTap(item.videoItem!),
                  ),
                ),
              ],
              if (item.voteTitle.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: OmniThemeTokens.softFillColor(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '投票：${item.voteTitle}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      for (final opt in item.voteOptions.take(4))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('• $opt', style: theme.textTheme.bodySmall),
                        ),
                    ],
                  ),
                ),
              ],
              if (item.origDynamic != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: OmniThemeTokens.softFillColor(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@${item.origDynamic!.authorName}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (item.origDynamic!.text.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.origDynamic!.text,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton.icon(
                    key: Key('rich_dyn_like_${item.id}'),
                    icon: BiliSvg(
                      item.isLiked
                          ? 'ui/hand_thumbsup_fill'
                          : 'ui/hand_thumbsup_line',
                      size: 16,
                      color: item.isLiked
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    label: Text('${item.likeCount}'),
                    onPressed: onTapLike,
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    key: Key('rich_dyn_comment_${item.id}'),
                    icon: BiliSvg(
                      'ui/bubble_comment_line',
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    label: Text(
                      item.commentCount > 0
                          ? OmniVideoItem.formatCount(item.commentCount)
                          : '0',
                    ),
                    onPressed: onTapDetail,
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: BiliSvg(
                      'ui/arrow_share_line',
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    label: Text('${item.forwardCount}'),
                    onPressed: onTapDetail,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
