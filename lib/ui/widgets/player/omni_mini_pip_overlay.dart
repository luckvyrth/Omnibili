import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../theme/omni_theme.dart';
import '../bili_icons.dart';

/// Compact, Option A frameless Mini-PiP overlay shared between Video
/// [PlayerPage] and Live [LiveRoomPage].
class OmniMiniPipOverlay extends StatelessWidget {
  final String badgeLabel;
  final bool showLiveDot;
  final bool isPlaying;
  final bool isMuted;
  final bool showDanmaku;
  final bool enableNativeDrag;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleDanmaku;
  final VoidCallback onExitMiniPip;
  final VoidCallback? onRefresh;
  final Key? exitButtonKey;
  final Key? restoreButtonKey;
  final String restoreLabel;
  final ValueChanged<bool>? onHoverChanged;

  const OmniMiniPipOverlay({
    super.key,
    required this.badgeLabel,
    this.showLiveDot = false,
    required this.isPlaying,
    required this.isMuted,
    required this.showDanmaku,
    required this.enableNativeDrag,
    required this.onTogglePlayPause,
    required this.onToggleMute,
    required this.onToggleDanmaku,
    required this.onExitMiniPip,
    this.onRefresh,
    this.exitButtonKey,
    this.restoreButtonKey,
    this.restoreLabel = '还原窗口',
    this.onHoverChanged,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return MouseRegion(
      onEnter: (_) => onHoverChanged?.call(true),
      onExit: (_) => onHoverChanged?.call(false),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xB80A0C12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showLiveDot) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: OmniThemeTokens.iosGreen,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        badgeLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (enableNativeDrag)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onPanStart: (_) => unawaited(windowManager.startDragging()),
                      child: const SizedBox(height: 28),
                    ),
                  )
                else
                  const Spacer(),
                Material(
                  color: const Color(0xB80A0C12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: IconButton(
                    key: exitButtonKey,
                    tooltip: '退出小窗',
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const BiliSvg(
                      'ui/arrow_expand_mirror_double_line',
                      size: 15,
                      color: Colors.white,
                    ),
                    onPressed: onExitMiniPip,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xD40C0F16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                children: [
                  _MiniPipBtn(
                    tooltip: isPlaying ? '暂停' : '播放',
                    iconName: isPlaying ? 'ui/pause_fill' : 'ui/play_fill',
                    onTap: onTogglePlayPause,
                  ),
                  const SizedBox(width: 6),
                  _MiniPipBtn(
                    tooltip: isMuted ? '取消静音' : '静音',
                    iconName: isMuted
                        ? 'ui/speaker_sound_off_line'
                        : 'ui/speaker_sound_on_line',
                    active: isMuted,
                    activeColor: accent,
                    onTap: onToggleMute,
                  ),
                  const SizedBox(width: 6),
                  _MiniPipBtn(
                    tooltip: showDanmaku ? '关闭弹幕' : '开启弹幕',
                    iconName: showDanmaku
                        ? 'ui/brandtv_danmu_on_line'
                        : 'ui/brandtv_danmu_off_line',
                    active: showDanmaku,
                    activeColor: accent,
                    onTap: onToggleDanmaku,
                  ),
                  if (onRefresh != null) ...[
                    const SizedBox(width: 6),
                    _MiniPipBtn(
                      tooltip: '刷新直播流',
                      iconName: 'ui/arrow_refresh_line',
                      onTap: onRefresh!,
                    ),
                  ],
                  const Spacer(),
                  FilledButton(
                    key: restoreButtonKey,
                    onPressed: onExitMiniPip,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 26),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: Text(
                      restoreLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPipBtn extends StatelessWidget {
  final String tooltip;
  final String iconName;
  final bool active;
  final Color? activeColor;
  final VoidCallback onTap;

  const _MiniPipBtn({
    required this.tooltip,
    required this.iconName,
    this.active = false,
    this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: active && activeColor != null
                ? activeColor!.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: BiliSvg(
            iconName,
            size: 13.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
