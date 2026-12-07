import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/social_message.dart';
import '../../core/models/video_item.dart';
import '../../core/network/bili_api_service.dart';
import '../../core/network/bili_endpoints.dart';
import '../theme/omni_theme.dart';
import '../widgets/bili_icons.dart';
import '../widgets/omni_state_view.dart';
import '../widgets/omni_window_chrome.dart';
import 'user_space_page.dart';

/// Social message center hosting Reply / @Me / Like / System / Whisper IM
/// with tab caching, auto-scroll on whisper send/open, clickable talker space,
/// and compact-viewport responsiveness.
class MessageCenterPage extends StatefulWidget {
  final BiliApiService apiService;
  final int currentUserMid;
  final void Function(OmniVideoItem item) onVideoTap;
  final bool enableNativeFullscreen;

  const MessageCenterPage({
    super.key,
    required this.apiService,
    required this.currentUserMid,
    required this.onVideoTap,
    this.enableNativeFullscreen = true,
  });

  @override
  State<MessageCenterPage> createState() => _MessageCenterPageState();
}

class _MessageCenterPageState extends State<MessageCenterPage> {
  int _tabIndex = 0; // 0:回复 1:@我 2:点赞 3:系统 4:私信

  final Map<int, List<OmniMessageFeedItem>> _feedCache =
      <int, List<OmniMessageFeedItem>>{};
  List<OmniMessageFeedItem> _feedItems = const <OmniMessageFeedItem>[];
  bool _loadingFeed = false;
  String? _feedError;

  List<OmniWhisperSession> _sessions = const <OmniWhisperSession>[];
  bool _loadingSessions = false;
  String? _sessionError;
  OmniWhisperSession? _activeSession;

  List<OmniWhisperMessage> _messages = const <OmniWhisperMessage>[];
  bool _loadingMessages = false;
  final TextEditingController _whisperInputController = TextEditingController();
  final ScrollController _whisperScrollController = ScrollController();
  bool _sendingWhisper = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentTab();
  }

  @override
  void dispose() {
    _whisperInputController.dispose();
    _whisperScrollController.dispose();
    super.dispose();
  }

  void _scrollWhisperToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_whisperScrollController.hasClients) return;
      _whisperScrollController.jumpTo(
        _whisperScrollController.position.maxScrollExtent,
      );
    });
  }

  Future<void> _loadCurrentTab({bool forceRefresh = false}) async {
    if (_tabIndex == 4) {
      await _loadSessions();
      return;
    }
    final targetTab = _tabIndex;
    final cached = _feedCache[targetTab];
    if (!forceRefresh && cached != null) {
      setState(() {
        _feedItems = cached;
        _feedError = null;
        _loadingFeed = false;
      });
      return;
    }

    setState(() {
      _loadingFeed = true;
      _feedError = null;
      if (cached == null) {
        _feedItems = const <OmniMessageFeedItem>[];
      }
    });
    final res = switch (targetTab) {
      0 => await widget.apiService.fetchReplyMessages(),
      1 => await widget.apiService.fetchAtMessages(),
      2 => await widget.apiService.fetchLikeMessages(),
      _ => await widget.apiService.fetchSystemMessages(),
    };
    if (!mounted) return;
    setState(() {
      _loadingFeed = false;
      switch (res) {
        case ApiSuccess<List<OmniMessageFeedItem>>(:final data):
          _feedCache[targetTab] = data;
          if (_tabIndex == targetTab) {
            _feedItems = data;
          }
        case ApiFailure<List<OmniMessageFeedItem>>(:final message):
          if (_tabIndex == targetTab) {
            _feedError = message;
          }
      }
    });
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loadingSessions = true;
      _sessionError = null;
    });
    final res = await widget.apiService.fetchWhisperSessions();
    if (!mounted) return;
    setState(() {
      _loadingSessions = false;
      switch (res) {
        case ApiSuccess<List<OmniWhisperSession>>(:final data):
          _sessions = data;
          if (_activeSession == null && data.isNotEmpty) {
            unawaited(_openSession(data.first));
          }
        case ApiFailure<List<OmniWhisperSession>>(:final message):
          _sessionError = message;
      }
    });
  }

  Future<void> _openSession(OmniWhisperSession session) async {
    setState(() {
      _activeSession = session;
      _loadingMessages = true;
    });
    final res = await widget.apiService.fetchWhisperMessages(
      talkerId: session.talkerId,
    );
    if (!mounted) return;
    setState(() {
      _loadingMessages = false;
      if (res is ApiSuccess<List<OmniWhisperMessage>>) {
        _messages = res.data;
      }
    });
    _scrollWhisperToBottom();
    if (session.unreadCount > 0 && session.lastMsgSeqno > 0) {
      unawaited(
        widget.apiService.ackWhisperSession(
          talkerId: session.talkerId,
          ackSeqno: session.lastMsgSeqno,
        ),
      );
    }
  }

  Future<void> _sendWhisper() async {
    final session = _activeSession;
    final text = _whisperInputController.text.trim();
    if (session == null || text.isEmpty || _sendingWhisper) return;
    setState(() => _sendingWhisper = true);
    final res = await widget.apiService.sendWhisperMessage(
      senderUid: widget.currentUserMid,
      receiverId: session.talkerId,
      content: text,
    );
    if (!mounted) return;
    setState(() => _sendingWhisper = false);
    if (res is ApiSuccess<bool>) {
      _whisperInputController.clear();
      setState(() {
        _messages = <OmniWhisperMessage>[
          ..._messages,
          OmniWhisperMessage(
            msgKey: DateTime.now().microsecondsSinceEpoch,
            senderUid: widget.currentUserMid,
            receiverId: session.talkerId,
            msgType: 1,
            text: text,
            timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ),
        ];
      });
      _scrollWhisperToBottom();
    } else if (res is ApiFailure<bool>) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  void _openTalkerSpace(OmniWhisperSession session) {
    if (session.talkerId <= 0 && session.talkerName.trim().isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserSpacePage(
          apiService: widget.apiService,
          mid: session.talkerId,
          uname: session.talkerName,
          enableNativeWindowControls: widget.enableNativeFullscreen,
          onLoginRequested: () => ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请先在首页左下角扫码登录')),
          ),
          onVideoTap: (video) {
            Navigator.of(context).pop();
            widget.onVideoTap(video);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hairline = OmniThemeTokens.hairlineColor(context);
    final tabs = <({String keyName, String label, String svg, int idx})>[
      (
        keyName: 'msg_tab_reply',
        label: '回复我的',
        svg: 'ui/bubble_comment_line',
        idx: 0,
      ),
      (
        keyName: 'msg_tab_at',
        label: '@ 我的',
        svg: 'ui/person_user_info_line',
        idx: 1,
      ),
      (
        keyName: 'msg_tab_like',
        label: '收到的赞',
        svg: 'ui/hand_thumbsup_line',
        idx: 2,
      ),
      (
        keyName: 'msg_tab_sys',
        label: '系统通知',
        svg: 'ui/info_help_circle_line',
        idx: 3,
      ),
      (
        keyName: 'msg_tab_whisper',
        label: '私信聊天',
        svg: 'ui/envelope_message_line',
        idx: 4,
      ),
    ];

    return Scaffold(
      body: Column(
        children: [
          OmniWindowTitleBar(
            useGlass: true,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            borderRadius: BorderRadius.circular(20),
            boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
            enableNativeWindowControls: widget.enableNativeFullscreen,
            leading: OmniBackButton(
              onPressed: () => Navigator.of(context).pop(),
            ),
            center: Text(
              '消息中心',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: IconButton(
              key: const Key('msg_refresh_btn'),
              tooltip: '刷新消息',
              icon: BiliSvg(
                'ui/arrow_refresh_line',
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => unawaited(_loadCurrentTab(forceRefresh: true)),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final navWidth = constraints.maxWidth < 820 ? 136.0 : 180.0;
                final sessionWidth =
                    constraints.maxWidth < 820 ? 168.0 : 240.0;
                return Row(
                  children: [
                    Container(
                      width: navWidth,
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: hairline)),
                      ),
                      child: ListView(
                        padding: const EdgeInsets.all(8),
                        children: [
                          for (final t in tabs)
                            ListTile(
                              key: Key(t.keyName),
                              dense: constraints.maxWidth < 820,
                              selected: _tabIndex == t.idx,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              leading: BiliSvg(
                                t.svg,
                                size: 17,
                                color: _tabIndex == t.idx
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(
                                t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _tabIndex == t.idx
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              onTap: () {
                                if (_tabIndex == t.idx) return;
                                setState(() => _tabIndex = t.idx);
                                unawaited(_loadCurrentTab());
                              },
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _tabIndex == 4
                          ? _buildWhisperView(theme, hairline, sessionWidth)
                          : _buildFeedView(theme),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar(String url, String fallbackSvg, {double radius = 18}) {
    final size = radius * 2;
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: OmniThemeTokens.softFillColor(context),
        child: url.isNotEmpty
            ? Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: 96,
                headers: const <String, String>{
                  'Referer': 'https://www.bilibili.com/',
                  'User-Agent': BiliEndpoints.pcUserAgent,
                },
                errorBuilder: (_, _, _) => Center(
                  child: BiliSvg(fallbackSvg, size: radius),
                ),
              )
            : Center(child: BiliSvg(fallbackSvg, size: radius)),
      ),
    );
  }

  Widget _buildFeedView(ThemeData theme) {
    if (_loadingFeed && _feedItems.isEmpty) {
      return const OmniStateView.loading(title: '正在加载消息...');
    }
    if (_feedError != null && _feedItems.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载失败',
        subtitle: _feedError!,
        actionLabel: '重试',
        onAction: () => _loadCurrentTab(forceRefresh: true),
      );
    }
    if (_feedItems.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/envelope_message_line',
        title: '暂无消息',
        subtitle: '当前分类暂无新消息通知',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: _feedItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = _feedItems[index];
        return ListTile(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          tileColor: OmniThemeTokens.softFillColor(context),
          leading: _buildAvatar(item.userFace, 'ui/envelope_message_line'),
          title: Text(
            '${item.userName} · ${item.title}',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.snippet.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  item.snippet,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (item.sourceTitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '来自：${item.sourceTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
          onTap: item.bvid.isEmpty
              ? null
              : () => widget.onVideoTap(
                    OmniVideoItem(
                      bvid: item.bvid,
                      aid: item.oid,
                      title: item.sourceTitle.isNotEmpty
                          ? item.sourceTitle
                          : item.bvid,
                      coverUrl: '',
                      authorName: item.userName,
                    ),
                  ),
        );
      },
    );
  }

  Widget _buildWhisperView(
    ThemeData theme,
    Color hairline,
    double sessionWidth,
  ) {
    if (_loadingSessions && _sessions.isEmpty) {
      return const OmniStateView.loading(title: '正在加载私信会话...');
    }
    if (_sessionError != null && _sessions.isEmpty) {
      return OmniStateView(
        biliSvgName: 'ui/brandtv_error_line',
        title: '加载私信失败',
        subtitle: _sessionError!,
        actionLabel: '重试',
        onAction: _loadSessions,
      );
    }
    if (_sessions.isEmpty) {
      return const OmniStateView(
        biliSvgName: 'ui/envelope_message_line',
        title: '暂无私信会话',
        subtitle: '还没有收到任何私信消息',
      );
    }

    return Row(
      children: [
        Container(
          width: sessionWidth,
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: hairline)),
          ),
          child: ListView.builder(
            itemCount: _sessions.length,
            itemBuilder: (context, index) {
              final s = _sessions[index];
              final selected = _activeSession?.talkerId == s.talkerId;
              return ListTile(
                key: Key('whisper_session_${s.talkerId}'),
                selected: selected,
                leading: _buildAvatar(s.talkerFace, 'ui/person_me_line', radius: 16),
                title: Text(
                  s.talkerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  s.lastMessagePreview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: s.unreadCount > 0
                    ? CircleAvatar(
                        radius: 10,
                        backgroundColor: theme.colorScheme.primary,
                        child: Text(
                          '${s.unreadCount}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : null,
                onTap: () => unawaited(_openSession(s)),
              );
            },
          ),
        ),
        Expanded(
          child: _activeSession == null
              ? const Center(child: Text('选择一个会话开始聊天'))
              : Column(
                  children: [
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: hairline)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _activeSession!.talkerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (_activeSession!.talkerId > 0)
                            TextButton(
                              key: const Key('whisper_talker_space_btn'),
                              onPressed: () =>
                                  _openTalkerSpace(_activeSession!),
                              child: const Text(
                                '查看空间',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _loadingMessages
                          ? const Center(child: CircularProgressIndicator())
                          : ListView.builder(
                              controller: _whisperScrollController,
                              padding: const EdgeInsets.all(16),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final m = _messages[index];
                                final isMine =
                                    m.senderUid == widget.currentUserMid &&
                                        widget.currentUserMid > 0;
                                return Align(
                                  alignment: isMine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    constraints:
                                        const BoxConstraints(maxWidth: 420),
                                    decoration: BoxDecoration(
                                      color: isMine
                                          ? theme.colorScheme.primary
                                              .withValues(alpha: 0.14)
                                          : OmniThemeTokens.softFillColor(
                                              context,
                                            ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: m.sharedBvid.isNotEmpty
                                        ? InkWell(
                                            onTap: () => widget.onVideoTap(
                                              OmniVideoItem(
                                                bvid: m.sharedBvid,
                                                title: m.sharedTitle,
                                                coverUrl: '',
                                                authorName: '',
                                              ),
                                            ),
                                            child: Text(
                                              '[视频] ${m.sharedTitle} (${m.sharedBvid})',
                                              style: TextStyle(
                                                color:
                                                    theme.colorScheme.primary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          )
                                        : (m.imageUrl.isNotEmpty
                                            ? Image.network(
                                                m.imageUrl,
                                                width: 180,
                                                cacheWidth: 480,
                                                headers: const <String, String>{
                                                  'Referer':
                                                      'https://www.bilibili.com/',
                                                  'User-Agent':
                                                      BiliEndpoints.pcUserAgent,
                                                },
                                                errorBuilder: (_, _, _) =>
                                                    const Text('[图片]'),
                                              )
                                            : Text(m.text)),
                                  ),
                                );
                              },
                            ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: hairline)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('whisper_input'),
                              controller: _whisperInputController,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendWhisper(),
                              decoration: const InputDecoration(
                                hintText: '输入私信内容...',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            key: const Key('whisper_send_btn'),
                            tooltip: '发送私信',
                            icon: const BiliSvg(
                              'ui/paper_plane_send_fill',
                              size: 16,
                              color: Colors.white,
                            ),
                            onPressed: _sendingWhisper ? null : _sendWhisper,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
