import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeChatApi api;
  late MemorySessionStore store;
  late FakeAuthService auth;
  late RecordingChimePlayer chime;
  late FakePrescriptionApi prescriptions;
  final user = UserProfile.fromJson(userJson());

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(auth),
        chatApiProvider.overrideWithValue(api),
        sessionStoreProvider.overrideWithValue(store),
        chimePlayerProvider.overrideWithValue(chime),
        prescriptionApiProvider.overrideWithValue(prescriptions),
        prescriptionStatusStoreProvider.overrideWithValue(MemoryPrescriptionStatusStore()),
        reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
        languageProvider.overrideWith(() => FixedLanguageController('en')),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    api = FakeChatApi();
    store = MemorySessionStore();
    auth = FakeAuthService();
    chime = RecordingChimePlayer();
    prescriptions = FakePrescriptionApi();
  });

  test('opens with the PWA greeting using the patient name', () {
    final state = makeContainer().read(chatControllerProvider);
    expect(state.messages.single.text, startsWith('Namaste Test Patient ji.'));
    expect(state.messages.single.textHi, startsWith('नमस्ते Test Patient जी।'));
  });

  test('creates a session in the patient language and saves it', () async {
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    expect(api.sessionLocales, ['hi']); // the patient's saved language
    expect(store.saved['user-1'], 'session-1');
    expect(container.read(chatControllerProvider).sessionId, 'session-1');
  });

  test('reuses a saved session without creating a new one', () async {
    store.saved['user-1'] = 'saved-session';
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    expect(api.sessionLocales, isEmpty);
    expect(container.read(chatControllerProvider).sessionId, 'saved-session');
  });

  test('a question adds the patient bubble, then the answer, with a turn- key and the start chime', () async {
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    await container.read(chatControllerProvider.notifier).sendMessage('BP?');

    final state = container.read(chatControllerProvider);
    expect(state.messages.map((m) => m.text), [startsWith('Namaste'), 'BP?', 'Answer: BP?']);
    expect(state.messages[1].isUser, isTrue);
    expect(api.turns.single.key, startsWith('turn-'));
    expect(api.turns.single.lang, 'en');
    expect(chime.played, ['start']);
    expect(state.isProcessing, isFalse);
  });

  test('a timed-out question reuses the same Idempotency-Key when sent again', () async {
    var calls = 0;
    api.onTurn = (turn) {
      calls++;
      if (calls == 1) throw VdaApiError('timeout', 0, code: 'REQUEST_TIMEOUT');
      return answerFor('ok');
    };
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.sendMessage('BP?');
    expect(
      container.read(chatControllerProvider).messages.last.text,
      'The connection timed out. Please retry your question.',
    );

    await controller.sendMessage('BP?');
    expect(api.turns, hasLength(2));
    expect(api.turns[1].key, api.turns[0].key);
  });

  test('an expired session is replaced and the question retried once with the same key', () async {
    api.onTurn = (turn) {
      if (turn.sessionId == 'session-1') throw VdaApiError('gone', 404, code: 'SESSION_EXPIRED');
      return answerFor('fresh');
    };
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    await container.read(chatControllerProvider.notifier).sendMessage('BP?');

    expect(api.turns.map((t) => t.sessionId), ['session-1', 'session-2']);
    expect(api.turns[1].key, api.turns[0].key);
    expect(store.saved['user-1'], 'session-2');
    expect(container.read(chatControllerProvider).messages.last.text, 'fresh');
  });

  test('a session recovery checks the prescription status for the new session (App.tsx:675)', () async {
    api.onTurn = (turn) {
      if (turn.sessionId == 'session-1') throw VdaApiError('gone', 404, code: 'SESSION_EXPIRED');
      return answerFor('fresh');
    };
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    await container.read(chatControllerProvider.notifier).sendMessage('BP?');
    expect(prescriptions.statusSessionIds, ['session-2']);
  });

  test('KNOWN ISSUE #48 copied: a failed status check during recovery fails the question', () async {
    api.onTurn = (turn) {
      if (turn.sessionId == 'session-1') throw VdaApiError('gone', 404, code: 'SESSION_EXPIRED');
      return answerFor('fresh');
    };
    prescriptions.onCurrent = () => throw AppException('API Error 500');
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.sendMessage('BP?');

    var state = container.read(chatControllerProvider);
    expect(state.messages.last.text, 'VDA service is unavailable. Please try again.');
    expect(api.turns.map((t) => t.sessionId), ['session-1']); // never retried
    expect(state.sessionId, 'session-2'); // but the new session is kept

    prescriptions.onCurrent = () => const CurrentPrescriptionState();
    await controller.sendMessage('again');
    state = container.read(chatControllerProvider);
    expect(api.turns.last.sessionId, 'session-2');
    expect(state.messages.last.text, 'fresh');
  });

  test('a health-worker decision message is added with the PWA id and the banner text', () {
    final container = makeContainer();
    container.read(chatControllerProvider.notifier).addPrescriptionStatusMessage('rec-1:VERIFIED:t', 'Approved');
    final message = container.read(chatControllerProvider).messages.last;
    expect(message.id, 'prescription-status-rec-1:VERIFIED:t');
    expect(message.text, 'Approved');
    expect(message.textHi, 'Approved');
    expect(message.agent, 'medication');
    expect(message.audioAvailable, isTrue);
  });

  test('a 401 signs the patient out without an error bubble', () async {
    api.onTurn = (_) => throw VdaApiError('unauthorized', 401, code: 'UNAUTHORIZED');
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    await container.read(chatControllerProvider.notifier).sendMessage('BP?');
    expect(auth.invalidated, isTrue);
    expect(container.read(chatControllerProvider).messages, hasLength(2)); // greeting + question only
  });

  test('KNOWN ISSUE #1 copied: a clinical-review answer is not shown', () async {
    api.onTurn = (_) => answerFor('review', responseType: 'clinical-review');
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    await container.read(chatControllerProvider.notifier).sendMessage('BP?');
    expect(container.read(chatControllerProvider).messages.map((m) => m.text), isNot(contains('review')));
  });

  test('an emergency answer puts the card under the patient message, and the next question clears it', () async {
    const hospital = ClinicalReviewFacility(name: 'CHC Ballabgarh');
    api.onTurn = (turn) =>
        turn.text == 'chest pain' ? answerFor('Go now', escalation: true, facilities: [hospital]) : answerFor('ok');
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    final controller = container.read(chatControllerProvider.notifier);

    await controller.sendMessage('chest pain');
    final state = container.read(chatControllerProvider);
    final patientMessage = state.messages.firstWhere((m) => m.isUser);
    expect(state.emergency?.messageId, patientMessage.id);
    expect(state.emergency?.facilities.single.name, 'CHC Ballabgarh');

    await controller.sendMessage('thanks');
    expect(container.read(chatControllerProvider).emergency, isNull);
  });

  test('error bubbles use the PWA texts for a lost connection and other failures', () async {
    final errors = [VdaApiError('net', 0, code: 'NETWORK_UNAVAILABLE'), VdaApiError('boom', 500, code: 'INTERNAL')];
    api.onTurn = (_) => throw errors.removeAt(0);
    final container = makeContainer()..read(chatControllerProvider);
    await settle();
    final controller = container.read(chatControllerProvider.notifier);
    await controller.sendMessage('a');
    await controller.sendMessage('b');
    final texts = container.read(chatControllerProvider).messages.map((m) => m.text).toList();
    expect(texts, contains('The connection was lost. Please retry when connected.'));
    expect(texts, contains('VDA service is unavailable. Please try again.'));
  });

  group('sending a prescription (App.tsx:913-1086)', () {
    final photo = PrescriptionFile(bytes: Uint8List.fromList([1, 2, 3]), name: 'rx.jpg', mimeType: 'image/jpeg');

    test('patient bubble with the file, then "देख रही हूँ", then what the AI read', () async {
      prescriptions.onCurrent = () => const CurrentPrescriptionState(
        latestSubmission: PrescriptionSubmission(
          id: 'rec-1',
          extractionStatus: 'EXTRACTED',
          verificationStatus: 'PENDING_VERIFICATION',
          medications: [ExtractedMedicine(name: 'Metformin', strength: '500 mg')],
          investigations: [],
        ),
      );
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container
          .read(chatControllerProvider.notifier)
          .sendPrescription(photo, '[Prescription Attachment: rx.jpg]');

      final messages = container.read(chatControllerProvider).messages;
      expect(messages.map((m) => m.textHi), [
        startsWith('नमस्ते'),
        '[Prescription Attachment: rx.jpg]',
        'मैं आपकी पर्ची देख रही हूँ…',
        'आपकी पर्ची से मुझे यह जानकारी मिली है:',
      ]);
      final bubble = messages[1];
      expect(bubble.isUser, isTrue);
      expect(bubble.attachment?.name, 'rx.jpg');
      expect(bubble.attachment?.type, 'JPEG');
      expect(bubble.attachment?.previewBytes, photo.bytes);
      expect(messages.last.sections.first.title, 'दवाइयाँ'); // no "unclear" note when it was read clearly
      expect(messages.last.sections.first.bullets, ['Metformin — 500 mg']);
      expect(messages.last.agent, 'medication');
      expect(prescriptions.uploads.single.sessionId, 'session-1');
      expect(prescriptions.statusChecks, 1);
      expect(prescriptions.statusSessionIds, ['session-1']);
      // The upload's status check is the full one: the shared status state now has this submission.
      expect(container.read(prescriptionStatusControllerProvider).latestSubmission?.id, 'rec-1');
      expect(chime.played, ['start']);
      expect(container.read(chatControllerProvider).isProcessing, isFalse);
    });

    test('a failed upload shows the PWA error bubble and nothing else', () async {
      prescriptions.onUpload = (_) => throw AppException('Upload failed with status 400');
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendPrescription(photo, 'x');

      final state = container.read(chatControllerProvider);
      expect(state.messages.last.textHi, 'पर्ची अपलोड सूचना: Upload failed with status 400');
      expect(state.messages.last.text, 'Prescription upload notice: Upload failed with status 400');
      expect(prescriptions.statusChecks, 0);
      expect(state.isProcessing, isFalse);
    });

    test('a failed status check still ends with the pending-verification message', () async {
      prescriptions.onCurrent = () => throw AppException('API Error 500');
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendPrescription(photo, 'x');
      expect(
        container.read(chatControllerProvider).messages.last.textHi,
        'पर्ची की जानकारी की जाँच बाकी है। स्वास्थ्यकर्मी द्वारा सत्यापन होने तक रिमाइंडर चालू नहीं किए जा सकते।',
      );
    });

    test('KNOWN ISSUE copied: text typed with the file is shown but never sent to Sehat Saathi', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendPrescription(photo, 'Is this dose right?');
      expect(container.read(chatControllerProvider).messages[1].text, 'Is this dose right?');
      expect(api.turns, isEmpty);
    });
  });

  group('medicine questions (App.tsx:1095-1136)', () {
    test('an adherence question is answered on the phone; nothing is sent to Sehat Saathi', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('Which medicine is pending today?');

      final state = container.read(chatControllerProvider);
      expect(api.turns, isEmpty);
      final answer = state.messages.last;
      expect(answer.id, startsWith('local-prescription-'));
      expect(answer.sender, 'vda');
      expect(answer.agent, 'medication');
      expect(answer.text, 'No confirmed medicine reminders are recorded for that day.');
      expect(answer.audioAvailable, isTrue);
      expect(state.isProcessing, isFalse);
      expect(chime.played, ['start']);
    });

    test('a medicine question asks Sehat Saathi to answer from the verified prescription', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      final controller = container.read(chatControllerProvider.notifier);
      await controller.sendMessage('Metformin kab leni hai?');
      await controller.sendMessage('BP?');
      expect(api.turns.map((t) => t.prescriptionContext), [true, false]);
    });

    test('a short follow-up counts only right after a message the app wrote about the prescription', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      final controller = container.read(chatControllerProvider.notifier);
      await controller.sendMessage('aur ye?'); // after the greeting
      await controller.sendMessage('Aaj ki kaunsi medicine pending hai?'); // answered on the phone
      await controller.sendMessage('aur ye?'); // after that answer
      await controller.sendMessage('aur ye?'); // after Sehat Saathi's answer
      expect(api.turns.map((t) => t.prescriptionContext), [false, true, false]);
    });

    test('the retry after an expired session keeps the prescription flag', () async {
      api.onTurn = (turn) {
        if (turn.sessionId == 'session-1') throw VdaApiError('gone', 404, code: 'SESSION_EXPIRED');
        return answerFor('fresh');
      };
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('Metformin kab leni hai?');
      expect(api.turns.map((t) => (t.sessionId, t.prescriptionContext)), [('session-1', true), ('session-2', true)]);
    });
  });
}
