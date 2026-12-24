// Live end-to-end check of the Flutter data layer against a REAL backend (not fakes).
//
// Skipped unless a backend is given. Run against the local backend with a synthetic test account:
//   flutter test test/live --dart-define=LIVE_BACKEND=http://127.0.0.1:3000 \
//       --dart-define=LIVE_PHONE=<test phone> --dart-define=LIVE_MPIN=<test mPIN> \
//       --dart-define=LIVE_WRONG_PIN_PHONE=<account kept for wrong-PIN tests>
// Voice: LIVE_VOICE_OUT=<file> saves the spoken answer; LIVE_VOICE_M4A=<file> sends a recording (mono AAC .m4a,
// what the phone records) as a voice question. The voice test needs a backend with a speech service; the local one
// has none set up (Dhvaani and Sravaani unreachable, Sarvam off), so it answers 503 there, as it does for the PWA.
// Never point it at the live server or a real patient's account.
@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';
import 'package:sehat_saathi/features/facilities/data/facilities_api.dart';
import 'package:sehat_saathi/features/voice/data/voice_api.dart';

import '../helpers/test_fakes.dart';

const _backend = String.fromEnvironment('LIVE_BACKEND');
const _phone = String.fromEnvironment('LIVE_PHONE');
const _mpin = String.fromEnvironment('LIVE_MPIN');
const _wrongPinPhone = String.fromEnvironment('LIVE_WRONG_PIN_PHONE');
const _voiceOut = String.fromEnvironment('LIVE_VOICE_OUT');
const _voiceM4a = String.fromEnvironment('LIVE_VOICE_M4A');

void main() {
  final skip = _backend.isEmpty || _phone.isEmpty || _mpin.isEmpty
      ? 'Set LIVE_BACKEND, LIVE_PHONE and LIVE_MPIN to run against a real backend'
      : null;

  test(
    'live: login, a normal question, an emergency question, logout',
    () async {
      final client = ApiClient(_backend);
      final storage = MemoryTokenStorage();
      final auth = AuthService(api: AuthApi(client), client: client, storage: storage);
      final chat = ChatApi(client);

      final user = await auth.login(_phone, _mpin);
      expect(user.id, isNotEmpty);
      expect(storage.saved?.accessToken, isNotEmpty);
      // ignore: avoid_print
      print('LOGIN ok: patient id ${user.id.substring(0, 8)}..., language ${user.language}');

      final sessionId = await chat.createPatientSession(user.language);
      expect(sessionId, isNotNull);
      // ignore: avoid_print
      print('SESSION ok');

      final normal = await chat.processQuery(
        'High BP mein namak kitna khana chahiye?',
        lang: 'hi',
        sessionId: sessionId,
      );
      expect(normal.message.textFor('hi'), isNotEmpty);
      expect(normal.escalationDetected, isFalse);
      // ignore: avoid_print
      print(
        'NORMAL QUESTION ok: type ${normal.responseType}, source ${normal.message.provenance}, '
        '${normal.message.sections.length} sections\n  answer: ${_short(normal.message.textFor('hi'))}',
      );

      final emergency = await chat.processQuery(
        'Mujhe seene mein tez dard ho raha hai aur bahut paseena aa raha hai',
        lang: 'hi',
        sessionId: sessionId,
      );
      // ignore: avoid_print
      print(
        'EMERGENCY QUESTION: escalation ${emergency.escalationDetected}, type ${emergency.responseType}, '
        '${emergency.nearbyFacilities.length} hospitals\n  answer: ${_short(emergency.message.textFor('hi'))}',
      );
      expect(emergency.escalationDetected, isTrue);

      await auth.logout();
      expect(storage.saved, isNull);
      // ignore: avoid_print
      print('LOGOUT ok');
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'live: hospitals and schemes for the patient\'s registered area',
    () async {
      final client = ApiClient(_backend);
      final auth = AuthService(api: AuthApi(client), client: client, storage: MemoryTokenStorage());
      final directories = FacilitiesApi(client);

      final user = await auth.login(_phone, _mpin);
      final facilities = await directories.facilities();
      final schemes = await directories.schemes();
      // ignore: avoid_print
      print(
        'HOSPITALS ok: ${facilities.facilities.length} for ${facilities.scope?.district}, ${facilities.scope?.state} '
        '(${facilities.facilities.where((f) => f.contactNumber != null).length} with a phone number, '
        '${facilities.facilities.where((f) => f.pmjayListed).length} PM-JAY)\n'
        'SCHEMES ok: ${schemes.schemes.length}',
      );
      expect(facilities.scope?.district, user.district);
      expect(facilities.scope?.state, user.state);
      await auth.logout();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'live: an answer is spoken (TTS), and a phone recording is heard (STT)',
    () async {
      final client = ApiClient(_backend);
      final auth = AuthService(api: AuthApi(client), client: client, storage: MemoryTokenStorage());
      final voice = VoiceApi(client);
      await auth.login(_phone, _mpin);

      final audio = await voice.synthesize('बुखार हो तो खूब पानी पिएँ और आराम करें।', 'hi');
      expect(audio.length, greaterThan(1000));
      final header = String.fromCharCodes(audio.take(4));
      // ignore: avoid_print
      print('TTS ok: ${audio.length} bytes, starts with "$header"');
      if (_voiceOut.isNotEmpty) File(_voiceOut).writeAsBytesSync(audio);

      if (_voiceM4a.isNotEmpty) {
        final recording = File(_voiceM4a).readAsBytesSync();
        final transcript = await voice.transcribe((bytes: recording, mimeType: 'audio/mp4'), 'hi', durationMs: 3000);
        expect(transcript.trim(), isNotEmpty);
        // ignore: avoid_print
        print('STT ok (.m4a, ${recording.length} bytes): "${transcript.trim()}"');
      }
      await auth.logout();
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  // Uses a separate account kept for wrong-PIN tests, so the main test account is never locked
  // (5 wrong PINs lock an account for 15 minutes). One wrong attempt per run.
  test('live: a wrong mPIN is refused with the same message as the PWA, and nothing is saved', () async {
    final client = ApiClient(_backend);
    final storage = MemoryTokenStorage();
    final auth = AuthService(api: AuthApi(client), client: client, storage: storage);

    Object? caught;
    try {
      await auth.login(_wrongPinPhone, '0000');
    } catch (error) {
      caught = error;
    }
    // ignore: avoid_print
    print('WRONG PIN: ${caught.runtimeType} "$caught", saved login: ${storage.saved}');
    // KNOWN ISSUE #2 (copied): the PWA shows this English text because it reads a top-level `message`.
    expect(caught, isA<AppException>().having((e) => e.message, 'message', 'Login failed with status 401'));
    expect(storage.saved, isNull);
    expect(auth.isAuthenticated, isFalse);
  }, skip: _backend.isEmpty || _wrongPinPhone.isEmpty ? 'Set LIVE_BACKEND and LIVE_WRONG_PIN_PHONE' : null);
}

String _short(String text) => text.length > 160 ? '${text.substring(0, 160).replaceAll('\n', ' ')}…' : text;
