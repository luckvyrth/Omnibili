import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'bili_icons.dart';

import '../theme/omni_theme.dart';
import 'glass/omni_glass.dart';

/// Frameless official Bilibili-style top titlebar with draggable empty space
/// and integrated minimize / maximize / close window controls.
class OmniWindowTitleBar extends StatelessWidget {
  final Widget? leading;
  final Widget? center;
  final Widget? trailing;
  final double height;
  final bool enableNativeWindowControls;
  final Color? backgroundColor;
  final bool useGlass;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final List<BoxShadow>? boxShadow;

  const OmniWindowTitleBar({
    super.key,
    this.leading,
    this.center,
    this.trailing,
    this.height = 52,
    this.enableNativeWindowControls = true,
    this.backgroundColor,
    this.useGlass = false,
    this.margin,
    this.borderRadius,
    this.boxShadow,
  });

  Future<void> _toggleMaximize() async {
    if (!enableNativeWindowControls) return;
    try {
      final isMax = await windowManager.isMaximized();
      if (isMax) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  Widget _wrapDrag(Widget child) {
    final gesture = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: _toggleMaximize,
      child: child,
    );
    if (!enableNativeWindowControls) return gesture;
    return DragToMoveArea(child: gesture);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);

    final rowContent = Row(
      children: [
        ?leading,
        if (leading != null) const SizedBox(width: 14),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _wrapDrag(const SizedBox.expand()),
              if (center != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: center!,
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
          const SizedBox(width: 4),
        ],
        OmniWindowControls(
          enableNativeWindowControls: enableNativeWindowControls,
        ),
      ],
    );

    return SelectionContainer.disabled(
      child: useGlass
          ? OmniGlassSurface(
              height: height,
              margin: margin,
              borderRadius: borderRadius ?? BorderRadius.zero,
              tintColor: backgroundColor,
              boxShadow: boxShadow,
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: rowContent,
            )
          : Container(
              height: height,
              margin: margin,
              decoration: BoxDecoration(
                color: backgroundColor ?? theme.colorScheme.surface,
                borderRadius: borderRadius,
                boxShadow: boxShadow,
                border: Border(
                  bottom: BorderSide(color: hairline, width: 1.0),
                ),
              ),
              padding: const EdgeInsets.only(left: 18, right: 8),
              child: rowContent,
            ),
    );
  }
}

/// Sleek Windows-style minimize / maximize / close button cluster for
/// frameless windows.
class OmniWindowControls extends StatefulWidget {
  final bool enableNativeWindowControls;

  const OmniWindowControls({
    super.key,
    this.enableNativeWindowControls = true,
  });

  @override
  State<OmniWindowControls> createState() => _OmniWindowControlsState();
}

class _OmniWindowControlsState extends State<OmniWindowControls> {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    _syncMaximized();
  }

  Future<void> _syncMaximized() async {
    if (!widget.enableNativeWindowControls) return;
    try {
      final max = await windowManager.isMaximized();
      if (mounted && max != _isMaximized) {
        setState(() => _isMaximized = max);
      }
    } catch (_) {}
  }

  Future<void> _minimize() async {
    if (!widget.enableNativeWindowControls) return;
    try {
      await windowManager.minimize();
    } catch (_) {}
  }

  Future<void> _toggleMaximize() async {
    if (!widget.enableNativeWindowControls) return;
    try {
      final max = await windowManager.isMaximized();
      if (max) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
      if (mounted) {
        setState(() => _isMaximized = !max);
      }
    } catch (_) {}
  }

  Future<void> _close() async {
    if (!widget.enableNativeWindowControls) return;
    try {
      await windowManager.close();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hoverNeutral = Theme.of(context).brightness == Brightness.dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.06);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowCaptionButton(
          key: const Key('window_minimize_button'),
          tooltip: '最小化',
          icon: Icons.remove_rounded,
          iconColor: scheme.onSurfaceVariant,
          hoverBg: hoverNeutral,
          hoverIconColor: scheme.onSurface,
          onTap: () => unawaited(_minimize()),
        ),
        _WindowCaptionButton(
          key: const Key('window_maximize_button'),
          tooltip: _isMaximized ? '还原' : '最大化',
          icon: _isMaximized
              ? Icons.filter_none_rounded
              : Icons.crop_square_rounded,
          iconSize: _isMaximized ? 13 : 15,
          iconColor: scheme.onSurfaceVariant,
          hoverBg: hoverNeutral,
          hoverIconColor: scheme.onSurface,
          onTap: () => unawaited(_toggleMaximize()),
        ),
        _WindowCaptionButton(
          key: const Key('window_close_button'),
          tooltip: '关闭',
          icon: Icons.close_rounded,
          iconColor: scheme.onSurfaceVariant,
          hoverBg: const Color(0xFFE81123),
          hoverIconColor: Colors.white,
          onTap: () => unawaited(_close()),
        ),
      ],
    );
  }
}

class _WindowCaptionButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final Color hoverBg;
  final Color hoverIconColor;
  final VoidCallback onTap;

  const _WindowCaptionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    this.iconSize = 16,
    required this.iconColor,
    required this.hoverBg,
    required this.hoverIconColor,
    required this.onTap,
  });

  @override
  State<_WindowCaptionButton> createState() => _WindowCaptionButtonState();
}

class _WindowCaptionButtonState extends State<_WindowCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 34,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: _hovered ? widget.hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hovered ? widget.hoverIconColor : widget.iconColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimalist desktop back button (返回 3): clean official `arrow_left_line`
/// stem arrow with zero resting border and a soft 8px hover highlight.
class OmniBackButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? color;
  final double iconSize;
  final double size;
  final bool? darkSurface;

  const OmniBackButton({
    super.key,
    required this.onPressed,
    this.tooltip = '返回',
    this.color,
    this.iconSize = 18,
    this.size = 32,
    this.darkSurface,
  });

  @override
  State<OmniBackButton> createState() => _OmniBackButtonState();
}

class _OmniBackButtonState extends State<OmniBackButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark =
        widget.darkSurface ?? (theme.brightness == Brightness.dark);
    final iconColor = widget.color ?? theme.colorScheme.onSurface;
    final hoverBg = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.06);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: widget.onPressed != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: BiliSvg(
              'ui/arrow_left_line',
              size: widget.iconSize,
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}
