import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/app.dart';
import 'package:sehat_saathi/core/storage/old_reminders_cleanup.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Voice questions are recorded on Android only for now.
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  // The earlier version's own medicine alarms go once, so nothing rings twice now that the server sends the
  // reminders. A failure is tried again at the next start.
  if (android) unawaited(OldRemindersCleanup().run().then<void>((_) {}, onError: (Object _) {}));
  runApp(
    ProviderScope(
      overrides: [if (android) voiceRecorderProvider.overrideWithValue(PhoneVoiceRecorder())],
      child: const SehatSaathiApp(),
    ),
  );
}
