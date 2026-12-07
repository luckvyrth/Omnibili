import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/material.dart';

/// Global desktop mouse side-back-button detector (matching PiliPlus).
class OmniBackDetector extends StatelessWidget {
  final VoidCallback onBack;
  final Widget child;

  const OmniBackDetector({
    super.key,
    required this.onBack,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.buttons == kBackMouseButton) {
          onBack();
        }
      },
      child: child,
    );
  }
}
