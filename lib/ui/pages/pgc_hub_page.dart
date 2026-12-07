import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../module_registry.dart';
import '../theme/omni_theme.dart';
import '../widgets/omni_segmented_bar.dart';
import '../widgets/omni_state_view.dart';
import 'pgc_detail_page.dart';

/// PGC / Bangumi hub with Index, Release Timeline, and My Follow tabs.
class PgcHubPage extends StatefulWidget {
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final VoidCallback onLoginRequested;
  final Future<bool> Function(OmniPlayerWindowLaunchPayload payload)?
      onOpenExternalPlayer;

  const PgcHubPage({
    super.key,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    required this.onLoginRequested,
    this.onOpenExternalPlayer,
  });

  @override
  State<PgcHubPage> createState() => _PgcHubPageState();
}

class _PgcHubPageState extends State<PgcHubPage> {
  static const List<({int type, String label})> _categories = [
    (type: 1, label: '番剧'),
    (type: 4, label: '国创'),
    (type: 2, label: '电影'),
    (type: 3, label: '纪录片'),
    (type: 5, label: '电视剧'),
  ];

  int _tabIndex = 0; // 0 = 索引, 1 = 时间表, 2 = 我的追番
  int _seasonType = 1;

  List<OmniPgcCardItem> _indexItems = const <OmniPgcCardItem>[];
  bool _loadingIndex = false;
  String? _indexError;

  List<OmniPgcTimelineDay> _timelineDays = const <OmniPgcTimelineDay>[];
  int _selectedDayIndex = 0;
  bool _loadingTimeline = false;
  String? _timelineError;

  List<OmniPgcCardItem> _followItems = const <OmniPgcCardItem>[];
  bool _loadingFollow = false;
  String? _followError;

  @override
  void initState() {
    super.initState();
    _loadIndex();
  }

  Future<void> _loadIndex() async {
    setState(() {
      _loadingIndex = true;
      _indexError = null;
    });
    final res = await widget.apiService.fetchPgcIndex(seasonType: _seasonType);
    if (!mounted) return;
    setState(() {
      _loadingIndex = false;
      switch (res) {
        case ApiSuccess<List<OmniPgcCardItem>>(:final data):
          _indexItems = data;
        case ApiFailure<List<OmniPgcCardItem>>(:final message):
          _indexError = message;
      }
    });
  }

  Future<void> _loadTimeline() async {
    setState(() {
      _loadingTimeline = true;
      _timelineError = null;
    });
    final res = await widget.apiService.fetchPgcTimeline(
      types: _seasonType == 4 ? 4 : 1,
    );
    if (!mounted) return;
    setState(() {
      _loadingTimeline = false;
      switch (res) {
        case ApiSuccess<List<OmniPgcTimelineDay>>(:final data):
          _timelineDays = data;
          final todayIdx = data.indexWhere((d) => d.isToday);
          _selectedDayIndex = todayIdx >= 0 ? todayIdx : 0;
        case ApiFailure<List<OmniPgcTimelineDay>>(:final message):
          _timelineError = message;
      }
    });
  }

  Future<void> _loadFollow() async {
    final mid = widget.appController.currentUser.mid;
    if (mid <= 0) {
      setState(() {
        _followItems = const <OmniPgcCardItem>[];
        _followError = '请先登录后查看追番列表';
      });
      return;
    }
    setState(() {
      _loadingFollow = true;
      _followError = null;
    });
    final res = await widget.apiService.fetchMyFollowPgc(mid: mid);
    if (!mounted) return;
    setState(() {
      _loadingFollow = false;
      switch (res) {
        case ApiSuccess<List<OmniPgcCardItem>>(:final data):
          _followItems = data;
        case ApiFailure<List<OmniPgcCardItem>>(:final message):
          _followError = message;
      }
    });
  }

  Future<void> _openSeason(int seasonId, {int? epId, String? title}) async {
    final followChanged = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PgcDetailPage(
          seasonId: seasonId,
          initialEpId: epId,
          fallbackTitle: title,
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
    if (mounted && followChanged == true && (_tabIndex == 2 || _followItems.isNotEmpty)) {
      unawaited(_loadFollow());
    }
  }

  void _selectTab(int idx) {
    setState(() => _tabIndex = idx);
    if (idx == 0 && _indexItems.isEmpty && !_loadingIndex) _loadIndex();
    if (idx == 1 && _timelineDays.isEmpty && !_loadingTimeline) _loadTimeline();
    if (idx == 2 && _followItems.isEmpty && !_loadingFollow) _loadFollow();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OmniSegmentedBar<int>(
                items: const <OmniSegmentedItem<int>>[
                  OmniSegmentedItem<int>(
                    key: Key('pgc_tab_index'),
                    value: 0,
                    label: '索引推荐',
                  ),
                  OmniSegmentedItem<int>(
                    key: Key('pgc_tab_timeline'),
                    value: 1,
                    label: '新番时间表',
                  ),
                  OmniSegmentedItem<int>(
                    key: Key('pgc_tab_follow'),
                    value: 2,
                    label: '我的追番',
                  ),
                ],
                selectedValue: _tabIndex,
                onChanged: _selectTab,
              ),
              if (_tabIndex == 0)
                OmniSegmentedBar<int>(
                  compact: true,
                  items: <OmniSegmentedItem<int>>[
                    for (final c in _categories)
                      OmniSegmentedItem<int>(value: c.type, label: c.label),
                  ],
                  selectedValue: _seasonType,
                  onChanged: (type) {
                    if (_seasonType == type) return;
                    setState(() => _seasonType = type);
                    _loadIndex();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (_tabIndex) {
            0 => _buildCardGrid(
                items: _indexItems,
                loading: _loadingIndex,
                error: _indexError,
                onRetry: _loadIndex,
              ),
            1 => _buildTimelineView(theme),
            _ => widget.appController.currentUser.mid <= 0
                ? OmniStateView(
                    biliSvgName: 'ui/brandtv_normal_line',
                    title: '请先登录',
                    subtitle: '登录后可同步查看个人追番与观看进度',
                    actionLabel: '扫码登录',
                    onAction: widget.onLoginRequested,
                  )
                : _buildCardGrid(
                    items: _followItems,
                    loading: _loadingFollow,
                    error: _followError,
                    onRetry: _loadFollow,
                  ),
          },
        ),
      ],
    );
  }

  Widget _buildCardGrid({
    required List<OmniPgcCardItem> items,
    required bool loading,
    required String? error,
    required VoidCallback onRetry,
  }) {
    if (loading && items.isEmpty) {
      return const OmniStateView.loading(title: '正在加载番剧列表...');
    }
    if (error != null && items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: error,
        actionLabel: '重试',
        onAction: onRetry,
      );
    }
    if (items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_normal_line',
        title: '暂无内容',
        subtitle: '当前分类暂无番剧数据',
        actionLabel: '刷新',
        onAction: onRetry,
      );
    }
    final theme = Theme.of(context);
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 190,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 0.62,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
            border: Border.all(color: OmniThemeTokens.hairlineColor(context)),
            boxShadow: OmniThemeTokens.cardShadow(theme.brightness),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: Key('pgc_card_${item.seasonId}'),
              borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
              onTap: () => _openSeason(item.seasonId, title: item.title),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              OmniThemeTokens.mediaRadius,
                            ),
                      child: Container(
                        color: OmniThemeTokens.softFillColor(context),
                        child: item.coverUrl.isNotEmpty
                            ? Image.network(
                                item.coverUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 360,
                                headers: const <String, String>{
                                  'Referer': 'https://www.bilibili.com/',
                                  'User-Agent': BiliEndpoints.pcUserAgent,
                                },
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    if (item.badge.isNotEmpty)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            item.badge,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    if (item.score.isNotEmpty)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            item.score,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFFFB027),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (item.indexShow.isNotEmpty || item.progress.isNotEmpty)
                Text(
                  item.progress.isNotEmpty ? item.progress : item.indexShow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimelineView(ThemeData theme) {
    if (_loadingTimeline && _timelineDays.isEmpty) {
      return const OmniStateView.loading(title: '正在加载新番时间表...');
    }
    if (_timelineError != null && _timelineDays.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: _timelineError!,
        actionLabel: '重试',
        onAction: _loadTimeline,
      );
    }
    if (_timelineDays.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/brandtv_normal_line',
        title: '暂无时间表数据',
        subtitle: '近期暂无更新排期',
      );
    }

    final safeIdx = _selectedDayIndex.clamp(0, _timelineDays.length - 1);
    final selectedDay = _timelineDays[safeIdx];
    const weekdays = ['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
          child: OmniSegmentedBar<int>(
            compact: true,
            items: <OmniSegmentedItem<int>>[
              for (var i = 0; i < _timelineDays.length; i++)
                OmniSegmentedItem<int>(
                  value: i,
                  label:
                      '${_timelineDays[i].isToday ? '今天 ' : ''}'
                      '${_timelineDays[i].date} '
                      '${(_timelineDays[i].dayOfWeek >= 1 && _timelineDays[i].dayOfWeek <= 7) ? weekdays[_timelineDays[i].dayOfWeek] : ''}',
                ),
            ],
            selectedValue: safeIdx,
            onChanged: (i) => setState(() => _selectedDayIndex = i),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            itemCount: selectedDay.episodes.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final ep = selectedDay.episodes[index];
              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                tileColor: OmniThemeTokens.softFillColor(context),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: ep.coverUrl.isNotEmpty
                        ? Image.network(
                            ep.coverUrl,
                            fit: BoxFit.cover,
                            cacheWidth: 120,
                            headers: const <String, String>{
                              'Referer': 'https://www.bilibili.com/',
                              'User-Agent': BiliEndpoints.pcUserAgent,
                            },
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                title: Text(
                  ep.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('${ep.pubTime} · ${ep.pubIndex}'),
                onTap: () => _openSeason(
                  ep.seasonId,
                  epId: ep.epId > 0 ? ep.epId : null,
                  title: ep.title,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
