import 'package:flutter/material.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/state/app_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_page_transitions.dart';
import '../widgets/omni_segmented_bar.dart';
import '../widgets/omni_state_view.dart';
import 'live_room_page.dart';

/// Live streaming hub with Following Live and Area/Recommend tabs.
class LiveHubPage extends StatefulWidget {
  final BiliApiService apiService;
  final AppController appController;
  final OmniEventBus eventBus;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final VoidCallback onLoginRequested;
  final ValueChanged<OmniVideoItem>? onVideoTap;
  final OmniPlayerController? activePlayerProxy;

  const LiveHubPage({
    super.key,
    required this.apiService,
    required this.appController,
    required this.eventBus,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    required this.onLoginRequested,
    this.onVideoTap,
    this.activePlayerProxy,
  });

  @override
  State<LiveHubPage> createState() => _LiveHubPageState();
}

class _LiveHubPageState extends State<LiveHubPage> {
  int _tabIndex = 0; // 0 = 推荐与分区, 1 = 关注开播
  int _selectedAreaId = 0;

  List<OmniLiveArea> _areas = const <OmniLiveArea>[];
  List<OmniLiveRoomCard> _recommendRooms = const <OmniLiveRoomCard>[];
  bool _loadingRecommend = false;
  String? _recommendError;

  List<OmniLiveRoomCard> _followRooms = const <OmniLiveRoomCard>[];
  bool _loadingFollow = false;
  String? _followError;

  @override
  void initState() {
    super.initState();
    _loadAreasAndRecommend();
  }

  Future<void> _loadAreasAndRecommend() async {
    setState(() {
      _loadingRecommend = true;
      _recommendError = null;
    });
    final results = await Future.wait<Object>(<Future<Object>>[
      widget.apiService.fetchLiveAreas(),
      widget.apiService.fetchRecommendLiveRooms(parentAreaId: _selectedAreaId),
    ]);
    final areaRes = results[0] as ApiResult<List<OmniLiveArea>>;
    final roomRes = results[1] as ApiResult<List<OmniLiveRoomCard>>;
    if (!mounted) return;
    setState(() {
      _loadingRecommend = false;
      if (areaRes is ApiSuccess<List<OmniLiveArea>>) {
        _areas = areaRes.data;
      }
      switch (roomRes) {
        case ApiSuccess<List<OmniLiveRoomCard>>(:final data):
          _recommendRooms = data;
        case ApiFailure<List<OmniLiveRoomCard>>(:final message):
          _recommendError = message;
      }
    });
  }

  Future<void> _loadFollowRooms() async {
    if (!widget.appController.isLoggedIn) {
      setState(() {
        _followRooms = const <OmniLiveRoomCard>[];
        _followError = '请先登录后查看关注主播开播状态';
      });
      return;
    }
    setState(() {
      _loadingFollow = true;
      _followError = null;
    });
    final res = await widget.apiService.fetchFollowingLiveRooms();
    if (!mounted) return;
    setState(() {
      _loadingFollow = false;
      switch (res) {
        case ApiSuccess<List<OmniLiveRoomCard>>(:final data):
          _followRooms = data;
        case ApiFailure<List<OmniLiveRoomCard>>(:final message):
          _followError = message;
      }
    });
  }

  void _openRoom(OmniLiveRoomCard room) {
    Navigator.of(context).push(
      buildOmniVideoPageRoute<void>(
        style: widget.appController.videoTransitionStyle,
        durationMs: widget.appController.videoTransitionDurationMs,
        builder: (_) => LiveRoomPage(
          roomId: room.roomId,
          fallbackTitle: room.title,
          fallbackUname: room.uname,
          apiService: widget.apiService,
          appController: widget.appController,
          eventBus: widget.eventBus,
          playerController: widget.playerControllerFactory?.call(widget.eventBus),
          enableNativeFullscreen: widget.enableNativeFullscreen,
          onVideoTap: widget.onVideoTap,
          onLoginRequested: widget.onLoginRequested,
          activePlayerProxy: widget.activePlayerProxy,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                OmniSegmentedBar<int>(
                  items: const <OmniSegmentedItem<int>>[
                    OmniSegmentedItem<int>(
                      key: Key('live_tab_recommend'),
                      value: 0,
                      label: '推荐与分区',
                    ),
                    OmniSegmentedItem<int>(
                      key: Key('live_tab_follow'),
                      value: 1,
                      label: '关注开播',
                    ),
                  ],
                  selectedValue: _tabIndex,
                  onChanged: (idx) {
                    setState(() => _tabIndex = idx);
                    if (idx == 1 && _followRooms.isEmpty && !_loadingFollow) {
                      _loadFollowRooms();
                    }
                  },
                ),
                if (_tabIndex == 0 && _areas.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  OmniSegmentedBar<int>(
                    compact: true,
                    items: <OmniSegmentedItem<int>>[
                      const OmniSegmentedItem<int>(value: 0, label: '全部'),
                      for (final area in _areas.take(8))
                        OmniSegmentedItem<int>(
                          value: area.id,
                          label: area.name,
                        ),
                    ],
                    selectedValue: _selectedAreaId,
                    onChanged: (areaId) {
                      if (_selectedAreaId == areaId) return;
                      setState(() => _selectedAreaId = areaId);
                      _loadAreasAndRecommend();
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: _tabIndex == 0
              ? _buildRoomGrid(
                  rooms: _recommendRooms,
                  loading: _loadingRecommend,
                  error: _recommendError,
                  onRetry: _loadAreasAndRecommend,
                )
              : (!widget.appController.isLoggedIn
                  ? OmniStateView(
                      biliSvgName: 'ui/bell_live_line',
                      title: '请先登录',
                      subtitle: '登录后可查看关注的主播开播动态',
                      actionLabel: '扫码登录',
                      onAction: widget.onLoginRequested,
                    )
                  : _buildRoomGrid(
                      rooms: _followRooms,
                      loading: _loadingFollow,
                      error: _followError,
                      onRetry: _loadFollowRooms,
                    )),
        ),
      ],
    );
  }

  Widget _buildRoomGrid({
    required List<OmniLiveRoomCard> rooms,
    required bool loading,
    required String? error,
    required VoidCallback onRetry,
  }) {
    if (loading && rooms.isEmpty) {
      return const OmniStateView.loading(title: '正在加载直播间...');
    }
    if (error != null && rooms.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: error,
        actionLabel: '重试',
        onAction: onRetry,
      );
    }
    if (rooms.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/bell_live_line',
        title: '暂无开播直播间',
        subtitle: '稍后再来看看吧',
        actionLabel: '刷新',
        onAction: onRetry,
      );
    }
    final theme = Theme.of(context);
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 310,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.18,
      ),
      itemCount: rooms.length,
      itemBuilder: (context, index) {
        final room = rooms[index];
        final statText = room.watchedText.isNotEmpty
            ? room.watchedText
            : (room.online > 0
                ? '${OmniVideoItem.formatCount(room.online)} 人气'
                : '');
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
              key: Key('live_card_${room.roomId}'),
              borderRadius: BorderRadius.circular(OmniThemeTokens.cardRadius),
              onTap: () => _openRoom(room),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              OmniThemeTokens.mediaRadius,
                            ),
                      child: Container(
                        color: OmniThemeTokens.softFillColor(context),
                        child: room.coverUrl.isNotEmpty
                            ? Image.network(
                                room.coverUrl,
                                fit: BoxFit.cover,
                                headers: const <String, String>{
                                  'Referer': BiliEndpoints.liveReferer,
                                  'User-Agent': BiliEndpoints.pcUserAgent,
                                },
                                errorBuilder: (_, _, _) => Center(
                                  child: BiliSvg(
                                    'ui/bell_live_line',
                                    size: 26,
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                              )
                            : Center(
                                child: BiliSvg(
                                  'ui/bell_live_line',
                                  size: 26,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BiliSvg(
                              'ui/bell_live_line',
                              size: 11,
                              color: Colors.white,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (statText.isNotEmpty)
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
                            statText,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                room.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${room.uname}${room.areaName.isNotEmpty ? ' · ${room.areaName}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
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
}
