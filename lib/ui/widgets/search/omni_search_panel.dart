import 'package:flutter/material.dart';

import '../../../core/bus/omni_event_bus.dart';
import '../../../core/desktop/player_window_ipc.dart';
import '../../../core/models/content_ecosystem.dart';
import '../../../core/models/video_item.dart';
import '../../../core/network/bili_api_service.dart';
import '../../../core/player/omni_player_controller.dart';
import '../../../core/plugin_api/module_context.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/state/feed_controller.dart';
import '../../../module_registry.dart';
import '../../pages/live_room_page.dart';
import '../../pages/pgc_detail_page.dart';
import '../../pages/video_feed_page.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import '../omni_segmented_bar.dart';
import '../omni_state_view.dart';

/// Multi-tab search results panel supporting Video (with order/duration filters),
/// User, Bangumi/PGC, Live Rooms, and Articles.
class OmniSearchResultsPanel extends StatefulWidget {
  final String keyword;
  final int searchTabIndex; // 0:视频 1:用户 2:番剧 3:直播 4:专栏
  final FeedController videoSearchController;
  final OmniSearchOrder selectedOrder;
  final OmniSearchDuration selectedDuration;
  final ValueChanged<OmniSearchOrder> onOrderChanged;
  final ValueChanged<OmniSearchDuration> onDurationChanged;
  final Widget userSearchTab;
  final Widget? bvidBanner;
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final void Function(OmniVideoItem item) onVideoTap;
  final VoidCallback onLoginRequested;
  final Future<bool> Function(OmniPlayerWindowLaunchPayload payload)?
      onOpenExternalPlayer;

  const OmniSearchResultsPanel({
    super.key,
    required this.keyword,
    required this.searchTabIndex,
    required this.videoSearchController,
    required this.selectedOrder,
    required this.selectedDuration,
    required this.onOrderChanged,
    required this.onDurationChanged,
    required this.userSearchTab,
    this.bvidBanner,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    required this.onVideoTap,
    required this.onLoginRequested,
    this.onOpenExternalPlayer,
  });

  @override
  State<OmniSearchResultsPanel> createState() => _OmniSearchResultsPanelState();
}

class _OmniSearchResultsPanelState extends State<OmniSearchResultsPanel> {
  String _loadedKeyword = '';

  List<OmniSearchPgcItem> _pgcItems = const <OmniSearchPgcItem>[];
  bool _loadingPgc = false;
  String? _pgcError;

  List<OmniSearchLiveItem> _liveItems = const <OmniSearchLiveItem>[];
  bool _loadingLive = false;
  String? _liveError;

  List<OmniSearchArticleItem> _articleItems = const <OmniSearchArticleItem>[];
  bool _loadingArticle = false;
  String? _articleError;

  @override
  void didUpdateWidget(covariant OmniSearchResultsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.keyword != widget.keyword) {
      _loadedKeyword = '';
      _pgcItems = const <OmniSearchPgcItem>[];
      _liveItems = const <OmniSearchLiveItem>[];
      _articleItems = const <OmniSearchArticleItem>[];
    }
    _ensureCurrentTabLoaded();
  }

  @override
  void initState() {
    super.initState();
    _ensureCurrentTabLoaded();
  }

  void _ensureCurrentTabLoaded() {
    if (widget.keyword.trim().isEmpty) return;
    if (widget.searchTabIndex == 2 &&
        (_loadedKeyword != widget.keyword || _pgcItems.isEmpty) &&
        !_loadingPgc) {
      _loadPgc();
    } else if (widget.searchTabIndex == 3 &&
        (_loadedKeyword != widget.keyword || _liveItems.isEmpty) &&
        !_loadingLive) {
      _loadLive();
    } else if (widget.searchTabIndex == 4 &&
        (_loadedKeyword != widget.keyword || _articleItems.isEmpty) &&
        !_loadingArticle) {
      _loadArticles();
    }
  }

  Future<void> _loadPgc() async {
    _loadedKeyword = widget.keyword;
    setState(() {
      _loadingPgc = true;
      _pgcError = null;
    });
    final res = await widget.apiService.searchPgc(keyword: widget.keyword);
    if (!mounted) return;
    setState(() {
      _loadingPgc = false;
      switch (res) {
        case ApiSuccess<List<OmniSearchPgcItem>>(:final data):
          _pgcItems = data;
        case ApiFailure<List<OmniSearchPgcItem>>(:final message):
          _pgcError = message;
      }
    });
  }

  Future<void> _loadLive() async {
    _loadedKeyword = widget.keyword;
    setState(() {
      _loadingLive = true;
      _liveError = null;
    });
    final res = await widget.apiService.searchLiveRooms(keyword: widget.keyword);
    if (!mounted) return;
    setState(() {
      _loadingLive = false;
      switch (res) {
        case ApiSuccess<List<OmniSearchLiveItem>>(:final data):
          _liveItems = data;
        case ApiFailure<List<OmniSearchLiveItem>>(:final message):
          _liveError = message;
      }
    });
  }

  Future<void> _loadArticles() async {
    _loadedKeyword = widget.keyword;
    setState(() {
      _loadingArticle = true;
      _articleError = null;
    });
    final res = await widget.apiService.searchArticles(keyword: widget.keyword);
    if (!mounted) return;
    setState(() {
      _loadingArticle = false;
      switch (res) {
        case ApiSuccess<List<OmniSearchArticleItem>>(:final data):
          _articleItems = data;
        case ApiFailure<List<OmniSearchArticleItem>>(:final message):
          _articleError = message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return switch (widget.searchTabIndex) {
      0 => _buildVideoSearchView(),
      1 => widget.userSearchTab,
      2 => _buildPgcResults(),
      3 => _buildLiveResults(),
      _ => _buildArticleResults(),
    };
  }

  Widget _buildVideoSearchView() {
    final filterHeader = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?widget.bvidBanner,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
          child: OmniSegmentedBar<OmniSearchOrder>(
            key: const Key('search_order_bar'),
            compact: true,
            items: <OmniSegmentedItem<OmniSearchOrder>>[
              for (final order in OmniSearchOrder.values)
                OmniSegmentedItem<OmniSearchOrder>(
                  key: Key('search_order_${order.paramValue}'),
                  value: order,
                  label: order.label,
                ),
            ],
            selectedValue: widget.selectedOrder,
            onChanged: widget.onOrderChanged,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(24, 2, 24, 6),
          child: OmniSegmentedBar<OmniSearchDuration>(
            key: const Key('search_duration_bar'),
            compact: true,
            items: <OmniSegmentedItem<OmniSearchDuration>>[
              for (final dur in OmniSearchDuration.values)
                OmniSegmentedItem<OmniSearchDuration>(
                  key: Key('search_duration_${dur.paramValue}'),
                  value: dur,
                  label: dur.label,
                ),
            ],
            selectedValue: widget.selectedDuration,
            onChanged: widget.onDurationChanged,
          ),
        ),
      ],
    );

    return VideoFeedPage(
      title: '搜索结果 · ${widget.keyword}',
      controller: widget.videoSearchController,
      onVideoTap: widget.onVideoTap,
      onLoginRequested: widget.onLoginRequested,
      header: filterHeader,
      emptyTitle: '未找到相关视频',
      emptySubtitle: '换个关键词或调整排序/时长筛选试试看',
    );
  }

  Widget _buildPgcResults() {
    if (_loadingPgc && _pgcItems.isEmpty) {
      return const OmniStateView.loading(title: '正在搜索番剧...');
    }
    if (_pgcError != null && _pgcItems.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '番剧搜索失败',
        subtitle: _pgcError!,
        actionLabel: '重试',
        onAction: _loadPgc,
      );
    }
    if (_pgcItems.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/magnifier_search_line',
        title: '未找到相关番剧',
        subtitle: '换个关键词试试看',
      );
    }
    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      itemCount: _pgcItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = _pgcItems[index];
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          tileColor: OmniThemeTokens.softFillColor(context),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 48,
              height: 64,
              child: item.coverUrl.isNotEmpty
                  ? Image.network(
                      item.coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          title: Text(
            item.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '${item.seasonTypeName} ${item.styles} ${item.indexShow}'.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: item.score > 0
              ? Text(
                  '${item.score.toStringAsFixed(1)}分',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : null,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PgcDetailPage(
                  seasonId: item.seasonId,
                  fallbackTitle: item.title,
                  apiService: widget.apiService,
                  appController: widget.appController,
                  eventBus: widget.eventBus,
                  moduleContext: widget.moduleContext,
                  registry: widget.registry,
                  playerControllerFactory: widget.playerControllerFactory,
                  enableNativeFullscreen: widget.enableNativeFullscreen,
                  onOpenExternalPlayer: widget.onOpenExternalPlayer,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveResults() {
    if (_loadingLive && _liveItems.isEmpty) {
      return const OmniStateView.loading(title: '正在搜索直播间...');
    }
    if (_liveError != null && _liveItems.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '直播搜索失败',
        subtitle: _liveError!,
        actionLabel: '重试',
        onAction: _loadLive,
      );
    }
    if (_liveItems.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/bell_live_line',
        title: '未找到相关直播间',
        subtitle: '换个关键词试试看',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      itemCount: _liveItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final room = _liveItems[index];
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          tileColor: OmniThemeTokens.softFillColor(context),
          leading: BiliSvg(
            'ui/bell_live_line',
            size: 22,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            room.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${room.uname} · ${room.areaName} · ${OmniVideoItem.formatCount(room.online)}人气',
          ),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LiveRoomPage(
                  roomId: room.roomId,
                  fallbackTitle: room.title,
                  fallbackUname: room.uname,
                  apiService: widget.apiService,
                  appController: widget.appController,
                  eventBus: widget.eventBus,
                  playerController:
                      widget.playerControllerFactory?.call(widget.eventBus),
                  enableNativeFullscreen: widget.enableNativeFullscreen,
                  onVideoTap: widget.onVideoTap,
                  onLoginRequested: widget.onLoginRequested,
                  activePlayerProxy: widget.moduleContext.playerController,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildArticleResults() {
    if (_loadingArticle && _articleItems.isEmpty) {
      return const OmniStateView.loading(title: '正在搜索专栏...');
    }
    if (_articleError != null && _articleItems.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '专栏搜索失败',
        subtitle: _articleError!,
        actionLabel: '重试',
        onAction: _loadArticles,
      );
    }
    if (_articleItems.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/magnifier_search_line',
        title: '未找到相关专栏',
        subtitle: '换个关键词试试看',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      itemCount: _articleItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final art = _articleItems[index];
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          tileColor: OmniThemeTokens.softFillColor(context),
          title: Text(
            art.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${art.authorName} · ${art.categoryName} · 阅读 ${OmniVideoItem.formatCount(art.viewCount)}',
          ),
          onTap: () {
            showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(art.title),
                content: SingleChildScrollView(
                  child: Text(art.desc.isEmpty ? '暂无专栏摘要' : art.desc),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
