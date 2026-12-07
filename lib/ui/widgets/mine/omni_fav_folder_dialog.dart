import 'package:flutter/material.dart';

import '../bili_icons.dart';

/// Result returned by [OmniFavFolderDialog].
class OmniFavFolderDraft {
  final String title;
  final String intro;
  final bool isPublic;

  const OmniFavFolderDraft({
    required this.title,
    required this.intro,
    required this.isPublic,
  });
}

/// Dialog for creating or editing a Bilibili favorite folder.
class OmniFavFolderDialog extends StatefulWidget {
  final String dialogTitle;
  final String initialTitle;
  final String initialIntro;
  final bool initialIsPublic;

  const OmniFavFolderDialog({
    super.key,
    required this.dialogTitle,
    this.initialTitle = '',
    this.initialIntro = '',
    this.initialIsPublic = true,
  });

  static Future<OmniFavFolderDraft?> show(
    BuildContext context, {
    required String dialogTitle,
    String initialTitle = '',
    String initialIntro = '',
    bool initialIsPublic = true,
  }) {
    return showDialog<OmniFavFolderDraft>(
      context: context,
      builder: (_) => OmniFavFolderDialog(
        dialogTitle: dialogTitle,
        initialTitle: initialTitle,
        initialIntro: initialIntro,
        initialIsPublic: initialIsPublic,
      ),
    );
  }

  @override
  State<OmniFavFolderDialog> createState() => _OmniFavFolderDialogState();
}

class _OmniFavFolderDialogState extends State<OmniFavFolderDialog> {
  late final TextEditingController _titleController =
      TextEditingController(text: widget.initialTitle);
  late final TextEditingController _introController =
      TextEditingController(text: widget.initialIntro);
  late bool _isPublic = widget.initialIsPublic;

  @override
  void dispose() {
    _titleController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('fav_folder_dialog'),
      title: Row(
        children: [
          const BiliSvg('ui/folder_add_line', size: 20),
          const SizedBox(width: 8),
          Text(widget.dialogTitle),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('fav_folder_title_input'),
              controller: _titleController,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: '收藏夹名称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('fav_folder_intro_input'),
              controller: _introController,
              maxLines: 2,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: '简介（可选）',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('公开收藏夹'),
              value: _isPublic,
              onChanged: (v) => setState(() => _isPublic = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('fav_folder_submit_btn'),
          onPressed: () {
            final title = _titleController.text.trim();
            if (title.isEmpty) return;
            Navigator.of(context).pop(
              OmniFavFolderDraft(
                title: title,
                intro: _introController.text.trim(),
                isPublic: _isPublic,
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
