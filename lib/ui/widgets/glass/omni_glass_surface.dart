import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/omni_glass_theme.dart';

/// BiliPai-inspired Liquid Glass surface container.
///
/// Applies a bounded [BackdropFilter] blur, translucent tint, specular sheen
/// gradient, and hairline rim border when Liquid Glass is enabled. When
/// disabled (performance mode or `enableBlur: false`), skips [BackdropFilter]
/// completely for zero blur overhead.
class OmniGlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final BoxShape shape;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final Color? tintColor;
  final Color? borderColor;
  final double? blurSigmaOverride;
  final bool? enableBlur;
  final bool darkOverlay;
  final List<BoxShadow>? boxShadow;
  final Clip clipBehavior;

  const OmniGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.shape = BoxShape.rectangle,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.tintColor,
    this.borderColor,
    this.blurSigmaOverride,
    this.enableBlur,
    this.darkOverlay = false,
    this.boxShadow,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final glass = OmniGlassThemeExtension.of(context);
    final useGlassVisuals = glass.enabled;
    final blurActive = enableBlur ?? useGlassVisuals;
    final effectiveSigma =
        blurActive ? (blurSigmaOverride ?? glass.effectiveBlurSigma) : 0.0;

    final resolvedRadius =
        shape == BoxShape.circle ? null : (borderRadius ?? BorderRadius.circular(16));
    var resolvedTint =
        tintColor ?? glass.surfaceTint(brightness, darkOverlay: darkOverlay);
    if (tintColor == null && useGlassVisuals && effectiveSigma == 0.0) {
      // Boost translucency slightly when BackdropFilter blur is skipped so
      // in-page glass cards keep Proposal-A depth at 0 GPU blur cost.
      final boostedAlpha = (glass.opacity + 0.14).clamp(0.20, 0.96);
      resolvedTint = resolvedTint.withValues(alpha: boostedAlpha);
    }
    final resolvedBorder =
        borderColor ?? glass.specularBorder(brightness, darkOverlay: darkOverlay);

    final decoration = BoxDecoration(
      shape: shape,
      borderRadius: resolvedRadius,
      color: resolvedTint,
      gradient: useGlassVisuals
          ? glass.sheenGradient(brightness, darkOverlay: darkOverlay)
          : null,
      border: Border.all(
        color: resolvedBorder,
        width: useGlassVisuals ? glass.rimStrokeWidth : 1.0,
      ),
    );

    final innerRefraction = useGlassVisuals
        ? glass.innerRefractionEdgeGradient(
            brightness,
            darkOverlay: darkOverlay,
          )
        : null;

    Widget innerChild =
        padding != null ? Padding(padding: padding!, child: child) : child;

    if (innerRefraction != null) {
      innerChild = DecoratedBox(
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: resolvedRadius,
          gradient: innerRefraction,
        ),
        child: innerChild,
      );
    }

    Widget content = DecoratedBox(
      decoration: decoration,
      child: innerChild,
    );

    if (effectiveSigma > 0) {
      final blurFilter = ImageFilter.blur(
        sigmaX: effectiveSigma,
        sigmaY: effectiveSigma,
        tileMode: TileMode.clamp,
      );
      final filtered = BackdropFilter(filter: blurFilter, child: content);
      content = shape == BoxShape.circle
          ? ClipOval(clipBehavior: clipBehavior, child: filtered)
          : ClipRRect(
              borderRadius: resolvedRadius ?? BorderRadius.zero,
              clipBehavior: clipBehavior,
              child: filtered,
            );
    }

    if (width != null || height != null || margin != null || boxShadow != null) {
      content = Container(
        width: width,
        height: height,
        margin: margin,
        decoration: boxShadow != null
            ? BoxDecoration(
                shape: shape,
                borderRadius: resolvedRadius,
                boxShadow: boxShadow,
              )
            : null,
        child: content,
      );
    }

    return content;
  }
}

/// Circular Liquid Glass icon button matching BiliPai's floating top/bottom
/// action buttons with elastic hover and press micro-motion.
class OmniGlassIconButton extends StatefulWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final bool darkOverlay;
  final bool? enableBlur;

  const OmniGlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size = 38.0,
    this.darkOverlay = false,
    this.enableBlur,
  });

  @override
  State<OmniGlassIconButton> createState() => _OmniGlassIconButtonState();
}

class _OmniGlassIconButtonState extends State<OmniGlassIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.94 : (_hovered ? 1.05 : 1.0);
    Widget button = MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onPressed != null
            ? (_) => setState(() => _pressed = true)
            : null,
        onTapUp: widget.onPressed != null
            ? (_) => setState(() => _pressed = false)
            : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: scale,
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          child: OmniGlassSurface(
            width: widget.size,
            height: widget.size,
            shape: BoxShape.circle,
            darkOverlay: widget.darkOverlay,
            enableBlur: widget.enableBlur,
            child: Center(child: widget.icon),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

/// Subtle elastic hover/press scale wrapper matching BiliPai spring feel.
class OmniGlassSpringHover extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double hoverScale;
  final double pressScale;

  const OmniGlassSpringHover({
    super.key,
    required this.child,
    this.onTap,
    this.hoverScale = 1.015,
    this.pressScale = 0.985,
  });

  @override
  State<OmniGlassSpringHover> createState() => _OmniGlassSpringHoverState();
}

class _OmniGlassSpringHoverState extends State<OmniGlassSpringHover> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed
        ? widget.pressScale
        : (_hovered ? widget.hoverScale : 1.0);

    return MouseRegion(
      cursor:
          widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown:
            widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp:
            widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: OmniMotion.fast,
          curve: OmniMotion.continuity,
          child: widget.child,
        ),
      ),
    );
  }
}
