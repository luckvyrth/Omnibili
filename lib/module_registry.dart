import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'core/bus/omni_event_bus.dart';
import 'core/plugin_api/module_context.dart';
import 'core/plugin_api/omni_module.dart';

/// Central registry managing lifecycle and dynamic discovery of [OmniModule]s.
class ModuleRegistry extends ChangeNotifier {
  static const String _storageKey = 'module_registry_enabled_v1';

  final OmniModuleContext _context;
  final List<OmniModule> _modules;
  final Map<String, bool> _enabledStates = <String, bool>{};
  final Set<String> _transitioningIds = <String>{};
  final Map<String, Object> _lastErrors = <String, Object>{};

  bool _initialized = false;
  bool _isDisposed = false;

  ModuleRegistry({
    required OmniModuleContext moduleContext,
    List<OmniModule> modules = const <OmniModule>[],
  })  : _context = moduleContext,
        _modules = List<OmniModule>.unmodifiable(modules) {
    final seenIds = <String>{};
    for (final module in _modules) {
      if (!seenIds.add(module.id)) {
        throw ArgumentError.value(
          module.id,
          'modules',
          'Duplicate OmniModule id detected: ${module.id}',
        );
      }
      _enabledStates[module.id] = module.defaultEnabled;
    }
  }

  /// All registered modules regardless of enabled state.
  List<OmniModule> get allModules => _modules;

  /// Only currently enabled modules, used for dynamic UI discovery.
  List<OmniModule> get activeModules => _modules
      .where((module) => _enabledStates[module.id] ?? false)
      .toList(growable: false);

  /// Returns whether the module with [moduleId] is currently enabled.
  bool isEnabled(String moduleId) => _enabledStates[moduleId] ?? false;

  /// Returns whether [moduleId] is currently transitioning (init/dispose).
  bool isTransitioning(String moduleId) =>
      _transitioningIds.contains(moduleId);

  /// Returns the latest initialization or disposal error for [moduleId], if any.
  Object? lastErrorFor(String moduleId) => _lastErrors[moduleId];

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Initializes all modules that are enabled (respecting persisted states),
  /// isolating failures.
  Future<void> initAll() async {
    if (_initialized) return;
    _initialized = true;
    final raw = await _context.storage?.readString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (_enabledStates.containsKey(entry.key) && entry.value is bool) {
              _enabledStates[entry.key] = entry.value as bool;
            }
          }
        }
      } catch (_) {}
    }
    for (final module in activeModules) {
      try {
        await module.onInit(_context);
        _lastErrors.remove(module.id);
      } catch (error) {
        _enabledStates[module.id] = false;
        _lastErrors[module.id] = error;
      }
    }
    _safeNotify();
  }

  /// Enables or disables a module at runtime and notifies listeners.
  Future<void> setEnabled(String moduleId, bool enabled) async {
    final index = _modules.indexWhere((m) => m.id == moduleId);
    if (index == -1) return;

    final current = _enabledStates[moduleId] ?? false;
    if (current == enabled || _transitioningIds.contains(moduleId)) return;

    final module = _modules[index];
    _transitioningIds.add(moduleId);
    _safeNotify();

    var stateChanged = false;
    try {
      if (enabled) {
        await module.onInit(_context);
        _enabledStates[moduleId] = true;
        _lastErrors.remove(moduleId);
        stateChanged = true;
      } else {
        try {
          await module.onDispose();
          _lastErrors.remove(moduleId);
        } catch (error) {
          _lastErrors[moduleId] = error;
        } finally {
          _enabledStates[moduleId] = false;
          stateChanged = true;
        }
      }
    } catch (error) {
      _enabledStates[moduleId] = false;
      _lastErrors[moduleId] = error;
    } finally {
      _transitioningIds.remove(moduleId);
    }

    if (stateChanged) {
      await _context.storage?.writeString(
        _storageKey,
        jsonEncode(_enabledStates),
      );
      _context.eventBus.emit(
        ModuleStateChangedEvent(moduleId: moduleId, enabled: enabled),
      );
    }
    _safeNotify();
  }

  /// Disposes all active modules on application shutdown, isolating errors.
  Future<void> disposeAll() async {
    for (final module in activeModules) {
      try {
        await module.onDispose();
      } catch (error) {
        _lastErrors[module.id] = error;
      }
    }
    _initialized = false;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
