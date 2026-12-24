import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminder_service.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_store_storage.dart';

import '../../../helpers/test_fakes.dart';

/// 10:00 on Wednesday 9 Dec 2026 in India.
final harnessNow = DateTime.utc(2026, 12, 9, 4, 30);

/// The signed-in app around one reminder screen: fake chat and prescription servers, reminders kept in memory,
/// and a fixed clock.
class RemindersHarness {
  RemindersHarness({FakeReminderNotifications? alarms, ReminderStoreStorage? storage})
    : alarms = alarms ?? FakeReminderNotifications(),
      storage = storage ?? MemoryReminderStoreStorage();

  final prescriptions = FakePrescriptionApi();
  final chime = RecordingChimePlayer();
  final FakeReminderNotifications alarms;
  final ReminderStoreStorage storage;
  final user = UserProfile.fromJson(userJson());
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, Widget screen, {String lang = 'hi'}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => SignedInAuthController(user)),
          authServiceProvider.overrideWithValue(FakeAuthService()),
          chatApiProvider.overrideWithValue(FakeChatApi()),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          chimePlayerProvider.overrideWithValue(chime),
          prescriptionApiProvider.overrideWithValue(prescriptions),
          prescriptionStatusStoreProvider.overrideWithValue(MemoryPrescriptionStatusStore()),
          reminderStoreStorageProvider.overrideWithValue(storage),
          reminderNotificationsProvider.overrideWithValue(alarms),
          medicineReminderServiceProvider.overrideWith(
            (ref) => MedicineReminderService(storage: storage, notifications: alarms, now: () => harnessNow),
          ),
          languageProvider.overrideWith(() => FixedLanguageController(lang)),
        ],
        child: MaterialApp(home: Scaffold(body: screen)),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.byWidget(screen)));
    container.read(chatControllerProvider); // the chat session, which status checks need
    await tester.pumpAndSettle();
  }

  MedicineRemindersController get controller => container.read(medicineRemindersControllerProvider.notifier);
  MedicineRemindersState get state => container.read(medicineRemindersControllerProvider);

  /// One prescription status check with this reply.
  Future<void> statusCheck(WidgetTester tester, CurrentPrescriptionState reply) async {
    prescriptions.onCurrent = () => reply;
    await container.read(prescriptionStatusControllerProvider.notifier).refresh();
    await tester.pumpAndSettle();
  }

  /// A verified plan with reminders: Amlodipine at 08:00, Metformin at 08:00 and 21:00.
  Future<void> withReminders(WidgetTester tester, {List<PrescriptionMedicine>? medications}) async {
    await statusCheck(tester, CurrentPrescriptionState(activePlan: verifiedPlan(medications: medications)));
    final draft = controller.activeVerifiedDraft!;
    const times = [
      ['08:00'],
      ['08:00', '21:00'],
    ];
    await controller.confirmDraft(
      draft.copyWith(
        medicines: [
          for (var i = 0; i < draft.medicines.length; i++)
            draft.medicines[i].copyWith(enabled: true, confirmed: true, times: times[i]),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  String reminderId(String medicineName) =>
      state.snapshot.reminders.firstWhere((reminder) => reminder.medicineName == medicineName).id;
}
