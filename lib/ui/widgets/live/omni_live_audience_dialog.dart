import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/content_ecosystem.dart';
import '../../../core/models/video_item.dart';
import '../../../core/network/bili_api_service.dart';
import '../../../core/network/bili_endpoints.dart';
import '../../theme/omni_theme.dart';
import '../bili_icons.dart';
import 'omni_live_room_widgets.dart';

/// Snapshot of live room stats displayed inside [OmniLiveRoomStatsDialog].
class OmniLiveRoomStatsSnapshot {
  final int realOnlineCount;
  final int popularity;
  final String watchedText;
  final OmniLiveRoomInfo? roomInfo;

  const OmniLiveRoomStatsSnapshot({
    required this.realOnlineCount,
    required this.popularity,
    required this.watchedText,
    required this.roomInfo,
  });
}

/// Editorial Data Sheet (Option A) modal for live room telemetry, ranked
/// high-energy audience list, guard list (大航海), and room info, with
/// in-place refresh, one-click copy, and click-to-UserSpace navigation.
class OmniLiveRoomStatsDialog extends StatefulWidget {
  final int roomId;
  final String title;
  final String uname;
  final BiliApiService apiService;
  final OmniLiveRoomStatsSnapshot initialSnapshot;
  final Future<OmniLiveRoomStatsSnapshot> Function() onRefreshStats;
  final void Function(int uid, String uname) onOpenUserSpace;
  final ValueChanged<String>? onFeedback;

  const OmniLiveRoomStatsDialog({
    super.key,
    required this.roomId,
    required this.title,
    required this.uname,
    required this.apiService,
    required this.initialSnapshot,
    required this.onRefreshStats,
    required this.onOpenUserSpace,
    this.onFeedback,
  });

  @override
  State<OmniLiveRoomStatsDialog> createState() =>
      _OmniLiveRoomStatsDialogState();
}

class _OmniLiveRoomStatsDialogState extends State<OmniLiveRoomStatsDialog> {
  static final RegExp _htmlTagExp = RegExp(r'<[^>]*>');
  static const Map<String, String> _liveImageHeaders = <String, String>{
    'Referer': BiliEndpoints.liveReferer,
    'User-Agent': BiliEndpoints.pcUserAgent,
  };

  late OmniLiveRoomStatsSnapshot _snapshot;
  int _tabIndex = 0; // 0: 高能观众, 1: 大航海, 2: 房间信息
  bool _refreshing = false;
  String _updatedLabel = '刚刚更新';

  final ScrollController _rankScrollController = ScrollController();
  final ScrollController _guardScrollController = ScrollController();

  List<OmniLiveAudienceMember> _onlineRank = const <OmniLiveAudienceMember>[];
  bool _loadingRank = false;
  bool _loadingMoreRank = false;
  bool _hasMoreRank = false;
  int _rankPage = 1;
  String? _rankError;

  List<OmniLiveAudienceMember> _guards = const <OmniLiveAudienceMember>[];
  int _guardTotal = 0;
  bool _guardsLoadedOnce = false;
  bool _loadingGuards = false;
  bool _loadingMoreGuards = false;
  bool _hasMoreGuards = false;
  int _guardPage = 1;
  String? _guardError;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.initialSnapshot;
    unawaited(_refreshAllInPlace(includeCurrentList: true));
  }

  @override
  void dispose() {
    _rankScrollController.dispose();
    _guardScrollController.dispose();
    super.dispose();
  }

  int get _anchorUid => _snapshot.roomInfo?.uid ?? 0;

  String get _anchorName {
    final infoName = _snapshot.roomInfo?.uname.trim() ?? '';
    return infoName.isNotEmpty ? infoName : widget.uname;
  }

  String get _roomTitle {
    final infoTitle = _snapshot.roomInfo?.title.trim() ?? '';
    return infoTitle.isNotEmpty ? infoTitle : widget.title;
  }

  String _formatUpdatedNow() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss 更新';
  }

  Future<void> _refreshAllInPlace({bool includeCurrentList = true}) async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      if (_anchorUid <= 0) {
        final next = await widget.onRefreshStats();
        if (!mounted) return;
        setState(() => _snapshot = next);
        if (includeCurrentList && _tabIndex == 0) {
          await _loadOnlineRank(reset: true);
        } else if (includeCurrentList && _tabIndex == 1) {
          await _loadGuards(reset: true);
        }
      } else {
        final futures = <Future<void>>[
          widget.onRefreshStats().then((next) {
            if (mounted) _snapshot = next;
          }),
          if (includeCurrentList && _tabIndex == 0)
            _loadOnlineRank(reset: true)
          else if (includeCurrentList && _tabIndex == 1)
            _loadGuards(reset: true),
        ];
        await Future.wait(futures);
      }
      if (mounted) {
        setState(() {
          _updatedLabel = _formatUpdatedNow();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _loadOnlineRank({required bool reset}) async {
    final ruid = _anchorUid;
    if (reset) {
      if (_loadingRank) return;
      setState(() {
        _loadingRank = true;
        _rankError = null;
        _rankPage = 1;
      });
    } else {
      if (_loadingMoreRank || !_hasMoreRank) return;
      setState(() => _loadingMoreRank = true);
    }

    final targetPage = reset ? 1 : _rankPage + 1;
    final res = await widget.apiService.fetchLiveOnlineRank(
      roomId: widget.roomId,
      ruid: ruid,
      page: targetPage,
    );
    if (!mounted) return;
    setState(() {
      _loadingRank = false;
      _loadingMoreRank = false;
      switch (res) {
        case ApiSuccess<OmniLiveOnlineRankPage>(:final data):
          if (data.onlineNum > 0) {
            _snapshot = OmniLiveRoomStatsSnapshot(
              realOnlineCount: data.onlineNum,
              popularity: _snapshot.popularity,
              watchedText: _snapshot.watchedText,
              roomInfo: _snapshot.roomInfo,
            );
          }
          _rankPage = targetPage;
          _hasMoreRank = data.hasMore;
          _onlineRank = reset
              ? data.items
              : <OmniLiveAudienceMember>[..._onlineRank, ...data.items];
        case ApiFailure<OmniLiveOnlineRankPage>(:final message):
          _rankError = message;
      }
    });
  }

  Future<void> _loadGuards({required bool reset}) async {
    final ruid = _anchorUid;
    if (reset) {
      if (_loadingGuards) return;
      setState(() {
        _loadingGuards = true;
        _guardError = null;
        _guardPage = 1;
      });
    } else {
      if (_loadingMoreGuards || !_hasMoreGuards) return;
      setState(() => _loadingMoreGuards = true);
    }

    final targetPage = reset ? 1 : _guardPage + 1;
    final res = await widget.apiService.fetchLiveGuardList(
      roomId: widget.roomId,
      ruid: ruid,
      page: targetPage,
    );
    if (!mounted) return;
    setState(() {
      _loadingGuards = false;
      _loadingMoreGuards = false;
      _guardsLoadedOnce = true;
      switch (res) {
        case ApiSuccess<OmniLiveGuardListPage>(:final data):
          _guardPage = targetPage;
          _guardTotal = data.totalCount;
          _hasMoreGuards = data.hasMore;
          _guards = reset
              ? data.items
              : <OmniLiveAudienceMember>[..._guards, ...data.items];
        case ApiFailure<OmniLiveGuardListPage>(:final message):
          _guardError = message;
      }
    });
  }

  void _selectTab(int index) {
    if (_tabIndex == index) return;
    setState(() => _tabIndex = index);
    if (index == 1 && !_guardsLoadedOnce && !_loadingGuards) {
      unawaited(_loadGuards(reset: true));
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    widget.onFeedback?.call('已复制$label');
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(480.0, math.max(280.0, size.width - 32));
    final dialogMaxHeight = math.min(620.0, math.max(300.0, size.height - 40));

    return Dialog(
      key: const Key('live_room_stats_dialog'),
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: dialogMaxHeight,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF14171F),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.11),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0xB0000000),
                blurRadius: 36,
                offset: Offset(0, 16),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              _buildMetricsBand(),
              _buildTabBar(),
              Expanded(child: _buildTabContent()),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final face = _snapshot.roomInfo?.faceUrl ?? '';
    final isLive = (_snapshot.roomInfo?.liveStatus ?? 1) == 1;
    final canOpenAnchor = _anchorUid > 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 13),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('live_stats_anchor_header'),
            borderRadius: BorderRadius.circular(8),
            onTap: canOpenAnchor
                ? () {
                    Navigator.of(context).pop();
                    widget.onOpenUserSpace(_anchorUid, _anchorName);
                  }
                : null,
            child: _buildAvatar(
              url: face,
              fallbackText: _anchorName.isNotEmpty ? _anchorName[0] : '播',
              size: 40,
              cacheSize: 96,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: canOpenAnchor
                  ? () {
                      Navigator.of(context).pop();
                      widget.onOpenUserSpace(_anchorUid, _anchorName);
                    }
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _roomTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                      height: 1.32,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isLive
                              ? OmniThemeTokens.iosGreen
                              : const Color(0xFF64748B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$_anchorName · ${isLive ? '正在直播中' : '未开播 / 轮播'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            key: const Key('live_stats_header_close_btn'),
            tooltip: '关闭',
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.05),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const BiliSvg(
              'ui/xmark_close_line',
              size: 14,
              color: Color(0xFF94A3B8),
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricsBand() {
    final online = _snapshot.realOnlineCount;
    final watchedRaw = _snapshot.watchedText.trim().isNotEmpty
        ? _snapshot.watchedText.trim()
        : (_snapshot.roomInfo?.watchedText ?? '').trim();
    final watchedDisplay = watchedRaw.isNotEmpty
        ? watchedRaw.replaceAll('人看过', '')
        : '--';
    final popularityDisplay = _snapshot.popularity > 0
        ? OmniVideoItem.formatCount(_snapshot.popularity)
        : '--';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _buildMetricCell(
                value: online > 0 ? OmniVideoItem.formatCount(online) : '获取中',
                label: '实时高能在线',
                hint: '含活跃弹幕观众',
                accent: true,
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: 0.07),
            ),
            Expanded(
              child: _buildMetricCell(
                value: watchedDisplay,
                label: '本场累计看过',
                hint: '场次总人次',
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: 0.07),
            ),
            Expanded(
              child: _buildMetricCell(
                value: popularityDisplay,
                label: '房间人气值',
                hint: 'B站已弱化参考',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCell({
    required String value,
    required String label,
    required String hint,
    bool accent = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: accent
                  ? const Color(0xFFFB7299)
                  : const Color(0xFFF8FAFC),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    final guardLabel = _guardsLoadedOnce && _guardTotal > 0
        ? '大航海 ($_guardTotal)'
        : '大航海';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          _buildUnderlineTab(
            key: const Key('live_stats_tab_audience'),
            label: '高能观众',
            selected: _tabIndex == 0,
            onTap: () => _selectTab(0),
          ),
          const SizedBox(width: 22),
          _buildUnderlineTab(
            key: const Key('live_stats_tab_guards'),
            label: guardLabel,
            selected: _tabIndex == 1,
            onTap: () => _selectTab(1),
          ),
          const SizedBox(width: 22),
          _buildUnderlineTab(
            key: const Key('live_stats_tab_info'),
            label: '房间信息',
            selected: _tabIndex == 2,
            onTap: () => _selectTab(2),
          ),
        ],
      ),
    );
  }

  Widget _buildUnderlineTab({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? const Color(0xFFFB7299) : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? const Color(0xFFF8FAFC)
                : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    return switch (_tabIndex) {
      0 => _buildMemberList(
          items: _onlineRank,
          loading: _loadingRank,
          loadingMore: _loadingMoreRank,
          hasMore: _hasMoreRank,
          error: _rankError,
          emptyText: '暂无高能观众榜单数据',
          scrollController: _rankScrollController,
          showScore: true,
          onRetry: () => _loadOnlineRank(reset: true),
          onLoadMore: () => _loadOnlineRank(reset: false),
          loadMoreKey: const Key('live_audience_load_more_btn'),
        ),
      1 => _buildMemberList(
          items: _guards,
          loading: _loadingGuards,
          loadingMore: _loadingMoreGuards,
          hasMore: _hasMoreGuards,
          error: _guardError,
          emptyText: '当前直播间暂无大航海成员',
          scrollController: _guardScrollController,
          showScore: false,
          onRetry: () => _loadGuards(reset: true),
          onLoadMore: () => _loadGuards(reset: false),
          loadMoreKey: const Key('live_guards_load_more_btn'),
        ),
      _ => _buildRoomInfoTab(),
    };
  }

  Widget _buildMemberList({
    required List<OmniLiveAudienceMember> items,
    required bool loading,
    required bool loadingMore,
    required bool hasMore,
    required String? error,
    required String emptyText,
    required ScrollController scrollController,
    required bool showScore,
    required VoidCallback onRetry,
    required VoidCallback onLoadMore,
    required Key loadMoreKey,
  }) {
    if (loading && items.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (error != null && items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE2E8F0),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
        ),
      );
    }

    final totalRows = items.length + (hasMore ? 1 : 0);
    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      itemCount: totalRows,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        thickness: 1,
        color: Colors.white.withValues(alpha: 0.05),
      ),
      itemBuilder: (context, index) {
        if (index >= items.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: TextButton(
                key: loadMoreKey,
                onPressed: loadingMore ? null : onLoadMore,
                child: Text(
                  loadingMore ? '加载中...' : '加载更多',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          );
        }

        final m = items[index];
        final displayRank = m.rank > 0 ? m.rank : index + 1;
        final rankColor = switch (displayRank) {
          1 => const Color(0xFFF59E0B),
          2 => const Color(0xFFCBD5E1),
          3 => const Color(0xFFD97706),
          _ => const Color(0xFF64748B),
        };
        final guardText = m.guardLabel;

        return RepaintBoundary(
          child: InkWell(
            key: Key('live_audience_item_${m.uid}'),
            borderRadius: BorderRadius.circular(8),
            onTap: m.uid > 0
                ? () {
                    Navigator.of(context).pop();
                    widget.onOpenUserSpace(m.uid, m.uname);
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '$displayRank',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: rankColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildAvatar(
                    url: m.faceUrl,
                    fallbackText: m.uname.isNotEmpty ? m.uname[0] : '友',
                    size: 32,
                    cacheSize: 80,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                m.uname.isNotEmpty ? m.uname : 'UID ${m.uid}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFF1F5F9),
                                ),
                              ),
                            ),
                            if (guardText.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                guardText,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFB7299),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (m.medalName.isNotEmpty && m.medalLevel > 0) ...[
                          const SizedBox(height: 3),
                          OmniLiveMedalBadge(
                            medalName: m.medalName,
                            level: m.medalLevel,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (showScore && m.score > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      '${OmniVideoItem.formatCount(m.score)} 贡献',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF94A3B8),
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  if (m.uid > 0) ...[
                    const SizedBox(width: 6),
                    const BiliSvg(
                      'ui/arrow_right_narrow_line',
                      size: 13,
                      color: Color(0xFF64748B),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRoomInfoTab() {
    final info = _snapshot.roomInfo;
    final area = (info?.areaName ?? '').trim();
    final isLive = (info?.liveStatus ?? 1) == 1;
    final rawDesc = (info?.description ?? '')
        .replaceAll(_htmlTagExp, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
      child: Column(
        children: [
          _buildInfoRow(
            label: '房间号',
            value: '${widget.roomId}',
            copyKey: const Key('live_stats_copy_room_id'),
            onCopy: () => _copyText('${widget.roomId}', '房间号 ${widget.roomId}'),
          ),
          if (_anchorUid > 0)
            _buildInfoRow(
              label: '主播 UID',
              value: '$_anchorUid',
              copyKey: const Key('live_stats_copy_uid'),
              onCopy: () => _copyText('$_anchorUid', '主播 UID $_anchorUid'),
            ),
          if (area.isNotEmpty)
            _buildInfoRow(label: '直播分区', value: area),
          _buildInfoRow(
            label: '直播状态',
            value: isLive ? '正在直播中' : '未开播 / 轮播',
          ),
          if (rawDesc.isNotEmpty)
            _buildInfoRow(
              label: '房间简介',
              value: rawDesc,
              isLast: true,
              muted: true,
            ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required String label,
    required String value,
    Key? copyKey,
    VoidCallback? onCopy,
    bool isLast = false,
    bool muted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
                bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: muted ? FontWeight.w400 : FontWeight.w500,
                color: muted
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFFE2E8F0),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (onCopy != null) ...[
            const SizedBox(width: 8),
            InkWell(
              key: copyKey,
              borderRadius: BorderRadius.circular(6),
              onTap: onCopy,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BiliSvg(
                      'ui/copy_line',
                      size: 12,
                      color: Color(0xFF94A3B8),
                    ),
                    SizedBox(width: 3),
                    Text(
                      '复制',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFooter() {
    final roomUrl = 'https://live.bilibili.com/${widget.roomId}';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 11, 18, 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          OutlinedButton.icon(
            key: const Key('live_stats_refresh_btn'),
            onPressed: _refreshing
                ? null
                : () => unawaited(_refreshAllInPlace(includeCurrentList: true)),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFE2E8F0),
              backgroundColor: Colors.white.withValues(alpha: 0.04),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const BiliSvg(
              'ui/arrow_refresh_line',
              size: 13,
              color: Color(0xFFFB7299),
            ),
            label: Text(
              _refreshing ? '刷新中' : '刷新数据',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _updatedLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          OutlinedButton.icon(
            key: const Key('live_stats_copy_url_btn'),
            onPressed: () => _copyText(roomUrl, '直播间链接'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFE2E8F0),
              backgroundColor: Colors.white.withValues(alpha: 0.04),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const BiliSvg(
              'ui/chain_link_line',
              size: 13,
              color: Color(0xFFE2E8F0),
            ),
            label: const Text(
              '复制链接',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('live_stats_close_btn'),
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFB7299),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              '关闭',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar({
    required String url,
    required String fallbackText,
    required double size,
    required int cacheSize,
  }) {
    if (url.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: cacheSize,
          headers: _liveImageHeaders,
          errorBuilder: (_, _, _) => _buildFallbackAvatar(fallbackText, size),
        ),
      );
    }
    return _buildFallbackAvatar(fallbackText, size);
  }

  Widget _buildFallbackAvatar(String fallbackText, double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFFB7299), Color(0xFF38BDF8)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        fallbackText,
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
