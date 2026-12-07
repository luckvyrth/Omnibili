import 'dart:convert';

import 'package:dio/dio.dart';

import '../logging/omni_log_store.dart';
import '../storage/key_value_storage.dart';

/// WebDAV server configuration persisted locally.
class WebDavConfig {
  final String serverUrl;
  final String username;
  final String password;
  final String remotePath;

  const WebDavConfig({
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.remotePath = '/omnibili/omnibili_backup.json',
  });

  bool get isValid => serverUrl.trim().startsWith('http');

  Map<String, Object?> toJson() => <String, Object?>{
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
        'remotePath': remotePath,
      };

  factory WebDavConfig.fromJson(Map<String, dynamic> json) {
    return WebDavConfig(
      serverUrl: (json['serverUrl'] ?? '').toString().trim(),
      username: (json['username'] ?? '').toString().trim(),
      password: (json['password'] ?? '').toString(),
      remotePath: (json['remotePath'] ?? '/omnibili/omnibili_backup.json')
          .toString()
          .trim(),
    );
  }
}

class WebDavSyncResult {
  final bool ok;
  final String message;
  final int restoredKeys;

  const WebDavSyncResult({
    required this.ok,
    required this.message,
    this.restoredKeys = 0,
  });
}

/// WebDAV configuration backup & restore service using Basic Auth over HTTP(S).
class WebDavSyncService {
  static const String configStorageKey = 'omni_webdav_config_v1';
  static const String backupSchema = 'omnibili_backup_v1';

  final Dio _dio;

  WebDavSyncService({Dio? dio}) : _dio = dio ?? Dio();

  static Future<WebDavConfig> loadConfig(KeyValueStorage storage) async {
    final raw = await storage.readString(configStorageKey);
    if (raw == null || raw.trim().isEmpty) return const WebDavConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return WebDavConfig.fromJson(decoded);
      }
    } catch (_) {}
    return const WebDavConfig();
  }

  static Future<void> saveConfig(
    KeyValueStorage storage,
    WebDavConfig config,
  ) async {
    await storage.writeString(configStorageKey, jsonEncode(config.toJson()));
  }

  Uri _resolveUri(WebDavConfig config) {
    final base = config.serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final rawPath = config.remotePath.trim();
    final path = rawPath.isEmpty
        ? '/omnibili/omnibili_backup.json'
        : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
    return Uri.parse('$base$path');
  }

  Map<String, String> _headers(WebDavConfig config) {
    final headers = <String, String>{};
    if (config.username.isNotEmpty || config.password.isNotEmpty) {
      final token = base64Encode(
        utf8.encode('${config.username}:${config.password}'),
      );
      headers['Authorization'] = 'Basic $token';
    }
    return headers;
  }

  Future<WebDavSyncResult> testConnection(WebDavConfig config) async {
    if (!config.isValid) {
      return const WebDavSyncResult(ok: false, message: '请输入有效的 WebDAV 地址');
    }
    try {
      final res = await _dio.request<dynamic>(
        config.serverUrl.trim(),
        options: Options(
          method: 'OPTIONS',
          headers: _headers(config),
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 400) {
        return WebDavSyncResult(ok: true, message: '连接成功 (HTTP $code)');
      }
      if (code == 401 || code == 403) {
        return WebDavSyncResult(ok: false, message: '认证失败 (HTTP $code)');
      }
      return WebDavSyncResult(ok: false, message: '服务器返回 HTTP $code');
    } catch (e) {
      OmniLogStore.instance.error('WebDAV', '测试连接失败', details: '$e');
      return WebDavSyncResult(ok: false, message: '连接失败: $e');
    }
  }

  Future<WebDavSyncResult> backupStorage(
    WebDavConfig config,
    KeyValueStorage storage,
  ) async {
    if (!config.isValid) {
      return const WebDavSyncResult(ok: false, message: '请输入有效的 WebDAV 地址');
    }
    try {
      final all = await storage.readAll();
      final filtered = <String, String>{};
      for (final entry in all.entries) {
        if (entry.key == configStorageKey) continue;
        filtered[entry.key] = entry.value;
      }
      final payload = jsonEncode(<String, Object?>{
        'schema': backupSchema,
        'exportedAt': DateTime.now().toIso8601String(),
        'data': filtered,
      });
      final uri = _resolveUri(config);
      final res = await _dio.putUri<dynamic>(
        uri,
        data: payload,
        options: Options(
          headers: <String, String>{
            ..._headers(config),
            'Content-Type': 'application/json; charset=utf-8',
          },
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        OmniLogStore.instance.info(
          'WebDAV',
          '备份成功 (${filtered.length} 项配置)',
        );
        return WebDavSyncResult(
          ok: true,
          message: '已备份 ${filtered.length} 项配置到云端',
          restoredKeys: filtered.length,
        );
      }
      return WebDavSyncResult(ok: false, message: '备份失败 (HTTP $code)');
    } catch (e) {
      OmniLogStore.instance.error('WebDAV', '备份失败', details: '$e');
      return WebDavSyncResult(ok: false, message: '备份异常: $e');
    }
  }

  Future<WebDavSyncResult> restoreStorage(
    WebDavConfig config,
    KeyValueStorage storage,
  ) async {
    if (!config.isValid) {
      return const WebDavSyncResult(ok: false, message: '请输入有效的 WebDAV 地址');
    }
    try {
      final uri = _resolveUri(config);
      final res = await _dio.getUri<dynamic>(
        uri,
        options: Options(
          headers: _headers(config),
          responseType: ResponseType.plain,
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        return WebDavSyncResult(ok: false, message: '拉取备份失败 (HTTP $code)');
      }
      final raw = res.data?.toString() ?? '';
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['schema'] != backupSchema) {
        return const WebDavSyncResult(ok: false, message: '备份格式无效或版本不匹配');
      }
      final data = decoded['data'];
      if (data is! Map) {
        return const WebDavSyncResult(ok: false, message: '备份数据为空');
      }
      var count = 0;
      for (final entry in data.entries) {
        await storage.writeString(
          entry.key.toString(),
          entry.value?.toString() ?? '',
        );
        count++;
      }
      OmniLogStore.instance.info('WebDAV', '恢复成功 ($count 项配置)');
      return WebDavSyncResult(
        ok: true,
        message: '已恢复 $count 项配置，重启后全部生效',
        restoredKeys: count,
      );
    } catch (e) {
      OmniLogStore.instance.error('WebDAV', '恢复失败', details: '$e');
      return WebDavSyncResult(ok: false, message: '恢复异常: $e');
    }
  }
}
