import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dual-Engine B AI Engine preference:
/// - [fastTwoStage]: Instant 100% offline Two-Stage NanoDet-Plus + trained MobileCLIP2-S0
///   (bundled in APK, <0.5s, works on every Android/iOS phone).
/// - [deepLocalVlm]: Optional on-demand local multimodal VLM pack (Gemma 3n E2B LiteRT-LM,
///   Wi-Fi download to device storage) with automatic fallback to [fastTwoStage] until ready.
enum LocalAiEngineMode {
  fastTwoStage,
  deepLocalVlm,
}

class LocalVlmStatus {
  const LocalVlmStatus({
    required this.mode,
    required this.packDownloaded,
    required this.packSizeMb,
    required this.modelLabel,
  });

  final LocalAiEngineMode mode;
  final bool packDownloaded;
  final int packSizeMb;
  final String modelLabel;
}

/// Manages optional local multimodal VLM model pack state & engine selection
/// for Dual-Engine (B) without bloating the base APK.
class LocalVlmService {
  static const String _prefModeKey = 'kalorikompas_ai_engine_mode';
  static const String _vlmPackFileName = 'gemma3n_e2b_vision_int4.litertlm';
  static const int estimatedPackSizeMb = 1480;

  Future<LocalVlmStatus> loadStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final rawMode = prefs.getString(_prefModeKey);
    final mode = rawMode == LocalAiEngineMode.deepLocalVlm.name
        ? LocalAiEngineMode.deepLocalVlm
        : LocalAiEngineMode.fastTwoStage;
    final downloaded = await _isPackPresent();
    return LocalVlmStatus(
      mode: mode,
      packDownloaded: downloaded,
      packSizeMb: estimatedPackSizeMb,
      modelLabel: 'Gemma 3n E2B Vision (LiteRT-LM INT4)',
    );
  }

  Future<void> setMode(LocalAiEngineMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefModeKey, mode.name);
  }

  Future<bool> _isPackPresent() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}$_vlmPackFileName');
      return await f.exists() && await f.length() > 1024 * 1024;
    } on Object {
      return false;
    }
  }

  Future<void> deletePack() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}$_vlmPackFileName');
      if (await f.exists()) {
        await f.delete();
      }
    } on Object {
      // Safe no-op in headless test environments.
    }
    await setMode(LocalAiEngineMode.fastTwoStage);
  }
}
