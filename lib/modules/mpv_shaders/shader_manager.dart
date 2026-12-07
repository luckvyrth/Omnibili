import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Built-in mpv shader quality presets and custom chain state.
enum OmniShaderPreset {
  off(
    id: 'off',
    label: '原画关闭',
    shortLabel: '原画关闭',
    subtitle: '直出不处理',
    gpuLoadLabel: 'GPU 无',
    shaderFiles: <String>[],
  ),
  anime4kEfficiency(
    id: 'anime4k_efficiency',
    label: 'Anime4K 效率档',
    shortLabel: '效率档',
    subtitle: '轻快 60fps',
    gpuLoadLabel: '低负载',
    shaderFiles: <String>[
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_M.glsl',
      'Anime4K_Restore_CNN_S.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_S.glsl',
    ],
  ),
  anime4kQuality(
    id: 'anime4k_quality',
    label: 'Anime4K 画质档',
    shortLabel: '画质档',
    subtitle: '高精线条重建',
    gpuLoadLabel: '中/高负载',
    shaderFiles: <String>[
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_VL.glsl',
      'Anime4K_Upscale_CNN_x2_VL.glsl',
      'Anime4K_AutoDownscalePre_x2.glsl',
      'Anime4K_AutoDownscalePre_x4.glsl',
      'Anime4K_Upscale_CNN_x2_M.glsl',
    ],
  ),
  anime4kRestore(
    id: 'anime4k_restore',
    label: '清晰度修复',
    shortLabel: '清晰度修复',
    subtitle: '去压缩噪点',
    gpuLoadLabel: '低负载',
    shaderFiles: <String>[
      'Anime4K_Clamp_Highlights.glsl',
      'Anime4K_Restore_CNN_M.glsl',
      'Anime4K_Restore_CNN_S.glsl',
    ],
  ),
  custom(
    id: 'custom',
    label: '自定义着色器链',
    shortLabel: '自定义',
    subtitle: '按顺序组合本地脚本',
    gpuLoadLabel: '自定义',
    shaderFiles: <String>[],
  );

  final String id;
  final String label;
  final String shortLabel;
  final String subtitle;
  final String gpuLoadLabel;
  final List<String> shaderFiles;

  const OmniShaderPreset({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.subtitle,
    required this.gpuLoadLabel,
    required this.shaderFiles,
  });

  static const List<OmniShaderPreset> selectablePresets = <OmniShaderPreset>[
    OmniShaderPreset.off,
    OmniShaderPreset.anime4kEfficiency,
    OmniShaderPreset.anime4kQuality,
    OmniShaderPreset.anime4kRestore,
  ];

  static OmniShaderPreset fromId(String? id) {
    for (final p in values) {
      if (p.id == id) return p;
    }
    return OmniShaderPreset.off;
  }
}

/// Result of deploying bundled Anime4K shaders into the target directory.
class OmniShaderDeployResult {
  final int deployedCount;
  final int skippedCount;
  final List<String> targetPaths;

  const OmniShaderDeployResult({
    required this.deployedCount,
    required this.skippedCount,
    required this.targetPaths,
  });
}

/// Result of validating and importing local `.glsl` shader files.
class OmniShaderImportResult {
  final int importedCount;
  final List<String> importedPaths;
  final List<String> rejectedReasons;

  const OmniShaderImportResult({
    required this.importedCount,
    required this.importedPaths,
    required this.rejectedReasons,
  });
}

/// Discovers, validates, deploys, and resolves `.glsl` shader scripts.
class ShaderManager {
  static const int maxShaderFileBytes = 2 * 1024 * 1024;
  static const String bundledAssetPrefix = 'assets/shaders/anime4k/';
  static const List<String> bundledAnime4KFiles = <String>[
    'Anime4K_Clamp_Highlights.glsl',
    'Anime4K_Restore_CNN_S.glsl',
    'Anime4K_Restore_CNN_M.glsl',
    'Anime4K_Restore_CNN_VL.glsl',
    'Anime4K_Upscale_CNN_x2_S.glsl',
    'Anime4K_Upscale_CNN_x2_M.glsl',
    'Anime4K_Upscale_CNN_x2_VL.glsl',
    'Anime4K_AutoDownscalePre_x2.glsl',
    'Anime4K_AutoDownscalePre_x4.glsl',
  ];

  static Future<Uint8List> defaultAssetLoader(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Extracts a safe `.glsl` filename or returns `null` if invalid/unsafe.
  static String? sanitizeShaderFileName(String rawName) {
    final base = rawName.trim();
    if (base.isEmpty ||
        base == '.' ||
        base == '..' ||
        base.contains('..') ||
        base.contains('/') ||
        base.contains('\\') ||
        base.contains(';') ||
        base.contains(':') ||
        base.contains('\x00')) {
      return null;
    }
    for (final code in base.codeUnits) {
      if (code < 32) return null;
    }
    if (!base.toLowerCase().endsWith('.glsl')) {
      return null;
    }
    return base;
  }

  /// Validates that [bytes] is non-empty, within 2 MB, and valid UTF-8 text.
  static bool isValidShaderTextBytes(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxShaderFileBytes) {
      return false;
    }
    for (final b in bytes) {
      if (b == 0) return false;
    }
    try {
      utf8.decode(bytes);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Deduplicates executable shader paths while preserving exact order and
  /// skipping Windows delimiter `;` injection.
  static List<String> sanitizeExecutablePaths(List<String> paths) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (Platform.isWindows && trimmed.contains(';')) continue;
      if (seen.add(trimmed)) {
        out.add(trimmed);
      }
    }
    return List<String>.unmodifiable(out);
  }

  /// Returns sorted `.glsl` shader files in [directoryPath].
  Future<List<File>> scanShaders(String directoryPath) async {
    final trimmed = directoryPath.trim();
    if (trimmed.isEmpty) return const <File>[];

    final dir = Directory(trimmed);
    if (!dir.existsSync()) return const <File>[];

    final shaders = <File>[];
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is File && entity.path.toLowerCase().endsWith('.glsl')) {
        shaders.add(entity);
      }
    }
    shaders.sort((a, b) => a.path.compareTo(b.path));
    return shaders;
  }

  /// Deploys the 9 MIT Anime4K v4.0.1 shaders into [targetDir] in parallel.
  Future<OmniShaderDeployResult> deployBundledAnime4K(
    String targetDir, {
    bool overwrite = false,
    Future<Uint8List> Function(String assetPath)? assetLoader,
  }) async {
    final trimmedDir = targetDir.trim();
    if (trimmedDir.isEmpty) {
      return const OmniShaderDeployResult(
        deployedCount: 0,
        skippedCount: 0,
        targetPaths: <String>[],
      );
    }
    final dir = Directory(trimmedDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final loader = assetLoader ?? defaultAssetLoader;
    var deployed = 0;
    var skipped = 0;

    final targetPaths = await Future.wait(
      bundledAnime4KFiles.map((fileName) async {
        final destPath = '${dir.path}${Platform.pathSeparator}$fileName';
        final destFile = File(destPath);
        final bytes = await loader('$bundledAssetPrefix$fileName');
        if (!overwrite && await destFile.exists()) {
          final existingLen = await destFile.length();
          if (existingLen == bytes.length) {
            skipped++;
            return destPath;
          }
        }
        await destFile.writeAsBytes(bytes, flush: true);
        deployed++;
        return destPath;
      }),
    );

    return OmniShaderDeployResult(
      deployedCount: deployed,
      skippedCount: skipped,
      targetPaths: List<String>.unmodifiable(targetPaths),
    );
  }

  /// Validates and imports local `.glsl` files into [targetDir].
  Future<OmniShaderImportResult> importLocalShaders(
    List<String> sourcePaths,
    String targetDir, {
    bool overwrite = true,
  }) async {
    final trimmedDir = targetDir.trim();
    if (trimmedDir.isEmpty) {
      return const OmniShaderImportResult(
        importedCount: 0,
        importedPaths: <String>[],
        rejectedReasons: <String>['目标着色器目录为空'],
      );
    }
    final dir = Directory(trimmedDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final imported = <String>[];
    final rejected = <String>[];

    for (final rawSrc in sourcePaths) {
      final srcTrimmed = rawSrc.trim();
      if (srcTrimmed.isEmpty) continue;
      final srcFile = File(srcTrimmed);
      if (!await srcFile.exists()) {
        rejected.add('${fileName(srcTrimmed)}: 文件不存在');
        continue;
      }

      final rawBase = fileName(srcTrimmed);
      final safeName = sanitizeShaderFileName(rawBase);
      if (safeName == null) {
        rejected.add('$rawBase: 仅支持安全的 .glsl 文件名');
        continue;
      }

      final stat = await srcFile.stat();
      if (stat.size <= 0 || stat.size > maxShaderFileBytes) {
        rejected.add('$safeName: 文件大小超出限制 (1B - 2MB)');
        continue;
      }

      final bytes = await srcFile.readAsBytes();
      if (!isValidShaderTextBytes(bytes)) {
        rejected.add('$safeName: 非法二进制或非 UTF-8 着色器文本');
        continue;
      }

      final destPath = '${dir.path}${Platform.pathSeparator}$safeName';
      final destFile = File(destPath);
      if (srcFile.absolute.path.toLowerCase() ==
          destFile.absolute.path.toLowerCase()) {
        imported.add(destPath);
        continue;
      }
      if (!overwrite && await destFile.exists()) {
        imported.add(destPath);
        continue;
      }
      await destFile.writeAsBytes(bytes, flush: true);
      imported.add(destPath);
    }

    return OmniShaderImportResult(
      importedCount: imported.length,
      importedPaths: List<String>.unmodifiable(imported),
      rejectedReasons: List<String>.unmodifiable(rejected),
    );
  }

  /// Resolves ordered paths for [preset] inside [shaderDir].
  List<String> resolvePresetPaths(OmniShaderPreset preset, String shaderDir) {
    final trimmedDir = shaderDir.trim();
    if (trimmedDir.isEmpty || preset.shaderFiles.isEmpty) {
      return const <String>[];
    }
    return preset.shaderFiles
        .map((name) => '$trimmedDir${Platform.pathSeparator}$name')
        .toList(growable: false);
  }

  /// Checks which files for [preset] currently exist in [shaderDir].
  Future<List<String>> resolveExistingPresetPaths(
    OmniShaderPreset preset,
    String shaderDir,
  ) async {
    final candidates = resolvePresetPaths(preset, shaderDir);
    if (candidates.isEmpty) return const <String>[];
    return List<String>.unmodifiable(
      candidates.where((p) => File(p).existsSync()),
    );
  }

  static String fileName(String path) {
    final idx = path.lastIndexOf(Platform.pathSeparator);
    final slash = path.lastIndexOf('/');
    final split = idx > slash ? idx : slash;
    return split >= 0 ? path.substring(split + 1) : path;
  }
}
