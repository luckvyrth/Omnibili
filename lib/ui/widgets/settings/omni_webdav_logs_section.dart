import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/logging/omni_log_store.dart';
import '../../../core/state/app_controller.dart';
import '../../../core/sync/webdav_sync_service.dart';
import '../bili_icons.dart';
import '../omni_segmented_bar.dart';
import 'omni_settings_components.dart';

/// Opens the diagnostic logs viewer dialog.
Future<void> showOmniDiagnosticLogsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => _DiagnosticLogsDialog(),
  );
}

/// Settings section for WebDAV configuration backup/restore and diagnostic logs.
class OmniWebDavLogsSection extends StatefulWidget {
  final AppController appController;
  final WebDavSyncService? syncService;
  final bool showLogsButton;

  const OmniWebDavLogsSection({
    super.key,
    required this.appController,
    this.syncService,
    this.showLogsButton = true,
  });

  @override
  State<OmniWebDavLogsSection> createState() => _OmniWebDavLogsSectionState();
}

class _OmniWebDavLogsSectionState extends State<OmniWebDavLogsSection> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  late final WebDavSyncService _syncService =
      widget.syncService ?? WebDavSyncService();

  bool _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final cfg = await WebDavSyncService.loadConfig(widget.appController.storage);
    if (!mounted) return;
    _urlController.text = cfg.serverUrl;
    _userController.text = cfg.username;
    _passController.text = cfg.password;
  }

  WebDavConfig _currentConfig() => WebDavConfig(
        serverUrl: _urlController.text.trim(),
        username: _userController.text.trim(),
        password: _passController.text,
      );

  Future<void> _runAction(
    Future<WebDavSyncResult> Function(WebDavConfig cfg) action,
  ) async {
    if (_busy) return;
    final cfg = _currentConfig();
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    await WebDavSyncService.saveConfig(widget.appController.storage, cfg);
    final res = await action(cfg);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _statusMessage = res.message;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  Future<void> _openLogsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _DiagnosticLogsDialog(),
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const OmniSettingsIconBadge(
                  svgName: 'ui/arrow_share_line',
                  size: 28,
                ),
                const SizedBox(width: 10),
                Text(
                  'WebDAV 配置同步与诊断日志',
                  style: OmniSettingsTypography.titleStyle(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('webdav_url_field'),
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: 'WebDAV 服务器地址',
                hintText: 'https://dav.example.com/dav',
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('webdav_user_field'),
                    controller: _userController,
                    decoration: const InputDecoration(
                      labelText: '用户名',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('webdav_pass_field'),
                    controller: _passController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '密码 / 应用密钥',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('webdav_test_btn'),
                  onPressed: _busy
                      ? null
                      : () => _runAction(_syncService.testConnection),
                  child: const Text('测试连接'),
                ),
                FilledButton(
                  key: const Key('webdav_backup_btn'),
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            (cfg) => _syncService.backupStorage(
                              cfg,
                              widget.appController.storage,
                            ),
                          ),
                  child: const Text('立即备份'),
                ),
                OutlinedButton(
                  key: const Key('webdav_restore_btn'),
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            (cfg) => _syncService.restoreStorage(
                              cfg,
                              widget.appController.storage,
                            ),
                          ),
                  child: const Text('云端恢复'),
                ),
                if (widget.showLogsButton)
                  TextButton.icon(
                    key: const Key('settings_open_logs_btn'),
                    icon: const BiliSvg('ui/info_help_circle_line', size: 16),
                    label: const Text('查看诊断日志'),
                    onPressed: _openLogsDialog,
                  ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DiagnosticLogsDialog extends StatefulWidget {
  @override
  State<_DiagnosticLogsDialog> createState() => _DiagnosticLogsDialogState();
}

class _DiagnosticLogsDialogState extends State<_DiagnosticLogsDialog> {
  OmniLogLevel? _filter;

  @override
  Widget build(BuildContext context) {
    final store = OmniLogStore.instance;
    return AlertDialog(
      title: const Text('运行诊断日志'),
      content: SizedBox(
        width: 640,
        height: 380,
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final entries = _filter == null
                ? store.entries
                : store.entries.where((e) => e.level == _filter).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: OmniSegmentedBar<OmniLogLevel?>(
                    compact: true,
                    items: <OmniSegmentedItem<OmniLogLevel?>>[
                      const OmniSegmentedItem<OmniLogLevel?>(
                        value: null,
                        label: '全部',
                      ),
                      for (final lvl in OmniLogLevel.values)
                        OmniSegmentedItem<OmniLogLevel?>(
                          value: lvl,
                          label: lvl.name.toUpperCase(),
                        ),
                    ],
                    selectedValue: _filter,
                    onChanged: (lvl) => setState(() => _filter = lvl),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: entries.isEmpty
                      ? const Center(child: Text('暂无日志记录'))
                      : ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SelectableText(
                              entries[index].formatLine(),
                              style: const TextStyle(
                                fontFamily: 'Consolas',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: store.exportText()));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('已复制全部日志')),
            );
          },
          child: const Text('复制'),
        ),
        TextButton(
          onPressed: () async {
            final dir = await getApplicationDocumentsDirectory();
            final path = await store.exportToFile(
              Directory('${dir.path}${Platform.pathSeparator}OmnibiliLogs'),
            );
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('已导出至 $path')),
            );
          },
          child: const Text('导出文件'),
        ),
        TextButton(
          onPressed: store.clear,
          child: const Text('清空'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
