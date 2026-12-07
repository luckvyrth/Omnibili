import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';

/// BiliPai-aligned motion curves and standard transition durations.
abstract final class OmniMotion {
  /// CSS/Web standard ease (0.25, 0.1, 0.25, 1.0).
  static const Curve standardEase = Cubic(0.25, 0.1, 0.25, 1.0);

  /// Quintic ease-out (0.23, 1.0, 0.32, 1.0) — smooth deceleration.
  static const Curve easeOutQuint = Cubic(0.23, 1.0, 0.32, 1.0);

  /// Emphasized enter curve (0.22, 1.0, 0.36, 1.0).
  static const Curve emphasizedEnter = Cubic(0.22, 1.0, 0.36, 1.0);

  /// BiliPai continuity curve (0.20, 0.90, 0.22, 1.00) for capsule & spring morphs.
  static const Curve continuity = Cubic(0.20, 0.90, 0.22, 1.00);

  /// Subtle spring overshoot for micro-interactions.
  static const Curve springOvershoot = Cubic(0.34, 1.26, 0.64, 1.0);

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 240);
  static const Duration capsuleSlide = Duration(milliseconds: 280);
}

/// ThemeExtension carrying BiliPai Liquid Glass configuration and surface tokens.
class OmniGlassThemeExtension extends ThemeExtension<OmniGlassThemeExtension> {
  final bool enabled;
  final OmniGlassStrength strength;
  final double opacity;
  final double refraction;

  const OmniGlassThemeExtension({
    this.enabled = true,
    this.strength = OmniGlassStrength.standard,
    this.opacity = 0.76,
    this.refraction = 0.55,
  });

  /// Effective Gaussian blur sigma; `0.0` when Liquid Glass is disabled.
  double get effectiveBlurSigma => enabled ? strength.blurSigma : 0.0;

  /// Effective rim border stroke width scaled by [refraction].
  double get rimStrokeWidth =>
      enabled ? (1.0 + 0.5 * refraction.clamp(0.0, 1.0)) : 1.0;

  static OmniGlassThemeExtension of(BuildContext context) {
    return Theme.of(context).extension<OmniGlassThemeExtension>() ??
        const OmniGlassThemeExtension();
  }

  /// Frosted surface fill tint, or crisp opaque fallback when blur is disabled.
  Color surfaceTint(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    if (enabled) {
      final a = opacity.clamp(0.20, 0.95);
      return useDark
          ? const Color(0xFF171B26).withValues(alpha: a)
          : const Color(0xFFFFFFFF).withValues(alpha: a);
    }
    return useDark ? const Color(0xF5171B26) : const Color(0xFAFFFFFF);
  }

  /// Outer pill track tint for [OmniGlassCapsuleBar].
  Color capsuleTrackTint(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    if (enabled) {
      final trackAlpha = (opacity * 0.86).clamp(0.18, 0.90);
      return useDark
          ? const Color(0xFF171B26).withValues(alpha: trackAlpha)
          : const Color(0xFFF1F3FF).withValues(alpha: trackAlpha);
    }
    return useDark ? const Color(0xFF1D2230) : const Color(0xFFEAEDFC);
  }

  /// Active sliding lens tint inside [OmniGlassCapsuleBar].
  Color capsuleLensTint(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    final ref = refraction.clamp(0.0, 1.0);
    return useDark
        ? Colors.white.withValues(alpha: 0.16 + 0.14 * ref)
        : Colors.white.withValues(alpha: 0.86 + 0.12 * ref);
  }

  /// Specular rim border color for glass containers scaled by [refraction].
  Color specularBorder(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    final ref = refraction.clamp(0.0, 1.0);
    if (!enabled) {
      return useDark ? const Color(0x18FFFFFF) : const Color(0xFFE4E8F5);
    }
    return useDark
        ? Colors.white.withValues(alpha: (0.10 + 0.34 * ref).clamp(0.08, 0.52))
        : Colors.white.withValues(alpha: (0.48 + 0.44 * ref).clamp(0.42, 0.96));
  }

  /// Cool-slate ambient shadow for Proposal-A floating glass panels.
  List<BoxShadow> ambientShadow(
    Brightness brightness, {
    bool darkOverlay = false,
  }) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    if (useDark) {
      return const <BoxShadow>[
        BoxShadow(
          color: Color(0x38000000),
          blurRadius: 24,
          offset: Offset(0, 8),
        ),
      ];
    }
    return const <BoxShadow>[
      BoxShadow(
        color: Color(0x12505E7F),
        blurRadius: 26,
        offset: Offset(0, 8),
      ),
    ];
  }

  /// Subtle outer contrast stroke for light-mode glass edges.
  Color outerContrastBorder(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    return useDark ? const Color(0x14000000) : const Color(0x16000000);
  }

  /// Top-left to bottom-right optical refraction sheen gradient.
  LinearGradient sheenGradient(Brightness brightness, {bool darkOverlay = false}) {
    final useDark = darkOverlay || brightness == Brightness.dark;
    final ref = refraction.clamp(0.0, 1.0);
    if (useDark) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const <double>[0.0, 0.42, 0.78, 1.0],
        colors: <Color>[
          Colors.white.withValues(alpha: 0.04 + 0.18 * ref),
          Colors.white.withValues(alpha: 0.01 + 0.05 * ref),
          Colors.transparent,
          Colors.white.withValues(alpha: 0.02 + 0.08 * ref),
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const <double>[0.0, 0.38, 0.75, 1.0],
      colors: <Color>[
        Colors.white.withValues(alpha: 0.18 + 0.38 * ref),
        Colors.white.withValues(alpha: 0.06 + 0.12 * ref),
        Colors.white.withValues(alpha: 0.02),
        Colors.white.withValues(alpha: 0.05 + 0.14 * ref),
      ],
    );
  }

  /// Top-edge optical prism highlight for glass surfaces when refraction > 0.05.
  LinearGradient? innerRefractionEdgeGradient(
    Brightness brightness, {
    bool darkOverlay = false,
  }) {
    final ref = refraction.clamp(0.0, 1.0);
    if (!enabled || ref <= 0.05) return null;
    final useDark = darkOverlay || brightness == Brightness.dark;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const <double>[0.0, 0.16, 1.0],
      colors: <Color>[
        Colors.white.withValues(
          alpha: useDark ? 0.14 * ref : 0.30 * ref,
        ),
        Colors.transparent,
        Colors.transparent,
      ],
    );
  }

  @override
  OmniGlassThemeExtension copyWith({
    bool? enabled,
    OmniGlassStrength? strength,
    double? opacity,
    double? refraction,
  }) {
    return OmniGlassThemeExtension(
      enabled: enabled ?? this.enabled,
      strength: strength ?? this.strength,
      opacity: opacity ?? this.opacity,
      refraction: refraction ?? this.refraction,
    );
  }

  @override
  OmniGlassThemeExtension lerp(
    covariant ThemeExtension<OmniGlassThemeExtension>? other,
    double t,
  ) {
    if (other is! OmniGlassThemeExtension) return this;
    return OmniGlassThemeExtension(
      enabled: t < 0.5 ? enabled : other.enabled,
      strength: t < 0.5 ? strength : other.strength,
      opacity: lerpDouble(opacity, other.opacity, t) ?? opacity,
      refraction: lerpDouble(refraction, other.refraction, t) ?? refraction,
    );
  }
}
