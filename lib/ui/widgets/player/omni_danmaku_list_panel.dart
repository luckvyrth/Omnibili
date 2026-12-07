import 'package:flutter/material.dart';

import '../../../core/models/video_item.dart';
import '../../../core/plugin_api/danmaku_filter.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';

/// Right-hand sidebar tab showing searchable danmaku list with click-to-seek
/// and quick copy / block actions.
class OmniDanmakuListPanel extends StatefulWidget {
  final List<DanmakuItem> items;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<DanmakuItem> onCopy;
  final ValueChanged<DanmakuItem> onBlockKeyword;
  final ValueChanged<DanmakuItem> onBlockUser;
  final ValueChanged<DanmakuItem>? onLike;

  const OmniDanmakuListPanel({
    super.key,
    required this.items,
    required this.onSeek,
    required this.onCopy,
    required this.onBlockKeyword,
    required this.onBlockUser,
    this.onLike,
  });

  @override
  State<OmniDanmakuListPanel> createState() => _OmniDanmakuListPanelState();
}

class _OmniDanmakuListPanelState extends State<OmniDanmakuListPanel> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items
            .where((d) => d.text.toLowerCase().contains(q))
            .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    key: const Key('danmaku_list_search_field'),
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: '搜索弹幕关键词...',
                      hintStyle: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 10, right: 6),
                        child: BiliSvg(
                          'ui/magnifier_search_line',
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 28,
                                height: 28,
                              ),
                              icon: BiliSvg(
                                'ui/xmark_close_line',
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: OmniThemeTokens.softFillColor(context),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                q.isEmpty
                    ? '共 ${widget.items.length} 条'
                    : '匹配 ${filtered.length} 条',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: hairline),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    q.isEmpty ? '暂无弹幕' : '未找到包含“$_query”的弹幕',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: hairline.withValues(alpha: 0.5)),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final timeText = OmniVideoItem.formatDuration(
                      item.timeSeconds.round(),
                    );
                    return InkWell(
                      key: Key('danmaku_list_row_$index'),
                      onTap: () => widget.onSeek(
                        Duration(milliseconds: (item.timeSeconds * 1000).round()),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              child: Text(
                                timeText,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                  color: theme.colorScheme.primary,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item.displayText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12.5,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '复制弹幕',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 26,
                                height: 26,
                              ),
                              icon: BiliSvg(
                                'ui/copy_line',
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () => widget.onCopy(item),
                            ),
                            if (widget.onLike != null && item.dmid > 0)
                              IconButton(
                                tooltip: '点赞弹幕',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 26,
                                  height: 26,
                                ),
                                icon: BiliSvg(
                                  'ui/hand_thumbsup_line',
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                onPressed: () => widget.onLike!(item),
                              ),
                            IconButton(
                              tooltip: '屏蔽此词',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 26,
                                height: 26,
                              ),
                              icon: BiliSvg(
                                'ui/blocked_line',
                                size: 14,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () => widget.onBlockKeyword(item),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
