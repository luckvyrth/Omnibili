import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/bili_endpoints.dart';
import '../../../core/player/omni_audio_hub_controller.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../glass/omni_glass.dart';

/// Bottom-right floating Liquid Glass mini-player island matching Proposal A's
/// signature floating audio capsule.
class OmniAudioMiniBar extends StatelessWidget {
  final OmniAudioHubController audioHub;
  final VoidCallback onExpand;

  const OmniAudioMiniBar({
    super.key,
    required this.audioHub,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final track = audioHub.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isPlaying = audioHub.isPlaying;

    return OmniGlassSurface(
      key: const Key('audio_mini_bar'),
      borderRadius: BorderRadius.circular(999),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: onExpand,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.14),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: track.coverUrl.isNotEmpty
                        ? Image.network(
                            track.coverUrl,
                            width: 36,
                            height: 36,
                            cacheWidth: 96,
                            fit: BoxFit.cover,
                            headers: const <String, String>{
                              'referer': BiliEndpoints.biliReferer,
                              'user-agent': BiliEndpoints.pcUserAgent,
                            },
                            errorBuilder: (_, _, _) => Center(
                              child: BiliSvg(
                                'ui/headset_audio_line',
                                size: 16,
                                color: accent,
                              ),
                            ),
                          )
                        : Center(
                            child: BiliSvg(
                              'ui/headset_audio_line',
                              size: 16,
                              color: accent,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 168),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          track.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            BiliSvg(
              'ui/audio_play_line',
              size: 16,
              color: isPlaying ? accent : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            InkWell(
              key: const Key('audio_mini_play_pause'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => unawaited(audioHub.togglePlayPause()),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: OmniThemeTokens.accentGradient(accent),
                  boxShadow: OmniThemeTokens.accentGlowShadow(accent),
                ),
                child: Center(
                  child: BiliSvg(
                    isPlaying ? 'ui/pause_fill' : 'ui/play_fill',
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              key: const Key('audio_mini_next'),
              tooltip: '下一首',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              icon: BiliSvg(
                'ui/next_fill',
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => unawaited(audioHub.next()),
            ),
            IconButton(
              key: const Key('audio_mini_expand'),
              tooltip: '展开听视频',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              icon: BiliSvg(
                'ui/arrow_up_narrow_line',
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: onExpand,
            ),
            IconButton(
              key: const Key('audio_mini_close'),
              tooltip: '关闭听视频',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              icon: BiliSvg(
                'ui/xmark_close_line',
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => unawaited(audioHub.stopAndClear()),
            ),
          ],
        ),
      ),
    );
  }
}
