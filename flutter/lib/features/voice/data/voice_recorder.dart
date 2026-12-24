import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sehat_saathi/features/voice/data/voice_api.dart';

/// Why recording could not start; each has its own message (VdaTab.tsx:294-297, 385-394).
enum RecorderFailure {
  /// No recorder on this device (the PWA: no `getUserMedia` or `MediaRecorder`).
  unavailable,

  /// The patient refused the microphone.
  denied,

  /// Anything else.
  failed,
}

class VoiceRecorderException implements Exception {
  VoiceRecorderException(this.reason);

  final RecorderFailure reason;

  @override
  String toString() => 'VoiceRecorderException($reason)';
}

/// The microphone. One recording at a time.
abstract class VoiceRecorder {
  /// Starts recording, asking for the microphone permission first if needed. Throws [VoiceRecorderException].
  Future<void> start();

  /// Stops and returns the recording, or null when nothing was recorded.
  Future<RecordedAudio?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();
}

/// Where recording is not possible (tests, the web preview): every start fails as "unavailable".
class UnsupportedVoiceRecorder implements VoiceRecorder {
  @override
  Future<void> start() async => throw VoiceRecorderException(RecorderFailure.unavailable);

  @override
  Future<RecordedAudio?> stop() async => null;

  @override
  Future<void> cancel() async {}
}

/// The phone's microphone, recording mono AAC (.m4a) to a temporary file.
///
/// The PWA records WebM/Opus where the WebView can, else the device default (voice-capture.ts:12-14); the
/// server accepts both. Echo cancellation, noise suppression and automatic gain are asked for and used where the
/// phone supports them, as in the PWA (voice-capture.ts:2-9).
class PhoneVoiceRecorder implements VoiceRecorder {
  AudioRecorder? _recorder;

  @override
  Future<void> start() async {
    final recorder = AudioRecorder();
    try {
      if (!await recorder.hasPermission()) throw VoiceRecorderException(RecorderFailure.denied);
      final folder = await getTemporaryDirectory();
      await recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: '${folder.path}/vda-recording-${DateTime.now().microsecondsSinceEpoch}.m4a',
      );
      _recorder = recorder;
    } catch (error) {
      await recorder.dispose();
      if (error is VoiceRecorderException) rethrow;
      throw VoiceRecorderException(RecorderFailure.failed);
    }
  }

  @override
  Future<RecordedAudio?> stop() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return null;
    try {
      final path = await recorder.stop();
      if (path == null) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      await file.delete().then<void>((_) {}, onError: (Object _) {});
      return bytes.isEmpty ? null : (bytes: bytes, mimeType: 'audio/mp4');
    } finally {
      await recorder.dispose();
    }
  }

  @override
  Future<void> cancel() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    try {
      await recorder.cancel(); // also deletes the file
    } finally {
      await recorder.dispose();
    }
  }
}
