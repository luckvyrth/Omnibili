import 'dart:math';

import '../models/video_detail.dart';
import '../models/video_item.dart';
import '../state/app_controller.dart';

/// Next or previous playback target resolved by [PlaylistScheduler].
class OmniPlayStep {
  final bool replayCurrent;
  final int? targetPageCid;
  final OmniVideoItem? targetVideo;

  const OmniPlayStep({
    this.replayCurrent = false,
    this.targetPageCid,
    this.targetVideo,
  });
}

/// Pure playlist & multi-P scheduling helper supporting all 5 [OmniPlayMode]s.
abstract final class PlaylistScheduler {
  static OmniPlayStep? resolveNext({
    required OmniPlayMode mode,
    required List<OmniVideoItem> queue,
    required String currentBvid,
    required int currentCid,
    List<OmniVideoPage> pages = const <OmniVideoPage>[],
    Random? random,
  }) {
    if (mode == OmniPlayMode.singleLoop) {
      return const OmniPlayStep(replayCurrent: true);
    }

    final rng = random ?? Random();

    // 1. Multi-P navigation within current video first.
    if (pages.length > 1) {
      final pageIdx = pages.indexWhere((p) => p.cid == currentCid);
      if (pageIdx >= 0) {
        switch (mode) {
          case OmniPlayMode.sequential:
            if (pageIdx + 1 < pages.length) {
              return OmniPlayStep(targetPageCid: pages[pageIdx + 1].cid);
            }
          case OmniPlayMode.reverse:
            if (pageIdx - 1 >= 0) {
              return OmniPlayStep(targetPageCid: pages[pageIdx - 1].cid);
            }
          case OmniPlayMode.listLoop:
            if (pageIdx + 1 < pages.length) {
              return OmniPlayStep(targetPageCid: pages[pageIdx + 1].cid);
            }
            if (queue.length <= 1) {
              return OmniPlayStep(targetPageCid: pages.first.cid);
            }
          case OmniPlayMode.shuffle:
            if (queue.length <= 1) {
              final nextIdx = _randomOtherIndex(pages.length, pageIdx, rng);
              return OmniPlayStep(targetPageCid: pages[nextIdx].cid);
            }
          case OmniPlayMode.singleLoop:
            return const OmniPlayStep(replayCurrent: true);
        }
      }
    }

    // 2. Queue navigation (playlist / UGC season / related fallback).
    if (queue.isEmpty) {
      return mode == OmniPlayMode.listLoop
          ? const OmniPlayStep(replayCurrent: true)
          : null;
    }

    final qIdx = queue.indexWhere((v) => v.bvid == currentBvid);
    switch (mode) {
      case OmniPlayMode.sequential:
        if (qIdx >= 0 && qIdx + 1 < queue.length) {
          return OmniPlayStep(targetVideo: queue[qIdx + 1]);
        }
        if (qIdx < 0 && queue.isNotEmpty) {
          return OmniPlayStep(targetVideo: queue.first);
        }
        return null;
      case OmniPlayMode.reverse:
        if (qIdx > 0) {
          return OmniPlayStep(targetVideo: queue[qIdx - 1]);
        }
        if (qIdx < 0 && queue.isNotEmpty) {
          return OmniPlayStep(targetVideo: queue.last);
        }
        return null;
      case OmniPlayMode.listLoop:
        if (queue.length == 1) {
          return const OmniPlayStep(replayCurrent: true);
        }
        final nextIdx = qIdx >= 0 ? (qIdx + 1) % queue.length : 0;
        return OmniPlayStep(targetVideo: queue[nextIdx]);
      case OmniPlayMode.shuffle:
        if (queue.length == 1) {
          return const OmniPlayStep(replayCurrent: true);
        }
        final nextIdx = _randomOtherIndex(queue.length, qIdx, rng);
        return OmniPlayStep(targetVideo: queue[nextIdx]);
      case OmniPlayMode.singleLoop:
        return const OmniPlayStep(replayCurrent: true);
    }
  }

  static OmniPlayStep? resolvePrevious({
    required OmniPlayMode mode,
    required List<OmniVideoItem> queue,
    required String currentBvid,
    required int currentCid,
    List<OmniVideoPage> pages = const <OmniVideoPage>[],
    Random? random,
  }) {
    if (pages.length > 1) {
      final pageIdx = pages.indexWhere((p) => p.cid == currentCid);
      if (pageIdx >= 0) {
        if (mode == OmniPlayMode.reverse) {
          if (pageIdx + 1 < pages.length) {
            return OmniPlayStep(targetPageCid: pages[pageIdx + 1].cid);
          }
        } else {
          if (pageIdx - 1 >= 0) {
            return OmniPlayStep(targetPageCid: pages[pageIdx - 1].cid);
          }
          if (mode == OmniPlayMode.listLoop && queue.length <= 1) {
            return OmniPlayStep(targetPageCid: pages.last.cid);
          }
        }
      }
    }

    if (queue.isEmpty) return null;
    final rng = random ?? Random();
    final qIdx = queue.indexWhere((v) => v.bvid == currentBvid);
    switch (mode) {
      case OmniPlayMode.reverse:
        if (qIdx >= 0 && qIdx + 1 < queue.length) {
          return OmniPlayStep(targetVideo: queue[qIdx + 1]);
        }
        return null;
      case OmniPlayMode.listLoop:
        if (queue.length == 1) {
          return const OmniPlayStep(replayCurrent: true);
        }
        final prevIdx = qIdx >= 0
            ? (qIdx - 1 + queue.length) % queue.length
            : queue.length - 1;
        return OmniPlayStep(targetVideo: queue[prevIdx]);
      case OmniPlayMode.shuffle:
        if (queue.length == 1) {
          return const OmniPlayStep(replayCurrent: true);
        }
        final prevIdx = _randomOtherIndex(queue.length, qIdx, rng);
        return OmniPlayStep(targetVideo: queue[prevIdx]);
      case OmniPlayMode.sequential:
      case OmniPlayMode.singleLoop:
        if (qIdx > 0) {
          return OmniPlayStep(targetVideo: queue[qIdx - 1]);
        }
        return null;
    }
  }

  static int _randomOtherIndex(int length, int currentIndex, Random rng) {
    if (length <= 1) return 0;
    if (currentIndex < 0 || currentIndex >= length) {
      return rng.nextInt(length);
    }
    var next = rng.nextInt(length - 1);
    if (next >= currentIndex) {
      next += 1;
    }
    return next;
  }
}
