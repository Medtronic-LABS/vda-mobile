import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Plays the short UI tones (PWA `playChime`, vda-mobile/src/utils/i18n.ts:442-487).
abstract class ChimePlayer {
  /// [type] is 'start', 'stop', 'alert' or 'success'.
  ///
  /// KNOWN ISSUE #4 (copied on purpose for parity): any other value, such as 'error',
  /// plays the success tone, exactly like the PWA's default branch.
  void play(String type);
}

class AudioChimePlayer implements ChimePlayer {
  @override
  void play(String type) {
    final file = switch (type) {
      'start' => 'start.wav',
      'stop' => 'stop.wav',
      'alert' => 'alert.wav',
      _ => 'success.wav',
    };
    _playAsset('sounds/$file');
  }

  Future<void> _playAsset(String path) async {
    try {
      final player = AudioPlayer();
      player.onPlayerComplete.first.then((_) => player.dispose());
      await player.play(AssetSource(path));
    } catch (_) {
      // Like the PWA: a sound that cannot play is ignored.
    }
  }
}

final chimePlayerProvider = Provider<ChimePlayer>((ref) => AudioChimePlayer());
