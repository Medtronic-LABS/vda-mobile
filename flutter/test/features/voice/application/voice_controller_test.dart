import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/auto_voice_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';

import '../../../helpers/test_fakes.dart';
import '../../directions/directions_samples.dart';

/// The auto-voice switch without phone storage.
class _AutoVoice extends AutoVoiceController {
  _AutoVoice(this.initial);

  final bool initial;

  @override
  bool build() => initial;

  @override
  Future<void> toggle() async => state = !state;
}

void main() {
  late FakeChatApi chatApi;
  late FakeVoiceApi voiceApi;
  late FakeVoiceRecorder recorder;
  late FakeSpeechPlayer player;
  late RecordingChimePlayer chime;
  late DateTime now;
  late FakeDirectionsApi directions;
  late FakeDeviceLocation location;
  final user = UserProfile.fromJson(userJson());

  setUp(() {
    chatApi = FakeChatApi();
    voiceApi = FakeVoiceApi();
    recorder = FakeVoiceRecorder();
    player = FakeSpeechPlayer();
    chime = RecordingChimePlayer();
    now = DateTime(2026, 12, 10, 10);
    directions = FakeDirectionsApi()
      ..onNearby = ((_) => harphalaNearby)
      ..onDirections = ((need, _) => harphalaAnswer(emergency: need == DirectionsNeed.emergency));
    location = FakeDeviceLocation(harphalaPhone);
    directions.onLocate = (_) => harphala;
  });

  ProviderContainer makeContainer({String lang = 'en', bool autoVoice = true}) {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(FakeAuthService()),
        chatApiProvider.overrideWithValue(chatApi),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        chimePlayerProvider.overrideWithValue(chime),
        prescriptionApiProvider.overrideWithValue(FakePrescriptionApi()),
        prescriptionStatusStoreProvider.overrideWithValue(MemoryPrescriptionStatusStore()),
        reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
        languageProvider.overrideWith(() => FixedLanguageController(lang)),
        autoVoiceControllerProvider.overrideWith(() => _AutoVoice(autoVoice)),
        voiceApiProvider.overrideWithValue(voiceApi),
        voiceRecorderProvider.overrideWithValue(recorder),
        speechPlayerProvider.overrideWithValue(player),
        voiceClockProvider.overrideWithValue(() => now),
        directionsApiProvider.overrideWithValue(directions),
        deviceLocationProvider.overrideWithValue(location),
      ],
    );
    addTearDown(container.dispose);
    container.listen(chatControllerProvider, (_, _) {});
    container.listen(voiceControllerProvider, (_, _) {});
    return container;
  }

  /// A container with the chat on screen, as the chat tab does when it opens.
  Future<ProviderContainer> openChat({String lang = 'en', bool autoVoice = true}) async {
    final container = makeContainer(lang: lang, autoVoice: autoVoice);
    await settle();
    container.read(voiceControllerProvider.notifier).chatShown();
    return container;
  }

  ChatMessage vda(String id, String text) =>
      ChatMessage(id: id, sender: 'vda', text: text, textHi: text, timestamp: '10:00 am');

  group('asking by voice', () {
    test('records, sends the recording, shows the words heard and sends them as a question', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      voiceApi.onTranscribe = () => '  When do I take my tablet?  ';

      await voice.toggleListening();
      expect(container.read(voiceControllerProvider).phase, VoicePhase.recording);
      expect(recorder.calls, ['start']);
      expect(chime.played, ['start']);

      final seen = <(VoicePhase, String)>[];
      container.listen(voiceControllerProvider, (_, state) => seen.add((state.phase, state.transcript)));
      now = now.add(const Duration(milliseconds: 2400));
      await voice.toggleListening();

      expect(recorder.calls, ['start', 'stop']);
      expect(voiceApi.transcribed.single, (bytes: 4096, mimeType: 'audio/mp4', lang: 'en', durationMs: 2400));
      expect(chatApi.turns.single.text, 'When do I take my tablet?');
      expect(seen.map((step) => step.$1).toSet().toList(), [
        VoicePhase.transcribing,
        VoicePhase.autoSending,
        VoicePhase.waitingForVda,
        VoicePhase.idle,
      ]);
      expect(seen, contains((VoicePhase.autoSending, 'When do I take my tablet?')));
      // Recording start, words heard, then the chat's own chime for a question.
      expect(chime.played, ['start', 'success', 'start']);
      final state = container.read(voiceControllerProvider);
      expect(state.inputClears, 1);
      expect(state.transcript, '');
      expect(state.busy, isFalse);
    });

    test('the controls are locked from sending the recording until the answer is in', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      final answer = Completer<TurnResult>();
      chatApi.onTurn = (_) => answer.future;
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      final stopping = voice.stopRecording();
      await settle();
      expect(container.read(voiceControllerProvider).phase, VoicePhase.waitingForVda);
      expect(container.read(voiceControllerProvider).busy, isTrue);
      answer.complete(answerFor('Take it after food.'));
      await stopping;
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);
    });

    test('under 350 ms, or nothing recorded, is "No audio was recorded"', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      await voice.toggleListening();
      now = now.add(const Duration(milliseconds: 349));
      await voice.toggleListening();
      expect(container.read(voiceControllerProvider).phase, VoicePhase.error);
      expect(container.read(voiceControllerProvider).error, 'No audio was recorded. Please try again.');

      recorder.audio = null;
      await voice.toggleListening(); // allowed again from the error state
      now = now.add(const Duration(seconds: 3));
      await voice.toggleListening();
      expect(container.read(voiceControllerProvider).error, 'No audio was recorded. Please try again.');
      expect(voiceApi.transcribed, isEmpty);
      expect(chime.played, ['start', 'start']); // no stop chime here, as in the PWA
    });

    test('a tiny recording or no words heard is "could not be understood", with the stop chime', () async {
      final container = await openChat(lang: 'hi');
      final voice = container.read(voiceControllerProvider.notifier);
      recorder.audio = (bytes: Uint8List(511), mimeType: 'audio/mp4');
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      await voice.toggleListening();
      expect(voiceApi.transcribed, isEmpty);
      expect(
        container.read(voiceControllerProvider).error,
        'आवाज़ समझी नहीं जा सकी। कृपया लिखकर पूछें या फिर से बोलें।',
      );

      recorder.audio = (bytes: Uint8List(512), mimeType: 'audio/mp4');
      voiceApi.onTranscribe = () => '   ';
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      await voice.toggleListening();
      expect(voiceApi.transcribed.single.lang, 'hi');
      expect(container.read(voiceControllerProvider).phase, VoicePhase.error);
      expect(
        container.read(voiceControllerProvider).error,
        'आवाज़ समझी नहीं जा सकी। कृपया लिखकर पूछें या फिर से बोलें।',
      );
      expect(chime.played, ['start', 'stop', 'start', 'stop']);
      expect(chatApi.turns, isEmpty);
    });

    test('a slow or missing connection has its own message', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      voiceApi.onTranscribe = () => throw VdaApiError('Connection unavailable.', 0, code: 'NETWORK_UNAVAILABLE');
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      await voice.toggleListening();
      expect(
        container.read(voiceControllerProvider).error,
        'The connection is slow or unavailable. Check it before trying your voice again.',
      );
      voiceApi.onTranscribe = () => throw VdaApiError('Timed out.', 0, code: 'REQUEST_TIMEOUT');
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      await voice.toggleListening();
      expect(container.read(voiceControllerProvider).error, startsWith('The connection is slow'));
      voiceApi.onTranscribe = () => throw AppException('Voice STT error 500');
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      await voice.toggleListening();
      expect(container.read(voiceControllerProvider).error, startsWith('Your voice could not be understood.'));
    });

    test('a refused microphone, no recorder, or a recorder fault each has its message', () async {
      final container = await openChat(lang: 'hi');
      final voice = container.read(voiceControllerProvider.notifier);
      final messages = <String>[];
      for (final reason in [RecorderFailure.denied, RecorderFailure.unavailable, RecorderFailure.failed]) {
        recorder.startFailure = reason;
        await voice.toggleListening();
        expect(container.read(voiceControllerProvider).phase, VoicePhase.error);
        messages.add(container.read(voiceControllerProvider).error);
      }
      expect(messages, [
        'माइक्रोफोन अनुमति नहीं मिली। कृपया लिखकर पूछें।',
        'इस डिवाइस पर रिकॉर्डिंग उपलब्ध नहीं है। कृपया लिखकर पूछें।',
        'रिकॉर्डिंग शुरू नहीं हो सकी। कृपया फिर प्रयास करें या लिखकर पूछें।',
      ]);
      expect(chime.played, isEmpty);
    });

    test('"Cancel" throws the recording away', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      await voice.toggleListening();
      await voice.cancelRecording();
      expect(recorder.calls, ['start', 'cancel']);
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);
      expect(voiceApi.transcribed, isEmpty);
    });

    test('a typed question clears the voice rows and throws a running recording away (known issue #59)', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      recorder.startFailure = RecorderFailure.denied;
      await voice.toggleListening();
      voice.typedQuestionSent();
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);

      recorder.startFailure = null;
      await voice.toggleListening();
      voice.typedQuestionSent();
      await settle();
      expect(recorder.calls.last, 'cancel');
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);
      expect(voiceApi.transcribed, isEmpty);
    });

    test('readText reads a directions answer; a second tap or closing the sheet stops it (not in the PWA)', () async {
      final container = await openChat(lang: 'hi');
      final voice = container.read(voiceControllerProvider.notifier);
      voice.readText('directions-sheet', 'हरफला से निकलें। सीकरी होते हुए जाएँ (AB PM-JAY)।');
      await settle();
      expect(container.read(voiceControllerProvider).speakingMessageId, 'directions-sheet');
      expect(voiceApi.synthesized.first.text, contains('हरफला से निकलें'));
      expect(voiceApi.synthesized.map((call) => call.text).join(), isNot(contains('PM-JAY')));

      voice.readText('directions-sheet', 'again');
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);

      voice.readText('directions-sheet', 'हरफला से निकलें।');
      await settle();
      voice.stopText('something-else');
      expect(container.read(voiceControllerProvider).speakingMessageId, 'directions-sheet');
      voice.stopText('directions-sheet');
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
    });

    test('readText says whether the voice was heard: false only when it could not be played', () async {
      final container = await openChat(lang: 'hi');
      final voice = container.read(voiceControllerProvider.notifier);
      final heard = voice.readText('directions-sheet', 'हरफला से निकलें।');
      await settle();
      player.current.finish();
      expect(await heard, isTrue);

      voiceApi.onSynthesize = (_) => throw StateError('voice service down');
      expect(await voice.readText('directions-sheet', 'हरफला से निकलें।'), isFalse);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);

      // Stopped by the patient is not a failure.
      final pending = Completer<Uint8List>();
      voiceApi.onSynthesize = (_) => pending.future;
      final reading = voice.readText('directions-sheet', 'हरफला से निकलें।');
      await settle();
      voice.stopText('directions-sheet');
      pending.complete(Uint8List(4));
      expect(await reading, isTrue);
      expect(await voice.readText('directions-sheet', ''), isTrue);
    });

    test('the mic first stops an answer being read, so it is not recorded', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      voice.readAloud(vda('m1', 'Drink water.'));
      await settle();
      expect(container.read(voiceControllerProvider).speakingMessageId, 'm1');
      final stopsBefore = player.stops; // "Read Aloud" also stops any earlier sound first
      await voice.toggleListening();
      expect(player.stops, stopsBefore + 1);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
      expect(container.read(voiceControllerProvider).phase, VoicePhase.recording);
    });

    test('a question heard as the chat closes is still sent, as in the PWA', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      final heard = Completer<String>();
      voiceApi.onTranscribe = () => heard.future;
      await voice.toggleListening();
      now = now.add(const Duration(seconds: 2));
      final stopping = voice.stopRecording();
      await settle();
      voice.chatHidden();
      heard.complete('Is my fever serious?');
      await stopping;
      expect(chatApi.turns.single.text, 'Is my fever serious?');
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);
    });

    test('closing the chat while recording throws the recording away', () async {
      final container = await openChat();
      final voice = container.read(voiceControllerProvider.notifier);
      await voice.toggleListening();
      voice.chatHidden();
      await settle();
      expect(recorder.calls, ['start', 'cancel']);
      expect(container.read(voiceControllerProvider).phase, VoicePhase.idle);
    });
  });

  group('hearing answers', () {
    test('auto-voice reads each new answer once, in turn; messages already there are not read', () async {
      final container = await openChat();
      final chat = container.read(chatControllerProvider.notifier);
      chat.addPrescriptionStatusMessage('a:APPROVED:1', 'First notice.');
      chat.addPrescriptionStatusMessage('b:APPROVED:1', 'Second notice.');
      await settle();

      expect(voiceApi.synthesized, [(text: 'First notice.', lang: 'en')]); // the greeting is not read
      var state = container.read(voiceControllerProvider);
      expect(state.speakingMessageId, 'prescription-status-a:APPROVED:1');
      expect(state.preparing, isTrue);
      expect(player.current.rate, 0.96);
      player.current.start();
      expect(container.read(voiceControllerProvider).preparing, isFalse);

      player.current.finish();
      await settle();
      expect(voiceApi.synthesized.map((call) => call.text), ['First notice.', 'Second notice.']);
      expect(container.read(voiceControllerProvider).speakingMessageId, 'prescription-status-b:APPROVED:1');
      player.current
        ..start()
        ..finish();
      await settle();
      state = container.read(voiceControllerProvider);
      expect(state.speakingMessageId, isNull);
      expect(voiceApi.synthesized, hasLength(2));
    });

    group('a reply with a hospital card under it (21 Dec)', () {
      /// Asks [question]; the backend answers [answer]. The directions are loaded first, as on the phone.
      Future<ProviderContainer> ask(String question, String answer, {bool autoVoice = true}) async {
        chatApi.onTurn = (_) => answerFor(answer);
        final container = await openChat(autoVoice: autoVoice);
        container.listen(directionsControllerProvider, (_, _) {});
        await settle();
        await container.read(chatControllerProvider.notifier).sendMessage(question);
        await settle();
        return container;
      }

      String heard() => voiceApi.synthesized.map((call) => call.text).join(' ');

      test('instead of the backend\'s own list, the voice says the centre the card shows', () async {
        await ask(
          'nearest government hospital',
          'Near your area:\n1. BK Civil Hospital\nPhone: 0129 2412345\n2. CHC Kheri Kalan\nPhone: 0129 2234567',
        );
        expect(heard(), contains('Sub-Divisional Hospital Ballabgarh'));
        expect(heard(), contains('12.3 kilometres away'));
        expect(heard(), contains('The Call and Show way buttons are below.'));
        expect(heard(), isNot(contains('Kheri Kalan')));
      });

      test('after an answer that sends the patient to a centre, the voice adds the centre', () async {
        await ask('I have fever for three days', 'Please go to the nearest hospital for a check-up.');
        expect(voiceApi.synthesized.single.text, 'Please go to the nearest hospital for a check-up.');
        player.current
          ..start()
          ..finish();
        await settle();
        expect(heard(), contains('Sub-Divisional Hospital Ballabgarh'));
      });

      test('"Read Aloud" says the same as the voice by itself', () async {
        final container = await ask(
          'I have fever for three days',
          'Please go to the nearest hospital for a check-up.',
          autoVoice: false,
        );
        expect(voiceApi.synthesized, isEmpty);
        final reply = container.read(chatControllerProvider).messages.last;
        container.read(voiceControllerProvider.notifier).readAloud(reply);
        await settle();
        expect(voiceApi.synthesized.first.text, 'Please go to the nearest hospital for a check-up.');
        player.current
          ..start()
          ..finish();
        await settle();
        expect(heard(), contains('Sub-Divisional Hospital Ballabgarh'));
      });

      test('location not allowed: the voice says so, and the button below, as the card does', () async {
        location.position = null;
        await ask('I have fever for three days', 'Please go to the nearest hospital for a check-up.');
        player.current
          ..start()
          ..finish();
        await settle();
        expect(heard(), contains('Allow location to see the hospital nearest to you. Tap "Allow location" below.'));
      });

      test('a centre asked about by its name: the voice says that centre', () async {
        await ask(
          'Sub-Divisional Hospital Ballabgarh kaise jaun?',
          'Hospitals:\n1. BK Civil Hospital\nPhone: 0129 2412345\n2. CHC Kheri Kalan\nPhone: 0129 2234567',
        );
        expect(heard(), startsWith('The centre you asked about: Sub-Divisional Hospital Ballabgarh'));
        expect(heard(), isNot(contains('Kheri Kalan')));
      });

      test('an ordinary answer is read as it is', () async {
        await ask('when do I take it', 'Take it after food.');
        expect(heard(), 'Take it after food.');
        expect(directions.asked, isEmpty);
      });
    });

    test('Hindi text is spoken with the Hindi voice even in English', () async {
      final container = await openChat();
      container
          .read(chatControllerProvider.notifier)
          .addPrescriptionStatusMessage('a:APPROVED:1', 'दवा खाने के बाद लें।');
      await settle();
      expect(voiceApi.synthesized.single.lang, 'hi');
    });

    test('with auto-voice off nothing is read by itself; "Read Aloud" reads, and tapping again stops', () async {
      final container = await openChat(autoVoice: false);
      container.read(chatControllerProvider.notifier).addPrescriptionStatusMessage('a:APPROVED:1', 'Notice.');
      await settle();
      expect(voiceApi.synthesized, isEmpty);

      final voice = container.read(voiceControllerProvider.notifier);
      final message = vda('m1', 'Drink water.');
      voice.readAloud(message);
      await settle();
      expect(voiceApi.synthesized.single.text, 'Drink water.');
      expect(container.read(voiceControllerProvider).speakingMessageId, 'm1');

      final stopsBefore = player.stops;
      voice.readAloud(message);
      expect(player.stops, stopsBefore + 1);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
      await settle();
      expect(voiceApi.synthesized, hasLength(1));
    });

    test('a long answer is read piece by piece, each piece after the last one ends', () async {
      final container = await openChat(autoVoice: false);
      final voice = container.read(voiceControllerProvider.notifier);
      final text = List.generate(120, (i) => 'Sentence number $i is here.').join(' ');
      voice.readAloud(vda('long', text));
      await settle();
      expect(voiceApi.synthesized, hasLength(1));
      expect(voiceApi.synthesized.single.text.length, lessThanOrEqualTo(2200));
      player.current.finish();
      await settle();
      expect(voiceApi.synthesized, hasLength(2));
      expect(container.read(voiceControllerProvider).preparing, isTrue);
      player.current.finish();
      await settle();
      expect(voiceApi.synthesized.map((call) => call.text).join(' '), text);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
    });

    test('a long general answer is not read by itself, only with "Read Aloud"', () async {
      final container = await openChat();
      container
          .read(chatControllerProvider.notifier)
          .addPrescriptionStatusMessage('x:1:1', 'Some general words. ' * 60);
      await settle();
      expect(voiceApi.synthesized, isEmpty);
    });

    test('a new question stops the reading and drops the waiting answers', () async {
      final container = await openChat();
      final chat = container.read(chatControllerProvider.notifier);
      chat.addPrescriptionStatusMessage('a:APPROVED:1', 'First notice.');
      chat.addPrescriptionStatusMessage('b:APPROVED:1', 'Second notice.');
      await settle();
      await chat.sendMessage('hello');
      await settle();
      expect(player.stops, 1);
      // The second notice was dropped; the new answer is read.
      expect(voiceApi.synthesized.map((call) => call.text), ['First notice.', 'Answer: hello']);
    });

    test('a failed playback stops quietly and drops the queue (known issue #58)', () async {
      final container = await openChat();
      voiceApi.onSynthesize = (_) => throw AppException('Voice TTS error 503');
      final chat = container.read(chatControllerProvider.notifier);
      chat.addPrescriptionStatusMessage('a:APPROVED:1', 'First notice.');
      chat.addPrescriptionStatusMessage('b:APPROVED:1', 'Second notice.');
      await settle();
      final state = container.read(voiceControllerProvider);
      expect(state.speakingMessageId, isNull);
      expect(state.preparing, isFalse);
      // Kept, but the red row needs the error phase, which only recording sets.
      expect(state.error, 'Voice playback is unavailable. You can still read the response.');
      expect(state.phase, VoicePhase.idle);
      expect(voiceApi.synthesized, hasLength(1));
    });

    test('a sound the player cannot play also stops the reading', () async {
      final container = await openChat(autoVoice: false);
      container.read(voiceControllerProvider.notifier).readAloud(vda('m1', 'Drink water.'));
      await settle();
      player.current.fail();
      await settle();
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
      expect(container.read(voiceControllerProvider).error, startsWith('Voice playback is unavailable.'));
    });

    test('switching auto-voice off stops the sound', () async {
      final container = await openChat();
      container.read(chatControllerProvider.notifier).addPrescriptionStatusMessage('a:APPROVED:1', 'Notice.');
      await settle();
      await container.read(autoVoiceControllerProvider.notifier).toggle();
      expect(player.stops, 1);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);
    });

    test('leaving the chat stops the sound; answers that came meanwhile are not read later', () async {
      final container = await openChat();
      final chat = container.read(chatControllerProvider.notifier);
      final voice = container.read(voiceControllerProvider.notifier);
      chat.addPrescriptionStatusMessage('a:APPROVED:1', 'First notice.');
      await settle();
      voice.chatHidden();
      expect(player.stops, 1);
      expect(container.read(voiceControllerProvider).speakingMessageId, isNull);

      chat.addPrescriptionStatusMessage('b:APPROVED:1', 'Second notice.');
      await settle();
      voice.chatShown();
      await settle();
      expect(voiceApi.synthesized.map((call) => call.text), ['First notice.']);

      chat.addPrescriptionStatusMessage('c:APPROVED:1', 'Third notice.');
      await settle();
      expect(voiceApi.synthesized.map((call) => call.text), ['First notice.', 'Third notice.']);
    });
  });
}
