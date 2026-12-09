import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final autoVoiceControllerProvider = NotifierProvider<AutoVoiceController, bool>(AutoVoiceController.new);

/// The "read answers aloud automatically" switch in the chat header (PWA VdaTab.tsx:84-87, 263-272).
///
/// Saved on the phone under `vda-auto-voice` as 'on' / 'off'. ON by default, unless the build sets
/// `--dart-define=AUTO_VOICE_DEFAULT=off` (the PWA's VITE_AUTO_VOICE_DEFAULT).
class AutoVoiceController extends Notifier<bool> {
  static const _key = 'vda-auto-voice';
  static const _buildDefault = String.fromEnvironment('AUTO_VOICE_DEFAULT');

  @override
  bool build() {
    Future.microtask(_load);
    return _buildDefault != 'off';
  }

  Future<void> _load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null) state = saved == 'on';
    } catch (_) {
      // Storage unavailable: keep the default.
    }
  }

  Future<void> toggle() async {
    state = !state;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, state ? 'on' : 'off');
    } catch (_) {
      // The switch still works for this run.
    }
  }
}
