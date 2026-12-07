import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/models/content_ecosystem.dart';
import '../../../core/state/app_controller.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../glass/omni_glass.dart';

/// Popover panel displaying search history and a two-column editorial Bilibili
/// hot-search ranking list (热搜 A).
class OmniSearchPopover extends StatelessWidget {
  final AppController appController;
  final List<OmniHotSearchWord> hotWords;
  final bool loadingHotWords;
  final ValueChanged<String> onSelectKeyword;
  final VoidCallback onClose;
  final double width;

  const OmniSearchPopover({
    super.key,
    required this.appController,
    required this.hotWords,
    this.loadingHotWords = false,
    required this.onSelectKeyword,
    required this.onClose,
    this.width = 480.0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final history = appController.searchHistory;
    final maxAllowedWidth = math.max(
      260.0,
      MediaQuery.sizeOf(context).width - 24.0,
    );
    final effectiveWidth = math.min(width, maxAllowedWidth);
    final twoColumns = effectiveWidth >= 380.0;
    final visibleHot = hotWords.take(10).toList(growable: false);
    final surfaceColor = isDark
        ? OmniThemeTokens.surfaceDark.withValues(alpha: 0.96)
        : OmniThemeTokens.surfacePureWhite.withValues(alpha: 0.98);
    final borderColor =
        isDark ? OmniThemeTokens.hairlineDark : OmniThemeTokens.hairlineLight;

    return Container(
      key: const Key('omni_search_popover_card'),
      width: effectiveWidth,
      constraints: const BoxConstraints(maxHeight: 420),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: isDark
                ? const Color(0x66000000)
                : const Color(0x22505E7F),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    '搜索历史',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (history.isNotEmpty)
                    TextButton(
                      key: const Key('search_history_clear_btn'),
                      onPressed: appController.clearSearchHistory,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('清空历史'),
                    ),
                  OmniGlassIconButton(
                    tooltip: '关闭',
                    size: 26,
                    onPressed: onClose,
                    icon: BiliSvg(
                      'ui/xmark_close_line',
                      size: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '暂无搜索历史',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final kw in history)
                      _HistoryTagChip(
                        key: Key('search_history_chip_$kw'),
                        label: kw,
                        onTap: () => onSelectKeyword(kw),
                        onDelete: () => appController.removeSearchHistory(kw),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  BiliSvg(
                    'ui/fire_trending_line',
                    size: 15,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'B站热搜',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (loadingHotWords && visibleHot.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (visibleHot.isEmpty)
                Text(
                  '暂无热搜榜单',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else if (twoColumns)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0;
                              i < math.min(5, visibleHot.length);
                              i++)
                            _HotSearchRow(
                              key: Key('hot_word_$i'),
                              rank: i + 1,
                              word: visibleHot[i],
                              onTap: () => onSelectKeyword(visibleHot[i].keyword),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 5; i < visibleHot.length; i++)
                            _HotSearchRow(
                              key: Key('hot_word_$i'),
                              rank: i + 1,
                              word: visibleHot[i],
                              onTap: () => onSelectKeyword(visibleHot[i].keyword),
                            ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < visibleHot.length; i++)
                      _HotSearchRow(
                        key: Key('hot_word_$i'),
                        rank: i + 1,
                        word: visibleHot[i],
                        onTap: () => onSelectKeyword(visibleHot[i].keyword),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryTagChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _HistoryTagChip({
    super.key,
    required this.label,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_HistoryTagChip> createState() => _HistoryTagChipState();
}

class _HistoryTagChipState extends State<_HistoryTagChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.11 : 0.065)
        : OmniThemeTokens.softFillLight;
    final border = _hovered
        ? theme.colorScheme.primary.withValues(alpha: 0.45)
        : (isDark
            ? OmniThemeTokens.hairlineDark
            : OmniThemeTokens.hairlineLight);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 24,
        padding: const EdgeInsets.only(left: 8, right: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: border, width: 0.85),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDelete,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: BiliSvg(
                  'ui/xmark_close_line',
                  size: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HotSearchRow extends StatefulWidget {
  final int rank;
  final OmniHotSearchWord word;
  final VoidCallback onTap;

  const _HotSearchRow({
    super.key,
    required this.rank,
    required this.word,
    required this.onTap,
  });

  @override
  State<_HotSearchRow> createState() => _HotSearchRowState();
}

class _HotSearchRowState extends State<_HotSearchRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.065)
        : Colors.black.withValues(alpha: 0.045);

    final (Color badgeBg, Color badgeFg) = switch (widget.rank) {
      1 => (const Color(0xFFFB7299), Colors.white),
      2 => (const Color(0xFFF97316), Colors.white),
      3 => (const Color(0xFFEAB308), const Color(0xFF111827)),
      _ => (Colors.transparent, theme.colorScheme.onSurfaceVariant),
    };

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Container(
                width: 19,
                height: 19,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${widget.rank}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight:
                        widget.rank <= 3 ? FontWeight.w700 : FontWeight.w600,
                    color: badgeFg,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.word.showName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight:
                        widget.rank <= 3 ? FontWeight.w600 : FontWeight.w400,
                    color: _hovered
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (widget.word.isHot) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFB7299).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    '热',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFB7299),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
