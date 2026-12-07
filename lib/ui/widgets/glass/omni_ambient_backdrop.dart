import 'package:flutter/material.dart';

import '../../theme/omni_theme.dart';

/// Lightweight Proposal-A atmospheric canvas backdrop.
///
/// Renders the porcelain-ice (light) or deep obsidian-slate (dark) base canvas
/// layered with soft static radial corner glows so Apple Liquid Glass panels
/// refract subtle color and depth with zero animation or BackdropFilter cost.
class OmniAmbientBackdrop extends StatelessWidget {
  final Widget child;
  final bool subtle;

  const OmniAmbientBackdrop({
    super.key,
    required this.child,
    this.subtle = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final baseColor =
        isDark ? OmniThemeTokens.canvasDark : OmniThemeTokens.canvasLight;
    final pinkAlpha = isDark ? (subtle ? 0.06 : 0.10) : (subtle ? 0.04 : 0.065);
    final cyanAlpha = isDark ? (subtle ? 0.05 : 0.08) : (subtle ? 0.04 : 0.065);

    return DecoratedBox(
      decoration: BoxDecoration(color: baseColor),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.88, -0.92),
                    radius: 1.05,
                    colors: <Color>[
                      accent.withValues(alpha: pinkAlpha),
                      accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.92, -0.78),
                    radius: 1.0,
                    colors: <Color>[
                      OmniThemeTokens.tertiaryCyan.withValues(alpha: cyanAlpha),
                      OmniThemeTokens.tertiaryCyan.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: child,
          ),
        ],
      ),
    );
  }
}
