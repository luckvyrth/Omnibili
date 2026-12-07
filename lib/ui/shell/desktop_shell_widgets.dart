import 'package:flutter/material.dart';

import '../../core/models/user_profile.dart';
import '../../core/models/video_item.dart';
import '../theme/omni_glass_theme.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';

/// Top bar tab chip with animated pink underline indicator.
class OmniTopTabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const OmniTopTabChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                color: selected ? accent : theme.colorScheme.onSurface,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: selected ? 20 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: selected ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Left navigation rail item supporting collapsed icon-only and extended states.
class OmniRailItem extends StatefulWidget {
  final String sectionId;
  final String label;
  final String svgName;
  final String selectedSvgName;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  const OmniRailItem({
    super.key,
    required this.sectionId,
    required this.label,
    required this.svgName,
    required this.selectedSvgName,
    required this.selected,
    required this.extended,
    required this.onTap,
  });

  @override
  State<OmniRailItem> createState() => _OmniRailItemState();
}

class _OmniRailItemState extends State<OmniRailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selected = widget.selected;
    final accent = theme.colorScheme.primary;
    final bgColor = selected
        ? accent.withValues(alpha: isDark ? 0.24 : 0.16)
        : (_hovered
            ? (isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0x0D505E7F))
            : Colors.transparent);
    final unselectedColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : OmniThemeTokens.textSecondaryLight;
    final fgColor = selected ? accent : unselectedColor;

    final itemWidget = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('nav_section_${widget.sectionId}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          width: widget.extended ? null : 46,
          height: widget.extended ? null : 46,
          padding: widget.extended
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: selected
                ? Border.all(
                    color: accent.withValues(alpha: isDark ? 0.42 : 0.28),
                    width: 1.0,
                  )
                : null,
          ),
          child: widget.extended
              ? Row(
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Center(
                        child: BiliSvg(
                          selected ? widget.selectedSvgName : widget.svgName,
                          size: 24,
                          color: fgColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          color: selected ? accent : theme.colorScheme.onSurface,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: BiliSvg(
                    selected ? widget.selectedSvgName : widget.svgName,
                    size: 24,
                    color: fgColor,
                  ),
                ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: widget.extended
          ? itemWidget
          : Tooltip(
              message: widget.label,
              waitDuration: const Duration(milliseconds: 350),
              child: itemWidget,
            ),
    );
  }
}

/// Utility action button in the left navigation rail (e.g. Theme mode).
class OmniRailUtilityIcon extends StatefulWidget {
  final String tooltip;
  final String svgName;
  final bool extended;
  final String label;
  final VoidCallback onTap;

  const OmniRailUtilityIcon({
    super.key,
    required this.tooltip,
    required this.svgName,
    required this.extended,
    required this.label,
    required this.onTap,
  });

  @override
  State<OmniRailUtilityIcon> createState() => _OmniRailUtilityIconState();
}

class _OmniRailUtilityIconState extends State<OmniRailUtilityIcon> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = _hovered
        ? (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.05))
        : Colors.transparent;

    final iconColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF4E5359);

    final itemWidget = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          width: widget.extended ? null : 46,
          height: widget.extended ? null : 46,
          padding: widget.extended
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: widget.extended
              ? Row(
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Center(
                        child: BiliSvg(
                          widget.svgName,
                          size: 24,
                          color: iconColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: BiliSvg(
                    widget.svgName,
                    size: 24,
                    color: iconColor,
                  ),
                ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: widget.extended
          ? itemWidget
          : Tooltip(
              message: widget.tooltip,
              waitDuration: const Duration(milliseconds: 350),
              child: itemWidget,
            ),
    );
  }
}

/// Account footer button in the left navigation rail.
class OmniRailAccountFooter extends StatefulWidget {
  final OmniUserProfile user;
  final bool extended;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenLogin;

  const OmniRailAccountFooter({
    super.key,
    required this.user,
    required this.extended,
    required this.onOpenSettings,
    required this.onOpenLogin,
  });

  @override
  State<OmniRailAccountFooter> createState() => _OmniRailAccountFooterState();
}

class _OmniRailAccountFooterState extends State<OmniRailAccountFooter> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = widget.user;

    if (!user.isLogin) {
      if (!widget.extended) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Tooltip(
            message: '扫码登录',
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: widget.onOpenLogin,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Center(
                  child: BiliSvg(
                    'ui/qrcode_line',
                    size: 24,
                    color: theme.brightness == Brightness.dark
                        ? theme.colorScheme.onSurfaceVariant
                        : const Color(0xFF4E5359),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: OutlinedButton.icon(
          onPressed: widget.onOpenLogin,
          icon: BiliSvg(
            'ui/qrcode_line',
            size: 16,
            color: theme.colorScheme.primary,
          ),
          label: const Text('扫码登录'),
        ),
      );
    }

    final row = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpenSettings,
        child: AnimatedContainer(
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          width: widget.extended ? null : 44,
          height: widget.extended ? null : 44,
          padding: widget.extended
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: _hovered
                ? (theme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: widget.extended
              ? Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Center(
                        child: CircleAvatar(
                          radius: 12,
                          backgroundImage: user.faceUrl.isNotEmpty
                              ? NetworkImage(
                                  user.faceUrl,
                                  headers: const <String, String>{
                                    'Referer': 'https://www.bilibili.com/',
                                    'User-Agent': 'Mozilla/5.0',
                                  },
                                )
                              : null,
                          child: user.faceUrl.isEmpty
                              ? BiliSvg(
                                  'ui/person_me_line',
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        user.uname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: CircleAvatar(
                    radius: 13,
                    backgroundImage: user.faceUrl.isNotEmpty
                        ? NetworkImage(user.faceUrl)
                        : null,
                    child: user.faceUrl.isEmpty
                        ? BiliSvg(
                            'ui/person_me_line',
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          )
                        : null,
                  ),
                ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: widget.extended
          ? row
          : Tooltip(
              message: '${user.uname} (已登录)',
              waitDuration: const Duration(milliseconds: 350),
              child: row,
            ),
    );
  }
}

/// User card in the User Search results grid.
class OmniUserSearchCard extends StatelessWidget {
  final OmniUserSearchItem user;
  final bool isFollowed;
  final bool isBusy;
  final Color hairline;
  final ThemeData theme;
  final VoidCallback onTap;
  final VoidCallback onToggleFollow;

  const OmniUserSearchCard({
    super.key,
    required this.user,
    required this.isFollowed,
    required this.isBusy,
    required this.hairline,
    required this.theme,
    required this.onTap,
    required this.onToggleFollow,
  });

  @override
  Widget build(BuildContext context) {
    return SelectionContainer.disabled(
      child: Material(
        color: theme.colorScheme.surface,
        shape: OmniThemeTokens.squircle(
          14,
          side: BorderSide(color: hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundImage: user.faceUrl.isNotEmpty
                      ? NetworkImage(user.faceUrl)
                      : null,
                  child: user.faceUrl.isEmpty
                      ? BiliSvg(
                          'ui/person_me_line',
                          size: 24,
                          color: theme.colorScheme.onSurfaceVariant,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.uname,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          BiliLevelBadge(level: user.level, height: 14),
                          if (user.isLive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFB7299),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                '直播中',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${OmniVideoItem.formatCount(user.fans)} 粉丝 · ${user.videos} 视频',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (user.usign.isNotEmpty ||
                          user.verifyInfo.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          user.verifyInfo.isNotEmpty
                              ? user.verifyInfo
                              : user.usign,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: isBusy ? null : onToggleFollow,
                  style: FilledButton.styleFrom(
                    backgroundColor: isFollowed
                        ? OmniThemeTokens.softFillColor(context)
                        : theme.colorScheme.primary,
                    foregroundColor: isFollowed
                        ? theme.colorScheme.onSurfaceVariant
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    minimumSize: const Size(68, 30),
                  ),
                  child: Text(isFollowed ? '已关注' : '+ 关注'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact stat column inside the `我的` profile banner.
class OmniMineStatColumn extends StatelessWidget {
  final int value;
  final String label;

  const OmniMineStatColumn({
    super.key,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          OmniVideoItem.formatCount(value),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
