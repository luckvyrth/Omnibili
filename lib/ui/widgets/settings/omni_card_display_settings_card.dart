import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/state/app_controller.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import 'omni_settings_components.dart';

/// Settings card configuring feed grid card density and hover thumbnail scrub preview.
class OmniCardDisplaySettingsCard extends StatelessWidget {
  final AppController app;

  const OmniCardDisplaySettingsCard({
    super.key,
    required this.app,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = cs.primary;
    final density = app.cardDensity;
    final previewColumns = switch (density) {
      OmniCardDensity.compact => 4,
      OmniCardDensity.standard => 3,
      OmniCardDensity.comfortable => 2,
    };

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BiliSvg('ui/image_line', size: 18, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '视频卡片密度与悬停预览',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          density.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('settings_card_density_preview'),
                    padding: EdgeInsets.all(density.coverInset + 2),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: OmniThemeTokens.hairlineColor(context),
                      ),
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < previewColumns; i++) ...[
                          Expanded(
                            child: Container(
                              height: 46,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: cs.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: OmniThemeTokens.hairlineColor(context),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    height: 5,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      color: cs.onSurfaceVariant
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (i < previewColumns - 1)
                            SizedBox(width: density.crossAxisSpacing * 0.6),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in OmniCardDensity.values)
                        ChoiceChip(
                          key: Key('card_density_${d.storageValue}'),
                          label: Text(d.label),
                          selected: density == d,
                          showCheckmark: false,
                          onSelected: (_) =>
                              unawaited(app.setCardDensity(d)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    density.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: OmniThemeTokens.hairlineColor(context),
            ),
            SwitchListTile(
              key: const Key('settings_card_hover_preview_switch'),
              title: Text(
                '悬停封面时间轴缩略图预览',
                style: OmniSettingsTypography.titleStyle(context),
              ),
              subtitle: Text(
                '鼠标停留在视频封面 0.26 秒后左右滑动预览关键帧（带 LRU 缓存）',
                style: OmniSettingsTypography.subtitleStyle(context),
              ),
              value: app.cardHoverPreviewEnabled,
              onChanged: (v) =>
                  unawaited(app.setCardHoverPreviewEnabled(v)),
            ),
          ],
        ),
      ),
    );
  }
}
