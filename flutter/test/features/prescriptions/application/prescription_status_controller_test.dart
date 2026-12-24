import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

import '../../../helpers/test_fakes.dart';

// The status check, copied from the PWA's refreshVerifiedPrescription (App.tsx:493-592).
void main() {
  late FakeChatApi chat;
  late FakePrescriptionApi prescriptions;
  late MemoryPrescriptionStatusStore store;
  final user = UserProfile.fromJson(userJson());
  const approvedHi = 'कम्युनिटी हेल्थ ऑफिसर (CHO) ने आपकी पर्ची मंज़ूर कर दी है। दवाइयाँ देखें और रिमाइंडर सेट करें।';
  const approvedEn =
      'The Community Health Officer (CHO) has approved your prescription. Check your medicines and set reminders.';

  ProviderContainer makeContainer({String lang = 'hi'}) {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => SignedInAuthController(user)),
        authServiceProvider.overrideWithValue(FakeAuthService()),
        chatApiProvider.overrideWithValue(chat),
        sessionStoreProvider.overrideWithValue(MemorySessionStore()),
        chimePlayerProvider.overrideWithValue(RecordingChimePlayer()),
        prescriptionApiProvider.overrideWithValue(prescriptions),
        prescriptionStatusStoreProvider.overrideWithValue(store),
        reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
        languageProvider.overrideWith(() => FixedLanguageController(lang)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// A signed-in container whose chat session ('session-1') is ready.
  Future<ProviderContainer> ready({String lang = 'hi'}) async {
    final container = makeContainer(lang: lang)..read(chatControllerProvider);
    await settle();
    return container;
  }

  PrescriptionStatusController controller(ProviderContainer c) => c.read(prescriptionStatusControllerProvider.notifier);
  String? notice(ProviderContainer c) => c.read(prescriptionStatusControllerProvider).notice;
  List<String> chatTexts(ProviderContainer c) => c.read(chatControllerProvider).messages.map((m) => m.textHi).toList();

  setUp(() {
    chat = FakeChatApi();
    prescriptions = FakePrescriptionApi();
    store = MemoryPrescriptionStatusStore();
  });

  test('uses the chat session and returns the status reply', () async {
    prescriptions.onCurrent = () => statusReply('PENDING_VERIFICATION');
    final c = await ready();
    final reply = await controller(c).refresh();
    expect(prescriptions.statusSessionIds, ['session-1']);
    expect(reply?.latestSubmission?.id, 'rec-1');
    expect(c.read(prescriptionStatusControllerProvider).latestSubmission?.verificationStatus, 'PENDING_VERIFICATION');
  });

  test('no session yet: no request', () async {
    chat.sessionIds.clear(); // session creation fails
    final c = makeContainer()..read(chatControllerProvider);
    await settle();
    expect(await controller(c).refresh(), isNull);
    expect(prescriptions.statusChecks, 0);
  });

  test('a pending submission saves its status but shows no banner and no message', () async {
    prescriptions.onCurrent = () => statusReply('PENDING_VERIFICATION');
    final c = await ready();
    await controller(c).refresh();
    expect(notice(c), isNull);
    expect(chatTexts(c), hasLength(1)); // greeting only
    expect(store.cursors['user-1'], 'rec-1:PENDING_VERIFICATION:2026-12-09T10:00:00Z');
  });

  test('a new approval shows the banner and one chat message with the same text, and is saved', () async {
    prescriptions.onCurrent = () => statusReply('VERIFIED');
    final c = await ready();
    await controller(c).refresh();

    expect(notice(c), approvedHi);
    final message = c.read(chatControllerProvider).messages.last;
    expect(message.id, 'prescription-status-rec-1:VERIFIED:2026-12-09T10:00:00Z');
    expect(message.textHi, approvedHi);
    expect(message.text, approvedHi);
    expect(message.agent, 'medication');
    expect(message.isUser, isFalse);
    expect(store.notices['user-1'], approvedHi);
    expect(store.cursors['user-1'], 'rec-1:VERIFIED:2026-12-09T10:00:00Z');
  });

  test('the same decision is announced only once', () async {
    prescriptions.onCurrent = () => statusReply('VERIFIED');
    final c = await ready();
    await controller(c).refresh();
    await controller(c).refresh();
    await controller(c).refresh();
    expect(chatTexts(c).where((text) => text == approvedHi), hasLength(1));
    expect(notice(c), approvedHi);
  });

  test('after a restart the saved notice shows again, without a new chat message', () async {
    store.cursors['user-1'] = 'rec-1:VERIFIED:2026-12-09T10:00:00Z';
    store.notices['user-1'] = approvedHi;
    prescriptions.onCurrent = () => statusReply('VERIFIED');
    final c = await ready();
    await controller(c).refresh();
    expect(notice(c), approvedHi);
    expect(chatTexts(c), hasLength(1));
  });

  test('Dismiss hides the banner and deletes the saved notice; it does not come back', () async {
    prescriptions.onCurrent = () => statusReply('VERIFIED');
    final c = await ready();
    await controller(c).refresh();
    controller(c).dismiss();
    await settle();
    expect(notice(c), isNull);
    expect(store.notices, isEmpty);
    expect(store.cursors['user-1'], isNotNull); // kept, so the decision is not announced again

    await controller(c).refresh();
    expect(notice(c), isNull);
    expect(chatTexts(c).where((text) => text == approvedHi), hasLength(1));
  });

  test('rejection and "needs a clearer photo" use the PWA texts', () async {
    final replies = [statusReply('REJECTED', id: 'rec-1'), statusReply('NEEDS_RESUBMISSION', id: 'rec-2')];
    prescriptions.onCurrent = () => replies.removeAt(0);
    final c = await ready();
    await controller(c).refresh();
    expect(notice(c), 'आपकी पर्ची मंज़ूर नहीं हुई। कृपया दवाइयाँ टैब में स्थिति देखें।');
    await controller(c).refresh();
    expect(notice(c), 'आपकी पर्ची के लिए साफ़ फोटो चाहिए। कृपया दवाइयाँ टैब देखें।');
  });

  test('a decision in the English app gets the English notice', () async {
    prescriptions.onCurrent = () => statusReply('VERIFIED');
    final c = await ready(lang: 'en');
    await controller(c).refresh();
    expect(notice(c), approvedEn);
    expect(chatTexts(c).last, approvedEn);
  });

  test('a new decision for the same record (new updatedAt) is announced again', () async {
    final replies = [
      statusReply('VERIFIED', updatedAt: '2026-12-09T10:00:00Z'),
      statusReply('VERIFIED', updatedAt: '2026-12-10T09:00:00Z'),
    ];
    prescriptions.onCurrent = () => replies.removeAt(0);
    final c = await ready();
    await controller(c).refresh();
    await controller(c).refresh();
    expect(chatTexts(c).where((text) => text == approvedHi), hasLength(2));
  });

  test('KNOWN ISSUE #47 copied: a new pending upload keeps the old decision banner until dismissed', () async {
    final replies = [statusReply('VERIFIED', id: 'rec-1'), statusReply('PENDING_VERIFICATION', id: 'rec-2')];
    prescriptions.onCurrent = () => replies.removeAt(0);
    final c = await ready();
    await controller(c).refresh();
    await controller(c).refresh();
    expect(notice(c), approvedHi);
    expect(store.cursors['user-1'], startsWith('rec-2:PENDING_VERIFICATION'));
  });

  test('two checks at the same time for the same session make one request', () async {
    final gate = Completer<CurrentPrescriptionState>();
    prescriptions.onCurrent = () => gate.future;
    final c = await ready();
    final first = controller(c).refresh();
    final second = controller(c).refresh();
    gate.complete(statusReply('PENDING_VERIFICATION'));
    await Future.wait([first, second]);
    expect(prescriptions.statusChecks, 1);

    await controller(c).refresh(); // a later check makes a new request
    expect(prescriptions.statusChecks, 2);
  });

  test('a failed request is passed to the caller and changes nothing', () async {
    prescriptions.onCurrent = () => throw AppException('API Error 500');
    final c = await ready();
    await expectLater(controller(c).refresh(), throwsA(isA<AppException>()));
    expect(notice(c), isNull);
    expect(store.cursors, isEmpty);
  });

  test('an explicit session is used instead of the chat session', () async {
    final c = await ready();
    await controller(c).refresh(sessionId: 'session-9');
    expect(prescriptions.statusSessionIds, ['session-9']);
  });
}
