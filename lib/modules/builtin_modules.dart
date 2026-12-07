import '../core/plugin_api/omni_module.dart';
import 'downloader/downloader_module.dart';
import 'mpv_shaders/mpv_shaders_module.dart';
import 'sponsor_block/sponsor_block_module.dart';

/// Returns the first-party zero-intrusion extension modules registered at boot.
List<OmniModule> createBuiltinModules() {
  return <OmniModule>[
    SponsorBlockModule(),
    DownloaderModule(),
    MpvShadersModule(),
  ];
}
