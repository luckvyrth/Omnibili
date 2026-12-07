import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/bili_endpoints.dart';
import 'bili_icons.dart';

/// Opens a dark modal image lightbox supporting `InteractiveViewer` zoom,
/// multi-image prev/next switching, and keyboard Arrow/Escape navigation.
Future<void> showOmniImageLightbox(
  BuildContext context, {
  required List<String> imageUrls,
  int initialIndex = 0,
}) {
  if (imageUrls.isEmpty) return Future<void>.value();
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.86),
    builder: (_) => OmniImageLightboxDialog(
      imageUrls: imageUrls,
      initialIndex: initialIndex.clamp(0, imageUrls.length - 1),
    ),
  );
}

class OmniImageLightboxDialog extends StatefulWidget {
  final List<String> imageUrls;
  final int initialIndex;

  const OmniImageLightboxDialog({
    super.key,
    required this.imageUrls,
    this.initialIndex = 0,
  });

  @override
  State<OmniImageLightboxDialog> createState() =>
      _OmniImageLightboxDialogState();
}

class _OmniImageLightboxDialogState extends State<OmniImageLightboxDialog> {
  late int _index;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.imageUrls.length - 1);
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _prev() {
    if (widget.imageUrls.length <= 1) return;
    setState(
      () => _index =
          (_index - 1 + widget.imageUrls.length) % widget.imageUrls.length,
    );
  }

  void _next() {
    if (widget.imageUrls.length <= 1) return;
    setState(() => _index = (_index + 1) % widget.imageUrls.length);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _prev();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _next();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrls[_index];
    final hasMulti = widget.imageUrls.length > 1;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Dialog(
        key: const Key('omni_image_lightbox'),
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 820),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  color: const Color(0xFF0E1118),
                  child: Column(
                    children: [
                      Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Color(0x1EFFFFFF)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '原图预览 · ${_index + 1} / ${widget.imageUrls.length}',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              key: const Key('lightbox_close_btn'),
                              tooltip: '关闭 (Esc)',
                              icon: const BiliSvg(
                                'ui/xmark_close_line',
                                size: 17,
                                color: Colors.white70,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InteractiveViewer(
                              minScale: 0.8,
                              maxScale: 4.0,
                              child: Center(
                                child: Image.network(
                                  url,
                                  fit: BoxFit.contain,
                                  headers: const <String, String>{
                                    'Referer': 'https://www.bilibili.com/',
                                    'User-Agent': BiliEndpoints.pcUserAgent,
                                  },
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Text(
                                      '图片加载失败',
                                      style: TextStyle(color: Colors.white54),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (hasMulti) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 12),
                                  child: IconButton.filled(
                                    key: const Key('lightbox_prev_btn'),
                                    tooltip: '上一张 (←)',
                                    style: IconButton.styleFrom(
                                      backgroundColor:
                                          Colors.black.withValues(alpha: 0.55),
                                    ),
                                    icon: const BiliSvg(
                                      'ui/arrow_left_narrow_line',
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    onPressed: _prev,
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: IconButton.filled(
                                    key: const Key('lightbox_next_btn'),
                                    tooltip: '下一张 (→)',
                                    style: IconButton.styleFrom(
                                      backgroundColor:
                                          Colors.black.withValues(alpha: 0.55),
                                    ),
                                    icon: const BiliSvg(
                                      'ui/arrow_right_narrow_line',
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    onPressed: _next,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
