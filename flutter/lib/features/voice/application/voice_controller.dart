import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/chat/application/auto_voice_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/application/place_reply.dart';
import 'package:sehat_saathi/features/voice/data/speech_player.dart';
import 'package:sehat_saathi/features/voice/data/voice_api.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';
import 'package:sehat_saathi/features/voice/domain/spoken_text.dart';

final voiceApiProvider = Provider<VoiceApi>((ref) => VoiceApi(ref.watch(apiClientProvider)));

/// The microphone. Recording works on Android only: main.dart puts in [PhoneVoiceRecorder] there.
final voiceRecorderProvider = Provider<VoiceRecorder>((ref) => UnsupportedVoiceRecorder());

final speechPlayerProvider = Provider<SpeechPlayer>((ref) => AudioSpeechPlayer());

/// The clock for the "too short" rule. Tests replace it.
final voiceClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final voiceControllerProvider = NotifierProvider<VoiceController, VoiceState>(VoiceController.new);

/// `voiceState` in the PWA (VdaTab.tsx:80).
enum VoicePhase { idle, recording, transcribing, autoSending, waitingForVda, error }

class VoiceState {
  const VoiceState({
    this.phase = VoicePhase.idle,
    this.transcript = '',
    this.error = '',
    this.speakingMessageId,
    this.preparing = false,
    this.inputClears = 0,
  });

  final VoicePhase phase;

  /// The words heard, shown while the question is sent (VdaTab.tsx:888-893).
  final String transcript;

  /// The red voice message. Shown only while [phase] is [VoicePhase.error] (VdaTab.tsx:902-904).
  final String error;

  /// The message being read aloud: its button reads "आवाज रोकें".
  final String? speakingMessageId;

  /// "आवाज़ में जवाब तैयार हो रहा है…" until the sound starts (VdaTab.tsx:906-911).
  final bool preparing;

  /// Goes up each time a voice question is sent: the text box is then emptied, as in the PWA (VdaTab.tsx:361).
  final int inputClears;

  /// While a voice question is on its way, the chat's buttons and text box are locked (VdaTab.tsx:569-571).
  bool get busy =>
      phase == VoicePhase.transcribing || phase == VoicePhase.autoSending || phase == VoicePhase.waitingForVda;

  VoiceState copyWith({
    VoicePhase? phase,
    String? transcript,
    String? error,
    String? Function()? speakingMessageId,
    bool? preparing,
    int? inputClears,
  }) => VoiceState(
    phase: phase ?? this.phase,
    transcript: transcript ?? this.transcript,
    error: error ?? this.error,
    speakingMessageId: speakingMessageId != null ? speakingMessageId() : this.speakingMessageId,
    preparing: preparing ?? this.preparing,
    inputClears: inputClears ?? this.inputClears,
  );
}

/// Voice in the chat, copied from the PWA (VdaTab.tsx:79-419): asking by voice, and hearing answers.
///
/// **Asking:** tap the mic, speak, tap again. The recording goes to the server, the words heard are shown, then
/// sent as a normal question. Under 350 ms is "nothing recorded"; recording stops by itself after 120 s.
///
/// **Hearing:** with auto-voice on, every new Sehat Saathi message is read in turn (long ones only when about
/// safety or the prescription, see [buildSpokenPlan]). "सुनें" reads one message in full. A new question, the
/// mic, or switching auto-voice off stops the sound. Each piece is turned into speech by the server and played a
/// little slower (0.96). If it fails, the sound stops; the patient can still read the answer.
///
/// The PWA keeps all of this inside the chat tab, which is rebuilt each time it is opened: leaving the chat
/// stops recording and sound, and messages that arrived meanwhile are not read aloud later. The chat screen
/// reports this with [chatShown] and [chatHidden].
class VoiceController extends Notifier<VoiceState> {
  /// Changes each time the chat is shown or hidden (a new VdaTab in the PWA). Late results from an earlier
  /// chat no longer change what is shown.
  int _mount = 0;
  bool _active = false;

  // Hearing (VdaTab.tsx:103-110).
  final Set<String> _seen = {};
  String? _lastUserMessageId;
  final List<ChatMessage> _queue = [];
  bool _draining = false;
  bool _audioBusy = false;
  int _playbackGeneration = 0;

  /// Changes when the patient changes. A voice question heard for an earlier patient is never sent.
  int _session = 0;
  late SpeechPlayer _player;
  late VoiceRecorder _recorder;

  // Asking (VdaTab.tsx:97-102).
  bool _recording = false;
  bool _starting = false;
  bool _cancelled = false;
  DateTime? _startedAt;
  Timer? _limit;
  String _recordingLang = 'hi';
  int? _autoSendingMount;

  @override
  VoiceState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    // A new patient: nothing carries over until their chat is shown.
    _session++;
    _active = false;
    _seen.clear();
    _lastUserMessageId = null;
    _player = ref.read(speechPlayerProvider);
    _recorder = ref.read(voiceRecorderProvider);
    ref.onDispose(() {
      _mount++;
      _session++;
      _stopEverything();
    });
    ref.listen(chatControllerProvider.select((chat) => chat.messages), (_, messages) => _onMessages(messages));
    ref.listen(languageProvider, (_, _) => _onMessages(ref.read(chatControllerProvider).messages));
    ref.listen(autoVoiceControllerProvider, (_, enabled) => _autoVoiceChanged(enabled));
    return const VoiceState();
  }

  VoiceApi get _api => ref.read(voiceApiProvider);
  String get _lang => ref.read(languageProvider);
  void _chime(String type) => ref.read(chimePlayerProvider).play(type);

  // ---------------------------------------------------------------------------------------------------------
  // The chat tab opening and closing.

  /// The chat tab is on screen: start fresh, and treat every message already there as heard (VdaTab.tsx:107).
  void chatShown() {
    if (!ref.mounted) return;
    final messages = ref.read(chatControllerProvider).messages;
    _mount++;
    _active = true;
    _seen
      ..clear()
      ..addAll([
        for (final message in messages)
          if (message.sender == 'vda') message.id,
      ]);
    _lastUserMessageId = _latestUserMessageId(messages);
    state = VoiceState(inputClears: state.inputClears);
  }

  /// The chat tab is gone: what the PWA does when VdaTab is removed (VdaTab.tsx:135-145).
  void chatHidden() {
    if (!ref.mounted) return;
    _mount++;
    _active = false;
    _stopEverything();
    state = VoiceState(inputClears: state.inputClears);
  }

  void _stopEverything() {
    if (_recording) {
      _recording = false;
      unawaited(_recorder.cancel().then<void>((_) {}, onError: (Object _) {}));
    }
    _limit?.cancel();
    _limit = null;
    _startedAt = null;
    _queue.clear();
    _draining = false;
    _playbackGeneration++;
    _player.stop();
    _audioBusy = false;
  }

  // ---------------------------------------------------------------------------------------------------------
  // Hearing answers.

  static String? _latestUserMessageId(List<ChatMessage> messages) {
    for (final message in messages.reversed) {
      if (message.sender == 'user') return message.id;
    }
    return null;
  }

  /// VdaTab.tsx:240-261: queue each new Sehat Saathi message when auto-voice is on; a new patient message stops
  /// the sound and empties the queue.
  void _onMessages(List<ChatMessage> messages) {
    if (!_active) return;
    final automatic = ref.read(autoVoiceControllerProvider);
    for (final message in messages) {
      if (message.sender != 'vda' || !_seen.add(message.id)) continue;
      if (automatic) _queue.add(message);
    }
    if (automatic) _drain();

    final latestUser = _latestUserMessageId(messages);
    if (latestUser != null && latestUser != _lastUserMessageId) {
      _queue.clear();
      _draining = false;
      _stopPlayback();
    }
    _lastUserMessageId = latestUser;
  }

  /// The auto-voice switch changed (VdaTab.tsx:263-272). Switching it off stops the sound.
  void _autoVoiceChanged(bool enabled) {
    if (!_active) return;
    if (!enabled) {
      _queue.clear();
      _draining = false;
      _stopPlayback();
    }
    _onMessages(ref.read(chatControllerProvider).messages);
  }

  /// "सुनें" under a message (VdaTab.tsx:274-280, 411-419): stops anything playing and reads this message in
  /// full. On the message being read, it stops instead.
  void readAloud(ChatMessage message) {
    final speaking = state.speakingMessageId == message.id;
    _queue.clear();
    _draining = false;
    _stopPlayback();
    if (speaking) return;
    final generation = _playbackGeneration;
    unawaited(
      _replyChunks(message, automatic: false).then((chunks) async {
        if (generation == _playbackGeneration) await _play(message.id, chunks);
      }),
    );
  }

  /// What is said for [message]: its own words, and what the hospital card under it shows (not in the PWA): the
  /// nearest centre and its distance, so the patient hears the centre they see. When the bubble shows one line
  /// instead of the backend's own list of hospitals, that list is not read either (21 Dec 2026).
  Future<List<String>> _replyChunks(ChatMessage message, {required bool automatic}) async {
    final own = buildSpokenPlan(message, _lang, automatic: automatic).chunks;
    SpokenPlace? place;
    try {
      place = await ref.read(spokenPlaceProvider)(message, _questionBefore(message));
    } catch (_) {
      place = null;
    }
    if (place == null) return own;
    final about = splitSpokenText(place.text);
    return place.replace ? about : [...own, ...about];
  }

  /// The message before [message] in the chat: the question it answers.
  ChatMessage? _questionBefore(ChatMessage message) {
    final messages = ref.read(chatControllerProvider).messages;
    final index = messages.indexWhere((other) => other.id == message.id);
    return index > 0 ? messages[index - 1] : null;
  }

  /// "सुनें" on a directions card (not in the PWA): like [readAloud], for a text that is not a chat message.
  /// [id] marks what is being read, so its button can say "आवाज रोकें"; tapping it again stops.
  /// Completes with false only when the voice could not be played, so the card can say so: the chat's own
  /// message for this is not shown (KNOWN ISSUE #58 below).
  Future<bool> readText(String id, String text) async {
    final speaking = state.speakingMessageId == id;
    _queue.clear();
    _draining = false;
    _stopPlayback();
    if (speaking) return true;
    return _play(id, splitSpokenText(stripSpokenParentheticalGlosses(text)));
  }

  /// Stops "सुनें" on a directions card when it closes, if it is the one being read.
  void stopText(String id) {
    if (state.speakingMessageId == id) _stopPlayback();
  }

  /// `drainAutoSpeechQueue` (VdaTab.tsx:227-238).
  void _drain() {
    if (_draining || _audioBusy || _queue.isEmpty) return;
    final next = _queue.removeAt(0);
    _draining = true;
    final generation = _playbackGeneration;
    unawaited(
      _replyChunks(next, automatic: true).then((chunks) async {
        // Stopped meanwhile (a new question, the switch turned off, "सुनें" on another message).
        if (generation != _playbackGeneration || !_draining) return;
        if (chunks.isEmpty) {
          _draining = false;
          _drain();
          return;
        }
        await _play(
          next.id,
          chunks,
          onFinished: () {
            _draining = false;
            _drain();
          },
        );
      }),
    );
  }

  /// `stopPlayback` (VdaTab.tsx:164-175).
  void _stopPlayback() {
    _playbackGeneration++;
    _player.stop();
    _audioBusy = false;
    state = state.copyWith(preparing: false, speakingMessageId: () => null);
  }

  /// `playTextAudio` (VdaTab.tsx:177-225): one piece after another, each turned into speech by the server.
  /// Completes with false only when the voice failed; finished or stopped is true.
  Future<bool> _play(String messageId, List<String> chunks, {void Function()? onFinished}) async {
    if (_audioBusy) return true;
    if (chunks.isEmpty) {
      onFinished?.call();
      return true;
    }
    final generation = ++_playbackGeneration;
    final lang = _lang;
    void finish() {
      if (generation != _playbackGeneration) return;
      _audioBusy = false;
      state = state.copyWith(preparing: false, speakingMessageId: () => null);
      onFinished?.call();
    }

    try {
      _audioBusy = true;
      state = state.copyWith(speakingMessageId: () => messageId);
      for (final chunk in chunks) {
        state = state.copyWith(preparing: true);
        final audio = await _api.synthesize(chunk, speechLanguageForText(chunk, lang));
        if (generation != _playbackGeneration) return true;
        await _player.play(
          audio,
          rate: 0.96,
          onPlaying: () {
            if (generation == _playbackGeneration) state = state.copyWith(preparing: false);
          },
        );
        if (generation != _playbackGeneration) return true;
      }
      finish();
      return true;
    } catch (_) {
      if (generation != _playbackGeneration) return true;
      _queue.clear();
      finish();
      // KNOWN ISSUE #58 (copied): the message is kept but shown only with a recording error, so after a failed
      // playback the patient usually sees nothing (VdaTab.tsx:223, 902).
      state = state.copyWith(
        error: lang == 'hi'
            ? 'आवाज़ चलाने में समस्या हुई। आप उत्तर पढ़ सकते हैं।'
            : 'Voice playback is unavailable. You can still read the response.',
      );
      return false;
    }
  }

  // ---------------------------------------------------------------------------------------------------------
  // Asking by voice.

  /// The big mic button (VdaTab.tsx:397-409): stop when recording; else start, stopping any sound first so the
  /// answer being read is not recorded.
  Future<void> toggleListening() async {
    if (state.phase == VoicePhase.recording) return stopRecording();
    if (state.phase != VoicePhase.idle && state.phase != VoicePhase.error) return;
    if (_audioBusy) {
      _queue.clear();
      _draining = false;
      _stopPlayback();
    }
    await _startRecording();
  }

  /// "रद्द करें" on the recording row throws the recording away.
  Future<void> cancelRecording() => stopRecording(cancel: true);

  /// `startRecording` (VdaTab.tsx:293-395).
  Future<void> _startRecording() async {
    if (_starting || _recording) return;
    _starting = true;
    final mount = _mount;
    final hi = _lang == 'hi';
    try {
      await _recorder.start();
    } on VoiceRecorderException catch (error) {
      if (mount != _mount) return;
      state = state.copyWith(
        phase: VoicePhase.error,
        error: switch (error.reason) {
          RecorderFailure.unavailable =>
            hi
                ? 'इस डिवाइस पर रिकॉर्डिंग उपलब्ध नहीं है। कृपया लिखकर पूछें।'
                : 'Recording is unavailable on this device. Please type your question.',
          RecorderFailure.denied =>
            hi
                ? 'माइक्रोफोन अनुमति नहीं मिली। कृपया लिखकर पूछें।'
                : 'Microphone permission was not granted. Please type your question.',
          RecorderFailure.failed =>
            hi
                ? 'रिकॉर्डिंग शुरू नहीं हो सकी। कृपया फिर प्रयास करें या लिखकर पूछें।'
                : 'Recording could not start. Please try again or type your question.',
        },
      );
      return;
    } finally {
      _starting = false;
    }
    if (mount != _mount) {
      // The chat closed while the microphone was being asked for.
      unawaited(_recorder.cancel().then<void>((_) {}, onError: (Object _) {}));
      return;
    }
    _recording = true;
    _cancelled = false;
    _recordingLang = _lang;
    _startedAt = ref.read(voiceClockProvider)();
    state = state.copyWith(error: '', transcript: '', phase: VoicePhase.recording);
    _limit = Timer(const Duration(seconds: 120), () => unawaited(stopRecording()));
    _chime('start');
  }

  /// `stopRecording` and the recorder's `onstop` (VdaTab.tsx:283-291, 315-375).
  Future<void> stopRecording({bool cancel = false}) async {
    if (!_recording) return;
    _recording = false;
    _limit?.cancel();
    _limit = null;
    _cancelled = cancel;
    final mount = _mount;
    final session = _session;
    RecordedAudio? audio;
    if (cancel) {
      await _recorder.cancel().then<void>((_) {}, onError: (Object _) {});
    } else {
      audio = await _recorder.stop().then<RecordedAudio?>((audio) => audio, onError: (Object _) => null);
    }
    if (mount != _mount || session != _session) return;
    if (_cancelled) {
      _cancelled = false;
      _startedAt = null;
      state = state.copyWith(phase: VoicePhase.idle);
      return;
    }
    final startedAt = _startedAt;
    _startedAt = null;
    final duration = startedAt == null ? null : ref.read(voiceClockProvider)().difference(startedAt);
    final hi = _recordingLang == 'hi';
    if (audio == null || (duration != null && duration < const Duration(milliseconds: 350))) {
      state = state.copyWith(
        phase: VoicePhase.error,
        error: hi ? 'कोई आवाज़ रिकॉर्ड नहीं हुई। कृपया फिर से बोलें।' : 'No audio was recorded. Please try again.',
      );
      return;
    }
    state = state.copyWith(phase: VoicePhase.transcribing);

    final String transcript;
    try {
      if (audio.bytes.length < 512) throw AppException('RECORDED_AUDIO_TOO_SMALL');
      transcript = (await _api.transcribe(audio, _recordingLang, durationMs: duration?.inMilliseconds)).trim();
      if (transcript.isEmpty) throw AppException('Voice transcription returned no text.');
    } catch (error) {
      if (session != _session) return;
      if (_autoSendingMount == mount) _autoSendingMount = null;
      final connection =
          error is VdaApiError && (error.code == 'REQUEST_TIMEOUT' || error.code == 'NETWORK_UNAVAILABLE');
      if (mount == _mount) {
        state = state.copyWith(
          phase: VoicePhase.error,
          error: connection
              ? (hi
                    ? 'नेटवर्क धीमा है या बंद है। आवाज़ दोबारा भेजने से पहले कनेक्शन जाँचें।'
                    : 'The connection is slow or unavailable. Check it before trying your voice again.')
              : (hi
                    ? 'आवाज़ समझी नहीं जा सकी। कृपया लिखकर पूछें या फिर से बोलें।'
                    : 'Your voice could not be understood. Please type your question or try again.'),
        );
      }
      _chime('stop');
      return;
    }

    // Show the words heard, then send them as a normal question on the next frame (VdaTab.tsx:345-363).
    // Like the PWA, a question heard just before the chat closed is still sent, but not after a sign-out.
    if (session != _session || _autoSendingMount == mount) return;
    _autoSendingMount = mount;
    if (mount == _mount) {
      state = state.copyWith(transcript: transcript, error: '', phase: VoicePhase.autoSending);
    }
    _chime('success');
    await Future<void>.delayed(Duration.zero);
    if (session != _session) return;
    if (mount == _mount) {
      state = state.copyWith(phase: VoicePhase.waitingForVda, inputClears: state.inputClears + 1);
    }
    await ref.read(chatControllerProvider.notifier).sendMessage(transcript);
    if (session != _session) return;
    // The controls unlock when that question is finished (VdaTab.tsx:119-133).
    if (_autoSendingMount == mount) _autoSendingMount = null;
    if (mount == _mount && state.phase == VoicePhase.waitingForVda) {
      state = state.copyWith(phase: VoicePhase.idle, transcript: '');
    }
  }

  /// A question sent with the send button (`handleSend`, VdaTab.tsx:564-565) clears the voice rows.
  ///
  /// NOT COPIED (known issue #59): in the PWA a recording still running at that moment carries on unseen, and
  /// its words are sent up to two minutes later. Here it is thrown away.
  void typedQuestionSent() {
    if (_recording) unawaited(stopRecording(cancel: true));
    state = state.copyWith(transcript: '', phase: VoicePhase.idle);
  }
}
