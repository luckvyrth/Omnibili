import 'package:dio/dio.dart';

import '../bus/omni_event_bus.dart';
import '../network/bili_api_service.dart';
import '../player/omni_player_controller.dart';
import '../storage/key_value_storage.dart';
import 'danmaku_filter.dart';

/// Controlled capability context provided to each [OmniModule] during [onInit].
class OmniModuleContext {
  final OmniEventBus eventBus;
  final OmniPlayerController playerController;
  final BiliApiService? apiService;
  final Dio? externalDio;
  final KeyValueStorage? storage;

  final List<DanmakuFilter> _danmakuFilters = <DanmakuFilter>[];
  final Map<String, Object?> _settings = <String, Object?>{};

  OmniModuleContext({
    required this.eventBus,
    required this.playerController,
    this.apiService,
    this.externalDio,
    this.storage,
  });

  /// Unmodifiable view of currently registered danmaku filters.
  List<DanmakuFilter> get danmakuFilters => List.unmodifiable(_danmakuFilters);

  /// Registers or replaces a [DanmakuFilter] by its unique [DanmakuFilter.id].
  void registerDanmakuFilter(DanmakuFilter filter) {
    _danmakuFilters.removeWhere((existing) => existing.id == filter.id);
    _danmakuFilters.add(filter);
  }

  /// Removes a previously registered [DanmakuFilter] by [filterId].
  void unregisterDanmakuFilter(String filterId) {
    _danmakuFilters.removeWhere((existing) => existing.id == filterId);
  }

  /// Reads an in-memory module-scoped setting value.
  T? getSetting<T>(String key) {
    final value = _settings[key];
    return value is T ? value : null;
  }

  /// Writes an in-memory module-scoped setting value.
  void setSetting<T>(String key, T value) {
    _settings[key] = value;
  }

  /// Reads a persisted module setting string from [storage] if available.
  Future<String?> loadPersistedSetting(String key) async {
    final st = storage;
    if (st == null) return null;
    return st.readString(key);
  }

  /// Persists a module setting string to [storage] if available.
  Future<void> savePersistedSetting(String key, String value) async {
    final st = storage;
    if (st == null) return;
    await st.writeString(key, value);
  }
}
