import 'package:flutter/material.dart';

import '../../../core/player/omni_player_controller.dart';
import '../bili_icons.dart';

/// Translucent video statistics overlay (right-click -> 统计信息).
class OmniPlayerStatsOverlay extends StatelessWidget {
  final VideoState state;
  final String bvid;
  final int cid;
  final int danmakuCount;
  final VoidCallback onClose;

  const OmniPlayerStatsOverlay({
    super.key,
    required this.state,
    required this.bvid,
    required this.cid,
    required this.danmakuCount,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('player_stats_overlay'),
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '视频统计信息',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 24),
                InkWell(
                  onTap: onClose,
                  child: const BiliSvg(
                    'ui/xmark_close_line',
                    size: 14,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
            Text('BV / CID: $bvid / $cid'),
            Text(
              '画质 / 解码: ${state.qualityLabel.isEmpty ? "自动" : state.qualityLabel} · D3D11VA',
            ),
            Text(
              '倍速 / 音量: ${state.playbackSpeed}x · ${(state.volume * 100).round()}%',
            ),
            Text('已加载弹幕: $danmakuCount 条'),
            Text(
              '着 色 器: ${state.activeShaders.isEmpty ? "无" : state.activeShaders.length.toString()}',
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact SVG icon + label metadata indicator.
class OmniMetaIconText extends StatelessWidget {
  final String svgName;
  final String text;
  final double fontSize;

  const OmniMetaIconText({
    super.key,
    required this.svgName,
    required this.text,
    this.fontSize = 12,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BiliSvg(svgName, size: fontSize + 2, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: fontSize,
                color: color,
              ),
        ),
      ],
    );
  }
}
