import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/bili_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models/user_profile.dart';
import '../../core/network/bili_api_service.dart';

/// Modal dialog for Bilibili Web QR code login.
class QrLoginDialog extends StatefulWidget {
  final BiliApiService apiService;

  const QrLoginDialog({
    super.key,
    required this.apiService,
  });

  static Future<bool> show(
    BuildContext context, {
    required BiliApiService apiService,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (_) => QrLoginDialog(apiService: apiService),
    );
    return result == true;
  }

  @override
  State<QrLoginDialog> createState() => _QrLoginDialogState();
}

class _QrLoginDialogState extends State<QrLoginDialog> {
  Timer? _pollTimer;
  QrCodeSession? _session;
  String _statusText = '正在生成登录二维码...';
  bool _isLoading = true;
  bool _isExpired = false;
  bool _isPolling = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _loadQrCode();
  }

  Future<void> _loadQrCode() async {
    _pollTimer?.cancel();
    setState(() {
      _isLoading = true;
      _isExpired = false;
      _hasError = false;
      _statusText = '正在生成登录二维码...';
    });

    final result = await widget.apiService.generateQrCode();
    if (!mounted) return;

    switch (result) {
      case ApiSuccess<QrCodeSession>(:final data):
        setState(() {
          _session = data;
          _isLoading = false;
          _statusText = '请使用哔哩哔哩手机客户端扫码登录';
        });
        _startPolling();
      case ApiFailure<QrCodeSession>(:final message):
        setState(() {
          _isLoading = false;
          _hasError = true;
          _statusText = message;
        });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final session = _session;
      if (!mounted || session == null || _isPolling || _isExpired) return;

      _isPolling = true;
      try {
        final poll = await widget.apiService.pollQrCode(session.qrcodeKey);
        if (!mounted) return;

        switch (poll) {
          case ApiSuccess<QrPollResult>(:final data):
            switch (data.status) {
              case QrPollStatus.confirmed:
                _pollTimer?.cancel();
                Navigator.of(context).pop(true);
              case QrPollStatus.scanned:
                setState(() {
                  _statusText = data.message;
                });
              case QrPollStatus.expired:
                _pollTimer?.cancel();
                setState(() {
                  _isExpired = true;
                  _statusText = data.message;
                });
              case QrPollStatus.waiting:
                setState(() {
                  _statusText = data.message;
                });
              case QrPollStatus.error:
                setState(() {
                  _statusText = data.message;
                });
            }
          case ApiFailure<QrPollResult>(:final message):
            setState(() {
              _statusText = message;
            });
        }
      } finally {
        _isPolling = false;
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('扫码登录哔哩哔哩'),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isLoading)
              const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_session != null && !_hasError)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0x14000000),
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      blurRadius: 14,
                      offset: Offset(0, 4),
                      color: Color(0x0A000000),
                    ),
                  ],
                ),
                child: QrImageView(
                  data: _session!.url,
                  size: 184,
                  backgroundColor: Colors.white,
                ),
              )
            else
              SizedBox(
                height: 120,
                child: Center(
                  child: BiliSvg(
                    'ui/warning_report_circle_line',
                    size: 42,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Text(
              _statusText,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      actions: [
        if (_isExpired || _hasError)
          TextButton.icon(
            onPressed: _loadQrCode,
            icon: BiliSvg(
              'ui/arrow_refresh_line',
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: const Text('刷新二维码'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
      ],
    );
  }
}
