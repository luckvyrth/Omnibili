import 'package:flutter/material.dart';

import '../../../core/network/bili_api_service.dart';
import '../../../core/network/omni_cookie_store.dart';
import '../bili_icons.dart';

/// Multi-account switcher + raw Cookie import dialog.
class OmniAccountSwitcherDialog extends StatefulWidget {
  final List<OmniSavedAccount> accounts;
  final int activeMid;
  final Future<void> Function(int mid) onSwitchAccount;
  final Future<void> Function(int mid) onRemoveAccount;
  final Future<bool> Function(String rawCookie) onImportCookie;
  final VoidCallback onAddQrLogin;

  const OmniAccountSwitcherDialog({
    super.key,
    required this.accounts,
    required this.activeMid,
    required this.onSwitchAccount,
    required this.onRemoveAccount,
    required this.onImportCookie,
    required this.onAddQrLogin,
  });

  static Future<void> show(
    BuildContext context, {
    required BiliApiService apiService,
    required int activeMid,
    required Future<void> Function() onAccountChanged,
    required VoidCallback onAddQrLogin,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => OmniAccountSwitcherDialog(
        accounts: apiService.savedAccounts,
        activeMid: activeMid,
        onSwitchAccount: (mid) async {
          final ok = await apiService.switchAccountInVault(mid);
          if (ok) await onAccountChanged();
        },
        onRemoveAccount: (mid) async {
          await apiService.removeSavedAccount(mid);
        },
        onImportCookie: (raw) async {
          final ok = await apiService.importCookieString(raw);
          if (ok) await onAccountChanged();
          return ok;
        },
        onAddQrLogin: onAddQrLogin,
      ),
    );
  }

  @override
  State<OmniAccountSwitcherDialog> createState() =>
      _OmniAccountSwitcherDialogState();
}

class _OmniAccountSwitcherDialogState extends State<OmniAccountSwitcherDialog> {
  final TextEditingController _cookieController = TextEditingController();
  late final List<OmniSavedAccount> _accounts =
      List<OmniSavedAccount>.from(widget.accounts);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _cookieController.dispose();
    super.dispose();
  }

  Future<void> _handleImport() async {
    final raw = _cookieController.text.trim();
    if (raw.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.onImportCookie(raw);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = 'Cookie 格式无效，需包含 SESSDATA=';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const Key('account_switcher_dialog'),
      title: const Row(
        children: [
          BiliSvg('ui/person_user_line', size: 20),
          SizedBox(width: 8),
          Text('账号切换与 Cookie 登录'),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_accounts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '暂无已保存的历史账号，扫码登录或导入 Cookie 后将自动保存。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _accounts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, idx) {
                    final acc = _accounts[idx];
                    final isActive = acc.mid == widget.activeMid;
                    return ListTile(
                      dense: true,
                      key: Key('account_vault_item_${acc.mid}'),
                      leading: CircleAvatar(
                        radius: 16,
                        child: Text(
                          acc.uname.isNotEmpty ? acc.uname[0] : 'B',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      title: Text(
                        acc.uname.isEmpty ? 'UID ${acc.mid}' : acc.uname,
                      ),
                      subtitle: Text('UID ${acc.mid}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isActive)
                            Chip(
                              label: const Text('当前'),
                              visualDensity: VisualDensity.compact,
                            )
                          else
                            TextButton(
                              key: Key('account_switch_btn_${acc.mid}'),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      setState(() => _busy = true);
                                      await widget.onSwitchAccount(acc.mid);
                                      if (context.mounted) {
                                        Navigator.of(context).pop();
                                      }
                                    },
                              child: const Text('切换'),
                            ),
                          IconButton(
                            key: Key('account_remove_btn_${acc.mid}'),
                            tooltip: '移除',
                            icon: const BiliSvg('ui/trash_delete_line', size: 15),
                            onPressed: _busy
                                ? null
                                : () async {
                                    await widget.onRemoveAccount(acc.mid);
                                    if (!mounted) return;
                                    setState(() {
                                      _accounts.removeWhere(
                                        (a) => a.mid == acc.mid,
                                      );
                                    });
                                  },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const Divider(height: 24),
            Text(
              'Cookie 导入登录',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('account_cookie_input'),
              controller: _cookieController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: '粘贴包含 SESSDATA=...; bili_jct=...; DedeUserID=... 的 Cookie',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            widget.onAddQrLogin();
          },
          child: const Text('扫码添加账号'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton(
          key: const Key('account_cookie_import_btn'),
          onPressed: _busy ? null : _handleImport,
          child: const Text('导入 Cookie'),
        ),
      ],
    );
  }
}
