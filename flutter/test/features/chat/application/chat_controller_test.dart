import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
import 'package:sehat_saathi/features/medicines/data/medicines_api.dart';
import 'package:sehat_saathi/features/medicines/domain/medicine_models.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeChatApi api;
  late MemorySessionStore store;
  late FakeAuthService auth;
  late RecordingChimePlayer chime;
  late FakeMedicinesApi medicines;
  final user = UserProfile.fromJson(userJson());

  ProviderContainer makeContainer() {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(auth),
        chatApiProvider.overrideWithValue(api),
        sessionStoreProvider.overrideWithValue(store),
        chimePlayerProvider.overrideWithValue(chime),
        medicinesApiProvider.overrideWithValue(medicines),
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
    medicines = FakeMedicinesApi(plan: samplePlan(), today: sampleToday());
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

  group('medicine questions, answered on the phone from the server\'s Today view', () {
    test(
      '"which medicine is pending?" loads today again and lists what is left; nothing goes to Sehat Saathi',
      () async {
        final container = makeContainer()..read(chatControllerProvider);
        await settle();
        await container.read(chatControllerProvider.notifier).sendMessage('Which medicine is pending today?');

        final state = container.read(chatControllerProvider);
        expect(api.turns, isEmpty);
        expect(medicines.todayCalls, 1);
        final answer = state.messages.last;
        expect(answer.id, startsWith('local-medicine-'));
        expect(answer.sender, 'vda');
        expect(answer.agent, 'medication');
        expect(
          answer.text,
          'Medicines left today: Morning 8:00 AM — Amlodipine 5 mg, Metformin 500 mg; '
          'Night 9:00 PM — Metformin 500 mg. After taking them, tap “Taken” in Medicines.',
        );
        expect(answer.audioAvailable, isTrue);
        expect(state.isProcessing, isFalse);
        expect(chime.played, ['start']);
      },
    );

    test('the "my medication schedule" suggestion is answered from the approved plan, not Sehat Saathi', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('My medication schedule');

      final state = container.read(chatControllerProvider);
      expect(api.turns, isEmpty, reason: 'Sehat Saathi cannot see the plan and would say there is none');
      expect(medicines.planCalls, 1);
      expect(state.messages.last.id, startsWith('local-medicine-'));
      expect(
        state.messages.last.text,
        'Your medicine times: Morning 8:00 AM — Amlodipine 5 mg (1 tablet), '
        'Metformin 500 mg (1 tablet, after food, until 26/01); '
        'Night 9:00 PM — Metformin 500 mg (½ tablet, after food, until 26/01). '
        'When needed: Paracetamol 500 mg.',
      );
      expect(state.isProcessing, isFalse);
    });

    test('a Hindi question gets a Hindi answer, even when the app is in English', () async {
      medicines.onToday = () => sampleToday(morning: DoseResponse.taken);
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('आज कौन सी दवा बाकी है?');
      expect(
        container.read(chatControllerProvider).messages.last.text,
        'आज की बाकी दवाइयाँ: रात 9:00 — Metformin 500 mg। दवा लेने के बाद दवाइयाँ टैब में “ले ली” दबाएँ।',
      );
    });

    test('when the medicines cannot be loaded, the answer says so', () async {
      medicines.onPlan = () => throw const MedicinesException(MedicinesFailure.network);
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('Which medicine is pending today?');
      expect(
        container.read(chatControllerProvider).messages.last.text,
        'Your medicines could not be loaded now. Please check Medicines in a while.',
      );
      expect(container.read(chatControllerProvider).isProcessing, isFalse);
    });

    test('a patient with no approved list is told so', () async {
      medicines.onPlan = () => const MedicinePlan();
      medicines.onToday = () => const MedicinesToday(day: '2026-12-28');
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('Which medicine is pending today?');
      expect(container.read(chatControllerProvider).messages.last.text, 'You have no medicine list yet.');
    });

    test('a question about what to do with a dose goes to Sehat Saathi, without the old prescription flag', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      final controller = container.read(chatControllerProvider.notifier);
      await controller.sendMessage('Should I take my pending medicine now?');
      await controller.sendMessage('Metformin kab leni hai?');
      expect(api.turns.map((t) => (t.text, t.prescriptionContext)), [
        ('Should I take my pending medicine now?', false),
        ('Metformin kab leni hai?', false),
      ]);
      expect(medicines.todayCalls, 0);
    });

    test('"by mistake I marked it taken" changes nothing and points to Medicines', () async {
      final container = makeContainer()..read(chatControllerProvider);
      await settle();
      await container.read(chatControllerProvider.notifier).sendMessage('By mistake I marked it taken');
      expect(
        container.read(chatControllerProvider).messages.last.text,
        'In Medicines, tap “Not taken” for that time of day. I have not changed anything.',
      );
      expect(medicines.answers, isEmpty);
      expect(api.turns, isEmpty);
    });
  });
}
