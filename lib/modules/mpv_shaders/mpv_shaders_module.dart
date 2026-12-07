import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/bus/omni_event_bus.dart';
import '../../core/player/omni_player_controller.dart';
import '../../core/plugin_api/module_context.dart';
import '../../core/plugin_api/omni_module.dart';
import '../../ui/theme/omni_theme.dart';
import '../../ui/widgets/bili_icons.dart';
import '../../ui/widgets/player/omni_cinema_control_bar.dart';
import '../../ui/widgets/glass/omni_glass.dart';
import '../../ui/widgets/omni_window_chrome.dart';
import '../../ui/widgets/settings/omni_settings_components.dart';
import 'shader_compare_preview.dart';
import 'shader_manager.dart';

/// Zero-intrusion mpv real-time `.glsl` shader manager module with
/// bundled MIT Anime4K v4.0.1 presets, local import, and live A/B compare.
class MpvShadersModule extends OmniModule {
  static const String _configStorageKey = 'module_mpv_shaders_v1';

  final ShaderManager _manager;
  final Future<Uint8List> Function(String assetPath)? _assetLoader;
  final Future<List<String>> Function()? _filePicker;
  final Future<void> Function(String dirPath)? _directoryOpener;

  OmniModuleContext? _context;
  StreamSubscription<VideoLoadedEvent>? _videoSub;
  ValueNotifier<int>? _stateNotifier;

  String _shaderDir = '';
  OmniShaderPreset _activePreset = OmniShaderPreset.off;
  List<String> _activeShaders = <String>[];
  List<String> _lastAppliedToPlayer = const <String>[];
  bool _comparingOriginal = false;

  MpvShadersModule({
    ShaderManager? manager,
    this._assetLoader,
    this._filePicker,
    this._directoryOpener,
  }) : _manager = manager ?? ShaderManager();

  @override
  String get id => 'com.omnibili.mpv_shaders';

  @override
  String get name => '画质着色器';

  @override
  String get version => '1.1.0';

  @override
  String get description => '一键部署 Anime4K 预设、导入本地 .glsl 与实时 A/B 画质对比';

  @override
  bool get hasSettingsPage => true;

  String get shaderDir => _shaderDir;
  OmniShaderPreset get activePreset => _activePreset;
  List<String> get activeShaders => List.unmodifiable(_activeShaders);
  bool get isComparingOriginal => _comparingOriginal;
  ValueListenable<int>? get stateListenable => _stateNotifier;

  @override
  Future<void> onInit(OmniModuleContext context) async {
    _context = context;
    _stateNotifier = ValueNotifier<int>(0);
    _comparingOriginal = false;
    _lastAppliedToPlayer = const <String>[];
    await _loadSettings(context);

    if (_shaderDir.isEmpty) {
      try {
        final supportDir = await getApplicationSupportDirectory();
        final defaultDir = Directory(
          '${supportDir.path}${Platform.pathSeparator}shaders',
        );
        if (!await defaultDir.exists()) {
          await defaultDir.create(recursive: true);
        }
        _shaderDir = defaultDir.path;
      } catch (_) {}
    }

    _videoSub = context.eventBus.on<VideoLoadedEvent>().listen((_) {
      _comparingOriginal = false;
      _notifyState();
      if (_activeShaders.isNotEmpty) {
        unawaited(_pushShadersToPlayer(_activeShaders, force: true));
      }
    });
  }

  void _notifyState() {
    final notifier = _stateNotifier;
    if (notifier != null) {
      notifier.value++;
    }
  }

  Future<void> _loadSettings(OmniModuleContext context) async {
    final raw = await context.loadPersistedSetting(_configStorageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _shaderDir = (map['shaderDir'] ?? _shaderDir).toString();
      final list = map['activeShaders'];
      if (list is List) {
        _activeShaders = ShaderManager.sanitizeExecutablePaths(
          list.map((e) => e.toString()).toList(growable: false),
        );
      }
      final rawPreset = map['activePreset']?.toString();
      if (rawPreset != null && rawPreset.isNotEmpty) {
        _activePreset = OmniShaderPreset.fromId(rawPreset);
      } else {
        _activePreset = _inferPreset(_activeShaders);
      }
    } catch (_) {}
  }

  OmniShaderPreset _inferPreset(List<String> paths) {
    if (paths.isEmpty) return OmniShaderPreset.off;
    final names = paths.map(ShaderManager.fileName).toList(growable: false);
    for (final preset in <OmniShaderPreset>[
      OmniShaderPreset.anime4kEfficiency,
      OmniShaderPreset.anime4kQuality,
      OmniShaderPreset.anime4kRestore,
    ]) {
      if (listEquals(names, preset.shaderFiles)) {
        return preset;
      }
    }
    return OmniShaderPreset.custom;
  }

  Future<void> _saveSettings() async {
    final ctx = _context;
    if (ctx == null) return;
    await ctx.savePersistedSetting(
      _configStorageKey,
      jsonEncode(<String, Object?>{
        'shaderDir': _shaderDir,
        'activePreset': _activePreset.id,
        'activeShaders': _activeShaders,
      }),
    );
  }

  Future<void> _pushShadersToPlayer(
    List<String> paths, {
    bool force = false,
  }) async {
    if (!force && listEquals(paths, _lastAppliedToPlayer)) {
      return;
    }
    _lastAppliedToPlayer = List<String>.unmodifiable(paths);
    await _context?.playerController.setShaders(_lastAppliedToPlayer);
  }

  Future<String> _ensureShaderDir({String? overrideDir}) async {
    final chosen = (overrideDir != null && overrideDir.trim().isNotEmpty)
        ? overrideDir.trim()
        : _shaderDir.trim();
    String targetPath;
    if (chosen.isNotEmpty) {
      targetPath = chosen;
    } else {
      final supportDir = await getApplicationSupportDirectory();
      targetPath = '${supportDir.path}${Platform.pathSeparator}shaders';
      _shaderDir = targetPath;
    }
    final dir = Directory(targetPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return targetPath;
  }

  Future<OmniShaderDeployResult> deployBundledAnime4K({
    bool overwrite = false,
  }) async {
    final dir = await _ensureShaderDir();
    final result = await _manager.deployBundledAnime4K(
      dir,
      overwrite: overwrite,
      assetLoader: _assetLoader,
    );
    _notifyState();
    return result;
  }

  Future<OmniShaderImportResult> importShadersFromPaths(
    List<String> sourcePaths, {
    String? targetDir,
  }) async {
    final dir = await _ensureShaderDir(overrideDir: targetDir);
    final result = await _manager.importLocalShaders(sourcePaths, dir);
    _notifyState();
    return result;
  }

  Future<OmniShaderImportResult?> pickAndImportShaders({
    String? targetDir,
  }) async {
    final pickedPaths = _filePicker != null
        ? await _filePicker()
        : await _defaultPickGlslFiles();
    if (pickedPaths.isEmpty) return null;
    return importShadersFromPaths(pickedPaths, targetDir: targetDir);
  }

  static Future<List<String>> _defaultPickGlslFiles() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const <String>['glsl'],
      dialogTitle: '选择 .glsl 着色器脚本',
    );
    if (res == null) return const <String>[];
    return res.paths.whereType<String>().toList(growable: false);
  }

  Future<void> openShaderDirectory({String? targetDir}) async {
    final dir = await _ensureShaderDir(overrideDir: targetDir);
    if (_directoryOpener != null) {
      await _directoryOpener(dir);
      return;
    }
    if (Platform.isWindows) {
      await Process.start('explorer.exe', <String>[dir], runInShell: false);
    } else if (Platform.isMacOS) {
      await Process.start('open', <String>[dir], runInShell: false);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', <String>[dir], runInShell: false);
    }
  }

  Future<void> selectPreset(OmniShaderPreset preset) async {
    _comparingOriginal = false;
    _activePreset = preset;

    if (preset == OmniShaderPreset.off) {
      _activeShaders = <String>[];
      await _pushShadersToPlayer(_activeShaders);
      await _saveSettings();
      _notifyState();
      return;
    }

    if (preset == OmniShaderPreset.custom) {
      await _pushShadersToPlayer(_activeShaders);
      await _saveSettings();
      _notifyState();
      return;
    }

    final dir = await _ensureShaderDir();
    var resolved = await _manager.resolveExistingPresetPaths(preset, dir);
    if (resolved.length < preset.shaderFiles.length) {
      await _manager.deployBundledAnime4K(
        dir,
        overwrite: false,
        assetLoader: _assetLoader,
      );
      resolved = await _manager.resolveExistingPresetPaths(preset, dir);
    }
    _activeShaders = ShaderManager.sanitizeExecutablePaths(resolved);
    await _pushShadersToPlayer(_activeShaders);
    await _saveSettings();
    _notifyState();
  }

  Future<void> applyShaders(
    List<String> paths, {
    OmniShaderPreset? preset,
  }) async {
    _comparingOriginal = false;
    _activeShaders = ShaderManager.sanitizeExecutablePaths(paths);
    _activePreset = preset ?? _inferPreset(_activeShaders);
    await _pushShadersToPlayer(_activeShaders);
    await _saveSettings();
    _notifyState();
  }

  Future<void> setOriginalCompare(bool comparingOriginal) async {
    if (_activeShaders.isEmpty) {
      if (_comparingOriginal) {
        _comparingOriginal = false;
        _notifyState();
      }
      return;
    }
    if (_comparingOriginal == comparingOriginal) return;
    _comparingOriginal = comparingOriginal;
    await _pushShadersToPlayer(
      comparingOriginal ? const <String>[] : _activeShaders,
    );
    _notifyState();
  }

  @override
  Future<void> onDispose() async {
    await _videoSub?.cancel();
    _videoSub = null;
    _comparingOriginal = false;
    _lastAppliedToPlayer = const <String>[];
    await _context?.playerController.setShaders(const <String>[]);
    _stateNotifier?.dispose();
    _stateNotifier = null;
    _context = null;
  }

  @override
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) {
    final notifier = _stateNotifier;
    if (_context == null || notifier == null) return null;
    return ValueListenableBuilder<int>(
      valueListenable: notifier,
      builder: (context, _, _) {
        final activeCount = _activeShaders.length;
        final isActive = activeCount > 0 && !_comparingOriginal;
        final tooltip = activeCount == 0
            ? 'mpv 画质着色器 (未开启)'
            : (_comparingOriginal
                ? 'mpv 画质着色器 (A/B 原画对比中)'
                : 'mpv 画质着色器 (${_activePreset.shortLabel} · $activeCount)');
        return OmniCinemaIconButton(
          key: const Key('player_shader_action_btn'),
          tooltip: tooltip,
          active: isActive,
          activeColor: const Color(0xFF7CC7FF),
          icon: BiliSvg(
            'ui/wand_effects_line',
            size: 18,
            color: isActive
                ? const Color(0xFF7CC7FF)
                : Colors.white.withValues(alpha: 0.92),
          ),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _ShaderQuickDialog(module: this),
          ),
        );
      },
    );
  }

  @override
  Widget? buildSettingsPage(BuildContext context) {
    return _ShadersSettingsPage(
      module: this,
      manager: _manager,
      onSave: (dir, preset, shaders) async {
        _shaderDir = dir;
        await applyShaders(shaders, preset: preset);
      },
    );
  }
}

class _ShaderQuickDialog extends StatefulWidget {
  final MpvShadersModule module;

  const _ShaderQuickDialog({required this.module});

  @override
  State<_ShaderQuickDialog> createState() => _ShaderQuickDialogState();
}

class _ShaderQuickDialogState extends State<_ShaderQuickDialog> {
  bool _busy = false;

  @override
  void dispose() {
    if (widget.module.isComparingOriginal) {
      unawaited(widget.module.setOriginalCompare(false));
    }
    super.dispose();
  }

  Future<void> _runPreset(OmniShaderPreset preset) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.module.selectPreset(preset);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final screenSize = MediaQuery.sizeOf(context);
    final maxDialogHeight = (screenSize.height - 48).clamp(240.0, 560.0);

    final notifier = widget.module.stateListenable;
    Widget contentBuilder(BuildContext context) {
      final preset = widget.module.activePreset;
      final activeCount = widget.module.activeShaders.length;
      final comparing = widget.module.isComparingOriginal;

      return Container(
        decoration: BoxDecoration(
          color: const Color(0xF01A1D24),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  BiliSvg('ui/wand_effects_line', size: 18, color: accent),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'mpv 实时画质着色器',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: activeCount > 0
                          ? accent.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      preset.shortLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: activeCount > 0 ? accent : Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in OmniShaderPreset.selectablePresets)
                        SizedBox(
                          width: tileWidth,
                          child: _QuickPresetButton(
                            key: Key('player_shader_preset_${item.id}'),
                            preset: item,
                            selected: preset == item,
                            accent: accent,
                            disabled: _busy,
                            onTap: () => unawaited(_runPreset(item)),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('player_shader_ab_compare_btn'),
                onPressed: activeCount == 0 || _busy
                    ? null
                    : () => unawaited(
                          widget.module.setOriginalCompare(!comparing),
                        ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: comparing ? Colors.white : Colors.white70,
                  backgroundColor: comparing
                      ? accent.withValues(alpha: 0.28)
                      : Colors.white.withValues(alpha: 0.06),
                  side: BorderSide(
                    color: comparing
                        ? accent
                        : Colors.white.withValues(alpha: 0.16),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: BiliSvg(
                  comparing ? 'ui/eye_browse_off_line' : 'ui/eye_browse_line',
                  size: 16,
                  color: activeCount == 0
                      ? Colors.white30
                      : (comparing ? accent : Colors.white70),
                ),
                label: Text(
                  comparing ? '正在对比原画（点击恢复着色器）' : '实时 A/B 原画对比',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                activeCount == 0
                    ? '当前为原画直出，未加载着色器'
                    : (comparing
                        ? '已临时暂停着色器，显示原始视频帧'
                        : '当前生效 $activeCount 个着色器阶段'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Colors.white60),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    key: const Key('player_shader_advanced_btn'),
                    onPressed: () {
                      final nav = Navigator.of(context);
                      nav.pop();
                      final page = widget.module.buildSettingsPage(context);
                      if (page != null) {
                        unawaited(
                          nav.push(
                            MaterialPageRoute<void>(builder: (_) => page),
                          ),
                        );
                      }
                    },
                    child: const Text(
                      '高级配置',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('完成'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 400,
          maxHeight: maxDialogHeight,
        ),
        child: notifier == null
            ? contentBuilder(context)
            : ValueListenableBuilder<int>(
                valueListenable: notifier,
                builder: (context, _, _) => contentBuilder(context),
              ),
      ),
    );
  }
}

class _QuickPresetButton extends StatelessWidget {
  final OmniShaderPreset preset;
  final bool selected;
  final Color accent;
  final bool disabled;
  final VoidCallback onTap;

  const _QuickPresetButton({
    super.key,
    required this.preset,
    required this.selected,
    required this.accent,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.24)
          : Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : Colors.white.withValues(alpha: 0.14),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  preset.shortLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : Colors.white70,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                BiliSvg('ui/checkmark_circle_fill', size: 13, color: accent),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ShadersSettingsPage extends StatefulWidget {
  final MpvShadersModule module;
  final ShaderManager manager;
  final Future<void> Function(
    String dir,
    OmniShaderPreset preset,
    List<String> shaders,
  ) onSave;

  const _ShadersSettingsPage({
    required this.module,
    required this.manager,
    required this.onSave,
  });

  @override
  State<_ShadersSettingsPage> createState() => _ShadersSettingsPageState();
}

class _ShadersSettingsPageState extends State<_ShadersSettingsPage> {
  late final TextEditingController _dirController;
  List<File> _files = const <File>[];
  late OmniShaderPreset _selectedPreset;
  late List<String> _orderedSelected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _dirController = TextEditingController(text: widget.module.shaderDir);
    _selectedPreset = widget.module.activePreset;
    _orderedSelected = List<String>.from(widget.module.activeShaders);
    unawaited(_rescan());
  }

  @override
  void dispose() {
    _dirController.dispose();
    super.dispose();
  }

  Future<void> _rescan() async {
    final files = await widget.manager.scanShaders(_dirController.text);
    if (!mounted) return;
    setState(() => _files = files);
  }

  Future<void> _deployBundledAnime4K() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dir = _dirController.text.trim().isNotEmpty
          ? _dirController.text.trim()
          : widget.module.shaderDir;
      final res = await widget.manager.deployBundledAnime4K(
        dir,
        overwrite: false,
        assetLoader: widget.module._assetLoader,
      );
      final files = await widget.manager.scanShaders(dir);
      if (!mounted) return;
      setState(() => _files = files);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Anime4K 官方包就绪：新部署 ${res.deployedCount} 个，已存在 ${res.skippedCount} 个',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importLocalShaders() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await widget.module.pickAndImportShaders(
        targetDir: _dirController.text.trim(),
      );
      if (!mounted || res == null) return;
      await _rescan();
      if (!mounted) return;
      final rejectedHint = res.rejectedReasons.isEmpty
          ? ''
          : '，跳过 ${res.rejectedReasons.length} 个无效文件';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('成功导入 ${res.importedCount} 个着色器$rejectedHint')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectPresetInEditor(OmniShaderPreset preset) async {
    if (_busy) return;
    if (preset == OmniShaderPreset.off) {
      setState(() {
        _selectedPreset = OmniShaderPreset.off;
        _orderedSelected = <String>[];
      });
      return;
    }

    setState(() => _busy = true);
    try {
      final dir = _dirController.text.trim().isNotEmpty
          ? _dirController.text.trim()
          : widget.module.shaderDir;
      final results = await Future.wait<Object>(<Future<Object>>[
        widget.manager.resolveExistingPresetPaths(preset, dir),
        widget.manager.scanShaders(dir),
      ]);
      var resolved = results[0] as List<String>;
      var files = results[1] as List<File>;
      if (resolved.length < preset.shaderFiles.length && dir.isNotEmpty) {
        await widget.manager.deployBundledAnime4K(
          dir,
          overwrite: false,
          assetLoader: widget.module._assetLoader,
        );
        final refreshed = await Future.wait<Object>(<Future<Object>>[
          widget.manager.resolveExistingPresetPaths(preset, dir),
          widget.manager.scanShaders(dir),
        ]);
        resolved = refreshed[0] as List<String>;
        files = refreshed[1] as List<File>;
      }
      if (!mounted) return;
      setState(() {
        _files = files;
        _selectedPreset = preset;
        _orderedSelected = List<String>.from(resolved);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleShaderFile(String path, bool enabled) {
    setState(() {
      if (enabled) {
        if (!_orderedSelected.contains(path)) {
          _orderedSelected = <String>[..._orderedSelected, path];
        }
      } else {
        _orderedSelected =
            _orderedSelected.where((p) => p != path).toList(growable: true);
      }
      _selectedPreset =
          _orderedSelected.isEmpty ? OmniShaderPreset.off : OmniShaderPreset.custom;
    });
  }

  void _moveSelected(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _orderedSelected.length) return;
    setState(() {
      final next = List<String>.from(_orderedSelected);
      final item = next.removeAt(index);
      next.insert(target, item);
      _orderedSelected = next;
      _selectedPreset = OmniShaderPreset.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final selectedSet = _orderedSelected.toSet();
    final unselectedFiles =
        _files.where((f) => !selectedSet.contains(f.path)).toList(growable: false);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: OmniAmbientBackdrop(
        subtle: true,
        child: Column(
          children: [
            OmniWindowTitleBar(
              useGlass: true,
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              borderRadius: BorderRadius.circular(20),
              boxShadow: OmniThemeTokens.sidebarShadow(theme.brightness),
              leading: OmniBackButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              center: Text(
                'mpv 画质着色器设置',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: FilledButton(
                key: const Key('shader_settings_save_btn'),
                onPressed: _busy
                    ? null
                    : () async {
                        await widget.onSave(
                          _dirController.text.trim(),
                          _selectedPreset,
                          _orderedSelected,
                        );
                        if (context.mounted) Navigator.of(context).pop();
                      },
                child: const Text('保存并应用'),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    children: [
                      OmniSettingsSectionCard(
                        title: '画质增强预设 & 实时对比',
                        iconSvg: 'ui/wand_effects_line',
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final cols =
                                        constraints.maxWidth >= 560 ? 4 : 2;
                                    final spacing = 10.0;
                                    final cardW = (constraints.maxWidth -
                                            spacing * (cols - 1)) /
                                        cols;
                                    return Wrap(
                                      spacing: spacing,
                                      runSpacing: spacing,
                                      children: [
                                        for (final preset in OmniShaderPreset
                                            .selectablePresets)
                                          SizedBox(
                                            width: cardW,
                                            child: _PresetSelectCard(
                                              key: Key(
                                                'shader_preset_card_${preset.id}',
                                              ),
                                              preset: preset,
                                              selected:
                                                  _selectedPreset == preset,
                                              accent: accent,
                                              onTap: () => unawaited(
                                                _selectPresetInEditor(preset),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 14),
                                OmniShaderComparePreview(
                                  preset: _selectedPreset,
                                  activeStageCount: _orderedSelected.length,
                                ),
                                const SizedBox(height: 12),
                                if (_orderedSelected.isEmpty)
                                  Text(
                                    '当前为原画直出，未启用着色器阶段',
                                    style: OmniSettingsTypography.subtitleStyle(
                                      context,
                                    ),
                                  )
                                else
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (var i = 0;
                                          i < _orderedSelected.length;
                                          i++)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(
                                              alpha: 0.10,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: accent.withValues(
                                                alpha: 0.25,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            '${i + 1}. ${ShaderManager.fileName(_orderedSelected[i]).replaceAll('.glsl', '')}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: accent,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      OmniSettingsSectionCard(
                        title: '一键导入与自定义着色器链',
                        iconSvg: 'ui/palette_theme_line',
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.icon(
                                      key: const Key(
                                        'shader_deploy_anime4k_btn',
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => unawaited(
                                                _deployBundledAnime4K(),
                                              ),
                                      icon: BiliSvg(
                                        'ui/arrow_download_down_line',
                                        size: 15,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                      label: const Text(
                                        '一键部署 Anime4K 官方包 (9个)',
                                      ),
                                    ),
                                    FilledButton.tonalIcon(
                                      key: const Key('shader_import_local_btn'),
                                      onPressed: _busy
                                          ? null
                                          : () => unawaited(
                                                _importLocalShaders(),
                                              ),
                                      icon: BiliSvg(
                                        'ui/folder_add_line',
                                        size: 15,
                                        color: theme
                                            .colorScheme.onSecondaryContainer,
                                      ),
                                      label: const Text('导入本地 .glsl'),
                                    ),
                                    OutlinedButton.icon(
                                      key: const Key('shader_open_dir_btn'),
                                      onPressed: () => unawaited(
                                        widget.module.openShaderDirectory(
                                          targetDir: _dirController.text.trim(),
                                        ),
                                      ),
                                      icon: BiliSvg(
                                        'ui/folder_download_line',
                                        size: 15,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                      label: const Text('打开目录'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _dirController,
                                        style: const TextStyle(fontSize: 12.5),
                                        decoration: const InputDecoration(
                                          labelText: '.glsl 着色器目录',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    FilledButton.tonal(
                                      key: const Key('shader_rescan_btn'),
                                      onPressed: () => unawaited(_rescan()),
                                      child: const Text('扫描'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (_orderedSelected.isEmpty && _files.isEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                              child: Text(
                                '未发现 .glsl 着色器脚本，可点击上方“一键部署 Anime4K 官方包”或“导入本地 .glsl”。',
                                style: OmniSettingsTypography.subtitleStyle(
                                  context,
                                ),
                              ),
                            )
                          else ...[
                            for (var i = 0; i < _orderedSelected.length; i++)
                              _buildActiveShaderRow(
                                context,
                                index: i,
                                path: _orderedSelected[i],
                                total: _orderedSelected.length,
                              ),
                            for (final file in unselectedFiles)
                              CheckboxListTile(
                                title: Text(
                                  ShaderManager.fileName(file.path),
                                  style:
                                      OmniSettingsTypography.titleStyle(context),
                                ),
                                subtitle: Text(
                                  file.path,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OmniSettingsTypography.subtitleStyle(
                                    context,
                                  ),
                                ),
                                value: false,
                                onChanged: (checked) => _toggleShaderFile(
                                  file.path,
                                  checked == true,
                                ),
                              ),
                          ],
                        ],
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

  Widget _buildActiveShaderRow(
    BuildContext context, {
    required int index,
    required String path,
    required int total,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Checkbox(
        value: true,
        onChanged: (checked) => _toggleShaderFile(path, checked == true),
      ),
      title: Text(
        '${index + 1}. ${ShaderManager.fileName(path)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OmniSettingsTypography.titleStyle(context),
      ),
      subtitle: Text(
        path,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: OmniSettingsTypography.subtitleStyle(context),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: Key('shader_move_up_$index'),
            tooltip: '上移',
            visualDensity: VisualDensity.compact,
            onPressed: index > 0 ? () => _moveSelected(index, -1) : null,
            icon: BiliSvg(
              'ui/arrow_up_narrow_line',
              size: 16,
              color: index > 0
                  ? theme.colorScheme.primary
                  : theme.disabledColor,
            ),
          ),
          IconButton(
            key: Key('shader_move_down_$index'),
            tooltip: '下移',
            visualDensity: VisualDensity.compact,
            onPressed:
                index + 1 < total ? () => _moveSelected(index, 1) : null,
            icon: BiliSvg(
              'ui/arrow_down_narrow_line',
              size: 16,
              color: index + 1 < total
                  ? theme.colorScheme.primary
                  : theme.disabledColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetSelectCard extends StatelessWidget {
  final OmniShaderPreset preset;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _PresetSelectCard({
    super.key,
    required this.preset,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? accent.withValues(alpha: 0.08)
          : theme.colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : OmniThemeTokens.hairlineColor(context),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preset.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? accent : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      preset.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OmniSettingsTypography.subtitleStyle(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (selected
                              ? accent
                              : theme.colorScheme.onSurfaceVariant)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      preset.gpuLoadLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? accent
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
