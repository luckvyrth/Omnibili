import 'package:flutter/material.dart';

import '../../../core/state/app_controller.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../glass/omni_glass.dart';

/// Unified typography tokens for all Settings rows so every option title and
/// subtitle shares the exact same visual hierarchy.
class OmniSettingsTypography {
  OmniSettingsTypography._();

  static TextStyle titleStyle(BuildContext context) {
    final theme = Theme.of(context);
    return (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: 14.5,
      fontWeight: FontWeight.w500,
      color: theme.colorScheme.onSurface,
    );
  }

  static TextStyle subtitleStyle(BuildContext context) {
    final theme = Theme.of(context);
    return (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      color: theme.colorScheme.onSurfaceVariant,
    );
  }
}

/// Soft tinted rounded icon badge matching BiliPai's settings rows.
class OmniSettingsIconBadge extends StatelessWidget {
  final String svgName;
  final Color? color;
  final double size;

  const OmniSettingsIconBadge({
    super.key,
    required this.svgName,
    this.color,
    this.size = 32,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tint = color ?? theme.colorScheme.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.18 : 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: tint.withValues(alpha: isDark ? 0.24 : 0.16),
          width: 1.0,
        ),
      ),
      child: Center(
        child: BiliSvg(
          svgName,
          size: size * 0.56,
          color: tint,
        ),
      ),
    );
  }
}

/// BiliPai-styled grouped settings card with optional leading icon badge,
/// trailing action, and crisp inset dividers.
class OmniSettingsSectionCard extends StatelessWidget {
  final String title;
  final String? iconSvg;
  final Color? iconColor;
  final Widget? trailing;
  final List<Widget> children;

  const OmniSettingsSectionCard({
    super.key,
    required this.title,
    this.iconSvg,
    this.iconColor,
    this.trailing,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = OmniThemeTokens.hairlineColor(context);

    return RepaintBoundary(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              if (iconSvg != null) ...[
                OmniSettingsIconBadge(
                  svgName: iconSvg!,
                  color: iconColor,
                  size: 24,
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: OmniThemeTokens.cardShadow(theme.brightness),
          ),
          child: Material(
            color: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: isDark ? const Color(0x1EFFFFFF) : hairline,
                width: 1.0,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: hairline,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

/// Interactive real-time preview card for Liquid Glass blur, opacity, and
/// optical refraction parameters.
class OmniLiquidGlassPreviewCard extends StatelessWidget {
  final AppController appController;

  const OmniLiquidGlassPreviewCard({
    super.key,
    required this.appController,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final ior = (1.0 + appController.glassRefraction * 0.8).toStringAsFixed(2);
    final opacityPct = '${(appController.glassOpacity * 100).round()}%';

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 124,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? <Color>[
                          accent.withValues(alpha: 0.45),
                          const Color(0xFF1A2238),
                          const Color(0xFF28193D),
                        ]
                      : <Color>[
                          accent.withValues(alpha: 0.48),
                          const Color(0xFFD6E4FF),
                          const Color(0xFFFFE5EE),
                        ],
                ),
              ),
            ),
            Positioned(
              left: 24,
              top: 12,
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.55),
                ),
              ),
            ),
            Positioned(
              right: 28,
              bottom: 10,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF007AFF).withValues(alpha: 0.42),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: OmniGlassSurface(
                  key: const Key('liquid_glass_live_preview'),
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      OmniSettingsIconBadge(
                        svgName: 'ui/palette_theme_line',
                        color: accent,
                        size: 34,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '液态玻璃实时预览',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '模糊 ${appController.glassStrength.label} · 透明度 $opacityPct · 折射率 $ior',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          'IOR $ior',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Descriptor for a single configurable player bottom control bar item.
class PlayerControlMeta {
  final String id;
  final String label;
  final String svgName;
  final String? previewBadge;

  const PlayerControlMeta({
    required this.id,
    required this.label,
    required this.svgName,
    this.previewBadge,
  });
}

/// Live-preview, two-zone drag-and-drop customizer for player bottom controls.
class OmniPlayerControlsCustomizer extends StatefulWidget {
  final AppController appController;

  const OmniPlayerControlsCustomizer({
    super.key,
    required this.appController,
  });

  static const Map<String, PlayerControlMeta> metaMap =
      <String, PlayerControlMeta>{
    'subtitle': PlayerControlMeta(
      id: 'subtitle',
      label: 'CC 字幕',
      svgName: 'ui/closed_caption_cn_text_square_line',
      previewBadge: 'CC',
    ),
    'quality': PlayerControlMeta(
      id: 'quality',
      label: '清晰度切换',
      svgName: 'ui/playsetting_line',
      previewBadge: '1080P',
    ),
    'speed': PlayerControlMeta(
      id: 'speed',
      label: '倍速播放',
      svgName: 'ui/speed_line_square',
      previewBadge: '1.0x',
    ),
    'volume': PlayerControlMeta(
      id: 'volume',
      label: '音量与静音',
      svgName: 'ui/headset_audio_line',
    ),
    'sponsor_block': PlayerControlMeta(
      id: 'sponsor_block',
      label: '空降助手',
      svgName: 'ui/playtime_square_line',
    ),
    'downloader': PlayerControlMeta(
      id: 'downloader',
      label: '无损下载',
      svgName: 'ui/arrow_download_down_line',
    ),
    'mpv_shaders': PlayerControlMeta(
      id: 'mpv_shaders',
      label: '画质着色器',
      svgName: 'ui/palette_theme_line',
    ),
    'play_mode': PlayerControlMeta(
      id: 'play_mode',
      label: '连播模式',
      svgName: 'ui/list_sort_line',
    ),
    'audio_only': PlayerControlMeta(
      id: 'audio_only',
      label: '听视频',
      svgName: 'ui/headset_audio_line',
    ),
    'sleep_timer': PlayerControlMeta(
      id: 'sleep_timer',
      label: '定时关闭',
      svgName: 'ui/clock_timeoff_line',
    ),
    'aspect_fit': PlayerControlMeta(
      id: 'aspect_fit',
      label: '画面比例',
      svgName: 'ui/crop_resize_line',
    ),
    'mirror': PlayerControlMeta(
      id: 'mirror',
      label: '屏幕反转',
      svgName: 'ui/flip_line',
    ),
    'screenshot': PlayerControlMeta(
      id: 'screenshot',
      label: '视频截图',
      svgName: 'ui/scissors_screenshot_line',
    ),
    'pip': PlayerControlMeta(
      id: 'pip',
      label: '置顶小窗',
      svgName: 'ui/miniplayer_line',
    ),
  };

  @override
  State<OmniPlayerControlsCustomizer> createState() =>
      _OmniPlayerControlsCustomizerState();
}

class _OmniPlayerControlsCustomizerState
    extends State<OmniPlayerControlsCustomizer> {
  String? _draggingId;

  PlayerControlMeta _metaFor(String id) {
    return OmniPlayerControlsCustomizer.metaMap[id] ??
        PlayerControlMeta(
          id: id,
          label: id,
          svgName: 'ui/playsetting_line',
        );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.appController;
    final order = app.playerControlOrder;
    final enabledIds = <String>[
      for (final id in order)
        if (app.isPlayerControlVisible(id)) id,
    ];
    final disabledIds = <String>[
      for (final id in order)
        if (!app.isPlayerControlVisible(id)) id,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '进度条下方功能栏',
                  style: OmniSettingsTypography.titleStyle(context),
                ),
              ),
              TextButton(
                key: const Key('player_ctrl_reset_btn'),
                onPressed: app.resetPlayerControls,
                child: const Text('恢复默认'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildLivePreview(context, enabledIds),
          const SizedBox(height: 14),
          _buildEnabledZone(context, enabledIds),
          const SizedBox(height: 12),
          _buildDisabledZone(context, disabledIds),
        ],
      ),
    );
  }

  Widget _buildLivePreview(BuildContext context, List<String> enabledIds) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return ClipRRect(
      key: const Key('player_ctrl_live_preview'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              const Color(0xFF141824),
              Color.lerp(const Color(0xFF1C2133), accent, 0.16)!,
              const Color(0xFF10131C),
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    '实时预览',
                    style: TextStyle(
                      color: Color(0xCCFFFFFF),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '已展示 ${enabledIds.length} 项',
                  style: const TextStyle(
                    color: Color(0x99FFFFFF),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Mini video progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 3.5,
                child: Stack(
                  children: [
                    Container(color: Colors.white.withValues(alpha: 0.22)),
                    FractionallySizedBox(
                      widthFactor: 0.36,
                      child: Container(color: accent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Simulated dark glass bottom control bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              child: Row(
                children: [
                  const BiliSvg(
                    'ui/play_fill',
                    size: 14,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '01:24 / 08:30',
                    style: TextStyle(
                      color: Color(0xDDFFFFFF),
                      fontSize: 11,
                      fontFeatures: <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const BiliSvg(
                    'bilibili/danmaku-switch',
                    size: 14,
                    color: Color(0xCCFFFFFF),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final id in enabledIds)
                              _buildPreviewControlItem(context, id),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Tooltip(
                    message: '全屏（固定在最右侧）',
                    child: BiliSvg(
                      'ui/arrow_expand_fullscreen_double_line',
                      size: 14,
                      color: Colors.white,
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

  Widget _buildPreviewControlItem(BuildContext context, String id) {
    final meta = _metaFor(id);
    final isDragging = _draggingId == id;
    final accent = Theme.of(context).colorScheme.primary;

    return Tooltip(
      message: meta.label,
      child: AnimatedContainer(
        key: Key('player_ctrl_preview_$id'),
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: meta.previewBadge != null
            ? const EdgeInsets.symmetric(horizontal: 5, vertical: 2)
            : const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: isDragging
              ? accent.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
          border: isDragging
              ? Border.all(color: accent, width: 1)
              : null,
        ),
        child: meta.previewBadge != null
            ? Text(
                meta.previewBadge!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              )
            : BiliSvg(
                meta.svgName,
                size: 13.5,
                color: Colors.white.withValues(alpha: 0.92),
              ),
      ),
    );
  }

  Widget _buildEnabledZone(BuildContext context, List<String> enabledIds) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final hairline = OmniThemeTokens.hairlineColor(context);

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          !widget.appController.isPlayerControlVisible(details.data),
      onAcceptWithDetails: (details) {
        widget.appController.enablePlayerControlAtEnd(details.data);
      },
      builder: (context, candidateData, _) {
        final isHovering = candidateData.isNotEmpty;
        return AnimatedContainer(
          key: const Key('player_ctrl_enabled_zone'),
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isHovering
                ? accent.withValues(alpha: 0.07)
                : OmniThemeTokens.softFillColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovering ? accent : hairline,
              width: isHovering ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '已开启功能',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${enabledIds.length}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '拖动调整顺序，拖入下方区域可隐藏',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (enabledIds.isEmpty)
                Container(
                  height: 44,
                  alignment: Alignment.center,
                  child: Text(
                    '拖入下方功能到此处即可开启',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in enabledIds)
                      _buildEnabledChip(context, id),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEnabledChip(BuildContext context, String id) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final meta = _metaFor(id);

    Widget buildPill({bool elevated = false, bool highlighted = false}) {
      return Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
        decoration: BoxDecoration(
          color: elevated
              ? theme.colorScheme.surface
              : highlighted
                  ? accent.withValues(alpha: 0.14)
                  : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: highlighted || elevated
                ? accent
                : OmniThemeTokens.hairlineColor(context),
            width: highlighted || elevated ? 1.4 : 1.0,
          ),
          boxShadow: elevated
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BiliSvg(
              meta.svgName,
              size: 15,
              color: accent,
            ),
            const SizedBox(width: 6),
            Text(
              meta.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              key: Key('player_ctrl_hide_$id'),
              borderRadius: BorderRadius.circular(999),
              onTap: () =>
                  widget.appController.setPlayerControlVisible(id, false),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: BiliSvg(
                  'ui/xmark_close_line',
                  size: 12,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.72),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != id,
      onAcceptWithDetails: (details) {
        widget.appController.placePlayerControlAt(details.data, id);
      },
      builder: (context, candidateData, _) {
        final isTarget = candidateData.isNotEmpty;
        return Draggable<String>(
          key: Key('player_ctrl_enabled_chip_$id'),
          data: id,
          onDragStarted: () => setState(() => _draggingId = id),
          onDragEnd: (_) => setState(() => _draggingId = null),
          onDraggableCanceled: (_, _) => setState(() => _draggingId = null),
          feedback: Material(
            color: Colors.transparent,
            child: buildPill(elevated: true),
          ),
          childWhenDragging: Opacity(
            opacity: 0.35,
            child: buildPill(),
          ),
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: buildPill(highlighted: isTarget),
          ),
        );
      },
    );
  }

  Widget _buildDisabledZone(BuildContext context, List<String> disabledIds) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final hairline = OmniThemeTokens.hairlineColor(context);

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) =>
          widget.appController.isPlayerControlVisible(details.data),
      onAcceptWithDetails: (details) {
        widget.appController.setPlayerControlVisible(details.data, false);
      },
      builder: (context, candidateData, _) {
        final isHovering = candidateData.isNotEmpty;
        return AnimatedContainer(
          key: const Key('player_ctrl_disabled_zone'),
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isHovering
                ? accent.withValues(alpha: 0.07)
                : theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isHovering ? accent : hairline,
              width: isHovering ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '已关闭功能',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${disabledIds.length}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '拖入上方区域或点击即可开启',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (disabledIds.isEmpty)
                Container(
                  height: 40,
                  alignment: Alignment.center,
                  child: Text(
                    '暂无已关闭功能，可将上方功能拖到此处隐藏',
                    style: OmniSettingsTypography.subtitleStyle(context),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in disabledIds)
                      _buildDisabledChip(context, id),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDisabledChip(BuildContext context, String id) {
    final theme = Theme.of(context);
    final meta = _metaFor(id);

    Widget buildPill({bool elevated = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: elevated
                ? theme.colorScheme.primary
                : OmniThemeTokens.hairlineColor(context),
          ),
          boxShadow: elevated
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BiliSvg(
              meta.svgName,
              size: 14.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              meta.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 5),
            BiliSvg(
              'ui/plus_add_line',
              size: 12,
              color: theme.colorScheme.primary,
            ),
          ],
        ),
      );
    }

    return Draggable<String>(
      key: Key('player_ctrl_disabled_chip_$id'),
      data: id,
      onDragStarted: () => setState(() => _draggingId = id),
      onDragEnd: (_) => setState(() => _draggingId = null),
      onDraggableCanceled: (_, _) => setState(() => _draggingId = null),
      feedback: Material(
        color: Colors.transparent,
        child: buildPill(elevated: true),
      ),
      childWhenDragging: Opacity(
        opacity: 0.35,
        child: buildPill(),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => widget.appController.enablePlayerControlAtEnd(id),
          child: buildPill(),
        ),
      ),
    );
  }
}
