import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Plays one spoken answer piece at a time (PWA `waitForAudioPlayback`, voice-playback.ts).
abstract class SpeechPlayer {
  /// Plays [audio] at [rate]. Calls [onPlaying] once the sound starts. Completes when it ends or [stop] is
  /// called; throws when it cannot play.
  Future<void> play(Uint8List audio, {required double rate, required void Function() onPlaying});

  /// Stops the current audio. Its [play] then completes normally, and nothing more is reported for it.
  void stop();
}

/// The phone's audio player.
class AudioSpeechPlayer implements SpeechPlayer {
  AudioPlayer? _player;
  Completer<void>? _done;

  @override
  Future<void> play(Uint8List audio, {required double rate, required void Function() onPlaying}) async {
    final player = AudioPlayer();
    final done = Completer<void>();
    _player = player;
    _done = done;
    var started = false;
    void complete() {
      if (!done.isCompleted) done.complete();
    }

    void fail(Object error) {
      if (!done.isCompleted) done.completeError(error);
    }

    final subscriptions = [
      player.onPlayerStateChanged.listen((state) {
        if (state == PlayerState.playing && !started && !done.isCompleted) {
          started = true;
          onPlaying();
        }
      }, onError: fail),
      player.onPlayerComplete.listen((_) => complete(), onError: fail),
    ];
    try {
      await player.setPlaybackRate(rate);
      await player.play(BytesSource(audio));
      // Some players only take the speed once playing.
      await player.setPlaybackRate(rate);
    } catch (error) {
      fail(error);
    }
    try {
      await done.future;
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      if (identical(_player, player)) {
        _player = null;
        _done = null;
      }
      unawaited(player.dispose().then<void>((_) {}, onError: (Object _) {}));
    }
  }

  @override
  void stop() {
    final player = _player;
    final done = _done;
    _player = null;
    _done = null;
    if (done != null && !done.isCompleted) done.complete();
    if (player != null) unawaited(player.stop().then<void>((_) {}, onError: (Object _) {}));
  }
}
