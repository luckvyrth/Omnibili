import 'package:flutter/material.dart';

import '../../../core/models/video_detail.dart';

/// Live synchronized CC subtitle overlay rendered above the player control bar.
class OmniSubtitleOverlay extends StatelessWidget {
  final List<SubtitleCue> cues;
  final Duration position;
  final bool enabled;
  final double fontSize;

  const OmniSubtitleOverlay({
    super.key,
    required this.cues,
    required this.position,
    this.enabled = true,
    this.fontSize = 18.0,
  });

  /// Finds the active subtitle text at [seconds] using `O(log N)` binary search.
  static String? findActiveText(List<SubtitleCue> cues, double seconds) {
    if (cues.isEmpty) return null;
    var low = 0;
    var high = cues.length - 1;
    var candidate = -1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (cues[mid].fromSeconds <= seconds) {
        candidate = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    if (candidate < 0) return null;

    // Collect overlapping cues around `candidate` (e.g. bilingual lines).
    final matched = <String>[];
    for (var i = (candidate - 2).clamp(0, cues.length - 1);
        i <= (candidate + 1).clamp(0, cues.length - 1);
        i++) {
      final cue = cues[i];
      if (seconds >= cue.fromSeconds && seconds <= cue.toSeconds) {
        matched.add(cue.content);
      }
    }
    if (matched.isEmpty) return null;
    return matched.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled || cues.isEmpty) return const SizedBox.shrink();
    final sec = position.inMilliseconds / 1000.0;
    final text = findActiveText(cues, sec);
    if (text == null || text.isEmpty) return const SizedBox.shrink();

    return IgnorePointer(
      child: Center(
        child: Container(
          key: const Key('player_subtitle_pill'),
          constraints: const BoxConstraints(maxWidth: 780),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xB8000000),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              height: 1.35,
              fontWeight: FontWeight.w500,
              shadows: const <Shadow>[
                Shadow(
                  color: Color(0xCC000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
