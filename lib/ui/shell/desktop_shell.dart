import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/desktop/deep_link_parser.dart';
import '../../core/desktop/player_window_ipc.dart';
import '../../core/desktop/player_window_slot_manager.dart';
import '../../core/desktop/window_tray_coordinator.dart';
import '../../core/filter/content_filter_engine.dart';
import '../../core/models/content_ecosystem.dart';
import '../../core/models/social_message.dart';
import '../../core/models/user_profile.dart';
import '../../core/models/video_detail.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/offline/offline_cache_manager.dart';
import '../../core/player/media_kit_player_controller.dart';
import '../../core/player/omni_audio_hub_controller.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/player/omni_videoshot_cache.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/state/app_controller.dart';
import '../../core/state/feed_controller.dart';
import '../../module_registry.dart';
import '../pages/audio_listen_page.dart';
import '../pages/discovery_hub_page.dart';
import '../pages/message_center_page.dart';
import '../pages/player_page.dart';
import '../pages/plugin_center_page.dart';
import '../pages/qr_login_dialog.dart';
import '../pages/rich_dynamics_page.dart';
import '../pages/settings_page.dart';
import '../pages/swipe_feed_page.dart';
import '../pages/user_space_page.dart';
import '../pages/video_feed_page.dart';
import '../theme/omni_glass_theme.dart';
import '../theme/omni_theme.dart';
import '../widgets/omni_update_dialog.dart';
import '../widgets/audio/omni_audio_mini_bar.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_card_action_scope.dart';
import '../widgets/glass/omni_glass.dart';
import '../widgets/mine/omni_fav_folder_dialog.dart';
import '../widgets/mine/omni_offline_library_view.dart';
import '../widgets/omni_page_transitions.dart';
import '../widgets/omni_segmented_bar.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_video_grid.dart';
import '../widgets/omni_window_chrome.dart';
import '../widgets/search/omni_search_panel.dart';
import '../widgets/search/omni_search_popover.dart';
import 'desktop_shell_widgets.dart';

enum _NavSection {
  recommend(
    'recommend',
    '推荐',
    'ui/house_home_line',
    'ui/house_home_line',
  ),
  dynamics(
    'dynamics',
    '关注',
    'ui/windmill_moments_fill',
    'ui/windmill_moments_fill',
  ),
  swipe(
    'swipe',
    '刷视频',
    'ui/video_circle_line',
    'ui/video_circle_line',
  ),
  listen(
    'listen',
    '听视频',
    'ui/headset_audio_line',
    'ui/headset_audio_line',
  ),
  plugins(
    'plugins',
    '插件',
    'ui/funnel_filter_line',
    'ui/funnel_filter_line',
  ),
  mine('mine', '我的', 'ui/brandtv_normal_line', 'ui/brandtv_normal_line'),
  settings('settings', '设置', 'ui/nut_setting_line', 'ui/nut_setting_line');

  const _NavSection(this.id, this.label, this.svgName, this.selectedSvgName);

  final String id;
  final String label;
  final String svgName;
  final String selectedSvgName;

  static _NavSection? fromId(String id) {
    for (final s in values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// Official Bilibili-aligned frameless desktop shell with slim left icon rail,
/// top tabbed navigation bar (`推荐` / `关注` / `我的` -> 历史/收藏/稍后再看),
/// integrated search (videos & UP users), and UP space browsing.
class DesktopShell extends StatefulWidget {
  final AppController appController;
  final BiliApiService apiService;
  final OmniEventBus eventBus;
  final OmniModuleContext moduleContext;
  final ModuleRegistry registry;
  final OmniPlayerController Function(OmniEventBus eventBus)?
      playerControllerFactory;
  final bool enableNativeFullscreen;
  final List<String> initialLinkArgs;
  final OfflineCacheManager? offlineCacheManager;
  final PlayerWindowSlotManager? playerWindowManager;
  final WindowTrayCoordinator? trayCoordinator;
  final bool? enableStartupUpdateCheck;
  final Duration startupUpdateDelay;

  const DesktopShell({
    super.key,
    required this.appController,
    required this.apiService,
    required this.eventBus,
    required this.moduleContext,
    required this.registry,
    this.playerControllerFactory,
    this.enableNativeFullscreen = true,
    this.initialLinkArgs = const <String>[],
    this.offlineCacheManager,
    this.playerWindowManager,
    this.trayCoordinator,
    this.enableStartupUpdateCheck,
    this.startupUpdateDelay = const Duration(seconds: 4),
  });

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  static final RegExp _bvidRegExp = RegExp(r'^BV[0-9A-Za-z]{10}$');

  _NavSection _selectedSection = _NavSection.dynamics;
  int _mineTabIndex = 0; // 0 = 历史记录, 1 = 我的收藏, 2 = 稍后再看
  bool _isSearchActive = false;
  int _searchTabIndex = 0; // 0 = 视频, 1 = 用户

  late final FeedController _dynamicsController;
  late final FeedController _recommendController;
  late final FeedController _watchLaterController;
  late final FeedController _historyController;
  late final FeedController _favController;
  late final FeedController _searchController;

  final TextEditingController _searchInputController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final LayerLink _searchBarLayerLink = LayerLink();
  bool _showSearchPopover = false;
  List<OmniHotSearchWord> _hotSearchWords = const <OmniHotSearchWord>[];
  bool _loadingHotWords = false;
  OmniSearchOrder _searchOrder = OmniSearchOrder.totalrank;
  OmniSearchDuration _searchDuration = OmniSearchDuration.all;
  String _activeSearchKeyword = '';
  final TextEditingController _historySearchController =
      TextEditingController();
  String _historySearchKeyword = '';

  List<OmniUserSearchItem> _userSearchItems = const <OmniUserSearchItem>[];
  bool _isLoadingUsers = false;
  String? _userSearchError;
  int _userSearchPage = 1;
  bool _userSearchHasMore = false;
  final Set<int> _followedMids = <int>{};
  final Set<int> _followBusyMids = <int>{};

  OmniUserSearchItem? _activeSpaceUser;

  List<OmniFavFolder> _favFolders = const <OmniFavFolder>[];
  int? _selectedFavMediaId;
  bool _isLoadingFavFolders = false;
  String? _favFolderError;
  bool _favRequiresLogin = false;
  bool _wasLoggedIn = false;
  bool _historyPaused = false;
  late final OfflineCacheManager _offlineCacheManager;
  late final bool _ownsOfflineManager;
  late final OmniAudioHubController _audioHub;
  late final ContentFilterEngine _contentFilter;
  int _unreadTotal = 0;
  Timer? _startupUpdateTimer;
  bool _startupUpdateChecked = false;
  final OmniVideoShotCache _videoShotCache = OmniVideoShotCache(maxEntries: 64);
  StreamSubscription<VideoState>? _proxyStateSub;
  TrayPlaybackStatus? _lastTrayStatus;

  @override
  void initState() {
    super.initState();

    _dynamicsController = FeedController(
      (cursor) => widget.apiService.fetchDynamics(offset: cursor),
    );
    _recommendController = FeedController(
      (cursor) => widget.apiService.fetchRecommend(
        freshIdx: int.tryParse(cursor ?? '') ?? 1,
      ),
    );
    _watchLaterController = FeedController(
      (cursor) => widget.apiService.fetchWatchLater(
        page: int.tryParse(cursor ?? '') ?? 1,
      ),
    );
    _historyController = FeedController((cursor) {
      var max = 0;
      var viewAt = 0;
      if (cursor != null && cursor.contains(':')) {
        final parts = cursor.split(':');
        max = int.tryParse(parts[0]) ?? 0;
        viewAt = int.tryParse(parts[1]) ?? 0;
      }
      return widget.apiService.fetchHistory(max: max, viewAt: viewAt);
    });
    _favController = FeedController((cursor) {
      final mediaId = _selectedFavMediaId;
      if (mediaId == null) {
        return Future<ApiResult<List<OmniVideoItem>>>.value(
          const ApiSuccess(<OmniVideoItem>[]),
        );
      }
      return widget.apiService.fetchFavResources(
        mediaId: mediaId,
        page: int.tryParse(cursor ?? '') ?? 1,
      );
    });
    _searchController = FeedController((cursor) {
      return widget.apiService.searchVideosFiltered(
        keyword: _activeSearchKeyword,
        page: int.tryParse(cursor ?? '') ?? 1,
        order: _searchOrder,
        duration: _searchDuration,
      );
    });
    _searchFocusNode.addListener(_onSearchFocusChanged);

    _wasLoggedIn = widget.appController.isLoggedIn;
    _ownsOfflineManager = widget.offlineCacheManager == null;
    _offlineCacheManager = widget.offlineCacheManager ??
        OfflineCacheManager(
          storage: widget.appController.storage,
          apiService: widget.apiService,
        );
    unawaited(_offlineCacheManager.init());
    _audioHub = OmniAudioHubController(
      apiService: widget.apiService,
      appController: widget.appController,
      eventBus: widget.eventBus,
      playerControllerFactory: widget.playerControllerFactory,
      enableSmtc: widget.enableNativeFullscreen,
    );
    if (widget.trayCoordinator != null) {
      _audioHub.addListener(_syncTrayPlaybackStatus);
      _proxyStateSub = widget.moduleContext.playerController.videoStateStream
          .listen((_) => _syncTrayPlaybackStatus());
      widget.trayCoordinator!.bindMediaControls(
        onTogglePlayPause: () async {
          final proxy = widget.moduleContext.playerController;
          if (proxy is ProxyOmniPlayerController && proxy.hasDelegate) {
            await proxy.togglePlayPause();
            return;
          }
          if (_audioHub.hasTrack) {
            await _audioHub.togglePlayPause();
          }
        },
        onToggleMute: () async {
          final proxy = widget.moduleContext.playerController;
          if (proxy is ProxyOmniPlayerController && proxy.hasDelegate) {
            await proxy.toggleMute();
            return;
          }
          if (_audioHub.hasTrack) {
            await _audioHub.toggleMute();
          }
        },
        onPlayNext: () async {
          if (_audioHub.hasTrack) {
            await _audioHub.next();
          }
        },
      );
      _syncTrayPlaybackStatus();
    }
    HardwareKeyboard.instance.addHandler(_handleGlobalMediaKey);
    _contentFilter = ContentFilterEngine(storage: widget.appController.storage);
    unawaited(_initContentFilter());
    if (_wasLoggedIn) {
      unawaited(_refreshUnreadSummary());
    }
    widget.appController.addListener(_onAppStateChanged);
    _ensureValidSelectedSection();
    _loadCurrentSection();
    if (widget.initialLinkArgs.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleInitialDeepLink();
      });
    }
    final shouldCheckUpdate =
        (widget.enableStartupUpdateCheck ?? widget.enableNativeFullscreen) &&
            widget.appController.autoCheckUpdates;
    if (shouldCheckUpdate) {
      _startupUpdateTimer = Timer(
        widget.startupUpdateDelay,
        () => unawaited(_checkStartupUpdate()),
      );
    }
  }

  Future<void> _initContentFilter() async {
    await _contentFilter.init();
    if (!mounted) return;
    final allowBackgroundNet =
        widget.enableStartupUpdateCheck ?? widget.enableNativeFullscreen;
    if (allowBackgroundNet) {
      unawaited(_contentFilter.refreshDueSubscriptions());
    }
  }

  Future<void> _checkStartupUpdate() async {
    if (_startupUpdateChecked ||
        !mounted ||
        !widget.appController.autoCheckUpdates) {
      return;
    }
    _startupUpdateChecked = true;
    try {
      final info = await widget.apiService.checkLatestUpdate();
      if (!mounted || info == null || !info.hasUpdate) return;
      if (info.latestVersion == widget.appController.dismissedUpdateVersion) {
        return;
      }
      await showOmniUpdateDialog(
        context,
        info: info,
        appController: widget.appController,
        allowDismissVersion: true,
      );
    } catch (_) {
      // Silent startup check should never disrupt desktop usage when offline.
    }
  }

  void _handleInitialDeepLink() {
    final link = OmniDeepLink.parseArgs(widget.initialLinkArgs);
    switch (link) {
      case OmniVideoDeepLink(:final bvid):
        _handleVideoTap(
          OmniVideoItem(
            bvid: bvid,
            aid: 0,
            cid: 0,
            title: bvid,
            coverUrl: '',
            authorName: '',
            durationSeconds: 0,
          ),
        );
      case OmniSpaceDeepLink(:final mid):
        _openUserSpace(
          OmniUserSearchItem(
            mid: mid,
            uname: 'UID $mid',
            faceUrl: '',
            usign: '',
            fans: 0,
            videos: 0,
          ),
        );
      case null:
        break;
    }
  }

  List<_NavSection> _visibleMainSections() {
    final ids = widget.appController.visibleSidebarIds;
    final list = <_NavSection>[];
    for (final id in ids) {
      final sec = _NavSection.fromId(id);
      if (sec != null && sec != _NavSection.settings) {
        list.add(sec);
      }
    }
    if (list.isEmpty) {
      list.add(_NavSection.dynamics);
    }
    return list;
  }

  void _ensureValidSelectedSection() {
    if (_selectedSection == _NavSection.settings) {
      return;
    }
    final visible = _visibleMainSections();
    if (!visible.contains(_selectedSection)) {
      _selectedSection = visible.contains(_NavSection.dynamics)
          ? _NavSection.dynamics
          : visible.first;
    }
  }

  void _onAppStateChanged() {
    final nowLoggedIn = widget.appController.isLoggedIn;
    if (_wasLoggedIn && !nowLoggedIn) {
      _dynamicsController.reset();
      _watchLaterController.reset();
      _historyController.reset();
      _historySearchController.clear();
      _historySearchKeyword = '';
      _favFolders = const <OmniFavFolder>[];
      _selectedFavMediaId = null;
      _favController.reset();
    }
    _wasLoggedIn = nowLoggedIn;

    if (_selectedSection != _NavSection.settings) {
      final visible = _visibleMainSections();
      if (!visible.contains(_selectedSection)) {
        setState(() {
          _selectedSection = visible.first;
        });
        _loadCurrentSection();
      }
    }
  }

  void _clearSearchState() {
    _isSearchActive = false;
    _searchTabIndex = 0;
    _activeSearchKeyword = '';
    _searchInputController.clear();
    _searchController.reset();
    _userSearchItems = const <OmniUserSearchItem>[];
    _userSearchError = null;
    _isLoadingUsers = false;
    _userSearchPage = 1;
    _userSearchHasMore = false;
    _activeSpaceUser = null;
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  void _selectSection(_NavSection next) {
    final wasSearching = _isSearchActive || _activeSpaceUser != null;
    if (_selectedSection == next && !wasSearching) return;
    if (next == _NavSection.swipe) {
      unawaited(_audioHub.pause());
    }

    setState(() {
      _selectedSection = next;
      if (wasSearching) {
        _clearSearchState();
      }
    });

    if (!wasSearching || next != _selectedSection) {
      _loadCurrentSection();
    }
  }

  void _selectMineTab(int index) {
    if (_mineTabIndex == index) return;
    setState(() => _mineTabIndex = index);
    _loadCurrentMineTab();
  }

  void _loadCurrentMineTab() {
    switch (_mineTabIndex) {
      case 0:
        _historyController.ensureLoaded();
        unawaited(_syncHistoryPaused());
      case 1:
        if (_favFolders.isEmpty && !_isLoadingFavFolders) {
          _loadFavFolders();
        }
      case 2:
        _watchLaterController.ensureLoaded();
    }
  }

  Future<void> _syncHistoryPaused() async {
    final res = await widget.apiService.fetchHistoryPaused();
    if (mounted && res is ApiSuccess<bool>) {
      setState(() => _historyPaused = res.data);
    }
  }

  Future<void> _toggleHistoryPaused() async {
    final target = !_historyPaused;
    final res = await widget.apiService.setHistoryPaused(target);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess<bool>(:final data):
        setState(() => _historyPaused = data);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data ? '已暂停记录观看历史' : '已恢复记录观看历史')),
        );
      case ApiFailure<bool>(:final message):
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空历史记录'),
        content: const Text('确定要清空所有观看历史吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('mine_clear_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final res = await widget.apiService.clearHistory();
    if (!mounted) return;
    if (res is ApiSuccess<bool>) {
      _historyController.reset();
      await _historyController.refresh();
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _createFavFolder() async {
    final draft = await OmniFavFolderDialog.show(
      context,
      dialogTitle: '新建收藏夹',
    );
    if (draft == null || !mounted) return;
    final res = await widget.apiService.createFavFolder(
      title: draft.title,
      intro: draft.intro,
      isPublic: draft.isPublic,
    );
    if (!mounted) return;
    if (res is ApiSuccess<OmniFavFolder>) {
      await _loadFavFolders();
    } else if (res is ApiFailure<OmniFavFolder>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _editSelectedFavFolder() async {
    final selectedId = _selectedFavMediaId;
    if (selectedId == null) return;
    final folder = _favFolders.where((f) => f.id == selectedId).firstOrNull;
    if (folder == null) return;
    final draft = await OmniFavFolderDialog.show(
      context,
      dialogTitle: '编辑收藏夹',
      initialTitle: folder.title,
    );
    if (draft == null || !mounted) return;
    final res = await widget.apiService.editFavFolder(
      mediaId: folder.id,
      title: draft.title,
      intro: draft.intro,
      isPublic: draft.isPublic,
    );
    if (!mounted) return;
    if (res is ApiSuccess<bool>) {
      await _loadFavFolders();
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _deleteSelectedFavFolder() async {
    final selectedId = _selectedFavMediaId;
    if (selectedId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除收藏夹'),
        content: const Text('确定要删除当前选中的收藏夹吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('mine_fav_delete_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final res = await widget.apiService.deleteFavFolder(selectedId);
    if (!mounted) return;
    if (res is ApiSuccess<bool>) {
      await _loadFavFolders();
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  Future<void> _clearWatchLater() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空稍后再看'),
        content: const Text('确定要清空稍后再看列表吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('mine_watch_later_clear_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final res = await widget.apiService.clearWatchLater();
    if (!mounted) return;
    if (res is ApiSuccess<bool>) {
      _watchLaterController.reset();
      await _watchLaterController.refresh();
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  void _loadCurrentSection() {
    switch (_selectedSection) {
      case _NavSection.dynamics:
        _dynamicsController.ensureLoaded();
      case _NavSection.recommend:
        _recommendController.ensureLoaded();
      case _NavSection.mine:
        _loadCurrentMineTab();
      case _NavSection.swipe:
      case _NavSection.listen:
      case _NavSection.plugins:
      case _NavSection.settings:
        break;
    }
  }

  Future<void> _loadFavFolders() async {
    final mid = widget.appController.currentUser.mid;
    if (mid <= 0) {
      setState(() {
        _favFolders = const <OmniFavFolder>[];
        _selectedFavMediaId = null;
        _favRequiresLogin = true;
        _favFolderError = '请先扫码登录后查看收藏夹';
      });
      return;
    }

    setState(() {
      _isLoadingFavFolders = true;
      _favRequiresLogin = false;
      _favFolderError = null;
    });

    final result = await widget.apiService.fetchFavFolders(mid);
    if (!mounted) return;

    setState(() {
      _isLoadingFavFolders = false;
      switch (result) {
        case ApiSuccess<List<OmniFavFolder>>(:final data):
          _favFolders = data;
          if (data.isNotEmpty) {
            _selectedFavMediaId = data.first.id;
          }
        case ApiFailure<List<OmniFavFolder>>(
            :final message,
            :final requiresLogin,
          ):
          _favRequiresLogin = requiresLogin;
          _favFolderError = message;
      }
    });

    if (_selectedFavMediaId != null) {
      await _favController.refresh();
    }
  }

  Future<void> _openQrLogin() async {
    final loggedIn = await QrLoginDialog.show(
      context,
      apiService: widget.apiService,
    );
    if (!loggedIn || !mounted) return;
    await widget.appController.refreshUser();
    _dynamicsController.reset();
    _watchLaterController.reset();
    _historyController.reset();
    _favFolders = const <OmniFavFolder>[];
    _selectedFavMediaId = null;
    _favController.reset();
    _loadCurrentSection();
  }

  Future<void> _refreshUnreadSummary() async {
    if (!widget.appController.isLoggedIn) return;
    final res = await widget.apiService.fetchUnreadSummary();
    if (!mounted) return;
    if (res is ApiSuccess<OmniUnreadSummary>) {
      setState(() => _unreadTotal = res.data.total);
    }
  }

  void _openMessageCenter() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessageCenterPage(
          apiService: widget.apiService,
          currentUserMid: widget.appController.currentUser.mid,
          onVideoTap: _handleVideoTap,
          enableNativeFullscreen: widget.enableNativeFullscreen,
        ),
      ),
    ).then((_) => unawaited(_refreshUnreadSummary()));
  }

  void _handleVideoTap(
    OmniVideoItem item, {
    List<OmniVideoItem> playlist = const <OmniVideoItem>[],
    String? localVideoPath,
    String? localDanmakuPath,
    Duration? initialSeekPosition,
  }) {
    unawaited(_audioHub.pause());
    final payload = OmniPlayerWindowLaunchPayload(
      item: item,
      playlist: playlist,
      localVideoPath: localVideoPath,
      localDanmakuPath: localDanmakuPath,
      currentUserMid: widget.appController.currentUser.mid,
    );
    if (initialSeekPosition == null &&
        widget.playerWindowManager != null &&
        widget.appController.playerWindowLimit > 0) {
      unawaited(_openExternalOrFallback(payload));
      return;
    }
    _pushInWindowPlayer(payload, initialSeekPosition: initialSeekPosition);
  }

  Future<bool> _openExternalOrFallback(
    OmniPlayerWindowLaunchPayload payload,
  ) async {
    final mgr = widget.playerWindowManager;
    if (mgr != null && widget.appController.playerWindowLimit > 0) {
      final opened = await mgr.openVideo(payload);
      if (opened) return true;
    }
    if (!mounted) return false;
    _pushInWindowPlayer(payload);
    return false;
  }

  void _pushInWindowPlayer(
    OmniPlayerWindowLaunchPayload payload, {
    Duration? initialSeekPosition,
  }) {
    final player = widget.playerControllerFactory?.call(widget.eventBus) ??
        MediaKitPlayerController(
          eventBus: widget.eventBus,
          hwdecMode: widget.appController.hwdecMode,
        );
    Navigator.of(context).push(
      buildOmniVideoPageRoute<void>(
        style: widget.appController.videoTransitionStyle,
        durationMs: widget.appController.videoTransitionDurationMs,
        builder: (_) => _wrapWithCardScope(
          PlayerPage(
            initialItem: payload.item,
          apiService: widget.apiService,
          playerController: player,
          moduleContext: widget.moduleContext,
          registry: widget.registry,
          appController: widget.appController,
          enableNativeFullscreen: widget.enableNativeFullscreen,
          currentUserMid: widget.appController.currentUser.mid,
          showEndRecommendations: widget.appController.showEndRecommendations,
          autoPlayNext: widget.appController.autoPlayNext,
          initialPlaylist: payload.playlist,
          initialPgcEpId: payload.initialPgcEpId,
          pgcSkipWindow: payload.pgcSkipWindow,
          pgcEpisodeMeta: payload.pgcEpisodeMeta,
          localVideoPath: payload.localVideoPath,
          localDanmakuPath: payload.localDanmakuPath,
          offlineCacheManager: _offlineCacheManager,
          initialSeekPosition: initialSeekPosition ??
              (payload.initialSeekSeconds > 0
                  ? Duration(seconds: payload.initialSeekSeconds)
                  : null),
          onSwitchToGlobalAudio: (handoff) {
            Navigator.of(context).maybePop();
            setState(() {
              _clearSearchState();
              _selectedSection = _NavSection.listen;
            });
            unawaited(_audioHub.playFromHandoff(handoff));
          },
          onSearchTag: (tag) {
            Navigator.of(context).maybePop();
            _submitSearch(tag);
          },
          ),
        ),
      ),
    ).whenComplete(() {
      if (mounted && _audioHub.hasTrack) {
        _audioHub.reattachSmtc();
      }
    });
  }

  void _onSearchFocusChanged() {
    if (_searchFocusNode.hasFocus) {
      setState(() => _showSearchPopover = true);
      if (_hotSearchWords.isEmpty && !_loadingHotWords) {
        _loadHotSearchWords();
      }
    }
  }

  Future<void> _loadHotSearchWords() async {
    setState(() => _loadingHotWords = true);
    final res = await widget.apiService.fetchHotSearchWords();
    if (!mounted) return;
    setState(() {
      _loadingHotWords = false;
      if (res is ApiSuccess<List<OmniHotSearchWord>>) {
        _hotSearchWords = res.data;
      }
    });
  }

  void _submitSearch([String? overrideQuery]) {
    final query = (overrideQuery ?? _searchInputController.text).trim();
    if (query.isEmpty) return;
    if (overrideQuery != null) {
      _searchInputController.text = query;
    }
    _searchFocusNode.unfocus();
    unawaited(widget.appController.addSearchHistory(query));
    setState(() {
      _showSearchPopover = false;
      _activeSearchKeyword = query;
      _isSearchActive = true;
      _activeSpaceUser = null;
    });
    _searchController.refresh();
    _loadUserSearch(reset: true);
  }

  Future<void> _loadUserSearch({required bool reset}) async {
    final query = _activeSearchKeyword.trim();
    if (query.isEmpty) return;
    final nextPage = reset ? 1 : _userSearchPage + 1;
    setState(() {
      _isLoadingUsers = true;
      if (reset) {
        _userSearchError = null;
      }
    });

    final res = await widget.apiService.searchUsers(
      keyword: query,
      page: nextPage,
    );
    if (!mounted) return;

    setState(() {
      _isLoadingUsers = false;
      switch (res) {
        case ApiSuccess<List<OmniUserSearchItem>>(:final data, :final hasMore):
          if (reset) {
            _userSearchItems = data;
          } else {
            _userSearchItems = <OmniUserSearchItem>[
              ..._userSearchItems,
              ...data,
            ];
          }
          _userSearchPage = nextPage;
          _userSearchHasMore = hasMore;
          _userSearchError = null;
        case ApiFailure<List<OmniUserSearchItem>>(:final message):
          _userSearchError = message;
      }
    });
  }

  Future<void> _toggleFollowUser(int mid) async {
    if (_followBusyMids.contains(mid)) return;
    final currentlyFollowing = _followedMids.contains(mid);
    setState(() => _followBusyMids.add(mid));
    final res = await widget.apiService.modifyRelation(
      fid: mid,
      follow: !currentlyFollowing,
    );
    if (!mounted) return;
    setState(() {
      _followBusyMids.remove(mid);
      switch (res) {
        case ApiSuccess<bool>(:final data):
          if (data) {
            _followedMids.add(mid);
          } else {
            _followedMids.remove(mid);
          }
        case ApiFailure<bool>(:final message):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
      }
    });
  }

  void _openUserSpace(OmniUserSearchItem user) {
    setState(() {
      _activeSpaceUser = user;
    });
  }

  void _handleTopBack() {
    if (_activeSpaceUser != null) {
      setState(() {
        _activeSpaceUser = null;
      });
      return;
    }
    setState(() {
      _clearSearchState();
    });
    _loadCurrentSection();
  }

  void _cycleThemeMode() {
    final current = widget.appController.themeMode;
    final next = switch (current) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.system => Theme.of(context).brightness == Brightness.dark
          ? ThemeMode.light
          : ThemeMode.dark,
    };
    widget.appController.setThemeMode(next);
  }

  void _syncTrayPlaybackStatus() {
    final coordinator = widget.trayCoordinator;
    final proxy = widget.moduleContext.playerController;
    final hasProxyPlayer =
        proxy is ProxyOmniPlayerController && proxy.hasDelegate;
    if (hasProxyPlayer && _audioHub.isPlaying) {
      unawaited(_audioHub.pause());
    }
    if (coordinator == null) return;
    late final TrayPlaybackStatus next;
    if (hasProxyPlayer) {
      final st = proxy.currentState;
      next = TrayPlaybackStatus(
        title: st.title,
        isPlaying: st.isPlaying,
        isMuted: st.isMuted,
        hasActiveMedia: true,
        canNext: false,
      );
    } else if (_audioHub.hasTrack) {
      next = TrayPlaybackStatus(
        title: _audioHub.currentTrack?.title ?? '',
        isPlaying: _audioHub.isPlaying,
        isMuted: _audioHub.isMuted,
        hasActiveMedia: true,
        canNext: _audioHub.queue.length > 1,
      );
    } else {
      next = TrayPlaybackStatus.idle;
    }
    if (next == _lastTrayStatus) return;
    _lastTrayStatus = next;
    unawaited(coordinator.updatePlaybackStatus(next));
  }

  bool _handleGlobalMediaKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (!_audioHub.hasTrack) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      unawaited(_audioHub.togglePlayPause());
      return true;
    }
    if (key == LogicalKeyboardKey.mediaPlay) {
      unawaited(_audioHub.play());
      return true;
    }
    if (key == LogicalKeyboardKey.mediaPause ||
        key == LogicalKeyboardKey.mediaStop) {
      unawaited(_audioHub.pause());
      return true;
    }
    if (key == LogicalKeyboardKey.mediaTrackNext) {
      unawaited(_audioHub.next());
      return true;
    }
    if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      unawaited(_audioHub.previous());
      return true;
    }
    if (key == LogicalKeyboardKey.audioVolumeMute) {
      unawaited(_audioHub.toggleMute());
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalMediaKey);
    unawaited(_proxyStateSub?.cancel());
    _audioHub.removeListener(_syncTrayPlaybackStatus);
    widget.trayCoordinator?.bindMediaControls();
    _startupUpdateTimer?.cancel();
    _videoShotCache.clear();
    widget.appController.removeListener(_onAppStateChanged);
    _dynamicsController.dispose();
    _recommendController.dispose();
    _watchLaterController.dispose();
    _historyController.dispose();
    _favController.dispose();
    _searchController.dispose();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchInputController.dispose();
    _historySearchController.dispose();
    _audioHub.dispose();
    _contentFilter.dispose();
    if (_ownsOfflineManager) {
      _offlineCacheManager.dispose();
    }
    super.dispose();
  }

  void _showUndoFilterSnack(String message, String recordId) {
    if (!mounted || recordId.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => unawaited(_contentFilter.undoRecord(recordId)),
          ),
        ),
      );
  }

  Future<void> _promptBlockKeyword(OmniVideoItem item) async {
    final controller = TextEditingController(
      text: item.tagText.isNotEmpty ? item.tagText : '',
    );
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('按关键词屏蔽'),
        content: SizedBox(
          width: 340,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '输入关键词或 /正则/i...',
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('屏蔽'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (submitted != null && submitted.trim().isNotEmpty && mounted) {
      final recId = await _contentFilter.addKeyword(
        submitted.trim(),
        sourceTitle: item.title,
      );
      _showUndoFilterSnack('已添加过滤规则「${submitted.trim()}」', recId);
    }
  }

  Widget _wrapWithCardScope(Widget child) {
    return OmniCardActionScope(
      contentFilter: _contentFilter,
      cardDensity: widget.appController.cardDensity,
      cardHoverPreviewEnabled: widget.appController.cardHoverPreviewEnabled,
      peekVideoShot: _videoShotCache.peek,
      resolveVideoShot: (bvid, cid) => _videoShotCache.fetchOrGet(
        bvid: bvid,
        cid: cid,
        fetcher: (b, c) async {
          final res = await widget.apiService.fetchVideoShot(bvid: b, cid: c);
          return res is ApiSuccess<OmniVideoShotData?> ? res.data : null;
        },
      ),
      onListenAudio: (item) {
        setState(() {
          _clearSearchState();
          _selectedSection = _NavSection.listen;
        });
        unawaited(_audioHub.playVideoItem(item));
      },
      onEnqueueAudio: (item) {
        _audioHub.enqueueVideoItem(item);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已将「${item.title}」加入听视频队列')),
        );
      },
      onNotInterested: (item) async {
        final recId = await _contentFilter.dismissVideo(item);
        _showUndoFilterSnack('已隐藏「${item.title}」', recId);
      },
      onBlockUp: (item) async {
        final recId = await _contentFilter.blockUp(
          item.authorMid,
          name: item.authorName,
          sourceTitle: item.title,
        );
        _showUndoFilterSnack('已屏蔽 UP 主「${item.authorName}」', recId);
      },
      onBlockKeyword: (item) => unawaited(_promptBlockKeyword(item)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appController,
      builder: (context, _) {
        final mainSections = _visibleMainSections();
        final windowWidth = MediaQuery.sizeOf(context).width;
        final isCompactWindow = windowWidth < 700;
        final canExtend = windowWidth >= OmniThemeTokens.railExtendedBreakpoint;
        final isExpanded = canExtend && !widget.appController.sidebarCollapsed;
        final user = widget.appController.currentUser;
        final theme = Theme.of(context);
        final hairline = OmniThemeTokens.hairlineColor(context);

        return _wrapWithCardScope(
          Scaffold(
          backgroundColor: Colors.transparent,
          body: OmniAmbientBackdrop(
            child: Stack(
              children: [
                Row(
                  children: [
                SelectionContainer.disabled(
                  child: Padding(
                    padding: isCompactWindow
                        ? const EdgeInsets.fromLTRB(6, 6, 0, 6)
                        : const EdgeInsets.fromLTRB(12, 12, 0, 12),
                    child: RepaintBoundary(
                      child: AnimatedContainer(
                      duration: OmniMotion.medium,
                      curve: OmniMotion.continuity,
                      width: isExpanded ? 196 : (isCompactWindow ? 62 : 68),
                      child: OmniGlassSurface(
                        key: const Key('frosted_sidebar'),
                        borderRadius: BorderRadius.circular(
                          isCompactWindow ? 16 : OmniThemeTokens.sidebarRadius,
                        ),
                        boxShadow: OmniThemeTokens.sidebarShadow(
                          theme.brightness,
                        ),
                      child: LayoutBuilder(
                    builder: (context, constraints) {
                      final showExpanded =
                          isExpanded && constraints.maxWidth >= 140;
                      return Column(
                        crossAxisAlignment: showExpanded
                            ? CrossAxisAlignment.stretch
                            : CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 52,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                mainAxisAlignment: showExpanded
                                    ? MainAxisAlignment.spaceBetween
                                    : MainAxisAlignment.center,
                                children: [
                                  if (showExpanded)
                                    const Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.only(left: 10),
                                        child: BiliWordmark(),
                                      ),
                                    ),
                                  if (canExtend)
                                    IconButton(
                                      key: const Key('sidebar_collapse_toggle'),
                                      tooltip: isExpanded ? '折叠侧边栏' : '展开侧边栏',
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints.tightFor(
                                        width: 32,
                                        height: 32,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      iconSize: 18,
                                      icon: BiliSvg(
                                        isExpanded
                                            ? 'ui/arrow_left_double_line'
                                            : 'ui/menu_line',
                                        size: 18,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      onPressed: widget.appController
                                          .toggleSidebarCollapsed,
                                    )
                                  else
                                    BiliTvLogo(
                                      size: 26,
                                      color: theme.colorScheme.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: SingleChildScrollView(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(
                                crossAxisAlignment: showExpanded
                                    ? CrossAxisAlignment.stretch
                                    : CrossAxisAlignment.center,
                                children: [
                                  for (final section in mainSections)
                                    OmniRailItem(
                                      sectionId: section.id,
                                      label: section.label,
                                      svgName: section.svgName,
                                      selectedSvgName: section.selectedSvgName,
                                      selected: !_isSearchActive &&
                                          _activeSpaceUser == null &&
                                          section == _selectedSection,
                                      extended: showExpanded,
                                      onTap: () => _selectSection(section),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          Divider(
                            color: hairline,
                            height: 12,
                            indent: 12,
                            endIndent: 12,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Column(
                              crossAxisAlignment: showExpanded
                                  ? CrossAxisAlignment.stretch
                                  : CrossAxisAlignment.center,
                              children: [
                                OmniRailAccountFooter(
                                  user: user,
                                  extended: showExpanded,
                                  onOpenSettings: () =>
                                      _selectSection(_NavSection.settings),
                                  onOpenLogin: _openQrLogin,
                                ),
                                OmniRailUtilityIcon(
                                  key: const Key('rail_theme_toggle'),
                                  tooltip: theme.brightness == Brightness.dark
                                      ? '切换至浅色模式'
                                      : '切换至深色模式',
                                  svgName: theme.brightness == Brightness.dark
                                      ? 'ui/sun_light_line'
                                      : 'ui/moon_dark_line',
                                  extended: showExpanded,
                                  label: theme.brightness == Brightness.dark
                                      ? '浅色模式'
                                      : '深色模式',
                                  onTap: _cycleThemeMode,
                                ),
                                OmniRailItem(
                                  sectionId: _NavSection.settings.id,
                                  label: _NavSection.settings.label,
                                  svgName: _NavSection.settings.svgName,
                                  selectedSvgName:
                                      _NavSection.settings.selectedSvgName,
                                  selected: !_isSearchActive &&
                                      _activeSpaceUser == null &&
                                      _selectedSection == _NavSection.settings,
                                  extended: showExpanded,
                                  onTap: () =>
                                      _selectSection(_NavSection.settings),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      );
                    },
                  ),
                  ),
                ),
                ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildFramelessTopBar(
                      context,
                      showBrandLogo: !isExpanded,
                    ),
                    Expanded(
                      child: RepaintBoundary(
                        child: _activeSpaceUser != null
                            ? UserSpaceView(
                                apiService: widget.apiService,
                                initialUser: _activeSpaceUser,
                                onVideoTap: _handleVideoTap,
                                onLoginRequested: _openQrLogin,
                              )
                            : (_isSearchActive
                                ? _buildSearchResultsView()
                                : _buildBody()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
              if (_showSearchPopover) ...[
                Positioned(
                  top: isCompactWindow ? 58 : 66,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      _searchFocusNode.unfocus();
                      setState(() => _showSearchPopover = false);
                    },
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  child: CompositedTransformFollower(
                    link: _searchBarLayerLink,
                    showWhenUnlinked: false,
                    targetAnchor: Alignment.bottomRight,
                    followerAnchor: Alignment.topRight,
                    offset: const Offset(0, 6),
                    child: OmniSearchPopover(
                      appController: widget.appController,
                      hotWords: _hotSearchWords,
                      loadingHotWords: _loadingHotWords,
                      width: math.min(
                        680.0,
                        math.max(
                          MediaQuery.sizeOf(context).width < 760
                              ? 170.0
                              : 240.0,
                          MediaQuery.sizeOf(context).width -
                              (isCompactWindow ? 180.0 : 290.0),
                        ),
                      ),
                      onSelectKeyword: (kw) => _submitSearch(kw),
                      onClose: () {
                        _searchFocusNode.unfocus();
                        setState(() => _showSearchPopover = false);
                      },
                    ),
                  ),
                ),
                ],
              ListenableBuilder(
                listenable: _audioHub,
                builder: (context, _) {
                  if (!_audioHub.hasTrack ||
                      _selectedSection == _NavSection.listen ||
                      _showSearchPopover) {
                    return const SizedBox.shrink();
                  }
                  return Positioned(
                    right: 18,
                    bottom: 16,
                    child: OmniAudioMiniBar(
                      audioHub: _audioHub,
                      onExpand: () => _selectSection(_NavSection.listen),
                    ),
                  );
                },
              ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }

  Widget _buildFramelessTopBar(
    BuildContext context, {
    required bool showBrandLogo,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hairline = OmniThemeTokens.hairlineColor(context);
    final accent = theme.colorScheme.primary;
    final windowWidth = MediaQuery.sizeOf(context).width;
    final isCompactWindow = windowWidth < 700;
    final showBack = _activeSpaceUser != null || _isSearchActive;

    Widget? leading;
    final hasCenterTitle = _activeSpaceUser != null ||
        _isSearchActive ||
        _selectedSection != _NavSection.mine;
    if (showBack || showBrandLogo) {
      leading = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showBack) ...[
            OmniBackButton(
              key: const Key('top_search_back'),
              onPressed: _handleTopBack,
            ),
            if (showBrandLogo) const SizedBox(width: 12),
          ],
          if (showBrandLogo) ...[
            const BiliWordmark(height: 24),
            if (hasCenterTitle) ...[
              const SizedBox(width: 16),
              Container(width: 1, height: 16, color: hairline),
              const SizedBox(width: 2),
            ],
          ],
        ],
      );
    }

    Widget centerWidget;
    if (_activeSpaceUser != null) {
      centerWidget = Text(
        'UP主空间 · ${_activeSpaceUser!.uname}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      );
    } else if (_isSearchActive) {
      centerWidget = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: OmniGlassCapsuleBar<int>(
          compact: true,
          enableBlur: false,
          accentPill: true,
          items: const <OmniGlassCapsuleItem<int>>[
            OmniGlassCapsuleItem<int>(
              key: Key('search_tab_video'),
              value: 0,
              label: '视频',
            ),
            OmniGlassCapsuleItem<int>(
              key: Key('search_tab_user'),
              value: 1,
              label: '用户',
            ),
            OmniGlassCapsuleItem<int>(
              key: Key('search_tab_pgc'),
              value: 2,
              label: '番剧',
            ),
            OmniGlassCapsuleItem<int>(
              key: Key('search_tab_live'),
              value: 3,
              label: '直播',
            ),
            OmniGlassCapsuleItem<int>(
              key: Key('search_tab_article'),
              value: 4,
              label: '专栏',
            ),
          ],
          selectedValue: _searchTabIndex,
          onChanged: (idx) => setState(() => _searchTabIndex = idx),
        ),
      );
    } else {
      centerWidget = switch (_selectedSection) {
        _NavSection.recommend => OmniTopTabChip(
            label: '推荐',
            selected: true,
            accent: accent,
            onTap: () {},
          ),
        _NavSection.dynamics => OmniTopTabChip(
            label: '关注动态',
            selected: true,
            accent: accent,
            onTap: () {},
          ),
        _NavSection.swipe => OmniTopTabChip(
            label: '刷视频',
            selected: true,
            accent: accent,
            onTap: () {},
          ),
        _NavSection.listen => OmniTopTabChip(
            label: '听视频',
            selected: true,
            accent: accent,
            onTap: () {},
          ),
        _NavSection.plugins => OmniTopTabChip(
            label: '插件中心',
            selected: true,
            accent: accent,
            onTap: () {},
          ),
        _NavSection.mine => const SizedBox.shrink(),
        _NavSection.settings => Text(
            '设置',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
      };
    }

    final isSearchExpanded = _searchFocusNode.hasFocus || _showSearchPopover;
    final collapsedSearchWidth = windowWidth < 760 ? 170.0 : 240.0;
    final expandedSearchWidth = math.min(
      680.0,
      math.max(
        collapsedSearchWidth,
        windowWidth - (isCompactWindow ? 180.0 : 290.0),
      ),
    );
    final currentSearchWidth =
        isSearchExpanded ? expandedSearchWidth : collapsedSearchWidth;

    final searchCapsule = CompositedTransformTarget(
      link: _searchBarLayerLink,
      child: CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _searchFocusNode.unfocus();
          if (_showSearchPopover) {
            setState(() => _showSearchPopover = false);
          }
        },
      },
      child: AnimatedContainer(
        key: const Key('top_search_capsule'),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        width: currentSearchWidth,
        height: 34,
        padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
        decoration: BoxDecoration(
          color: isSearchExpanded
              ? (isDark
                  ? OmniThemeTokens.surfaceDark.withValues(alpha: 0.98)
                  : OmniThemeTokens.surfacePureWhite)
              : (isDark
                  ? OmniThemeTokens.softFillDark.withValues(alpha: 0.92)
                  : OmniThemeTokens.softFillLight.withValues(alpha: 0.92)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSearchExpanded
                ? accent.withValues(alpha: 0.78)
                : hairline,
          ),
          boxShadow: isSearchExpanded
              ? <BoxShadow>[
                  BoxShadow(
                    color: accent.withValues(alpha: 0.14),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            BiliSvg(
              'ui/magnifier_search_line',
              size: 15,
              color: isSearchExpanded
                  ? accent
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('top_search_field'),
                controller: _searchInputController,
                focusNode: _searchFocusNode,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _submitSearch(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontSize: 13,
                ),
                decoration: const InputDecoration(
                  hintText: '搜索番剧、UP 主或 BV 号...',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 6),
                ),
              ),
            ),
            if (!isCompactWindow && _searchInputController.text.isEmpty)
              Container(
                margin: const EdgeInsets.only(right: 2),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: hairline),
                ),
                child: Text(
                  'Ctrl K',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            IconButton(
              key: const Key('top_search_submit'),
              tooltip: '搜索',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 26),
              icon: BiliSvg(
                'ui/arrow_right_narrow_line',
                size: 15,
                color: isSearchExpanded
                    ? accent
                    : theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: _submitSearch,
            ),
          ],
        ),
      ),
      ),
    );

    final msgButton = Tooltip(
      message: '消息中心',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          OmniGlassSurface(
            width: 34,
            height: 34,
            shape: BoxShape.circle,
            enableBlur: false,
            child: Center(
              child: IconButton(
                key: const Key('top_message_center_btn'),
                tooltip: '消息中心',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                icon: BiliSvg(
                  'ui/envelope_message_line',
                  size: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onPressed: _openMessageCenter,
              ),
            ),
          ),
          if (_unreadTotal > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _unreadTotal > 99 ? '99+' : '$_unreadTotal',
                  style: const TextStyle(
                    fontSize: 9,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return OmniWindowTitleBar(
      useGlass: true,
      height: 54,
      margin: isCompactWindow
          ? const EdgeInsets.fromLTRB(6, 6, 6, 2)
          : const EdgeInsets.fromLTRB(12, 12, 12, 4),
      borderRadius: BorderRadius.circular(isCompactWindow ? 12 : 14),
      boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
      enableNativeWindowControls: widget.enableNativeFullscreen,
      leading: leading,
      center: centerWidget,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          msgButton,
          const SizedBox(width: 8),
          searchCapsule,
        ],
      ),
    );
  }

  Widget _buildBody() {
    return switch (_selectedSection) {
      _NavSection.dynamics => RichDynamicsHostPage(
          videoDynamicsController: _dynamicsController,
          apiService: widget.apiService,
          appController: widget.appController,
          onVideoTap: _handleVideoTap,
          onLoginRequested: _openQrLogin,
          enableNativeFullscreen: widget.enableNativeFullscreen,
        ),
      _NavSection.recommend => DiscoveryHubPage(
          recommendController: _recommendController,
          apiService: widget.apiService,
          appController: widget.appController,
          eventBus: widget.eventBus,
          moduleContext: widget.moduleContext,
          registry: widget.registry,
          playerControllerFactory: widget.playerControllerFactory,
          enableNativeFullscreen: widget.enableNativeFullscreen,
          onVideoTap: _handleVideoTap,
          onLoginRequested: _openQrLogin,
          onOpenExternalPlayer: _openExternalOrFallback,
        ),
      _NavSection.swipe => SwipeFeedPage(
          apiService: widget.apiService,
          appController: widget.appController,
          eventBus: widget.eventBus,
          moduleContext: widget.moduleContext,
          registry: widget.registry,
          playerControllerFactory: widget.playerControllerFactory,
          onOpenFullPlayer: _handleVideoTap,
          onLoginRequested: _openQrLogin,
          enableNativeFullscreen: widget.enableNativeFullscreen,
        ),
      _NavSection.listen => AudioListenPage(
          audioHub: _audioHub,
          apiService: widget.apiService,
          appController: widget.appController,
          onSwitchToVideo: (track) {
            final pos = _audioHub.currentPosition;
            unawaited(_audioHub.pause());
            _handleVideoTap(
              track.toVideoItem(),
              initialSeekPosition: pos,
            );
          },
          onLoginRequested: _openQrLogin,
          onOpenUserSpace: (mid, uname) {
            setState(() {
              _activeSpaceUser = OmniUserSearchItem(
                mid: mid,
                uname: uname,
                faceUrl: '',
              );
            });
          },
        ),
      _NavSection.plugins => PluginCenterPage(
          registry: widget.registry,
          contentFilter: _contentFilter,
        ),
      _NavSection.mine => _buildMineBody(),
      _NavSection.settings => SettingsPage(
          appController: widget.appController,
          registry: widget.registry,
          onLoginRequested: _openQrLogin,
          onOpenPluginCenter: () => _selectSection(_NavSection.plugins),
        ),
    };
  }

  String _formatCoinVal(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  Widget _buildMineBody() {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final hairline = OmniThemeTokens.hairlineColor(context);
    final user = widget.appController.currentUser;

    final profileBanner = OmniGlassSurface(
      key: const Key('mine_profile_banner'),
      enableBlur: false,
      margin: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      borderRadius: BorderRadius.circular(18),
      child: user.isLogin
          ? Row(
              children: [
                ClipOval(
                  child: Container(
                    width: 56,
                    height: 56,
                    color: theme.colorScheme.surface,
                    child: user.faceUrl.isNotEmpty
                        ? Image.network(
                            user.faceUrl,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            cacheWidth: 112,
                            isAntiAlias: true,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => Center(
                              child: BiliSvg(
                                'ui/person_me_line',
                                size: 26,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Center(
                            child: BiliSvg(
                              'ui/person_me_line',
                              size: 26,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            user.uname,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          BiliLevelBadge(level: user.level, height: 14),
                          if (user.vipLabel.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFB7299)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const BiliSvg(
                                    'brand/badge-big-vip',
                                    size: 14,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    user.vipLabel,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFFB7299),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'B币: ${_formatCoinVal(user.bcoin)}   ·   硬币: ${_formatCoinVal(user.coins)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OmniMineStatColumn(value: user.dynamicCount, label: '动态'),
                    const SizedBox(width: 24),
                    OmniMineStatColumn(value: user.followingCount, label: '关注'),
                    const SizedBox(width: 24),
                    OmniMineStatColumn(value: user.followerCount, label: '粉丝'),
                    const SizedBox(width: 20),
                    TextButton(
                      key: const Key('mine_open_space_button'),
                      onPressed: () {
                        setState(() {
                          _activeSpaceUser = OmniUserSearchItem(
                            mid: user.mid,
                            uname: user.uname,
                            faceUrl: user.faceUrl,
                            level: user.level,
                            fans: user.followerCount,
                          );
                        });
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '空间',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 2),
                          BiliSvg(
                            'ui/arrow_right_narrow_line',
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                BiliTvLogo(size: 30, color: accent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '登录哔哩哔哩账号',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '扫码登录后即可同步观看历史、个人收藏夹与稍后再看',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _openQrLogin,
                  child: const Text('扫码登录'),
                ),
              ],
            ),
    );

    final tabAndSearchBar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          OmniGlassCapsuleBar<int>(
            compact: true,
            accentPill: true,
            items: const <OmniGlassCapsuleItem<int>>[
              OmniGlassCapsuleItem<int>(
                key: Key('mine_tab_history'),
                value: 0,
                label: '历史记录',
              ),
              OmniGlassCapsuleItem<int>(
                key: Key('mine_tab_favorites'),
                value: 1,
                label: '我的收藏',
              ),
              OmniGlassCapsuleItem<int>(
                key: Key('mine_tab_watch_later'),
                value: 2,
                label: '稍后再看',
              ),
              OmniGlassCapsuleItem<int>(
                key: Key('mine_tab_offline'),
                value: 3,
                label: '离线缓存',
              ),
            ],
            selectedValue: _mineTabIndex,
            onChanged: _selectMineTab,
          ),
          const Spacer(),
          if (_mineTabIndex == 0) ...[
            TextButton.icon(
              key: const Key('mine_history_pause_btn'),
              icon: BiliSvg(
                _historyPaused ? 'ui/play_fill' : 'ui/pause_fill',
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              label: Text(
                _historyPaused ? '恢复历史' : '暂停历史',
                style: const TextStyle(fontSize: 12.5),
              ),
              onPressed: _toggleHistoryPaused,
            ),
            TextButton.icon(
              key: const Key('mine_history_clear_btn'),
              icon: BiliSvg(
                'ui/trash_delete_line',
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              label: const Text('清空', style: TextStyle(fontSize: 12.5)),
              onPressed: _clearHistory,
            ),
            const SizedBox(width: 8),
            Container(
              width: 220,
              height: 32,
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
              decoration: BoxDecoration(
                color: OmniThemeTokens.softFillColor(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: hairline),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('mine_history_search_field'),
                      controller: _historySearchController,
                      onChanged: (v) =>
                          setState(() => _historySearchKeyword = v),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontSize: 12.5,
                      ),
                      decoration: const InputDecoration(
                        hintText: '搜索你的历史记录',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 6),
                      ),
                    ),
                  ),
                  if (_historySearchKeyword.isNotEmpty)
                    InkWell(
                      onTap: () {
                        _historySearchController.clear();
                        setState(() => _historySearchKeyword = '');
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: BiliSvg(
                          'ui/xmark_close_line',
                          size: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  BiliSvg(
                    'ui/magnifier_search_line',
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ] else if (_mineTabIndex == 2) ...[
            FilledButton.icon(
              key: const Key('mine_watch_later_play_all_btn'),
              icon: const BiliSvg('ui/play_fill', size: 13, color: Colors.white),
              label: const Text('播放全部', style: TextStyle(fontSize: 12.5)),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
              onPressed: _watchLaterController.items.isEmpty
                  ? null
                  : () => _handleVideoTap(
                        _watchLaterController.items.first,
                        playlist: _watchLaterController.items,
                      ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              key: const Key('mine_watch_later_clear_btn'),
              icon: BiliSvg(
                'ui/trash_delete_line',
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              label: const Text('清空', style: TextStyle(fontSize: 12.5)),
              onPressed: _clearWatchLater,
            ),
          ],
        ],
      ),
    );

    final Widget tabContent = switch (_mineTabIndex) {
      0 => _buildMineHistoryContent(),
      1 => _buildFavoritesView(),
      3 => OmniOfflineLibraryView(
          manager: _offlineCacheManager,
          onPlayOffline: (task) => _handleVideoTap(
            OmniVideoItem(
              bvid: task.bvid,
              cid: task.cid,
              title: task.title,
              coverUrl: task.coverUrl,
              authorName: task.authorName,
              durationSeconds: task.durationSeconds,
            ),
            localVideoPath: task.videoPath,
            localDanmakuPath: task.danmakuXmlPath,
          ),
        ),
      _ => VideoFeedPage(
          title: '稍后再看',
          controller: _watchLaterController,
          onVideoTap: (item) => _handleVideoTap(
            item,
            playlist: _watchLaterController.items,
          ),
          onLoginRequested: _openQrLogin,
          emptyTitle: '稍后再看为空',
          emptySubtitle: '还没有添加稍后再看视频',
          cardActionTooltip: '从稍后再看移出',
          cardActionSvgName: 'ui/trash_delete_line',
          onCardActionTap: (item) async {
            final res = await widget.apiService.removeFromWatchLater(
              aid: item.aid,
            );
            if (!mounted) return;
            if (res is ApiSuccess<bool>) {
              _watchLaterController.removeWhere((v) => v.aid == item.aid);
            } else if (res is ApiFailure<bool>) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(res.message)));
            }
          },
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        profileBanner,
        tabAndSearchBar,
        Divider(height: 1, color: hairline),
        Expanded(child: tabContent),
      ],
    );
  }

  Widget _buildMineHistoryContent() {
    final kw = _historySearchKeyword.trim().toLowerCase();
    if (kw.isEmpty) {
      return VideoFeedPage(
        title: '历史记录',
        controller: _historyController,
        onVideoTap: _handleVideoTap,
        onLoginRequested: _openQrLogin,
        emptyTitle: '暂无观看历史',
        emptySubtitle: '观看视频后会在这里显示历史记录',
        cardActionTooltip: '删除该条历史',
        cardActionSvgName: 'ui/trash_delete_line',
        onCardActionTap: (item) async {
          final res = await widget.apiService.deleteHistoryItem(
            business: 'archive',
            oid: item.aid,
          );
          if (!mounted) return;
          if (res is ApiSuccess<bool>) {
            _historyController.removeWhere((v) => v.bvid == item.bvid);
          } else if (res is ApiFailure<bool>) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(res.message)));
          }
        },
      );
    }

    return AnimatedBuilder(
      animation: _historyController,
      builder: (context, _) {
        final filtered = _historyController.items.where((item) {
          return item.title.toLowerCase().contains(kw) ||
              item.authorName.toLowerCase().contains(kw) ||
              item.bvid.toLowerCase().contains(kw);
        }).toList(growable: false);
        if (filtered.isEmpty) {
          return OmniStateView(
            biliSvgName: 'ui/magnifier_search_line',
            title: '未找到匹配的历史记录',
            subtitle: '没有找到与“${_historySearchKeyword.trim()}”相关的观看记录',
            actionLabel: '清空筛选',
            onAction: () {
              _historySearchController.clear();
              setState(() => _historySearchKeyword = '');
            },
          );
        }
        return OmniVideoGrid(
          items: filtered,
          hasMore: false,
          isLoadingMore: false,
          onLoadMore: () {},
          onVideoTap: _handleVideoTap,
        );
      },
    );
  }

  Widget _buildFavoritesView() {
    if (_isLoadingFavFolders) {
      return const OmniStateView.loading(
        title: '正在加载收藏夹...',
        subtitle: '正在同步你的 B站收藏夹列表',
      );
    }
    if (_favRequiresLogin) {
      return OmniStateView(
        biliSvgName: 'ui/star_favorite_line',
        title: '需要登录 B站账号',
        subtitle: _favFolderError ?? '登录后即可查看个人收藏夹',
        actionLabel: '扫码登录',
        onAction: _openQrLogin,
      );
    }
    if (_favFolderError != null && _favFolders.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '收藏夹加载失败',
        subtitle: _favFolderError!,
        actionLabel: '重试',
        onAction: _loadFavFolders,
      );
    }
    if (_favFolders.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/star_favorite_line',
        title: '暂无收藏夹',
        subtitle: '当前账号还没有创建收藏夹',
        actionLabel: '刷新',
        onAction: _loadFavFolders,
      );
    }

    return VideoFeedPage(
      title: '我的收藏',
      controller: _favController,
      onVideoTap: _handleVideoTap,
      onLoginRequested: _openQrLogin,
      emptyTitle: '收藏夹为空',
      emptySubtitle: '该收藏夹暂无视频内容',
      cardActionTooltip: '移出收藏夹',
      cardActionSvgName: 'ui/trash_delete_line',
      onCardActionTap: (item) async {
        final folderId = _selectedFavMediaId;
        if (folderId == null) return;
        final res = await widget.apiService.dealFavVideo(
          aid: item.aid,
          delMediaIds: <int>[folderId],
        );
        if (!mounted) return;
        if (res is ApiSuccess<bool>) {
          _favController.removeWhere((v) => v.aid == item.aid);
        } else if (res is ApiFailure<bool>) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(res.message)));
        }
      },
      header: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: _favFolders.isEmpty
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(24, 6, 8, 6),
                      child: OmniSegmentedBar<int>(
                        items: <OmniSegmentedItem<int>>[
                          for (final folder in _favFolders)
                            OmniSegmentedItem<int>(
                              value: folder.id,
                              label: '${folder.title} (${folder.mediaCount})',
                            ),
                        ],
                        selectedValue:
                            _selectedFavMediaId ?? _favFolders.first.id,
                        onChanged: (folderId) {
                          if (folderId == _selectedFavMediaId) return;
                          setState(() {
                            _selectedFavMediaId = folderId;
                          });
                          _favController.refresh();
                        },
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('mine_fav_create_btn'),
                    tooltip: '新建收藏夹',
                    icon: const BiliSvg('ui/folder_add_line', size: 18),
                    onPressed: _createFavFolder,
                  ),
                  IconButton(
                    key: const Key('mine_fav_edit_btn'),
                    tooltip: '编辑当前收藏夹',
                    icon: const BiliSvg('ui/pen_edit_line', size: 17),
                    onPressed: _editSelectedFavFolder,
                  ),
                  IconButton(
                    key: const Key('mine_fav_delete_btn'),
                    tooltip: '删除当前收藏夹',
                    icon: const BiliSvg('ui/trash_delete_line', size: 17),
                    onPressed: _deleteSelectedFavFolder,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResultsView() {
    final isBvid = _bvidRegExp.hasMatch(_activeSearchKeyword.trim());
    final bvidBanner = isBvid
        ? Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 2),
            child: Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _handleVideoTap(
                  OmniVideoItem(
                    bvid: _activeSearchKeyword.trim(),
                    title: _activeSearchKeyword.trim(),
                    coverUrl: '',
                    authorName: '',
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      BiliSvg(
                        'ui/video_circle_line',
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '检测到 BV 号 ${_activeSearchKeyword.trim()}，点击直接播放',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : null;

    return OmniSearchResultsPanel(
      keyword: _activeSearchKeyword,
      searchTabIndex: _searchTabIndex,
      videoSearchController: _searchController,
      selectedOrder: _searchOrder,
      selectedDuration: _searchDuration,
      onOrderChanged: (order) {
        if (_searchOrder == order) return;
        setState(() => _searchOrder = order);
        _searchController.refresh();
      },
      onDurationChanged: (dur) {
        if (_searchDuration == dur) return;
        setState(() => _searchDuration = dur);
        _searchController.refresh();
      },
      userSearchTab: _buildUserSearchTab(header: bvidBanner),
      bvidBanner: bvidBanner,
      apiService: widget.apiService,
      appController: widget.appController,
      eventBus: widget.eventBus,
      moduleContext: widget.moduleContext,
      registry: widget.registry,
      playerControllerFactory: widget.playerControllerFactory,
      enableNativeFullscreen: widget.enableNativeFullscreen,
      onVideoTap: _handleVideoTap,
      onLoginRequested: _openQrLogin,
      onOpenExternalPlayer: _openExternalOrFallback,
    );
  }

  Widget _buildUserSearchTab({Widget? header}) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);

    Widget content;
    if (_isLoadingUsers && _userSearchItems.isEmpty) {
      content = const OmniStateView.loading(
        title: '正在搜索 UP 主...',
        subtitle: '正在匹配 B 站创作者信息',
      );
    } else if (_userSearchError != null && _userSearchItems.isEmpty) {
      content = OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '用户搜索失败',
        subtitle: _userSearchError!,
        actionLabel: '重试',
        onAction: () => _loadUserSearch(reset: true),
      );
    } else if (_userSearchItems.isEmpty) {
      content = OmniStateView(
        biliSvgName: 'ui/magnifier_search_line',
        title: '未找到相关 UP 主',
        subtitle: '没有找到与“$_activeSearchKeyword”匹配的用户',
        actionLabel: '刷新',
        onAction: () => _loadUserSearch(reset: true),
      );
    } else {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final twoColumns = constraints.maxWidth >= 780;
          return GridView.builder(
            key: const Key('search_user_results'),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: twoColumns ? 2 : 1,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              mainAxisExtent: 96,
            ),
            itemCount: _userSearchItems.length + (_userSearchHasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= _userSearchItems.length) {
                if (!_isLoadingUsers) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _loadUserSearch(reset: false);
                  });
                }
                return const Center(child: CircularProgressIndicator());
              }
              final user = _userSearchItems[index];
              final isFollowed = _followedMids.contains(user.mid);
              final isBusy = _followBusyMids.contains(user.mid);
              return OmniUserSearchCard(
                key: Key('search_user_card_${user.mid}'),
                user: user,
                isFollowed: isFollowed,
                isBusy: isBusy,
                hairline: hairline,
                theme: theme,
                onTap: () => _openUserSpace(user),
                onToggleFollow: () => _toggleFollowUser(user.mid),
              );
            },
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?header,
        if (_isLoadingUsers && _userSearchItems.isNotEmpty)
          const LinearProgressIndicator(minHeight: 2),
        Expanded(child: content),
      ],
    );
  }
}
