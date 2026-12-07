import 'package:flutter/material.dart';

import '../../../core/models/video_item.dart';
import '../bili_icons.dart';

/// Floating resume-playback notification pill with one-click restart.
class OmniResumeToast extends StatelessWidget {
  final int resumeSeconds;
  final VoidCallback onRestartFromZero;
  final VoidCallback onDismiss;

  const OmniResumeToast({
    super.key,
    required this.resumeSeconds,
    required this.onRestartFromZero,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      key: const Key('player_resume_toast'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xD9121316),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BiliSvg('ui/clock_history_line', size: 15, color: Colors.white70),
          const SizedBox(width: 6),
          Text(
            '已自动定位到 ${OmniVideoItem.formatDuration(resumeSeconds)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            key: const Key('player_resume_restart'),
            borderRadius: BorderRadius.circular(6),
            onTap: onRestartFromZero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BiliSvg('ui/arrow_replay_line', size: 14, color: accent),
                  const SizedBox(width: 3),
                  Text(
                    '从头播放',
                    style: TextStyle(
                      color: accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onDismiss,
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: BiliSvg(
                'ui/xmark_close_line',
                size: 13,
                color: Colors.white60,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
