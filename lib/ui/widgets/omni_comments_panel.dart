import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/video_interaction.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../theme/omni_theme.dart';
import 'bili_icons.dart';
import 'glass/omni_glass.dart';
import 'omni_card_action_scope.dart';
import 'omni_segmented_bar.dart';
import 'omni_state_view.dart';

/// Decoupled comment feed and composer panel for the player side drawer,
/// featuring single sort toggle, native Bilibili LV0-LV6 & UP badges, inline
/// emote rendering, comment picture thumbnails + Lightbox viewer, emote/image
/// sending, and the official `< 详情` reply thread detail sub-view.
class OmniCommentsPanel extends StatefulWidget {
  final int aid;
  final int commentType;
  final int? videoAuthorMid;
  final int currentUserMid;
  final BiliApiService apiService;
  final Future<List<String>> Function()? onPickImages;
  final void Function(int mid, String uname)? onUserTap;
  final int initialTotalCount;
  final ValueChanged<int>? onTotalCountChanged;

  const OmniCommentsPanel({
    super.key,
    required this.aid,
    this.commentType = 1,
    this.videoAuthorMid,
    this.currentUserMid = 0,
    required this.apiService,
    this.onPickImages,
    this.onUserTap,
    this.initialTotalCount = 0,
    this.onTotalCountChanged,
  });

  @override
  State<OmniCommentsPanel> createState() => _OmniCommentsPanelState();
}

class _CommentDialogSession {
  final int rootRpid;
  final OmniCommentItem target;
  final List<OmniCommentItem> initialItems;

  const _CommentDialogSession({
    required this.rootRpid,
    required this.target,
    required this.initialItems,
  });
}

class _OmniCommentsPanelState extends State<OmniCommentsPanel>
    with SingleTickerProviderStateMixin {
  final TextEditingController _composerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _threadScrollController = ScrollController();
  late final AnimationController _dialogAnim;
  late final Animation<double> _dialogCurve;
  _CommentDialogSession? _activeDialogState;
  int _dialogSessionToken = 0;

  CommentSortMode _sort = CommentSortMode.hot;
  List<OmniCommentItem> _items = const <OmniCommentItem>[];
  int _totalCount = 0;
  String _nextOffset = '';
  bool _hasMore = false;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isSubmitting = false;
  String? _error;

  OmniCommentItem? _replyTarget;
  OmniCommentItem? _activeThreadRoot;
  final Map<int, List<OmniCommentItem>> _expandedSubReplies =
      <int, List<OmniCommentItem>>{};
  final Set<int> _loadingSubRpids = <int>{};
  final Set<int> _dislikedRpids = <int>{};
  int _requestToken = 0;

  List<OmniEmotePackage> _emotePackages = const <OmniEmotePackage>[];
  final Map<String, OmniCommentEmote> _globalEmoteMap =
      <String, OmniCommentEmote>{};
  bool _showEmotePicker = false;
  int _selectedEmotePkg = 0;
  final List<String> _pendingImagePaths = <String>[];

  static const Map<String, String> _biliHeaders = <String, String>{
    'referer': BiliEndpoints.biliReferer,
    'user-agent': BiliEndpoints.pcUserAgent,
  };

  @override
  void initState() {
    super.initState();
    _dialogAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _dialogCurve = CurvedAnimation(
      parent: _dialogAnim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _totalCount = widget.initialTotalCount;
    _scrollController.addListener(_onScroll);
    _loadEmotes();
    if (widget.aid > 0) {
      _loadInitial();
    }
  }

  @override
  void didUpdateWidget(covariant OmniCommentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aid != widget.aid) {
      _dialogSessionToken++;
      _activeDialogState = null;
      _dialogAnim.value = 0.0;
      if (widget.aid > 0) {
        _replyTarget = null;
        _activeThreadRoot = null;
        _expandedSubReplies.clear();
        _totalCount = widget.initialTotalCount;
        _loadInitial();
      }
    } else if (oldWidget.initialTotalCount != widget.initialTotalCount &&
        widget.initialTotalCount > 0 &&
        _totalCount == 0 &&
        _items.isEmpty) {
      _totalCount = widget.initialTotalCount;
    }
  }

  @override
  void dispose() {
    _dialogAnim.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _threadScrollController.dispose();
    _composerController.dispose();
    super.dispose();
  }

  Future<void> _loadEmotes() async {
    final res = await widget.apiService.fetchEmotePackages();
    if (!mounted) return;
    if (res is ApiSuccess<List<OmniEmotePackage>>) {
      setState(() {
        _emotePackages = res.data;
        for (final pkg in res.data) {
          for (final emote in pkg.emotes) {
            _globalEmoteMap.putIfAbsent(emote.text, () => emote);
          }
        }
      });
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore || !_hasMore) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    if (widget.aid <= 0) return;
    final token = ++_requestToken;
    setState(() {
      _isLoading = true;
      _error = null;
      _nextOffset = '';
      _hasMore = false;
    });

    final result = widget.commentType == 1
        ? await widget.apiService.fetchComments(
            aid: widget.aid,
            sort: _sort,
          )
        : await widget.apiService.fetchTypedComments(
            oid: widget.aid,
            type: widget.commentType,
            sort: _sort,
          );
    if (!mounted || token != _requestToken) return;

    setState(() {
      _isLoading = false;
      switch (result) {
        case ApiSuccess<OmniCommentPage>(:final data):
          _items = data.items;
          _totalCount = data.totalCount;
          _nextOffset = data.nextOffset;
          _hasMore = data.hasMore;
          _expandedSubReplies.clear();
        case ApiFailure<OmniCommentPage>(:final message):
          _error = message;
      }
    });
    if (mounted && result is ApiSuccess<OmniCommentPage>) {
      widget.onTotalCountChanged?.call(_totalCount);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || widget.aid <= 0) return;
    final token = _requestToken;
    setState(() => _isLoadingMore = true);

    final result = widget.commentType == 1
        ? await widget.apiService.fetchComments(
            aid: widget.aid,
            sort: _sort,
            nextOffset: _nextOffset,
          )
        : await widget.apiService.fetchTypedComments(
            oid: widget.aid,
            type: widget.commentType,
            sort: _sort,
            nextOffset: _nextOffset,
          );
    if (!mounted || token != _requestToken) return;

    setState(() {
      _isLoadingMore = false;
      switch (result) {
        case ApiSuccess<OmniCommentPage>(:final data):
          final seen = _items.map((e) => e.rpid).toSet();
          _items = <OmniCommentItem>[
            ..._items,
            for (final item in data.items)
              if (seen.add(item.rpid)) item,
          ];
          _totalCount = data.totalCount > 0 ? data.totalCount : _totalCount;
          _nextOffset = data.nextOffset;
          _hasMore = data.hasMore;
        case ApiFailure<OmniCommentPage>(:final message):
          _showSnack(message);
      }
    });
    if (mounted &&
        result is ApiSuccess<OmniCommentPage> &&
        result.data.totalCount > 0) {
      widget.onTotalCountChanged?.call(_totalCount);
    }
  }

  Future<void> _openThreadDetail(OmniCommentItem root) async {
    setState(() {
      _activeThreadRoot = root;
      _replyTarget = root;
    });
    if (_expandedSubReplies.containsKey(root.rpid) ||
        _loadingSubRpids.contains(root.rpid)) {
      return;
    }

    setState(() => _loadingSubRpids.add(root.rpid));
    final result = await widget.apiService.fetchSubComments(
      aid: widget.aid,
      rootRpid: root.rpid,
    );
    if (!mounted) return;

    setState(() {
      _loadingSubRpids.remove(root.rpid);
      switch (result) {
        case ApiSuccess<List<OmniCommentItem>>(:final data):
          _expandedSubReplies[root.rpid] =
              data.isNotEmpty ? data : root.previewReplies;
        case ApiFailure<List<OmniCommentItem>>(:final message):
          _showSnack(message);
      }
    });
  }

  void _closeThreadDetail() {
    _dialogSessionToken++;
    _dialogAnim.value = 0.0;
    setState(() {
      _activeDialogState = null;
      _activeThreadRoot = null;
      _replyTarget = null;
    });
  }

  List<OmniCommentItem> _buildLocalDialogChain(
    OmniCommentItem target, {
    required int rootRpid,
  }) {
    final pool = <OmniCommentItem>[
      ...(_expandedSubReplies[rootRpid] ?? const <OmniCommentItem>[]),
    ];
    for (final root in _items) {
      if (root.rpid == rootRpid) {
        for (final p in root.previewReplies) {
          if (!pool.any((e) => e.rpid == p.rpid)) {
            pool.add(p);
          }
        }
        break;
      }
    }
    if (!pool.any((e) => e.rpid == target.rpid)) {
      pool.add(target);
    }

    // 1. Prefer exact Bilibili `dialog` thread ID match when present.
    if (target.dialog > 0) {
      final matched = pool
          .where((e) => e.dialog == target.dialog || e.rpid == target.rpid)
          .toList();
      if (matched.length > 1) {
        return matched;
      }
    }

    // 2. Trace parent/child rpid links and mutual `@authorName` reply pairs.
    final byRpid = <int, OmniCommentItem>{
      for (final item in pool)
        if (item.rpid > 0) item.rpid: item,
    };
    final relatedIds = <int>{target.rpid};
    var cursor = target;
    var guard = 0;
    while (cursor.parent > 0 &&
        cursor.parent != rootRpid &&
        byRpid.containsKey(cursor.parent) &&
        guard < 24) {
      guard++;
      final parentItem = byRpid[cursor.parent]!;
      relatedIds.add(parentItem.rpid);
      cursor = parentItem;
    }

    // Expand descendants and direct @mentions within the same dialog pair.
    final mentionExp = RegExp(r'回复\s*@([^\s:：@]+)');
    final targetMatch = mentionExp.firstMatch(target.message);
    final peerName = targetMatch?.group(1)?.trim() ?? '';
    var expanded = true;
    while (expanded) {
      expanded = false;
      for (final item in pool) {
        if (relatedIds.contains(item.rpid)) continue;
        final isChild = item.parent > 0 && relatedIds.contains(item.parent);
        final isMutualPeer = peerName.isNotEmpty &&
            ((item.authorName == peerName &&
                    (item.message.contains('@${target.authorName}') ||
                        item.rpid == target.parent ||
                        item.dialog == target.dialog)) ||
                (item.authorName == target.authorName &&
                    item.message.contains('@$peerName')));
        if (isChild || isMutualPeer) {
          relatedIds.add(item.rpid);
          expanded = true;
        }
      }
    }

    final result = pool.where((e) => relatedIds.contains(e.rpid)).toList();
    if (!result.any((e) => e.rpid == target.rpid)) {
      result.add(target);
    }
    return result;
  }

  void _openCommentDialog(
    OmniCommentItem target, {
    required int rootRpid,
  }) {
    final initialChain = _buildLocalDialogChain(target, rootRpid: rootRpid);
    _dialogSessionToken++;
    setState(() {
      _activeDialogState = _CommentDialogSession(
        rootRpid: rootRpid,
        target: target,
        initialItems: initialChain,
      );
    });
    unawaited(_dialogAnim.forward(from: 0.0));
  }

  void _closeCommentDialog() {
    if (_activeDialogState == null) return;
    final token = ++_dialogSessionToken;
    unawaited(
      _dialogAnim.reverse().then((_) {
        if (!mounted || token != _dialogSessionToken) return;
        setState(() => _activeDialogState = null);
      }),
    );
  }

  Future<void> _toggleCommentLike(
    OmniCommentItem item, {
    int? parentRootRpid,
  }) async {
    final targetLiked = !item.isLiked;
    final updated = item.copyWith(
      isLiked: targetLiked,
      likeCount: (item.likeCount + (targetLiked ? 1 : -1)).clamp(0, 1 << 30),
    );
    _replaceComment(updated, parentRootRpid: parentRootRpid);

    final res = await widget.apiService.likeComment(
      aid: widget.aid,
      rpid: item.rpid,
      like: targetLiked,
    );
    if (!mounted) return;
    if (res is ApiFailure<bool>) {
      _replaceComment(item, parentRootRpid: parentRootRpid);
      _showSnack(res.message);
    }
  }

  Future<void> _toggleCommentDislike(OmniCommentItem item) async {
    final targetHate = !_dislikedRpids.contains(item.rpid);
    setState(() {
      if (targetHate) {
        _dislikedRpids.add(item.rpid);
      } else {
        _dislikedRpids.remove(item.rpid);
      }
    });
    final res = await widget.apiService.hateComment(
      aid: widget.aid,
      rpid: item.rpid,
      hate: targetHate,
    );
    if (!mounted) return;
    if (res is ApiFailure<bool>) {
      setState(() {
        if (targetHate) {
          _dislikedRpids.remove(item.rpid);
        } else {
          _dislikedRpids.add(item.rpid);
        }
      });
      _showSnack(res.message);
    }
  }

  Future<void> _copyComment(OmniCommentItem item) async {
    await Clipboard.setData(ClipboardData(text: item.message));
    if (mounted) _showSnack('已复制评论内容');
  }

  Future<void> _deleteComment(
    OmniCommentItem item, {
    int? parentRootRpid,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除评论'),
        content: const Text('确定要删除这条评论吗？删除后无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('comment_delete_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await widget.apiService.deleteComment(
      aid: widget.aid,
      rpid: item.rpid,
    );
    if (!mounted) return;
    switch (res) {
      case ApiSuccess<bool>():
        setState(() {
          if (parentRootRpid != null) {
            final subList = _expandedSubReplies[parentRootRpid];
            if (subList != null) {
              _expandedSubReplies[parentRootRpid] = subList
                  .where((s) => s.rpid != item.rpid)
                  .toList();
            }
          } else {
            _items = _items.where((c) => c.rpid != item.rpid).toList();
            _totalCount = (_totalCount - 1).clamp(0, 1 << 30);
            if (_activeThreadRoot?.rpid == item.rpid) {
              _activeThreadRoot = null;
            }
            if (_activeDialogState?.rootRpid == item.rpid) {
              _dialogSessionToken++;
              _dialogAnim.value = 0.0;
              _activeDialogState = null;
            }
          }
        });
        if (mounted && parentRootRpid == null) {
          widget.onTotalCountChanged?.call(_totalCount);
        }
        _showSnack('评论已删除');
      case ApiFailure<bool>(:final message):
        _showSnack(message);
    }
  }

  void _replaceComment(OmniCommentItem replacement, {int? parentRootRpid}) {
    setState(() {
      if (parentRootRpid != null) {
        final subList = _expandedSubReplies[parentRootRpid];
        if (subList != null) {
          _expandedSubReplies[parentRootRpid] = [
            for (final s in subList)
              if (s.rpid == replacement.rpid) replacement else s,
          ];
        }
      } else {
        _items = [
          for (final item in _items)
            if (item.rpid == replacement.rpid) replacement else item,
        ];
        if (_activeThreadRoot?.rpid == replacement.rpid) {
          _activeThreadRoot = replacement;
        }
      }
    });
  }

  Future<void> _pickImages() async {
    List<String> paths = const <String>[];
    if (widget.onPickImages != null) {
      paths = await widget.onPickImages!.call();
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );
      if (result != null) {
        paths = result.paths.whereType<String>().toList(growable: false);
      }
    }
    if (!mounted || paths.isEmpty) return;
    setState(() {
      for (final p in paths) {
        if (!_pendingImagePaths.contains(p) && _pendingImagePaths.length < 3) {
          _pendingImagePaths.add(p);
        }
      }
    });
  }

  void _insertEmote(String emoteText) {
    final ctrl = _composerController;
    final text = ctrl.text;
    final sel = ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final updated = text.replaceRange(start, end, emoteText);
    ctrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + emoteText.length),
    );
  }

  Future<void> _submitComment() async {
    final text = _composerController.text.trim();
    if ((text.isEmpty && _pendingImagePaths.isEmpty) ||
        _isSubmitting ||
        widget.aid <= 0) {
      return;
    }

    final target = _replyTarget ?? _activeThreadRoot;
    final rootRpid = target == null
        ? null
        : (target.root > 0 ? target.root : target.rpid);
    final parentRpid = target?.rpid;

    setState(() => _isSubmitting = true);

    final uploadedPics = <OmniCommentPicture>[];
    for (final path in _pendingImagePaths) {
      final up = await widget.apiService.uploadCommentImage(path);
      if (!mounted) return;
      switch (up) {
        case ApiSuccess<OmniCommentPicture>(:final data):
          uploadedPics.add(data);
        case ApiFailure<OmniCommentPicture>(:final message):
          setState(() => _isSubmitting = false);
          _showSnack('图片上传失败: $message');
          return;
      }
    }

    final res = widget.commentType == 1
        ? await widget.apiService.addComment(
            aid: widget.aid,
            message: text.isEmpty ? '[图片]' : text,
            rootRpid: rootRpid,
            parentRpid: parentRpid,
            pictures: uploadedPics,
          )
        : await widget.apiService.addTypedComment(
            oid: widget.aid,
            type: widget.commentType,
            message: text.isEmpty ? '[图片]' : text,
            rootRpid: rootRpid,
            parentRpid: parentRpid,
          );
    if (!mounted) return;

    setState(() => _isSubmitting = false);
    switch (res) {
      case ApiSuccess<OmniCommentItem>(:final data):
        _composerController.clear();
        setState(() {
          _pendingImagePaths.clear();
          _showEmotePicker = false;
          _replyTarget = _activeThreadRoot;
          _totalCount += 1;
          if (rootRpid != null && rootRpid > 0) {
            final existing = _expandedSubReplies[rootRpid] ??
                _items
                    .where((e) => e.rpid == rootRpid)
                    .expand((e) => e.previewReplies)
                    .toList();
            _expandedSubReplies[rootRpid] = <OmniCommentItem>[
              ...existing,
              data,
            ];
          } else {
            _items = <OmniCommentItem>[data, ..._items];
          }
        });
        if (mounted) {
          widget.onTotalCountChanged?.call(_totalCount);
        }
      case ApiFailure<OmniCommentItem>(:final message):
        _showSnack(message);
    }
  }

  void _toggleSortMode() {
    setState(() {
      _sort = _sort == CommentSortMode.hot
          ? CommentSortMode.latest
          : CommentSortMode.hot;
    });
    _loadInitial();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  bool _isVideoAuthor(int mid) =>
      widget.videoAuthorMid != null &&
      widget.videoAuthorMid! > 0 &&
      mid == widget.videoAuthorMid;

  Future<void> _openImageLightbox(
    List<OmniCommentPicture> pictures,
    int initialIndex,
  ) async {
    var currentIndex = initialIndex;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final pic = pictures[currentIndex];
          return Dialog.fullscreen(
            backgroundColor: Colors.black87,
            child: Stack(
              children: [
                Center(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4.0,
                    child: Image.network(
                      pic.imgSrc,
                      headers: _biliHeaders,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const BiliSvg(
                        'ui/image_line',
                        size: 42,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: IconButton(
                    icon: const BiliSvg(
                      'ui/xmark_close_line',
                      size: 20,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                if (pictures.length > 1)
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: currentIndex > 0
                                ? () => setDlgState(() => currentIndex--)
                                : null,
                            icon: BiliSvg(
                              'ui/arrow_left_narrow_line',
                              size: 22,
                              color: currentIndex > 0
                                  ? Colors.white
                                  : Colors.white38,
                            ),
                          ),
                          Text(
                            '${currentIndex + 1} / ${pictures.length}',
                            style: const TextStyle(color: Colors.white),
                          ),
                          IconButton(
                            onPressed: currentIndex < pictures.length - 1
                                ? () => setDlgState(() => currentIndex++)
                                : null,
                            icon: BiliSvg(
                              'ui/arrow_right_narrow_line',
                              size: 22,
                              color: currentIndex < pictures.length - 1
                                  ? Colors.white
                                  : Colors.white38,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.aid <= 0) {
      return const OmniStateView.loading(
        title: '等待视频元数据...',
        subtitle: '正在解析视频 AV 号后加载评论区',
      );
    }

    final threadRoot = _activeThreadRoot;
    final theme = Theme.of(context);
    final Widget baseContent = threadRoot != null
        ? Column(
            children: [
              _buildThreadHeader(context),
              const Divider(height: 1),
              Expanded(child: _buildThreadDetailBody(context, threadRoot)),
              const Divider(height: 1),
              _buildComposer(),
            ],
          )
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
                child: Row(
                  children: [
                    Text(
                      '评论 (${OmniVideoItem.formatCount(_totalCount)})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      key: const Key('comment_sort_toggle'),
                      onPressed: _toggleSortMode,
                      icon: BiliSvg(
                        'ui/list_sort_line',
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(_sort == CommentSortMode.hot ? '按热度' : '按时间'),
                    ),
                    IconButton(
                      tooltip: '刷新评论',
                      icon: BiliSvg(
                        'ui/arrow_refresh_line',
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: _isLoading ? null : _loadInitial,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: _buildBody()),
              const Divider(height: 1),
              _buildComposer(),
            ],
          );

    final activeDialog = _activeDialogState;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        baseContent,
        if (activeDialog != null)
          Positioned.fill(
            child: _buildLocalCommentDialogOverlay(context, activeDialog),
          ),
      ],
    );
  }

  Widget _buildLocalCommentDialogOverlay(
    BuildContext context,
    _CommentDialogSession session,
  ) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _closeCommentDialog,
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const Key('comment_dialog_scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: _closeCommentDialog,
              child: FadeTransition(
                opacity: _dialogCurve,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.30),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Align(
                alignment: Alignment.center,
                child: FadeTransition(
                  opacity: _dialogCurve,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.96,
                      end: 1.0,
                    ).animate(_dialogCurve),
                    child: _OmniCommentDialogModal(
                      key: ValueKey<int>(session.target.rpid),
                      aid: widget.aid,
                      commentType: widget.commentType,
                      rootRpid: session.rootRpid,
                      target: session.target,
                      initialItems: session.initialItems,
                      videoAuthorMid: widget.videoAuthorMid ?? 0,
                      apiService: widget.apiService,
                      onClose: _closeCommentDialog,
                      onUserTap: widget.onUserTap,
                      onImageTap: _openImageLightbox,
                      messageBuilder: _buildFormattedMessage,
                      onCopy: _copyComment,
                      onLikeToggle: (item) => _toggleCommentLike(
                        item,
                        parentRootRpid: session.rootRpid,
                      ),
                      onReplyCreated: (created) {
                        if (!mounted) return;
                        setState(() {
                          final current =
                              _expandedSubReplies[session.rootRpid] ??
                                  <OmniCommentItem>[];
                          if (!current.any((e) => e.rpid == created.rpid)) {
                            _expandedSubReplies[session.rootRpid] =
                                <OmniCommentItem>[...current, created];
                          }
                        });
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThreadHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('comment_thread_back'),
            onPressed: _closeThreadDetail,
            icon: BiliSvg(
              'ui/arrow_left_line',
              size: 18,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            label: Text(
              '详情',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildThreadDetailBody(BuildContext context, OmniCommentItem root) {
    final scheme = Theme.of(context).colorScheme;
    final subReplies = _expandedSubReplies[root.rpid] ?? root.previewReplies;
    final isLoadingSubs = _loadingSubRpids.contains(root.rpid);
    final totalSubCount =
        root.replyCount > subReplies.length ? root.replyCount : subReplies.length;

    return Stack(
      children: [
        ListView(
          controller: _threadScrollController,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 64),
          children: [
            _buildOfficialCommentRow(
              context,
              item: root,
              isRootInDetail: true,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '相关回复共 $totalSubCount 条',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
            if (isLoadingSubs && subReplies.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else
              for (var i = 0; i < subReplies.length; i++) ...[
                _buildOfficialCommentRow(
                  context,
                  item: subReplies[i],
                  parentRootRpid: root.rpid,
                ),
                if (i < subReplies.length - 1)
                  Divider(
                    height: 20,
                    thickness: 0.6,
                    color: OmniThemeTokens.hairlineColor(context),
                  ),
              ],
          ],
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: Material(
            color: scheme.surfaceContainerHigh,
            elevation: 2,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                if (_threadScrollController.hasClients) {
                  _threadScrollController.animateTo(
                    0,
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BiliSvg(
                      'ui/arrow_up_triangle_fill',
                      size: 16,
                      color: scheme.onSurface,
                    ),
                    Text(
                      '顶部',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading && _items.isEmpty) {
      return const OmniStateView.loading(title: '正在加载评论...');
    }
    if (_error != null && _items.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '评论加载失败',
        subtitle: _error!,
        actionLabel: '重试',
        onAction: _loadInitial,
      );
    }
    if (_items.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/bubble_comment_line',
        title: '暂无评论',
        subtitle: '来发第一条友善评论吧',
      );
    }

    final filter = OmniCardActionScope.maybeOf(context)?.contentFilter;
    if (filter == null) {
      return _buildCommentList(context, _items);
    }
    return ListenableBuilder(
      listenable: filter,
      builder: (context, _) {
        final visibleItems = filter.filterComments(_items);
        return _buildCommentList(context, visibleItems);
      },
    );
  }

  Widget _buildCommentList(
    BuildContext context,
    List<OmniCommentItem> visibleItems,
  ) {
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      itemCount: visibleItems.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => Divider(
        height: 1,
        thickness: 1.0,
        indent: 44,
        color: OmniThemeTokens.hairlineColor(context),
      ),
      itemBuilder: (context, index) {
        if (index >= visibleItems.length) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _isLoadingMore
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: _loadMore,
                      child: const Text('加载更多评论'),
                    ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: _buildCommentTile(visibleItems[index]),
        );
      },
    );
  }

  Widget _buildCommentTile(OmniCommentItem item) {
    final subReplies = _expandedSubReplies[item.rpid] ?? item.previewReplies;
    final hasThread = subReplies.isNotEmpty || item.replyCount > 0;
    final replyLabelCount =
        item.replyCount > subReplies.length ? item.replyCount : subReplies.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildOfficialCommentRow(context, item: item),
        if (hasThread)
          Container(
            margin: const EdgeInsets.only(left: 44, top: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: OmniThemeTokens.softFillColor(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < subReplies.take(2).length; i++) ...[
                  _buildCompactPreviewRow(context, subReplies[i]),
                  if (i < subReplies.take(2).length - 1)
                    const SizedBox(height: 6),
                ],
                Padding(
                  padding: EdgeInsets.only(
                    top: subReplies.isNotEmpty ? 6 : 0,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () => _openThreadDetail(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '展开 $replyLabelCount 条回复',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 2),
                          BiliSvg(
                            'ui/arrow_right_narrow_line',
                            size: 14,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCompactPreviewRow(BuildContext context, OmniCommentItem sub) {
    final scheme = Theme.of(context).colorScheme;
    final authorColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF7CB7FF)
        : const Color(0xFF008AC5);

    return Text.rich(
      TextSpan(
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: scheme.onSurface,
              height: 1.55,
            ),
        children: [
          TextSpan(
            text: sub.authorName,
            style: TextStyle(
              color: authorColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const TextSpan(text: '：'),
          ..._buildEmoteSpans(context, sub.message, sub.emotes),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildOfficialCommentRow(
    BuildContext context, {
    required OmniCommentItem item,
    int? parentRootRpid,
    bool isRootInDetail = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final metaParts = <String>[
      if (item.timeDesc.isNotEmpty) item.timeDesc,
      if (item.location.isNotEmpty) item.location,
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: widget.onUserTap != null && item.authorMid > 0
              ? () => widget.onUserTap!(item.authorMid, item.authorName)
              : null,
          child: MouseRegion(
            cursor: widget.onUserTap != null && item.authorMid > 0
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            child: ClipOval(
              child: Container(
                width: 34,
                height: 34,
                color: OmniThemeTokens.softFillColor(context),
                child: item.authorFace.isNotEmpty
                    ? Image.network(
                        item.authorFace,
                        headers: _biliHeaders,
                        width: 34,
                        height: 34,
                        cacheWidth: 96,
                        fit: BoxFit.cover,
                        isAntiAlias: true,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, _, _) => Center(
                          child: BiliSvg(
                            'ui/person_me_line',
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : Center(
                        child: BiliSvg(
                          'ui/person_me_line',
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: widget.onUserTap != null && item.authorMid > 0
                        ? () => widget.onUserTap!(
                              item.authorMid,
                              item.authorName,
                            )
                        : null,
                    child: MouseRegion(
                      cursor: widget.onUserTap != null && item.authorMid > 0
                          ? SystemMouseCursors.click
                          : SystemMouseCursors.basic,
                      child: Text(
                        item.authorName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface.withValues(alpha: 0.78),
                            ),
                      ),
                    ),
                  ),
                  if (item.authorLevel > 0)
                    BiliLevelBadge(level: item.authorLevel, height: 14),
                  if (_isVideoAuthor(item.authorMid))
                    const BiliUpBadge(filled: true),
                  if (item.isTop)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '置顶',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.timeDesc.isNotEmpty)
                      Text(
                        item.timeDesc,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.68),
                            ),
                      ),
                    if (item.timeDesc.isNotEmpty && item.location.isNotEmpty)
                      const SizedBox(width: 12),
                    if (item.location.isNotEmpty)
                      Text(
                        item.location,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.68),
                            ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              _buildFormattedMessage(context, item),
              if (item.pictures.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < item.pictures.length; i++)
                      GestureDetector(
                        onTap: () => _openImageLightbox(item.pictures, i),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            item.pictures[i].imgSrc,
                            headers: _biliHeaders,
                            width: 84,
                            height: 84,
                            cacheWidth: 200,
                            fit: BoxFit.cover,
                            isAntiAlias: true,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => Container(
                              width: 84,
                              height: 84,
                              color: OmniThemeTokens.softFillColor(context),
                              child: Center(
                                child: BiliSvg(
                                  'ui/image_line',
                                  size: 22,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _toggleCommentLike(
                      item,
                      parentRootRpid: parentRootRpid,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BiliLikeIcon(
                            size: 16,
                            color: item.isLiked
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            filled: item.isLiked,
                          ),
                          if (item.likeCount > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              OmniVideoItem.formatCount(item.likeCount),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: item.isLiked
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    key: Key('comment_dislike_${item.rpid}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _toggleCommentDislike(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: BiliSvg(
                        'bilibili/comment-dislike',
                        size: 15,
                        color: _dislikedRpids.contains(item.rpid)
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!isRootInDetail)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(() => _replyTarget = item),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: BiliSvg(
                          'ui/bubble_comment_line',
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  InkWell(
                    key: Key('comment_copy_${item.rpid}'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _copyComment(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: BiliSvg(
                        'ui/copy_line',
                        size: 15,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (widget.currentUserMid > 0 &&
                      item.authorMid == widget.currentUserMid) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      key: Key('comment_delete_${item.rpid}'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _deleteComment(
                        item,
                        parentRootRpid: parentRootRpid,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: BiliSvg(
                          'ui/trash_delete_line',
                          size: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (parentRootRpid != null) ...[
                    const SizedBox(width: 12),
                    InkWell(
                      key: Key('comment_view_dialog_${item.rpid}'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _openCommentDialog(
                        item,
                        rootRpid: parentRootRpid,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          '查看对话',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: scheme.primary.withValues(alpha: 0.88),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFormattedMessage(BuildContext context, OmniCommentItem item) {
    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          height: 1.55,
          color: Theme.of(context).colorScheme.onSurface,
        );
    final mentionColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF53B8F2)
        : const Color(0xFF008AC5);

    return _MentionMessageText(
      message: item.message,
      baseStyle: baseStyle,
      mentionColor: mentionColor,
      atNameToMid: item.atNameToMid,
      onUserTap: widget.onUserTap,
      emoteSpanBuilder: (segment) =>
          _buildEmoteSpans(context, segment, item.emotes),
    );
  }

  List<InlineSpan> _buildEmoteSpans(
    BuildContext context,
    String text,
    Map<String, OmniCommentEmote> localEmotes,
  ) {
    final spans = <InlineSpan>[];
    final exp = RegExp(r'\[[^\[\]]+\]');
    var last = 0;

    for (final m in exp.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      final token = m.group(0)!;
      final emote = localEmotes[token] ?? _globalEmoteMap[token];
      if (emote != null && emote.url.isNotEmpty) {
        final sz = emote.size >= 2 ? 38.0 : 20.0;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Image.network(
                emote.url,
                headers: _biliHeaders,
                width: sz,
                height: sz,
                cacheWidth: 96,
                fit: BoxFit.contain,
                isAntiAlias: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => Text(token),
              ),
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: token));
      }
      last = m.end;
    }

    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text));
    }
    return spans;
  }

  Widget _buildComposer() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: OmniGlassSurface(
        key: const Key('comment_composer_glass'),
        borderRadius: BorderRadius.circular(18),
        enableBlur: false,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyTarget != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '回复 @${_replyTarget!.authorName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                          ),
                    ),
                  ),
                  IconButton(
                    icon: BiliSvg(
                      'ui/xmark_close_line',
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => setState(() => _replyTarget = null),
                  ),
                ],
              ),
            ),
          if (_pendingImagePaths.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                height: 60,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _pendingImagePaths.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final path = _pendingImagePaths[i];
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(path),
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 60,
                              height: 60,
                              color: OmniThemeTokens.softFillColor(context),
                              child: Center(
                                child: BiliSvg(
                                  'ui/image_line',
                                  size: 20,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: InkWell(
                            onTap: () => setState(
                              () => _pendingImagePaths.removeAt(i),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const BiliSvg(
                                'ui/xmark_close_line',
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          if (_showEmotePicker) _buildEmoteDrawer(context),
          Row(
            children: [
              IconButton(
                key: const Key('comment_emote_button'),
                tooltip: '表情包',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                icon: BiliSvg(
                  _showEmotePicker
                      ? 'ui/emoji_circle_fill'
                      : 'ui/emoji_circle_line',
                  size: 20,
                  color: _showEmotePicker
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                onPressed: () =>
                    setState(() => _showEmotePicker = !_showEmotePicker),
              ),
              IconButton(
                key: const Key('comment_image_button'),
                tooltip: '添加图片',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                icon: BiliSvg(
                  'ui/image_line',
                  size: 20,
                  color: _pendingImagePaths.isNotEmpty
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                onPressed: _pickImages,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  key: const Key('comment_composer_field'),
                  controller: _composerController,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submitComment(),
                  decoration: const InputDecoration(
                    hintText: '发一条友善的评论...',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('comment_send_button'),
                onPressed: _isSubmitting ? null : _submitComment,
                child: Text(_isSubmitting ? '发送中' : '发送'),
              ),
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildEmoteDrawer(BuildContext context) {
    final pkg = _emotePackages.isEmpty
        ? null
        : _emotePackages[_selectedEmotePkg.clamp(0, _emotePackages.length - 1)];
    return Container(
      height: 150,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: OmniThemeTokens.softFillColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: OmniThemeTokens.hairlineColor(context)),
      ),
      child: _emotePackages.isEmpty
          ? const Center(
              child: Text(
                '暂无可用表情包（登录后同步账号表情）',
                style: TextStyle(fontSize: 12),
              ),
            )
          : Column(
              children: [
                SizedBox(
                  height: 32,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: OmniSegmentedBar<int>(
                      compact: true,
                      items: <OmniSegmentedItem<int>>[
                        for (var i = 0; i < _emotePackages.length; i++)
                          OmniSegmentedItem<int>(
                            value: i,
                            label: _emotePackages[i].text,
                          ),
                      ],
                      selectedValue: _selectedEmotePkg,
                      onChanged: (i) => setState(() => _selectedEmotePkg = i),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 42,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: pkg?.emotes.length ?? 0,
                    itemBuilder: (_, i) {
                      final e = pkg!.emotes[i];
                      return Tooltip(
                        message: e.text,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => _insertEmote(e.text),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Image.network(
                              e.url,
                              headers: _biliHeaders,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  e.text,
                                  style: const TextStyle(fontSize: 9),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _MentionMessageText extends StatefulWidget {
  final String message;
  final TextStyle? baseStyle;
  final Color mentionColor;
  final Map<String, int> atNameToMid;
  final void Function(int mid, String uname)? onUserTap;
  final List<InlineSpan> Function(String segment) emoteSpanBuilder;

  const _MentionMessageText({
    required this.message,
    required this.baseStyle,
    required this.mentionColor,
    required this.atNameToMid,
    required this.onUserTap,
    required this.emoteSpanBuilder,
  });

  @override
  State<_MentionMessageText> createState() => _MentionMessageTextState();
}

class _MentionMessageTextState extends State<_MentionMessageText> {
  static final RegExp _mentionExp = RegExp(r'@[^\s:：@]+');
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    var last = 0;

    for (final m in _mentionExp.allMatches(widget.message)) {
      if (m.start > last) {
        spans.addAll(
          widget.emoteSpanBuilder(widget.message.substring(last, m.start)),
        );
      }
      final rawToken = m.group(0)!;
      final uname = rawToken.substring(1);
      final mid = widget.atNameToMid[uname] ?? 0;

      TapGestureRecognizer? recognizer;
      if (widget.onUserTap != null && uname.isNotEmpty) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onUserTap!(mid, uname);
        _recognizers.add(recognizer);
      }

      spans.add(
        TextSpan(
          text: rawToken,
          style: TextStyle(
            color: widget.mentionColor,
            fontWeight: FontWeight.w500,
          ),
          recognizer: recognizer,
          mouseCursor: recognizer != null
              ? SystemMouseCursors.click
              : MouseCursor.defer,
        ),
      );
      last = m.end;
    }

    if (last < widget.message.length) {
      spans.addAll(widget.emoteSpanBuilder(widget.message.substring(last)));
    }

    return Text.rich(
      TextSpan(style: widget.baseStyle, children: spans),
    );
  }
}

/// Edition A Apple Music-style floating conversation modal opened from
/// sub-comment「查看对话」actions.
class _OmniCommentDialogModal extends StatefulWidget {
  final int aid;
  final int commentType;
  final int rootRpid;
  final OmniCommentItem target;
  final List<OmniCommentItem> initialItems;
  final int videoAuthorMid;
  final BiliApiService apiService;
  final VoidCallback onClose;
  final void Function(int mid, String uname)? onUserTap;
  final void Function(List<OmniCommentPicture> pictures, int initialIndex)
      onImageTap;
  final Widget Function(BuildContext context, OmniCommentItem item)
      messageBuilder;
  final Future<void> Function(OmniCommentItem item) onCopy;
  final Future<void> Function(OmniCommentItem item) onLikeToggle;
  final ValueChanged<OmniCommentItem> onReplyCreated;

  const _OmniCommentDialogModal({
    super.key,
    required this.aid,
    required this.commentType,
    required this.rootRpid,
    required this.target,
    required this.initialItems,
    required this.videoAuthorMid,
    required this.apiService,
    required this.onClose,
    this.onUserTap,
    required this.onImageTap,
    required this.messageBuilder,
    required this.onCopy,
    required this.onLikeToggle,
    required this.onReplyCreated,
  });

  @override
  State<_OmniCommentDialogModal> createState() =>
      _OmniCommentDialogModalState();
}

class _OmniCommentDialogModalState extends State<_OmniCommentDialogModal> {
  static const Map<String, String> _biliHeaders = <String, String>{
    'referer': BiliEndpoints.biliReferer,
    'user-agent': BiliEndpoints.pcUserAgent,
  };

  late List<OmniCommentItem> _items;
  late OmniCommentItem _replyTarget;
  final TextEditingController _composerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isLoadingRemote = false;
  bool _isSending = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _items = List<OmniCommentItem>.from(widget.initialItems);
    _replyTarget = widget.target;
    if (widget.target.dialog > 0 &&
        widget.apiService is BiliCommentDialogApi) {
      unawaited(_fetchRemoteDialog());
    }
  }

  @override
  void dispose() {
    _composerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchRemoteDialog() async {
    final BiliApiService rawApi = widget.apiService;
    if (rawApi is! BiliCommentDialogApi) return;
    final BiliCommentDialogApi dialogApi = rawApi as BiliCommentDialogApi;
    setState(() => _isLoadingRemote = true);
    final result = await dialogApi.fetchCommentDialog(
      aid: widget.aid,
      rootRpid: widget.rootRpid,
      dialogId: widget.target.dialog,
      type: widget.commentType,
    );
    if (!mounted) return;
    setState(() {
      _isLoadingRemote = false;
      if (result is ApiSuccess<List<OmniCommentItem>> &&
          result.data.isNotEmpty) {
        final merged = <OmniCommentItem>[...result.data];
        if (!merged.any((e) => e.rpid == widget.target.rpid)) {
          merged.add(widget.target);
        }
        _items = merged;
      }
    });
  }

  Future<void> _handleLike(OmniCommentItem item) async {
    final targetLiked = !item.isLiked;
    final optimistic = item.copyWith(
      isLiked: targetLiked,
      likeCount: (item.likeCount + (targetLiked ? 1 : -1)).clamp(0, 1 << 30),
    );
    setState(() {
      _items = [
        for (final c in _items)
          if (c.rpid == item.rpid) optimistic else c,
      ];
    });
    await widget.onLikeToggle(item);
  }

  Future<void> _sendReply() async {
    final raw = _composerController.text.trim();
    if (raw.isEmpty || _isSending) return;
    final msg = _replyTarget.authorName.isNotEmpty &&
            !raw.startsWith('回复 @')
        ? '回复 @${_replyTarget.authorName} :$raw'
        : raw;
    setState(() {
      _isSending = true;
      _statusMessage = null;
    });
    final res = await widget.apiService.addComment(
      aid: widget.aid,
      message: msg,
      rootRpid: widget.rootRpid,
      parentRpid: _replyTarget.rpid,
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    switch (res) {
      case ApiSuccess<OmniCommentItem>(:final data):
        _composerController.clear();
        setState(() {
          if (!_items.any((e) => e.rpid == data.rpid)) {
            _items = <OmniCommentItem>[..._items, data];
          }
          _statusMessage = '回复已发送';
        });
        widget.onReplyCreated(data);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            unawaited(
              _scrollController.animateTo(
                _scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              ),
            );
          }
        });
      case ApiFailure<OmniCommentItem>(:final message):
        setState(() => _statusMessage = message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceBg = isDark ? const Color(0xFF1A1D24) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFFE5E7EB);

    return SizedBox(
      width: double.infinity,
      child: Material(
        key: const Key('comment_dialog_modal'),
        color: surfaceBg,
        elevation: 16,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
              child: Row(
                children: [
                  Text(
                    '查看对话',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: OmniThemeTokens.softFillColor(context),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '共 ${_items.length} 条对话',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_isLoadingRemote) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    key: const Key('comment_dialog_close_btn'),
                    tooltip: '关闭',
                    onPressed: widget.onClose,
                    icon: BiliSvg(
                      'ui/xmark_close_line',
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),
            // Chronological conversation thread with vertical connector line
            Flexible(
              child: ListView.builder(
                controller: _scrollController,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final isTarget = item.rpid == widget.target.rpid;
                      final isLast = index == _items.length - 1;
                      final isUp = widget.videoAuthorMid > 0 &&
                          item.authorMid == widget.videoAuthorMid;

                      return Stack(
                        children: [
                          if (!isLast)
                            Positioned(
                              left: 25,
                              top: 40,
                              bottom: 0,
                              child: Container(
                                width: 2,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      isTarget
                                          ? scheme.primary
                                              .withValues(alpha: 0.55)
                                          : borderColor,
                                      borderColor,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          Container(
                            margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
                            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                            decoration: BoxDecoration(
                              color: isTarget
                                  ? scheme.primary.withValues(
                                      alpha: isDark ? 0.14 : 0.06,
                                    )
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              border: isTarget
                                  ? Border.all(
                                      color: scheme.primary
                                          .withValues(alpha: 0.28),
                                    )
                                  : null,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GestureDetector(
                                  onTap: widget.onUserTap != null &&
                                          item.authorMid > 0
                                      ? () => widget.onUserTap!(
                                            item.authorMid,
                                            item.authorName,
                                          )
                                      : null,
                                  child: ClipOval(
                                    child: item.authorFace.isNotEmpty
                                        ? Image.network(
                                            item.authorFace,
                                            headers: _biliHeaders,
                                            width: 32,
                                            height: 32,
                                            cacheWidth: 96,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) =>
                                                _buildFallbackAvatar(
                                              item,
                                              scheme,
                                            ),
                                          )
                                        : _buildFallbackAvatar(item, scheme),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          GestureDetector(
                                            onTap: widget.onUserTap != null &&
                                                    item.authorMid > 0
                                                ? () => widget.onUserTap!(
                                                      item.authorMid,
                                                      item.authorName,
                                                    )
                                                : null,
                                            child: Text(
                                              item.authorName,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: isUp
                                                    ? scheme.primary
                                                    : scheme.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (isUp) const BiliUpBadge(),
                                          if (item.authorLevel > 0)
                                            BiliLevelBadge(
                                              level: item.authorLevel,
                                              height: 14,
                                            ),
                                          if (isTarget)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1,
                                              ),
                                              decoration: BoxDecoration(
                                                color: scheme.primary
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '当前查看',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: scheme.primary,
                                                ),
                                              ),
                                            ),
                                          if (item.timeDesc.isNotEmpty)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  item.timeDesc,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: scheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.72),
                                                  ),
                                                ),
                                                if (item.location.isNotEmpty) ...[
                                                  const SizedBox(width: 12),
                                                  Text(
                                                    item.location,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: scheme
                                                          .onSurfaceVariant
                                                          .withValues(
                                                            alpha: 0.72,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      widget.messageBuilder(context, item),
                                      if (item.pictures.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (var i = 0;
                                                i < item.pictures.length;
                                                i++)
                                              GestureDetector(
                                                onTap: () => widget.onImageTap(
                                                  item.pictures,
                                                  i,
                                                ),
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  child: Image.network(
                                                    item.pictures[i].imgSrc,
                                                    headers: _biliHeaders,
                                                    width: 72,
                                                    height: 72,
                                                    cacheWidth: 180,
                                                    fit: BoxFit.cover,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            onTap: () =>
                                                unawaited(_handleLike(item)),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 2,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  BiliLikeIcon(
                                                    size: 14.5,
                                                    filled: item.isLiked,
                                                    color: item.isLiked
                                                        ? scheme.primary
                                                        : scheme
                                                            .onSurfaceVariant,
                                                  ),
                                                  if (item.likeCount > 0) ...[
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      OmniVideoItem.formatCount(
                                                        item.likeCount,
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: item.isLiked
                                                            ? scheme.primary
                                                            : scheme
                                                                .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            onTap: () => setState(
                                              () => _replyTarget = item,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 2,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  BiliSvg(
                                                    'ui/bubble_comment_line',
                                                    size: 14,
                                                    color: _replyTarget.rpid ==
                                                            item.rpid
                                                        ? scheme.primary
                                                        : scheme
                                                            .onSurfaceVariant,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '回复',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          _replyTarget.rpid ==
                                                                  item.rpid
                                                              ? scheme.primary
                                                              : scheme
                                                                  .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            onTap: () => unawaited(
                                              widget.onCopy(item),
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 2,
                                              ),
                                              child: BiliSvg(
                                                'ui/copy_line',
                                                size: 14,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                // Bottom inline reply composer
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF14171E)
                        : const Color(0xFFF8FAFC),
                    border: Border(top: BorderSide(color: borderColor)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_statusMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6, left: 4),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('comment_dialog_reply_input'),
                              controller: _composerController,
                              onSubmitted: (_) => unawaited(_sendReply()),
                              style: const TextStyle(fontSize: 13),
                              decoration: InputDecoration(
                                hintText:
                                    '回复 @${_replyTarget.authorName} 参与对话...',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                filled: true,
                                fillColor: surfaceBg,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(999),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(999),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 34,
                            child: FilledButton(
                              key: const Key('comment_dialog_send_btn'),
                              onPressed: _isSending
                                  ? null
                                  : () => unawaited(_sendReply()),
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('发送'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  }

  Widget _buildFallbackAvatar(OmniCommentItem item, ColorScheme scheme) {
    return Container(
      width: 32,
      height: 32,
      color: scheme.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        item.authorName.isNotEmpty ? item.authorName.characters.first : 'B',
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
