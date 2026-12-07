import 'package:flutter/material.dart';

import '../../core/filter/content_filter_engine.dart';
import '../../core/models/video_detail.dart';
import '../../core/models/video_item.dart';
import '../../core/state/app_controller.dart';

/// Inherited scope providing card-level quick actions, layout density, and
/// videoshot hover preview resolvers to [OmniVideoCard] and [OmniVideoGrid]
/// without requiring every intermediate page to forward extra parameters.
class OmniCardActionScope extends InheritedWidget {
  final ValueChanged<OmniVideoItem>? onListenAudio;
  final ValueChanged<OmniVideoItem>? onEnqueueAudio;
  final ContentFilterEngine? contentFilter;
  final ValueChanged<OmniVideoItem>? onBlockUp;
  final ValueChanged<OmniVideoItem>? onBlockKeyword;
  final ValueChanged<OmniVideoItem>? onNotInterested;
  final OmniCardDensity cardDensity;
  final bool cardHoverPreviewEnabled;
  final OmniVideoShotData? Function(String bvid)? peekVideoShot;
  final Future<OmniVideoShotData?> Function(String bvid, int cid)?
      resolveVideoShot;

  const OmniCardActionScope({
    super.key,
    this.onListenAudio,
    this.onEnqueueAudio,
    this.contentFilter,
    this.onBlockUp,
    this.onBlockKeyword,
    this.onNotInterested,
    this.cardDensity = OmniCardDensity.standard,
    this.cardHoverPreviewEnabled = true,
    this.peekVideoShot,
    this.resolveVideoShot,
    required super.child,
  });

  static OmniCardActionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<OmniCardActionScope>();
  }

  /// Clones the nearest [OmniCardActionScope] from [sourceContext] onto
  /// [child] so pushed modal/page routes retain filtering and quick actions.
  static Widget wrapIfPresent(
    BuildContext sourceContext, {
    required Widget child,
  }) {
    final scope = maybeOf(sourceContext);
    if (scope == null) return child;
    return OmniCardActionScope(
      onListenAudio: scope.onListenAudio,
      onEnqueueAudio: scope.onEnqueueAudio,
      contentFilter: scope.contentFilter,
      onBlockUp: scope.onBlockUp,
      onBlockKeyword: scope.onBlockKeyword,
      onNotInterested: scope.onNotInterested,
      cardDensity: scope.cardDensity,
      cardHoverPreviewEnabled: scope.cardHoverPreviewEnabled,
      peekVideoShot: scope.peekVideoShot,
      resolveVideoShot: scope.resolveVideoShot,
      child: child,
    );
  }

  @override
  bool updateShouldNotify(covariant OmniCardActionScope oldWidget) {
    return onListenAudio != oldWidget.onListenAudio ||
        onEnqueueAudio != oldWidget.onEnqueueAudio ||
        contentFilter != oldWidget.contentFilter ||
        onBlockUp != oldWidget.onBlockUp ||
        onBlockKeyword != oldWidget.onBlockKeyword ||
        onNotInterested != oldWidget.onNotInterested ||
        cardDensity != oldWidget.cardDensity ||
        cardHoverPreviewEnabled != oldWidget.cardHoverPreviewEnabled ||
        peekVideoShot != oldWidget.peekVideoShot ||
        resolveVideoShot != oldWidget.resolveVideoShot;
  }
}
