import 'package:flutter/material.dart';

import '../../core/state/app_controller.dart';
import '../theme/omni_glass_theme.dart';

/// Builds a configurable, GPU-composited [PageRoute] for opening videos and
/// live rooms across the app.
PageRoute<T> buildOmniVideoPageRoute<T>({
  required WidgetBuilder builder,
  required OmniVideoTransitionStyle style,
  required int durationMs,
}) {
  if (style == OmniVideoTransitionStyle.none) {
    return PageRouteBuilder<T>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => builder(context),
    );
  }

  final clampedMs = durationMs.clamp(120, 480);
  final reverseMs = (clampedMs * 0.85).round().clamp(100, 420);

  return PageRouteBuilder<T>(
    transitionDuration: Duration(milliseconds: clampedMs),
    reverseTransitionDuration: Duration(milliseconds: reverseMs),
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, _, child) {
      final curve = style == OmniVideoTransitionStyle.fade
          ? OmniMotion.standardEase
          : OmniMotion.continuity;
      final curved = CurvedAnimation(
        parent: animation,
        curve: curve,
        reverseCurve: OmniMotion.easeOutQuint,
      );

      return switch (style) {
        OmniVideoTransitionStyle.smooth => FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.03),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            ),
          ),
        OmniVideoTransitionStyle.slide => FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.10, 0),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          ),
        OmniVideoTransitionStyle.fade => FadeTransition(
            opacity: curved,
            child: child,
          ),
        OmniVideoTransitionStyle.none => child,
      };
    },
  );
}
