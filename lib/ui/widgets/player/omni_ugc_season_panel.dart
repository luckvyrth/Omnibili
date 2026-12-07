import 'package:flutter/material.dart';

import '../../../core/models/video_detail.dart';
import '../../../core/models/video_item.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../omni_segmented_bar.dart';

/// Collection (`ugc_season`) episode list panel in the player info tab.
class OmniUgcSeasonPanel extends StatefulWidget {
  final OmniUgcSeason season;
  final String currentBvid;
  final ValueChanged<OmniUgcEpisode> onEpisodeTap;

  const OmniUgcSeasonPanel({
    super.key,
    required this.season,
    required this.currentBvid,
    required this.onEpisodeTap,
  });

  @override
  State<OmniUgcSeasonPanel> createState() => _OmniUgcSeasonPanelState();
}

class _OmniUgcSeasonPanelState extends State<OmniUgcSeasonPanel> {
  int _sectionIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncSectionToCurrent();
  }

  @override
  void didUpdateWidget(covariant OmniUgcSeasonPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentBvid != widget.currentBvid ||
        oldWidget.season.id != widget.season.id) {
      _syncSectionToCurrent();
    }
  }

  void _syncSectionToCurrent() {
    for (var i = 0; i < widget.season.sections.length; i++) {
      if (widget.season.sections[i].episodes.any(
        (e) => e.bvid == widget.currentBvid,
      )) {
        _sectionIndex = i;
        return;
      }
    }
    _sectionIndex = 0;
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget.season.sections;
    if (sections.isEmpty) return const SizedBox.shrink();
    final safeIdx = _sectionIndex.clamp(0, sections.length - 1);
    final activeSection = sections[safeIdx];
    final allEps = widget.season.allEpisodes;
    final currentOrder =
        allEps.indexWhere((e) => e.bvid == widget.currentBvid) + 1;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final hairline = OmniThemeTokens.hairlineColor(context);

    return Container(
      key: const Key('player_season_panel'),
      decoration: BoxDecoration(
        color: OmniThemeTokens.softFillColor(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: hairline, width: 1.0),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BiliSvg('ui/list_select_line', size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '合集 · ${widget.season.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${currentOrder > 0 ? currentOrder : 1}/${allEps.length}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (sections.length > 1) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 32,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: OmniSegmentedBar<int>(
                  compact: true,
                  items: <OmniSegmentedItem<int>>[
                    for (var idx = 0; idx < sections.length; idx++)
                      OmniSegmentedItem<int>(
                        value: idx,
                        label: sections[idx].title,
                      ),
                  ],
                  selectedValue: safeIdx,
                  onChanged: (idx) => setState(() => _sectionIndex = idx),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 210),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: activeSection.episodes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 5),
              itemBuilder: (context, idx) {
                final ep = activeSection.episodes[idx];
                final isCurrent = ep.bvid == widget.currentBvid;
                return Tooltip(
                  message: ep.title,
                  waitDuration: const Duration(milliseconds: 350),
                  child: InkWell(
                    key: Key('season_episode_${ep.bvid}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => widget.onEpisodeTap(ep),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? accent.withValues(alpha: 0.14)
                            : theme.colorScheme.surface.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent
                              ? accent.withValues(alpha: 0.55)
                              : hairline,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              ep.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isCurrent
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isCurrent
                                    ? accent
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (ep.durationSeconds > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              OmniVideoItem.formatDuration(ep.durationSeconds),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isCurrent
                                    ? accent
                                    : theme.colorScheme.onSurfaceVariant,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
