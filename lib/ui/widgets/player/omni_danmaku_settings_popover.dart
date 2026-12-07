import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/danmaku_settings.dart';
import '../bili_icons.dart';

/// Calculated screen-space placement for [OmniDanmakuSettingsPopoverController].
@immutable
class OmniDanmakuPopoverPlacement {
  final double left;
  final double bottom;
  final double width;
  final double maxCardHeight;
  final double arrowCenterX;

  const OmniDanmakuPopoverPlacement({
    required this.left,
    required this.bottom,
    required this.width,
    required this.maxCardHeight,
    required this.arrowCenterX,
  });

  /// Computes edge-clamped placement anchored directly above [triggerRect]
  /// within the horizontal bounds of [stageRect].
  ///
  /// - When the trigger button is on the left, the panel clamps to
  ///   `stageRect.left + edgeMargin`.
  /// - When centered, the panel centers directly above the trigger button.
  /// - When on the right, the panel clamps to `stageRect.right - width - edgeMargin`.
  /// - [arrowCenterX] always points to `triggerRect.center.dx` within safe
  ///   corner margins `[20, width - 20]`.
  static OmniDanmakuPopoverPlacement compute({
    required Rect triggerRect,
    required Rect stageRect,
    required Size overlaySize,
    double preferredWidth = 324.0,
    double edgeMargin = 12.0,
    double gap = 10.0,
    double arrowHeight = 7.0,
  }) {
    final maxAllowedWidth = math.max(220.0, stageRect.width - edgeMargin * 2);
    final width = maxAllowedWidth < 268.0
        ? maxAllowedWidth
        : preferredWidth.clamp(268.0, maxAllowedWidth);

    final minLeft = stageRect.left + edgeMargin;
    final maxLeft = math.max(minLeft, stageRect.right - width - edgeMargin);
    final left = (triggerRect.center.dx - width / 2.0).clamp(minLeft, maxLeft);

    final arrowCenterX = (triggerRect.center.dx - left)
        .clamp(20.0, math.max(20.0, width - 20.0))
        .toDouble();

    final topBoundary = math.max(8.0, stageRect.top + 8.0);
    final desiredAnchorBottomY = triggerRect.top - gap;
    final availableAbove = desiredAnchorBottomY - arrowHeight - topBoundary;
    final maxCardHeight = availableAbove.clamp(140.0, 560.0);

    final minBottomY = topBoundary + maxCardHeight + arrowHeight;
    final maxBottomY = math.max(minBottomY, overlaySize.height - 8.0);
    final effectiveBottomY = desiredAnchorBottomY.clamp(minBottomY, maxBottomY);
    final bottom = math.max(8.0, overlaySize.height - effectiveBottomY);

    return OmniDanmakuPopoverPlacement(
      left: left,
      bottom: bottom,
      width: width,
      maxCardHeight: maxCardHeight,
      arrowCenterX: arrowCenterX,
    );
  }
}

/// Manages a top-level [OverlayEntry] displaying the unified Template B
/// Danmaku Settings popover shared by `PlayerPage` and `SwipeFeedPage`.
///
/// Guarantees:
/// - Always renders in the top-level [Overlay], above `@UP主` metadata, video
///   titles, subtitles, danmaku, and player control bars.
/// - Dynamically anchors above the trigger button via its [GlobalKey] and
///   edge-clamps within the video stage so it is never clipped.
/// - Shares a [TapRegion] group ID with the trigger button so clicking the
///   trigger toggles cleanly while clicking outside dismisses immediately.
class OmniDanmakuSettingsPopoverController {
  final Object tapRegionGroupId = Object();

  OverlayEntry? _entry;
  bool _hovering = false;
  Size? _lastOverlaySize;

  GlobalKey? _triggerKey;
  GlobalKey? _stageKey;
  ValueGetter<OmniDanmakuSettings>? _settingsGetter;
  void Function(OmniDanmakuSettings next, {bool persist})? _onSettingsChanged;
  ValueGetter<int>? _blockRuleCountGetter;
  VoidCallback? _onOpenBlocklist;
  ValueChanged<bool>? _onVisibilityChanged;
  ValueChanged<bool>? _onPointerHoverChanged;
  Key _panelKey = const Key('player_danmaku_settings_panel');

  bool get isOpen => _entry != null;

  void toggle({
    required BuildContext context,
    required GlobalKey triggerKey,
    GlobalKey? stageKey,
    required ValueGetter<OmniDanmakuSettings> settingsGetter,
    required void Function(OmniDanmakuSettings next, {bool persist})
        onSettingsChanged,
    ValueGetter<int>? blockRuleCountGetter,
    VoidCallback? onOpenBlocklist,
    ValueChanged<bool>? onVisibilityChanged,
    ValueChanged<bool>? onPointerHoverChanged,
    Key panelKey = const Key('player_danmaku_settings_panel'),
  }) {
    if (isOpen) {
      hide();
    } else {
      show(
        context: context,
        triggerKey: triggerKey,
        stageKey: stageKey,
        settingsGetter: settingsGetter,
        onSettingsChanged: onSettingsChanged,
        blockRuleCountGetter: blockRuleCountGetter,
        onOpenBlocklist: onOpenBlocklist,
        onVisibilityChanged: onVisibilityChanged,
        onPointerHoverChanged: onPointerHoverChanged,
        panelKey: panelKey,
      );
    }
  }

  void show({
    required BuildContext context,
    required GlobalKey triggerKey,
    GlobalKey? stageKey,
    required ValueGetter<OmniDanmakuSettings> settingsGetter,
    required void Function(OmniDanmakuSettings next, {bool persist})
        onSettingsChanged,
    ValueGetter<int>? blockRuleCountGetter,
    VoidCallback? onOpenBlocklist,
    ValueChanged<bool>? onVisibilityChanged,
    ValueChanged<bool>? onPointerHoverChanged,
    Key panelKey = const Key('player_danmaku_settings_panel'),
  }) {
    _triggerKey = triggerKey;
    _stageKey = stageKey;
    _settingsGetter = settingsGetter;
    _onSettingsChanged = onSettingsChanged;
    _blockRuleCountGetter = blockRuleCountGetter;
    _onOpenBlocklist = onOpenBlocklist;
    _onVisibilityChanged = onVisibilityChanged;
    _onPointerHoverChanged = onPointerHoverChanged;
    _panelKey = panelKey;

    if (_entry != null) {
      _entry!.markNeedsBuild();
      return;
    }

    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _lastOverlaySize = null;
    _entry = OverlayEntry(
      builder: (overlayContext) => _buildOverlay(overlayContext, overlay),
    );
    overlay.insert(_entry!);
    _onVisibilityChanged?.call(true);
  }

  void markNeedsBuild() {
    _entry?.markNeedsBuild();
  }

  void hide({bool notify = true}) {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    _lastOverlaySize = null;
    if (_hovering) {
      _hovering = false;
      if (notify) {
        _onPointerHoverChanged?.call(false);
      }
    }
    entry.remove();
    if (notify) {
      _onVisibilityChanged?.call(false);
    }
  }

  void dispose() {
    hide(notify: false);
    _triggerKey = null;
    _stageKey = null;
    _settingsGetter = null;
    _onSettingsChanged = null;
    _blockRuleCountGetter = null;
    _onOpenBlocklist = null;
    _onVisibilityChanged = null;
    _onPointerHoverChanged = null;
  }

  Rect? _rectInOverlay(GlobalKey? key, RenderBox? overlayBox) {
    final ctx = key?.currentContext;
    if (ctx == null) return null;
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final globalTopLeft = renderObject.localToGlobal(Offset.zero);
    final topLeft = overlayBox != null
        ? overlayBox.globalToLocal(globalTopLeft)
        : globalTopLeft;
    return topLeft & renderObject.size;
  }

  Widget _buildOverlay(BuildContext overlayContext, OverlayState overlay) {
    final mediaSize = MediaQuery.sizeOf(overlayContext);
    final overlayRenderObj = overlay.context.findRenderObject();
    final overlayBox =
        overlayRenderObj is RenderBox && overlayRenderObj.hasSize
            ? overlayRenderObj
            : null;
    final overlaySize = overlayBox?.size ?? mediaSize;

    // Re-sync anchor coordinates right after a window resize finishes layout.
    if (_lastOverlaySize != null && _lastOverlaySize != overlaySize) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        markNeedsBuild();
      });
    }
    _lastOverlaySize = overlaySize;

    final stageRect = _rectInOverlay(_stageKey, overlayBox) ??
        (Offset.zero & overlaySize);
    final triggerRect = _rectInOverlay(_triggerKey, overlayBox) ??
        Rect.fromCenter(
          center: Offset(stageRect.center.dx, stageRect.bottom - 30.0),
          width: 30.0,
          height: 30.0,
        );

    final placement = OmniDanmakuPopoverPlacement.compute(
      triggerRect: triggerRect,
      stageRect: stageRect,
      overlaySize: overlaySize,
    );

    final settings = _settingsGetter?.call() ?? const OmniDanmakuSettings();
    final blockRuleCount = _blockRuleCountGetter?.call() ?? 0;

    return Positioned(
      left: placement.left,
      bottom: placement.bottom,
      width: placement.width,
      child: TapRegion(
        groupId: tapRegionGroupId,
        onTapOutside: (_) => hide(),
        child: MouseRegion(
          onEnter: (_) {
            if (!_hovering) {
              _hovering = true;
              _onPointerHoverChanged?.call(true);
            }
          },
          onExit: (_) {
            if (_hovering) {
              _hovering = false;
              _onPointerHoverChanged?.call(false);
            }
          },
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): hide,
            },
            child: _OmniDanmakuSettingsCard(
              panelKey: _panelKey,
              settings: settings,
              maxCardHeight: placement.maxCardHeight,
              arrowCenterX: placement.arrowCenterX,
              blockRuleCount: blockRuleCount,
              onClose: hide,
              onSettingsChanged: (next, {bool persist = true}) {
                _onSettingsChanged?.call(next, persist: persist);
                markNeedsBuild();
              },
              onOpenBlocklist: _onOpenBlocklist == null
                  ? null
                  : () {
                      final cb = _onOpenBlocklist;
                      hide();
                      cb?.call();
                    },
            ),
          ),
        ),
      ),
    );
  }
}

/// Template B ("经典单列高清精修 · 上字下滑块零裁切") Danmaku Settings card.
class _OmniDanmakuSettingsCard extends StatelessWidget {
  static const Color _cardBg = Color(0xF5151923);
  static const Color _cardBorder = Color(0x24FFFFFF);
  static const double _arrowWidth = 14.0;
  static const double _arrowHeight = 7.0;

  final Key panelKey;
  final OmniDanmakuSettings settings;
  final double maxCardHeight;
  final double arrowCenterX;
  final int blockRuleCount;
  final VoidCallback onClose;
  final void Function(OmniDanmakuSettings next, {bool persist})
      onSettingsChanged;
  final VoidCallback? onOpenBlocklist;

  const _OmniDanmakuSettingsCard({
    required this.panelKey,
    required this.settings,
    required this.maxCardHeight,
    required this.arrowCenterX,
    required this.blockRuleCount,
    required this.onClose,
    required this.onSettingsChanged,
    this.onOpenBlocklist,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final s = settings;

    Widget chip({
      Key? key,
      required String label,
      required bool active,
      required VoidCallback onTap,
      Widget? leading,
    }) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 4),
            decoration: BoxDecoration(
              color: active
                  ? accent
                  : Colors.white.withValues(alpha: 0.085),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: active
                    ? accent
                    : Colors.white.withValues(alpha: 0.14),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[
                  leading,
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget areaSegment(String label, double value) {
      final selected = (s.displayArea - value).abs() < 0.05;
      return Expanded(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSettingsChanged(s.copyWith(displayArea: value)),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.74),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget templateBSlider({
      required Key sliderKey,
      required String label,
      required String valueText,
      required double value,
      required double min,
      required double max,
      required ValueChanged<double> onChanged,
      required ValueChanged<double> onChangeEnd,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Text(
                  valueText,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            SizedBox(
              height: 22,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3.0,
                  activeTrackColor: accent,
                  inactiveTrackColor: Colors.white.withValues(alpha: 0.16),
                  thumbColor: Colors.white,
                  overlayColor: accent.withValues(alpha: 0.18),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5.5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 11,
                  ),
                ),
                child: Slider(
                  key: sliderKey,
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: onChanged,
                  onChangeEnd: onChangeEnd,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RepaintBoundary(
      child: SelectionContainer.disabled(
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: panelKey,
                constraints: BoxConstraints(maxHeight: maxCardHeight),
                decoration: BoxDecoration(
                  color: _cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _cardBorder, width: 0.95),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      blurRadius: 28,
                      offset: Offset(0, 12),
                      color: Color(0x8A000000),
                    ),
                    BoxShadow(
                      blurRadius: 8,
                      offset: Offset(0, 2),
                      color: Color(0x40000000),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
                      Row(
                        children: [
                          const Text(
                            '弹幕设置',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            key: const Key('danmaku_settings_reset'),
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              minimumSize: const Size(0, 24),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => onSettingsChanged(
                              const OmniDanmakuSettings(),
                            ),
                            child: const Text(
                              '恢复默认',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              key: const Key('danmaku_settings_close'),
                              behavior: HitTestBehavior.opaque,
                              onTap: onClose,
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: BiliSvg(
                                  'ui/xmark_close_line',
                                  size: 14,
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Style presets
                      Text(
                        '风格预设',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5.5,
                        runSpacing: 5.5,
                        children: [
                          for (final preset in OmniDanmakuStylePreset.values)
                            chip(
                              label: preset.label,
                              active: s.presetId == preset.id,
                              onTap: () =>
                                  onSettingsChanged(preset.toSettings()),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Type filters + merge duplicates
                      Text(
                        '按类型屏蔽',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5.5,
                        runSpacing: 5.5,
                        children: [
                          chip(
                            label: '滚动',
                            active: s.blockScroll,
                            onTap: () => onSettingsChanged(
                              s.copyWith(blockScroll: !s.blockScroll),
                            ),
                          ),
                          chip(
                            label: '顶部',
                            active: s.blockTop,
                            onTap: () => onSettingsChanged(
                              s.copyWith(blockTop: !s.blockTop),
                            ),
                          ),
                          chip(
                            label: '底部',
                            active: s.blockBottom,
                            onTap: () => onSettingsChanged(
                              s.copyWith(blockBottom: !s.blockBottom),
                            ),
                          ),
                          chip(
                            label: '彩色',
                            active: s.blockColor,
                            onTap: () => onSettingsChanged(
                              s.copyWith(blockColor: !s.blockColor),
                            ),
                          ),
                          chip(
                            key: const Key('danmaku_merge_duplicates_toggle'),
                            label: '合并刷屏 (×N)',
                            active: s.mergeDuplicates,
                            leading: const BiliSvg(
                              'ui/danmu_repeat_square_line',
                              size: 13,
                              color: Colors.white,
                            ),
                            onTap: () => onSettingsChanged(
                              s.copyWith(mergeDuplicates: !s.mergeDuplicates),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Stroke & typography
                      Text(
                        '描边与字体',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5.5,
                        runSpacing: 5.5,
                        children: [
                          for (final st in OmniDanmakuStrokeStyle.values)
                            chip(
                              label: st.label,
                              active: s.strokeStyle == st,
                              onTap: () => onSettingsChanged(
                                s.copyWith(strokeStyle: st),
                              ),
                            ),
                          chip(
                            label: '加粗',
                            active: s.fontBold,
                            onTap: () => onSettingsChanged(
                              s.copyWith(fontBold: !s.fontBold),
                            ),
                          ),
                          chip(
                            label: '防挡字幕',
                            active: s.protectSubtitles,
                            onTap: () => onSettingsChanged(
                              s.copyWith(
                                protectSubtitles: !s.protectSubtitles,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Display area segmented capsule
                      Text(
                        '显示区域',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.065),
                          borderRadius: BorderRadius.circular(9.5),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.10),
                            width: 0.85,
                          ),
                        ),
                        child: Row(
                          children: [
                            areaSegment('1/4屏', 0.25),
                            areaSegment('半屏', 0.5),
                            areaSegment('3/4屏', 0.75),
                            areaSegment('全屏', 1.0),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.09),
                        ),
                      ),
                      // Template B 2-row sliders (label + tabular value on top, full-width slider below)
                      templateBSlider(
                        sliderKey: const Key('danmaku_slider_opacity'),
                        label: '不透明度',
                        valueText: '${(s.opacity * 100).round()}%',
                        value: s.opacity,
                        min: 0.2,
                        max: 1.0,
                        onChanged: (v) => onSettingsChanged(
                          s.copyWith(opacity: v),
                          persist: false,
                        ),
                        onChangeEnd: (v) => onSettingsChanged(
                          s.copyWith(opacity: v),
                        ),
                      ),
                      templateBSlider(
                        sliderKey: const Key('danmaku_slider_font_size'),
                        label: '弹幕字号',
                        valueText: '${s.fontSize.round()} px',
                        value: s.fontSize,
                        min: 14.0,
                        max: 28.0,
                        onChanged: (v) => onSettingsChanged(
                          s.copyWith(fontSize: v),
                          persist: false,
                        ),
                        onChangeEnd: (v) => onSettingsChanged(
                          s.copyWith(fontSize: v),
                        ),
                      ),
                      templateBSlider(
                        sliderKey: const Key('danmaku_slider_speed'),
                        label: '弹幕速度',
                        valueText: '${s.speedScale.toStringAsFixed(1)}x',
                        value: s.speedScale,
                        min: 0.5,
                        max: 2.0,
                        onChanged: (v) => onSettingsChanged(
                          s.copyWith(speedScale: v),
                          persist: false,
                        ),
                        onChangeEnd: (v) => onSettingsChanged(
                          s.copyWith(speedScale: v),
                        ),
                      ),
                      if (onOpenBlocklist != null) ...[
                        const SizedBox(height: 4),
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: OutlinedButton.icon(
                            key: const Key('player_danmaku_block_btn'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.04),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 0,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const BiliSvg(
                              'ui/blocked_line',
                              size: 14.5,
                              color: Colors.white70,
                            ),
                            label: Text(
                              '屏蔽词管理 ($blockRuleCount)',
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            onPressed: onOpenBlocklist,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Downward anchor caret aligned precisely over the trigger button
              SizedBox(
                height: _arrowHeight,
                child: CustomPaint(
                  key: const Key('danmaku_settings_popover_arrow'),
                  painter: _PopoverCaretPainter(
                    tipX: arrowCenterX,
                    arrowWidth: _arrowWidth,
                    arrowHeight: _arrowHeight,
                    fillColor: _cardBg,
                    borderColor: _cardBorder,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PopoverCaretPainter extends CustomPainter {
  static final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _borderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.95
    ..strokeJoin = StrokeJoin.round;

  final double tipX;
  final double arrowWidth;
  final double arrowHeight;
  final Color fillColor;
  final Color borderColor;

  const _PopoverCaretPainter({
    required this.tipX,
    required this.arrowWidth,
    required this.arrowHeight,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final halfW = arrowWidth / 2.0;
    final clampedTipX =
        tipX.clamp(halfW, math.max(halfW, size.width - halfW)).toDouble();

    // Overlap top by 1.2px so the caret merges seamlessly with the card border.
    final fillPath = Path()
      ..moveTo(clampedTipX - halfW, -1.2)
      ..lineTo(clampedTipX, arrowHeight)
      ..lineTo(clampedTipX + halfW, -1.2)
      ..close();

    _fillPaint.color = fillColor;
    canvas.drawPath(fillPath, _fillPaint);

    final borderPath = Path()
      ..moveTo(clampedTipX - halfW, 0)
      ..lineTo(clampedTipX, arrowHeight)
      ..lineTo(clampedTipX + halfW, 0);

    _borderPaint.color = borderColor;
    canvas.drawPath(borderPath, _borderPaint);
  }

  @override
  bool shouldRepaint(covariant _PopoverCaretPainter oldDelegate) {
    return oldDelegate.tipX != tipX ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}
