import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/filter/content_filter_engine.dart';
import '../../core/models/video_item.dart';
import '../../core/state/app_controller.dart';
import 'omni_card_action_scope.dart';
import 'omni_video_card.dart';

/// Responsive desktop video grid with infinite-scroll load-more support.
class OmniVideoGrid extends StatefulWidget {
  final List<OmniVideoItem> items;
  final bool hasMore;
  final bool isLoadingMore;
  final VoidCallback? onLoadMore;
  final ValueChanged<OmniVideoItem> onVideoTap;
  final String? cardActionTooltip;
  final String? cardActionSvgName;
  final ValueChanged<OmniVideoItem>? onCardActionTap;

  const OmniVideoGrid({
    super.key,
    required this.items,
    required this.hasMore,
    required this.isLoadingMore,
    required this.onVideoTap,
    this.onLoadMore,
    this.cardActionTooltip,
    this.cardActionSvgName,
    this.onCardActionTap,
  });

  @override
  State<OmniVideoGrid> createState() => _OmniVideoGridState();
}

class _OmniVideoGridState extends State<OmniVideoGrid> {
  final ScrollController _scrollController = ScrollController();
  ContentFilterEngine? _attachedFilter;
  int _filterVersion = 0;
  List<OmniVideoItem>? _cachedSourceItems;
  int _cachedFilterVersion = -1;
  List<OmniVideoItem> _cachedVisibleItems = const <OmniVideoItem>[];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextFilter = OmniCardActionScope.maybeOf(context)?.contentFilter;
    if (!identical(_attachedFilter, nextFilter)) {
      _attachedFilter?.removeListener(_onFilterChanged);
      _attachedFilter = nextFilter;
      _attachedFilter?.addListener(_onFilterChanged);
      _filterVersion++;
    }
  }

  void _onFilterChanged() {
    if (!mounted) return;
    setState(() {
      _filterVersion++;
    });
  }

  void _onScroll() {
    if (!widget.hasMore || widget.isLoadingMore || widget.onLoadMore == null) {
      return;
    }
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      widget.onLoadMore!();
    }
  }

  @override
  void dispose() {
    _attachedFilter?.removeListener(_onFilterChanged);
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = _attachedFilter;
    if (filter == null) {
      return _buildGrid(context, widget.items);
    }
    if (!identical(_cachedSourceItems, widget.items) ||
        _cachedFilterVersion != _filterVersion) {
      _cachedSourceItems = widget.items;
      _cachedFilterVersion = _filterVersion;
      _cachedVisibleItems = filter.filterVideos(widget.items);
    }
    return _buildGrid(context, _cachedVisibleItems);
  }

  Widget _buildGrid(BuildContext context, List<OmniVideoItem> visibleItems) {
    final density =
        OmniCardActionScope.maybeOf(context)?.cardDensity ??
        OmniCardDensity.standard;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = density.columnsForWidth(constraints.maxWidth);
        return CustomScrollView(
          controller: _scrollController,
          scrollCacheExtent: const ScrollCacheExtent.pixels(640),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: density.crossAxisSpacing,
                  mainAxisSpacing: density.mainAxisSpacing,
                  childAspectRatio: density.childAspectRatio,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    return OmniVideoCard(
                      item: visibleItems[index],
                      onTap: widget.onVideoTap,
                      actionTooltip: widget.cardActionTooltip,
                      actionSvgName: widget.cardActionSvgName,
                      onActionTap: widget.onCardActionTap,
                    );
                  },
                  childCount: visibleItems.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Center(
                  child: widget.isLoadingMore
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : widget.hasMore
                          ? FilledButton.tonal(
                              onPressed: widget.onLoadMore,
                              child: const Text('加载更多'),
                            )
                          : Text(
                              '已显示全部 ${visibleItems.length} 条视频',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
