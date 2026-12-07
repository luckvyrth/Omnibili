import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/models/danmaku_settings.dart';
import '../../../core/state/app_controller.dart';
import '../bili_icons.dart';

/// Interactive danmaku preset selector & live dual-contrast preview card in Settings.
class OmniDanmakuSettingsCard extends StatefulWidget {
  final AppController app;

  const OmniDanmakuSettingsCard({
    super.key,
    required this.app,
  });

  @override
  State<OmniDanmakuSettingsCard> createState() =>
      _OmniDanmakuSettingsCardState();
}

class _OmniDanmakuSettingsCardState extends State<OmniDanmakuSettingsCard> {
  late final ValueNotifier<OmniDanmakuSettings> _draft;

  @override
  void initState() {
    super.initState();
    _draft = ValueNotifier<OmniDanmakuSettings>(widget.app.danmakuSettings);
    widget.app.addListener(_syncFromApp);
  }

  @override
  void didUpdateWidget(covariant OmniDanmakuSettingsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != widget.app) {
      oldWidget.app.removeListener(_syncFromApp);
      widget.app.addListener(_syncFromApp);
      _draft.value = widget.app.danmakuSettings;
    }
  }

  void _syncFromApp() {
    final latest = widget.app.danmakuSettings;
    if (_draft.value != latest) {
      _draft.value = latest;
    }
  }

  @override
  void dispose() {
    widget.app.removeListener(_syncFromApp);
    _draft.dispose();
    super.dispose();
  }

  void _applyAndCommit(OmniDanmakuSettings next) {
    _draft.value = next;
    unawaited(widget.app.setDanmakuSettings(next));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = cs.primary;

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: ValueListenableBuilder<OmniDanmakuSettings>(
            valueListenable: _draft,
            builder: (context, s, _) {
              final activePreset = OmniDanmakuStylePreset.fromId(s.presetId);
              final badgeLabel = activePreset?.label ?? '自定义';

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BiliSvg(
                        'ui/brandtv_danmu_on_line',
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '弹幕样式与实时预览',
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
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        key: const Key('settings_danmaku_reset_btn'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () =>
                            _applyAndCommit(const OmniDanmakuSettings()),
                        child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    key: const Key('settings_danmaku_preview'),
                    borderRadius: BorderRadius.circular(14),
                    child: RepaintBoundary(
                      child: SizedBox(
                        height: 168,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // Dual-contrast backdrop so stroke & shadow legibility is testable
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    const Color(0xFF141B2D),
                                    const Color(0xFF283451),
                                    Color.lerp(accent, const Color(0xFFFFD8B8), 0.55)!,
                                  ],
                                  stops: const <double>[0.0, 0.58, 1.0],
                                ),
                              ),
                            ),
                            CustomPaint(
                              size: Size.infinite,
                              painter: _DanmakuPreviewPainter(
                                settings: s,
                                accentColor: accent,
                              ),
                            ),
                            Positioned(
                              top: 8,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${(s.opacity * 100).round()}% · ${s.fontSize.round()}px · ${s.speedScale.toStringAsFixed(1)}x · ${s.strokeStyle.label}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontFeatures: <FontFeature>[
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in OmniDanmakuStylePreset.values)
                        ChoiceChip(
                          key: Key('danmaku_preset_${p.id}'),
                          label: Text(p.label),
                          selected: s.presetId == p.id,
                          showCheckmark: false,
                          onSelected: (_) {
                            final next = p.toSettings();
                            _draft.value = next;
                            unawaited(widget.app.applyDanmakuPreset(p));
                          },
                        ),
                    ],
                  ),
                  if (activePreset != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      activePreset.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    '描边风格',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final st in OmniDanmakuStrokeStyle.values)
                        ChoiceChip(
                          key: Key('danmaku_stroke_${st.storageValue}'),
                          label: Text(st.label),
                          selected: s.strokeStyle == st,
                          showCheckmark: false,
                          onSelected: (_) =>
                              _applyAndCommit(s.copyWith(strokeStyle: st)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '显示区域',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final area in const <(String, double)>[
                        ('1/4屏', 0.25),
                        ('半屏', 0.50),
                        ('3/4屏', 0.75),
                        ('全屏', 1.00),
                      ])
                        ChoiceChip(
                          key: Key('danmaku_area_${(area.$2 * 100).round()}'),
                          label: Text(area.$1),
                          selected: (s.displayArea - area.$2).abs() < 0.05,
                          showCheckmark: false,
                          onSelected: (_) =>
                              _applyAndCommit(s.copyWith(displayArea: area.$2)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _sliderRow(
                    context,
                    label: '不透明度',
                    valueText: '${(s.opacity * 100).round()}%',
                    value: s.opacity,
                    min: 0.2,
                    max: 1.0,
                    onChanged: (v) => _draft.value = s.copyWith(opacity: v),
                    onChangeEnd: (v) =>
                        _applyAndCommit(s.copyWith(opacity: v)),
                  ),
                  _sliderRow(
                    context,
                    label: '弹幕字号',
                    valueText: '${s.fontSize.round()}px',
                    value: s.fontSize,
                    min: 14.0,
                    max: 28.0,
                    onChanged: (v) => _draft.value = s.copyWith(fontSize: v),
                    onChangeEnd: (v) =>
                        _applyAndCommit(s.copyWith(fontSize: v)),
                  ),
                  _sliderRow(
                    context,
                    label: '弹幕速度',
                    valueText: '${s.speedScale.toStringAsFixed(1)}x',
                    value: s.speedScale,
                    min: 0.5,
                    max: 2.0,
                    onChanged: (v) => _draft.value = s.copyWith(speedScale: v),
                    onChangeEnd: (v) =>
                        _applyAndCommit(s.copyWith(speedScale: v)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        key: const Key('settings_danmaku_bold_chip'),
                        label: const Text('字体加粗'),
                        selected: s.fontBold,
                        onSelected: (v) =>
                            _applyAndCommit(s.copyWith(fontBold: v)),
                      ),
                      FilterChip(
                        key: const Key('settings_danmaku_protect_sub_chip'),
                        label: const Text('防挡字幕区'),
                        selected: s.protectSubtitles,
                        onSelected: (v) =>
                            _applyAndCommit(s.copyWith(protectSubtitles: v)),
                      ),
                      FilterChip(
                        key: const Key('settings_danmaku_merge_chip'),
                        label: const Text('合并刷屏 (×N)'),
                        selected: s.mergeDuplicates,
                        onSelected: (v) =>
                            _applyAndCommit(s.copyWith(mergeDuplicates: v)),
                      ),
                      FilterChip(
                        key: const Key('settings_danmaku_block_color_chip'),
                        label: const Text('屏蔽彩色弹幕'),
                        selected: s.blockColor,
                        onSelected: (v) =>
                            _applyAndCommit(s.copyWith(blockColor: v)),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sliderRow(
    BuildContext context, {
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            valueText,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelMedium?.copyWith(
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _DanmakuPreviewPainter extends CustomPainter {
  static final Paint _guidePaint = Paint()
    ..strokeWidth = 1.0
    ..style = PaintingStyle.stroke;
  static final Paint _zoneFillPaint = Paint()..style = PaintingStyle.fill;

  final OmniDanmakuSettings settings;
  final Color accentColor;

  const _DanmakuPreviewPainter({
    required this.settings,
    required this.accentColor,
  });

  void _paintDanmakuText(
    Canvas canvas, {
    required String text,
    required Color color,
    required Offset offset,
    required double fontSize,
    bool forceBold = false,
  }) {
    final effectiveColor = (settings.blockColor ? Colors.white : color)
        .withValues(alpha: settings.opacity);
    final weight =
        (settings.fontBold || forceBold) ? FontWeight.w700 : FontWeight.w500;
    final shadows = settings.strokeStyle == OmniDanmakuStrokeStyle.shadow
        ? const <Shadow>[
            Shadow(
              offset: Offset(1, 1),
              blurRadius: 2.2,
              color: Colors.black87,
            ),
          ]
        : null;

    if (settings.strokeStyle == OmniDanmakuStrokeStyle.outline ||
        settings.strokeStyle == OmniDanmakuStrokeStyle.boldOutline) {
      final strokeW =
          settings.strokeStyle == OmniDanmakuStrokeStyle.boldOutline ? 3.0 : 1.9;
      final strokePainter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: weight,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW
              ..strokeJoin = StrokeJoin.round
              ..color = Colors.black.withValues(
                alpha: (settings.opacity * 0.92).clamp(0.25, 0.95),
              ),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      strokePainter.paint(canvas, offset);
      strokePainter.dispose();
    }

    final fillPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: effectiveColor,
          fontSize: fontSize,
          fontWeight: weight,
          shadows: shadows,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    fillPainter.paint(canvas, offset);
    fillPainter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final subReserve = settings.protectSubtitles ? 32.0 : 14.0;
    final usableH = math.max(40.0, size.height - subReserve);
    final areaY = (size.height * settings.displayArea).clamp(32.0, usableH);

    // Subtle display area boundary line
    _guidePaint.color = Colors.white.withValues(alpha: 0.22);
    canvas.drawLine(Offset(0, areaY), Offset(size.width, areaY), _guidePaint);

    // Subtitle safe zone highlight when protectSubtitles is on
    if (settings.protectSubtitles) {
      _zoneFillPaint.color = Colors.black.withValues(alpha: 0.34);
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 28, size.width, 28),
        _zoneFillPaint,
      );
      final subPainter = TextPainter(
        text: const TextSpan(
          text: '视频字幕保护区 · 弹幕自动避让不遮挡',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      subPainter.paint(
        canvas,
        Offset((size.width - subPainter.width) / 2, size.height - 21),
      );
      subPainter.dispose();
    }

    final scaledFont = (settings.fontSize * 0.85).clamp(12.0, 22.0);
    if (!settings.blockTop) {
      _paintDanmakuText(
        canvas,
        text: '顶部固定弹幕 · 名场面打卡',
        color: const Color(0xFF4CC3F7),
        offset: Offset(size.width * 0.26, 26),
        fontSize: scaledFont,
      );
    }

    if (!settings.blockScroll) {
      final y1 = math.min(areaY - scaledFont - 8, 52.0);
      if (y1 >= 26) {
        _paintDanmakuText(
          canvas,
          text: settings.mergeDuplicates ? '前方高能 ×6' : '前方高能名场面！',
          color: accentColor,
          offset: Offset(size.width * 0.50, y1),
          fontSize: scaledFont,
          forceBold: settings.mergeDuplicates,
        );
      }
      final y2 = math.min(areaY - scaledFont - 6, 78.0);
      if (y2 >= 44 && settings.displayArea >= 0.49) {
        _paintDanmakuText(
          canvas,
          text: '高光背景也能看清白色弹幕描边',
          color: Colors.white,
          offset: Offset(size.width * 0.14, y2),
          fontSize: scaledFont,
        );
      }
      final y3 = math.min(areaY - scaledFont - 4, 106.0);
      if (y3 >= 68 && settings.displayArea >= 0.74) {
        _paintDanmakuText(
          canvas,
          text: '这波画质和帧率太丝滑了',
          color: const Color(0xFFFFE57F),
          offset: Offset(size.width * 0.44, y3),
          fontSize: scaledFont,
        );
      }
    }

    if (!settings.blockBottom) {
      final bottomY = size.height - subReserve - scaledFont - 4;
      if (bottomY > 30) {
        _paintDanmakuText(
          canvas,
          text: '底部弹幕已避让字幕区',
          color: Colors.white,
          offset: Offset(size.width * 0.28, bottomY),
          fontSize: scaledFont,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DanmakuPreviewPainter oldDelegate) =>
      oldDelegate.settings != settings ||
      oldDelegate.accentColor != accentColor;
}
