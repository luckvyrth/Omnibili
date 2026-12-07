import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_comments_panel.dart';
import '../widgets/omni_image_lightbox_dialog.dart';
import '../widgets/omni_window_chrome.dart';
import 'user_space_page.dart';

/// Full-page detail view for a rich dynamic post with embedded comments,
/// clickable author space link, image lightbox, forwarded post, and responsive
/// split/stacked layout across narrow viewports.
class DynamicDetailPage extends StatelessWidget {
  final OmniDynamicItem item;
  final BiliApiService apiService;
  final int currentUserMid;
  final void Function(OmniVideoItem video) onVideoTap;
  final bool enableNativeFullscreen;

  const DynamicDetailPage({
    super.key,
    required this.item,
    required this.apiService,
    this.currentUserMid = 0,
    required this.onVideoTap,
    this.enableNativeFullscreen = true,
  });

  void _openUserSpace(BuildContext context, int mid, String uname) {
    if (mid <= 0 && uname.trim().isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserSpacePage(
          apiService: apiService,
          mid: mid,
          uname: uname,
          enableNativeWindowControls: enableNativeFullscreen,
          onLoginRequested: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请先在首页左下角扫码登录')),
          ),
          onVideoTap: (video) {
            Navigator.of(context).pop();
            onVideoTap(video);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final oid = int.tryParse(item.commentIdStr) ?? int.tryParse(item.id) ?? 0;

    return Scaffold(
      body: Column(
        children: [
          OmniWindowTitleBar(
            useGlass: true,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            borderRadius: BorderRadius.circular(20),
            boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
            enableNativeWindowControls: enableNativeFullscreen,
            leading: OmniBackButton(
              onPressed: () => Navigator.of(context).pop(),
            ),
            center: Text(
              '动态详情 · ${item.authorName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final contentScroll = _buildDetailContent(context, theme, hairline);
                final commentWidget = oid > 0
                    ? OmniCommentsPanel(
                        aid: oid,
                        commentType: item.commentType,
                        videoAuthorMid: item.authorMid,
                        currentUserMid: currentUserMid,
                        apiService: apiService,
                        initialTotalCount: item.commentCount,
                        onUserTap: (mid, uname) =>
                            _openUserSpace(context, mid, uname),
                      )
                    : const Center(child: Text('该动态暂不支持评论'));

                if (constraints.maxWidth >= 860) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: contentScroll),
                      Container(
                        width: constraints.maxWidth >= 1100 ? 420 : 350,
                        decoration: BoxDecoration(
                          border: Border(left: BorderSide(color: hairline)),
                        ),
                        child: commentWidget,
                      ),
                    ],
                  );
                }

                return Column(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * 0.48,
                      ),
                      child: contentScroll,
                    ),
                    Divider(height: 1, color: hairline),
                    Expanded(child: commentWidget),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailContent(
    BuildContext context,
    ThemeData theme,
    Color hairline,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: Key('detail_author_${item.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: () =>
                _openUserSpace(context, item.authorMid, item.authorName),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipOval(
                    child: Container(
                      width: 40,
                      height: 40,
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
                                child: BiliSvg('ui/person_me_line', size: 18),
                              ),
                            )
                          : const Center(
                              child: BiliSvg('ui/person_me_line', size: 18),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.authorName,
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
            const SizedBox(height: 14),
            Text(
              item.articleTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (item.text.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText(
              item.text,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
          ],
          if (item.imageUrls.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < item.imageUrls.length; i++)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: Key('detail_img_${item.id}_$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => unawaited(
                        showOmniImageLightbox(
                          context,
                          imageUrls: item.imageUrls,
                          initialIndex: i,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 180,
                          height: 180,
                          color: OmniThemeTokens.softFillColor(context),
                          child: Image.network(
                            item.imageUrls[i],
                            width: 180,
                            height: 180,
                            cacheWidth: 480,
                            fit: BoxFit.cover,
                            headers: const <String, String>{
                              'Referer': 'https://www.bilibili.com/',
                              'User-Agent': BiliEndpoints.pcUserAgent,
                            },
                            errorBuilder: (_, _, _) => const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (item.videoItem != null) ...[
            const SizedBox(height: 14),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: hairline),
              ),
              tileColor: OmniThemeTokens.softFillColor(context),
              leading: const BiliSvg('ui/play_fill', size: 20),
              title: Text(item.videoItem!.title),
              subtitle: Text(item.videoItem!.authorName),
              onTap: () => onVideoTap(item.videoItem!),
            ),
          ],
          if (item.voteTitle.isNotEmpty) ...[
            const SizedBox(height: 14),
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
                    '投票：${item.voteTitle}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final opt in item.voteOptions.take(6))
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('• $opt', style: theme.textTheme.bodySmall),
                    ),
                ],
              ),
            ),
          ],
          if (item.origDynamic != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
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
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.origDynamic!.text.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      item.origDynamic!.text,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                    ),
                  ],
                  if (item.origDynamic!.imageUrls.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0;
                            i < item.origDynamic!.imageUrls.take(6).length;
                            i++)
                          GestureDetector(
                            onTap: () => unawaited(
                              showOmniImageLightbox(
                                context,
                                imageUrls: item.origDynamic!.imageUrls,
                                initialIndex: i,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                item.origDynamic!.imageUrls[i],
                                width: 112,
                                height: 112,
                                cacheWidth: 320,
                                fit: BoxFit.cover,
                                headers: const <String, String>{
                                  'Referer': 'https://www.bilibili.com/',
                                  'User-Agent': BiliEndpoints.pcUserAgent,
                                },
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
