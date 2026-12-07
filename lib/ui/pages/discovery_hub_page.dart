import 'package:flutter/material.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../core/state/feed_controller.dart';
import '../../module_registry.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_video_grid.dart';
import 'live_hub_page.dart';
import 'pgc_hub_page.dart';
import 'video_feed_page.dart';

/// Discovery hub hosting Recommend, Popular, Ranking, Weekly, Precious, PGC, and Live.
class DiscoveryHubPage extends StatefulWidget {
  final FeedController recommendController;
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

  const DiscoveryHubPage({
    super.key,
    required this.recommendController,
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
  State<DiscoveryHubPage> createState() => _DiscoveryHubPageState();
}

class _DiscoveryHubPageState extends State<DiscoveryHubPage> {
  static const List<({int rid, String label})> _rankCategories = [
    (rid: 0, label: '全站'),
    (rid: 1, label: '动画'),
    (rid: 3, label: '音乐'),
    (rid: 4, label: '游戏'),
    (rid: 36, label: '知识'),
    (rid: 188, label: '科技'),
    (rid: 160, label: '生活'),
    (rid: 119, label: '鬼畜'),
  ];

  int _tabIndex = 0; // 0:推荐 1:热门 2:排行榜 3:每周必看 4:入站必刷 5:番剧 6:直播
  int _rankRid = 0;

  late final FeedController _hotController;
  late final FeedController _rankController;
  late final FeedController _preciousController;

  List<OmniWeeklySeriesItem> _weeklySeries = const <OmniWeeklySeriesItem>[];
  int? _selectedWeeklyNumber;
  List<OmniVideoItem> _weeklyVideos = const <OmniVideoItem>[];
  bool _loadingWeekly = false;
  String? _weeklyError;

  @override
  void initState() {
    super.initState();
    _hotController = FeedController(
      (cursor) => widget.apiService.fetchPopularVideos(
        page: int.tryParse(cursor ?? '') ?? 1,
      ),
    );
    _rankController = FeedController(
      (_) => widget.apiService.fetchRankingVideos(rid: _rankRid),
    );
    _preciousController = FeedController(
      (_) => widget.apiService.fetchPreciousVideos(),
    );
  }

  @override
  void dispose() {
    _hotController.dispose();
    _rankController.dispose();
    _preciousController.dispose();
    super.dispose();
  }

  Future<void> _loadWeekly({int? numberOverride}) async {
    setState(() {
      _loadingWeekly = true;
      _weeklyError = null;
    });

    if (_weeklySeries.isEmpty) {
      final listRes = await widget.apiService.fetchWeeklySeriesList();
      if (!mounted) return;
      if (listRes is ApiSuccess<List<OmniWeeklySeriesItem>>) {
        _weeklySeries = listRes.data;
        if (_weeklySeries.isNotEmpty) {
          _selectedWeeklyNumber ??= _weeklySeries.first.number;
        }
      } else if (listRes is ApiFailure<List<OmniWeeklySeriesItem>>) {
        setState(() {
          _loadingWeekly = false;
          _weeklyError = listRes.message;
        });
        return;
      }
    }

    final targetNum = numberOverride ?? _selectedWeeklyNumber ?? 1;
    _selectedWeeklyNumber = targetNum;
    final vidRes = await widget.apiService.fetchWeeklySeriesVideos(targetNum);
    if (!mounted) return;
    setState(() {
      _loadingWeekly = false;
      switch (vidRes) {
        case ApiSuccess<List<OmniVideoItem>>(:final data):
          _weeklyVideos = data;
        case ApiFailure<List<OmniVideoItem>>(:final message):
          _weeklyError = message;
      }
    });
  }

  void _selectTab(int idx) {
    setState(() => _tabIndex = idx);
    switch (idx) {
      case 1:
        _hotController.ensureLoaded();
      case 2:
        _rankController.ensureLoaded();
      case 3:
        if (_weeklyVideos.isEmpty && !_loadingWeekly) {
          _loadWeekly();
        }
      case 4:
        _preciousController.ensureLoaded();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appController,
      builder: (context, _) {
        if (!widget.appController.showDiscoveryTabs) {
          return VideoFeedPage(
            title: '推荐',
            controller: widget.recommendController,
            onVideoTap: widget.onVideoTap,
            onLoginRequested: widget.onLoginRequested,
          );
        }

        final tabs = <({String keyName, String label, int idx})>[
          (keyName: 'discovery_tab_recommend', label: '推荐', idx: 0),
          (keyName: 'discovery_tab_hot', label: '热门', idx: 1),
          (keyName: 'discovery_tab_rank', label: '排行榜', idx: 2),
          (keyName: 'discovery_tab_weekly', label: '每周必看', idx: 3),
          (keyName: 'discovery_tab_precious', label: '入站必刷', idx: 4),
          (keyName: 'discovery_tab_pgc', label: '番剧', idx: 5),
          (keyName: 'discovery_tab_live', label: '直播', idx: 6),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 6),
              child: OmniGlassCapsuleBar<int>(
                accentPill: true,
                items: <OmniGlassCapsuleItem<int>>[
                  for (final t in tabs)
                    OmniGlassCapsuleItem<int>(
                      key: Key(t.keyName),
                      value: t.idx,
                      label: t.label,
                    ),
                ],
                selectedValue: _tabIndex,
                onChanged: _selectTab,
              ),
            ),
            Expanded(
              child: switch (_tabIndex) {
                0 => VideoFeedPage(
                    title: '推荐',
                    controller: widget.recommendController,
                    onVideoTap: widget.onVideoTap,
                    onLoginRequested: widget.onLoginRequested,
                  ),
                1 => VideoFeedPage(
                    title: '热门',
                    controller: _hotController,
                    onVideoTap: widget.onVideoTap,
                    onLoginRequested: widget.onLoginRequested,
                  ),
                2 => VideoFeedPage(
                    title: '排行榜',
                    controller: _rankController,
                    onVideoTap: widget.onVideoTap,
                    onLoginRequested: widget.onLoginRequested,
                    header: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 6),
                      child: OmniGlassCapsuleBar<int>(
                        compact: true,
                        accentPill: true,
                        items: <OmniGlassCapsuleItem<int>>[
                          for (final c in _rankCategories)
                            OmniGlassCapsuleItem<int>(
                              key: Key('rank_cat_${c.rid}'),
                              value: c.rid,
                              label: c.label,
                            ),
                        ],
                        selectedValue: _rankRid,
                        onChanged: (rid) {
                          if (_rankRid == rid) return;
                          setState(() => _rankRid = rid);
                          _rankController.refresh();
                        },
                      ),
                    ),
                  ),
                3 => _buildWeeklyView(),
                4 => VideoFeedPage(
                    title: '入站必刷',
                    controller: _preciousController,
                    onVideoTap: widget.onVideoTap,
                    onLoginRequested: widget.onLoginRequested,
                  ),
                5 => PgcHubPage(
                    apiService: widget.apiService,
                    appController: widget.appController,
                    eventBus: widget.eventBus,
                    moduleContext: widget.moduleContext,
                    registry: widget.registry,
                    playerControllerFactory: widget.playerControllerFactory,
                    enableNativeFullscreen: widget.enableNativeFullscreen,
                    onLoginRequested: widget.onLoginRequested,
                    onOpenExternalPlayer: widget.onOpenExternalPlayer,
                  ),
                _ => LiveHubPage(
                    apiService: widget.apiService,
                    appController: widget.appController,
                    eventBus: widget.eventBus,
                    playerControllerFactory: widget.playerControllerFactory,
                    enableNativeFullscreen: widget.enableNativeFullscreen,
                    onLoginRequested: widget.onLoginRequested,
                    onVideoTap: widget.onVideoTap,
                    activePlayerProxy: widget.moduleContext.playerController,
                  ),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildWeeklyView() {
    if (_loadingWeekly && _weeklyVideos.isEmpty) {
      return const OmniStateView.loading(title: '正在加载每周必看...');
    }
    if (_weeklyError != null && _weeklyVideos.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: _weeklyError!,
        actionLabel: '重试',
        onAction: () => _loadWeekly(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_weeklySeries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 6),
            child: Row(
              children: [
                const Text('选择期数：'),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  key: const Key('weekly_series_dropdown'),
                  value: _selectedWeeklyNumber,
                  items: [
                    for (final s in _weeklySeries)
                      DropdownMenuItem<int>(
                        value: s.number,
                        child: Text(
                          '第 ${s.number} 期 · ${s.subject.isNotEmpty ? s.subject : s.name}',
                        ),
                      ),
                  ],
                  onChanged: (val) {
                    if (val == null || val == _selectedWeeklyNumber) return;
                    setState(() => _selectedWeeklyNumber = val);
                    _loadWeekly(numberOverride: val);
                  },
                ),
              ],
            ),
          ),
        Expanded(
          child: OmniVideoGrid(
            items: _weeklyVideos,
            hasMore: false,
            isLoadingMore: false,
            onVideoTap: widget.onVideoTap,
          ),
        ),
      ],
    );
  }
}
