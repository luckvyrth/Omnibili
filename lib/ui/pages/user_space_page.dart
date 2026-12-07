import 'package:flutter/material.dart';

import '../../core/models/user_profile.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/state/feed_controller.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_window_chrome.dart';
import 'video_feed_page.dart';

/// Reusable UP creator space view supporting profile summary, follow toggle,
/// in-space video search, and paginated uploaded videos.
class UserSpaceView extends StatefulWidget {
  final BiliApiService apiService;
  final ValueChanged<OmniVideoItem> onVideoTap;
  final VoidCallback onLoginRequested;
  final OmniUserSearchItem? initialUser;
  final int mid;
  final String uname;

  const UserSpaceView({
    super.key,
    required this.apiService,
    required this.onVideoTap,
    required this.onLoginRequested,
    this.initialUser,
    this.mid = 0,
    this.uname = '',
  });

  @override
  State<UserSpaceView> createState() => _UserSpaceViewState();
}

class _UserSpaceViewState extends State<UserSpaceView> {
  late final FeedController _spaceController;
  final TextEditingController _searchController = TextEditingController();

  int _resolvedMid = 0;
  String _displayName = '';
  String _faceUrl = '';
  String _sign = '';
  int _fans = 0;
  int _videos = 0;
  int _level = 0;
  bool _isFollowing = false;
  bool _followBusy = false;
  bool _resolvingUser = false;
  String? _resolveError;
  String _searchKeyword = '';

  @override
  void initState() {
    super.initState();
    _spaceController = FeedController((cursor) {
      if (_resolvedMid <= 0) {
        return Future<ApiResult<List<OmniVideoItem>>>.value(
          const ApiSuccess(<OmniVideoItem>[]),
        );
      }
      return widget.apiService.fetchUserSpaceVideos(
        mid: _resolvedMid,
        page: int.tryParse(cursor ?? '') ?? 1,
        keyword: _searchKeyword,
      );
    });
    _initUser();
  }

  @override
  void didUpdateWidget(covariant UserSpaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialUser?.mid != widget.initialUser?.mid ||
        oldWidget.mid != widget.mid ||
        oldWidget.uname != widget.uname) {
      _searchKeyword = '';
      _searchController.clear();
      _initUser();
    }
  }

  Future<void> _initUser() async {
    final initUser = widget.initialUser;
    if (initUser != null) {
      _resolvedMid = initUser.mid;
      _displayName = initUser.uname;
      _faceUrl = initUser.faceUrl;
      _sign = initUser.usign;
      _fans = initUser.fans;
      _videos = initUser.videos;
      _level = initUser.level;
      _resolveError = null;
      _spaceController.refresh();
      _loadAuthorCard(_resolvedMid);
      return;
    }

    _resolvedMid = widget.mid;
    _displayName = widget.uname.isNotEmpty ? widget.uname : 'UP 主空间';
    _faceUrl = '';
    _sign = '';
    _fans = 0;
    _videos = 0;
    _level = 0;
    _resolveError = null;

    if (_resolvedMid > 0) {
      _spaceController.refresh();
      _loadAuthorCard(_resolvedMid);
      return;
    }

    final targetName = widget.uname.trim();
    if (targetName.isEmpty) {
      setState(() => _resolveError = '未指定 UP 主信息');
      return;
    }

    setState(() => _resolvingUser = true);
    final res = await widget.apiService.searchUsers(keyword: targetName);
    if (!mounted) return;

    if (res is ApiSuccess<List<OmniUserSearchItem>> && res.data.isNotEmpty) {
      final exact = res.data
          .where((u) => u.uname.toLowerCase() == targetName.toLowerCase())
          .firstOrNull;
      final picked = exact ?? res.data.first;
      setState(() {
        _resolvingUser = false;
        _resolvedMid = picked.mid;
        _displayName = picked.uname;
        _faceUrl = picked.faceUrl;
        _sign = picked.usign;
        _fans = picked.fans;
        _videos = picked.videos;
        _level = picked.level;
      });
      _spaceController.refresh();
      _loadAuthorCard(picked.mid);
    } else {
      setState(() {
        _resolvingUser = false;
        _resolveError = res is ApiFailure<List<OmniUserSearchItem>>
            ? res.message
            : '未找到用户 @$targetName';
      });
    }
  }

  Future<void> _loadAuthorCard(int mid) async {
    if (mid <= 0) return;
    final res = await widget.apiService.fetchAuthorCard(mid);
    if (!mounted) return;
    if (res is ApiSuccess<OmniAuthorCard>) {
      final card = res.data;
      setState(() {
        if (card.name.isNotEmpty) _displayName = card.name;
        if (card.faceUrl.isNotEmpty) _faceUrl = card.faceUrl;
        if (card.sign.isNotEmpty) _sign = card.sign;
        if (card.fans > 0) _fans = card.fans;
        if (card.archiveCount > 0) _videos = card.archiveCount;
        _isFollowing = card.isFollowing;
      });
    }
  }

  Future<void> _toggleFollow() async {
    if (_resolvedMid <= 0 || _followBusy) return;
    setState(() => _followBusy = true);
    final res = await widget.apiService.modifyRelation(
      fid: _resolvedMid,
      follow: !_isFollowing,
    );
    if (!mounted) return;
    setState(() {
      _followBusy = false;
      switch (res) {
        case ApiSuccess<bool>(:final data):
          if (data != _isFollowing) {
            _fans = (_fans + (data ? 1 : -1)).clamp(0, 1 << 30);
          }
          _isFollowing = data;
        case ApiFailure<bool>(:final message):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
      }
    });
  }

  void _submitSpaceSearch() {
    final q = _searchController.text.trim();
    if (q == _searchKeyword && _spaceController.items.isNotEmpty) return;
    setState(() => _searchKeyword = q);
    _spaceController.refresh();
  }

  void _clearSpaceSearch() {
    _searchController.clear();
    if (_searchKeyword.isEmpty) return;
    setState(() => _searchKeyword = '');
    _spaceController.refresh();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _spaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);

    if (_resolvingUser) {
      return const OmniStateView.loading(
        title: '正在前往 UP 主空间...',
        subtitle: '正在加载创作者信息与投稿作品',
      );
    }

    if (_resolveError != null && _resolvedMid <= 0) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '无法打开用户主页',
        subtitle: _resolveError!,
        actionLabel: '重试',
        onAction: _initUser,
      );
    }

    return Column(
      key: const Key('user_space_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: ShapeDecoration(
            color: theme.colorScheme.surface,
            shape: OmniThemeTokens.squircle(
              14,
              side: BorderSide(color: hairline),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 740;
              final profileRow = Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundImage: _faceUrl.isNotEmpty
                        ? NetworkImage(
                            _faceUrl,
                            headers: const <String, String>{
                              'Referer': 'https://www.bilibili.com/',
                              'User-Agent': 'Mozilla/5.0',
                            },
                          )
                        : null,
                    child: _faceUrl.isEmpty
                        ? BiliSvg(
                            'ui/person_me_line',
                            size: 24,
                            color: theme.colorScheme.onSurfaceVariant,
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_level > 0) ...[
                              const SizedBox(width: 8),
                              BiliLevelBadge(level: _level, height: 15),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${OmniVideoItem.formatCount(_fans)} 粉丝'
                          '${_videos > 0 ? " · $_videos 投稿" : ""}'
                          '${_sign.isNotEmpty ? " · $_sign" : ""}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final searchBox = Container(
                width: compact ? null : 240,
                height: 34,
                padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
                decoration: BoxDecoration(
                  color: OmniThemeTokens.softFillColor(context),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('space_search_field'),
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _submitSpaceSearch(),
                        onChanged: (_) => setState(() {}),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontSize: 12.5,
                        ),
                        decoration: const InputDecoration(
                          hintText: '搜索 TA 的投稿作品...',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 6),
                        ),
                      ),
                    ),
                    if (_searchController.text.isNotEmpty ||
                        _searchKeyword.isNotEmpty)
                      IconButton(
                        key: const Key('space_search_clear'),
                        tooltip: '清空',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 24,
                          height: 24,
                        ),
                        icon: BiliSvg(
                          'ui/xmark_close_line',
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed: _clearSpaceSearch,
                      ),
                    IconButton(
                      key: const Key('space_search_submit'),
                      tooltip: '搜索空间作品',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      icon: BiliSvg(
                        'ui/magnifier_search_line',
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: _submitSpaceSearch,
                    ),
                  ],
                ),
              );

              final followBtn = SelectionContainer.disabled(
                child: FilledButton(
                  key: const Key('space_follow_button'),
                  onPressed: _followBusy ? null : _toggleFollow,
                  style: FilledButton.styleFrom(
                    backgroundColor: _isFollowing
                        ? OmniThemeTokens.softFillColor(context)
                        : theme.colorScheme.primary,
                    foregroundColor: _isFollowing
                        ? theme.colorScheme.onSurfaceVariant
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                  child: Text(_isFollowing ? '已关注' : '+ 关注'),
                ),
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    profileRow,
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: searchBox),
                        const SizedBox(width: 10),
                        followBtn,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: profileRow),
                  const SizedBox(width: 12),
                  searchBox,
                  const SizedBox(width: 10),
                  followBtn,
                ],
              );
            },
          ),
        ),
        Expanded(
          child: VideoFeedPage(
            title: '$_displayName 的投稿',
            controller: _spaceController,
            onVideoTap: widget.onVideoTap,
            onLoginRequested: widget.onLoginRequested,
            emptyTitle:
                _searchKeyword.isNotEmpty ? '未找到匹配的作品' : '暂无投稿视频',
            emptySubtitle: _searchKeyword.isNotEmpty
                ? '没有找到包含“$_searchKeyword”的投稿，换个关键词试试'
                : '该 UP 主暂未发布公开视频',
          ),
        ),
      ],
    );
  }
}

/// Standalone route wrapper for opening a UP creator's space from comments
/// or player author headers.
class UserSpacePage extends StatelessWidget {
  final BiliApiService apiService;
  final ValueChanged<OmniVideoItem> onVideoTap;
  final VoidCallback onLoginRequested;
  final OmniUserSearchItem? initialUser;
  final int mid;
  final String uname;
  final bool enableNativeWindowControls;

  const UserSpacePage({
    super.key,
    required this.apiService,
    required this.onVideoTap,
    required this.onLoginRequested,
    this.initialUser,
    this.mid = 0,
    this.uname = '',
    this.enableNativeWindowControls = true,
  });

  @override
  Widget build(BuildContext context) {
    final titleName = initialUser?.uname ?? (uname.isNotEmpty ? uname : 'UP 主空间');
    return SelectionArea(
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OmniWindowTitleBar(
              useGlass: true,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              borderRadius: BorderRadius.circular(20),
              boxShadow: OmniThemeTokens.sidebarShadow(
                Theme.of(context).brightness,
              ),
              enableNativeWindowControls: enableNativeWindowControls,
              leading: OmniBackButton(
                key: const Key('user_space_back'),
                size: 30,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              center: Text(
                'UP主空间 · $titleName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Expanded(
              child: UserSpaceView(
                apiService: apiService,
                onVideoTap: onVideoTap,
                onLoginRequested: onLoginRequested,
                initialUser: initialUser,
                mid: mid,
                uname: uname,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
