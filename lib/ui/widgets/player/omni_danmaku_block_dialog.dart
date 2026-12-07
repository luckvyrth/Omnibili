import 'package:flutter/material.dart';

import '../../../core/player/danmaku_block_filter.dart';
import '../bili_icons.dart';

/// Dialog for managing local + cloud-synced danmaku blocklist rules.
class OmniDanmakuBlockDialog extends StatefulWidget {
  final List<OmniDanmakuBlockRule> initialRules;
  final Future<List<OmniDanmakuBlockRule>> Function(int type, String filter)
      onAddRule;
  final Future<List<OmniDanmakuBlockRule>> Function(OmniDanmakuBlockRule rule)
      onDeleteRule;
  final Future<List<OmniDanmakuBlockRule>> Function()? onSyncCloud;

  const OmniDanmakuBlockDialog({
    super.key,
    required this.initialRules,
    required this.onAddRule,
    required this.onDeleteRule,
    this.onSyncCloud,
  });

  static Future<void> show(
    BuildContext context, {
    required List<OmniDanmakuBlockRule> initialRules,
    required Future<List<OmniDanmakuBlockRule>> Function(int type, String filter)
        onAddRule,
    required Future<List<OmniDanmakuBlockRule>> Function(
      OmniDanmakuBlockRule rule,
    )
        onDeleteRule,
    Future<List<OmniDanmakuBlockRule>> Function()? onSyncCloud,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => OmniDanmakuBlockDialog(
        initialRules: initialRules,
        onAddRule: onAddRule,
        onDeleteRule: onDeleteRule,
        onSyncCloud: onSyncCloud,
      ),
    );
  }

  @override
  State<OmniDanmakuBlockDialog> createState() => _OmniDanmakuBlockDialogState();
}

class _OmniDanmakuBlockDialogState extends State<OmniDanmakuBlockDialog> {
  final TextEditingController _inputController = TextEditingController();
  late List<OmniDanmakuBlockRule> _rules;
  int _selectedType = 0; // 0: keyword, 1: regex, 2: userHash
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _rules = List<OmniDanmakuBlockRule>.from(widget.initialRules);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _handleAdd() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.onAddRule(_selectedType, text);
      if (!mounted) return;
      _inputController.clear();
      setState(() => _rules = updated);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDelete(OmniDanmakuBlockRule rule) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.onDeleteRule(rule);
      if (!mounted) return;
      setState(() => _rules = updated);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSync() async {
    if (widget.onSyncCloud == null || _busy) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.onSyncCloud!();
      if (!mounted) return;
      setState(() => _rules = updated);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _typeLabel(int type) => switch (type) {
        1 => '正则',
        2 => '用户Hash',
        _ => '关键词',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _rules.where((r) => r.type == _selectedType).toList();

    return AlertDialog(
      key: const Key('danmaku_block_dialog'),
      title: Row(
        children: [
          const BiliSvg('ui/blocked_line', size: 20),
          const SizedBox(width: 8),
          const Expanded(child: Text('弹幕屏蔽词管理')),
          if (widget.onSyncCloud != null)
            IconButton(
              key: const Key('danmaku_block_sync_btn'),
              tooltip: '从 B站云端同步屏蔽词',
              onPressed: _busy ? null : _handleSync,
              icon: const BiliSvg('ui/arrow_refresh_line', size: 18),
            ),
        ],
      ),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<int>>[
                ButtonSegment<int>(value: 0, label: Text('关键词')),
                ButtonSegment<int>(value: 1, label: Text('正则表达式')),
                ButtonSegment<int>(value: 2, label: Text('用户 Hash')),
              ],
              selected: <int>{_selectedType},
              onSelectionChanged: (v) {
                if (v.isNotEmpty) {
                  setState(() => _selectedType = v.first);
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('danmaku_block_input'),
                    controller: _inputController,
                    onSubmitted: (_) => _handleAdd(),
                    decoration: InputDecoration(
                      hintText: '输入要屏蔽的${_typeLabel(_selectedType)}...',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('danmaku_block_add_btn'),
                  onPressed: _busy ? null : _handleAdd,
                  child: const Text('添加'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        '暂无${_typeLabel(_selectedType)}屏蔽规则',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final rule = filtered[index];
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                          ),
                          title: Text(
                            rule.filter,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            key: Key('danmaku_block_del_${rule.filter}'),
                            tooltip: '删除',
                            icon: BiliSvg(
                              'ui/trash_delete_line',
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            onPressed: _busy ? null : () => _handleDelete(rule),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('完成'),
        ),
      ],
    );
  }
}
