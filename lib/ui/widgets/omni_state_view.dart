import 'package:flutter/material.dart';

import '../theme/omni_theme.dart';
import 'bili_icons.dart';

/// Unified empty, loading, error, and login-required state placeholder.
class OmniStateView extends StatelessWidget {
  final IconData? icon;
  final String? biliSvgName;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isLoading;

  const OmniStateView({
    super.key,
    this.icon,
    this.biliSvgName,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.isLoading = false,
  });

  const OmniStateView.loading({
    super.key,
    this.title = '正在加载...',
    this.subtitle = '正在从 B站获取最新数据',
  })  : icon = null,
        biliSvgName = null,
        actionLabel = null,
        onAction = null,
        isLoading = true;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading)
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: OmniThemeTokens.hairlineColor(context),
                    ),
                    boxShadow: OmniThemeTokens.cardShadow(
                      Theme.of(context).brightness,
                    ),
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                )
              else
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.22),
                    ),
                    boxShadow: OmniThemeTokens.cardShadow(
                      Theme.of(context).brightness,
                    ),
                  ),
                  child: biliSvgName != null
                      ? Center(
                          child: BiliSvg(
                            biliSvgName!,
                            size: 32,
                            color: colorScheme.primary,
                          ),
                        )
                      : (icon != null
                          ? Icon(
                              icon!,
                              size: 32,
                              color: colorScheme.primary,
                            )
                          : Center(
                              child: BiliSvg(
                                'ui/info_help_circle_line',
                                size: 32,
                                color: colorScheme.primary,
                              ),
                            )),
                ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
