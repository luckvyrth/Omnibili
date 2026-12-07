import 'package:flutter/widgets.dart';

import '../player/omni_player_controller.dart';
import 'module_context.dart';

/// Standard microkernel extension contract (v2.1).
///
/// Every feature module under `lib/modules/` implements this class and is
/// discovered dynamically by the shell through `ModuleRegistry.activeModules`.
abstract class OmniModule {
  /// Unique reverse-DNS identifier, e.g. `com.omnibili.sponsor_block`.
  String get id;

  /// Human-readable display name.
  String get name;

  /// Semantic version string.
  String get version;

  /// Optional short description shown in Settings -> 扩展模块.
  String get description => '';

  /// Whether this module is enabled by default on first launch.
  bool get defaultEnabled => true;

  /// Whether this module provides a dedicated settings page.
  bool get hasSettingsPage => false;

  /// Lifecycle hook invoked when the module is activated.
  Future<void> onInit(OmniModuleContext context);

  /// Lifecycle hook invoked when the module is disabled or the app exits.
  Future<void> onDispose();

  /// Optional action widget injected into the right side of player controls.
  Widget? buildPlayerControlAction(BuildContext context, VideoState state) =>
      null;

  /// Optional tab panel injected into the video detail/player sidebar.
  Widget? buildSidePanelTab(BuildContext context, VideoState state) => null;

  /// Optional overlay painted over the player progress bar (e.g. SponsorBlock).
  Widget? buildProgressBarOverlay(BuildContext context, VideoState state) =>
      null;

  /// Optional dedicated settings page inside Settings -> 扩展模块.
  Widget? buildSettingsPage(BuildContext context) => null;
}
