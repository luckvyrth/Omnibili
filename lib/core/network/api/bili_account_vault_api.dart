import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../desktop/update_checker.dart';
import '../bili_api_service.dart';
import '../omni_cookie_store.dart';
import '../omni_http_client.dart';

/// Modular multi-account vault, raw Cookie import, Buvid anti-risk activation,
/// and release update-check APIs.
abstract interface class BiliAccountVaultApi {
  List<OmniSavedAccount> get savedAccounts;
  Future<void> saveCurrentAccountToVault({
    required int mid,
    required String uname,
    String faceUrl = '',
  });
  Future<bool> switchAccountInVault(int mid);
  Future<void> removeSavedAccount(int mid);
  Future<bool> importCookieString(String rawCookie);
  Future<void> activateBuvid();
  Future<OmniUpdateInfo?> checkLatestUpdate();
}

/// Safe extension on [BiliApiService] keeping legacy test fakes compatible.
extension BiliApiServiceAccountVaultExt on BiliApiService {
  List<OmniSavedAccount> get savedAccounts => this is BiliAccountVaultApi
      ? (this as BiliAccountVaultApi).savedAccounts
      : const <OmniSavedAccount>[];

  Future<void> saveCurrentAccountToVault({
    required int mid,
    required String uname,
    String faceUrl = '',
  }) {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).saveCurrentAccountToVault(
        mid: mid,
        uname: uname,
        faceUrl: faceUrl,
      );
    }
    return Future<void>.value();
  }

  Future<bool> switchAccountInVault(int mid) {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).switchAccountInVault(mid);
    }
    return Future<bool>.value(false);
  }

  Future<void> removeSavedAccount(int mid) {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).removeSavedAccount(mid);
    }
    return Future<void>.value();
  }

  Future<bool> importCookieString(String rawCookie) {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).importCookieString(rawCookie);
    }
    return Future<bool>.value(false);
  }

  Future<void> activateBuvid() {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).activateBuvid();
    }
    return Future<void>.value();
  }

  Future<OmniUpdateInfo?> checkLatestUpdate() {
    if (this is BiliAccountVaultApi) {
      return (this as BiliAccountVaultApi).checkLatestUpdate();
    }
    return Future<OmniUpdateInfo?>.value(null);
  }
}

/// Concrete [BiliAccountVaultApi] backed by [OmniHttpClient].
class BiliAccountVaultApiHelper implements BiliAccountVaultApi {
  final OmniHttpClient _client;
  bool _buvidActivated = false;

  BiliAccountVaultApiHelper(this._client);

  @override
  List<OmniSavedAccount> get savedAccounts => _client.cookieStore.savedAccounts;

  @override
  Future<void> saveCurrentAccountToVault({
    required int mid,
    required String uname,
    String faceUrl = '',
  }) =>
      _client.cookieStore.saveCurrentAccount(
        mid: mid,
        uname: uname,
        faceUrl: faceUrl,
      );

  @override
  Future<bool> switchAccountInVault(int mid) =>
      _client.cookieStore.switchAccount(mid);

  @override
  Future<void> removeSavedAccount(int mid) =>
      _client.cookieStore.removeSavedAccount(mid);

  @override
  Future<bool> importCookieString(String rawCookie) =>
      _client.cookieStore.importRawCookieString(rawCookie);

  @override
  Future<void> activateBuvid() async {
    if (_buvidActivated) return;
    _buvidActivated = true;
    try {
      final rng = Random();
      final tailBytes = <int>[
        ...List<int>.generate(32, (_) => rng.nextInt(256)),
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        ...List<int>.generate(4, (_) => rng.nextInt(256)),
      ];
      final randPngEnd = base64.encode(tailBytes);
      final payload = jsonEncode(<String, Object?>{
        '3064': 1,
        '39c8': '333.1387.fp.risk',
        '3c43': <String, String>{
          'adca': 'Windows',
          'bfe9': randPngEnd.substring(max(0, randPngEnd.length - 50)),
        },
      });
      await _client.dio.post<Map<String, dynamic>>(
        '/x/internal/gaia-gateway/ExClimbWuzhi',
        data: <String, Object?>{'payload': payload},
        options: Options(contentType: Headers.jsonContentType),
      );
    } catch (_) {
      // Non-fatal anti-risk fingerprint activation.
    }
  }

  @override
  Future<OmniUpdateInfo?> checkLatestUpdate() async {
    try {
      return await OmniUpdateChecker.checkLatestRelease(_client.dio);
    } catch (_) {
      return null;
    }
  }
}
