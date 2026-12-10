import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/app.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/data/phone_reminder_notifications.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Medicine reminder alarms ring on Android. Elsewhere (the web preview) reminders are saved but nothing rings,
  // like the PWA's web build. Voice questions are recorded on Android only for now.
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  runApp(
    ProviderScope(
      overrides: [
        if (android) reminderNotificationsProvider.overrideWithValue(PhoneReminderNotifications()),
        if (android) voiceRecorderProvider.overrideWithValue(PhoneVoiceRecorder()),
      ],
      child: const SehatSaathiApp(),
    ),
  );
}
