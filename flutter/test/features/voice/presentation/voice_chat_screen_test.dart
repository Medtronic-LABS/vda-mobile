import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/auto_voice_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/chat/presentation/chat_screen.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';

import '../../../helpers/test_fakes.dart';

class _AutoVoice extends AutoVoiceController {
  _AutoVoice(this.initial);

  final bool initial;

  @override
  bool build() => initial;
}

void main() {
  late FakeChatApi api;
  late FakeVoiceApi voiceApi;
  late FakeVoiceRecorder recorder;
  late FakeSpeechPlayer player;
  late DateTime now;
  final user = UserProfile.fromJson(userJson());

  setUp(() {
    api = FakeChatApi();
    voiceApi = FakeVoiceApi();
    recorder = FakeVoiceRecorder();
    player = FakeSpeechPlayer();
    now = DateTime(2026, 12, 10, 10);
  });

  Widget app({bool visible = true, bool autoVoice = false}) => ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => SignedInAuthController(user)),
      authServiceProvider.overrideWithValue(FakeAuthService()),
      chatApiProvider.overrideWithValue(api),
      sessionStoreProvider.overrideWithValue(MemorySessionStore()),
      chimePlayerProvider.overrideWithValue(RecordingChimePlayer()),
      languageProvider.overrideWith(() => FixedLanguageController('hi')),
      prescriptionApiProvider.overrideWithValue(FakePrescriptionApi()),
      reminderStoreStorageProvider.overrideWithValue(MemoryReminderStoreStorage()),
      autoVoiceControllerProvider.overrideWith(() => _AutoVoice(autoVoice)),
      voiceApiProvider.overrideWithValue(voiceApi),
      voiceRecorderProvider.overrideWithValue(recorder),
      speechPlayerProvider.overrideWithValue(player),
      voiceClockProvider.overrideWithValue(() => now),
      // No location here: a hospital card shows why, and never waits on the phone.
      deviceLocationProvider.overrideWithValue(FakeDeviceLocation()),
      directionsApiProvider.overrideWithValue(FakeDirectionsApi()),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ChatScreen(user: user, visible: visible),
      ),
    ),
  );

  Future<void> pumpChat(WidgetTester tester, {bool autoVoice = false}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(autoVoice: autoVoice));
    await tester.pumpAndSettle();
  }

  /// A few frames; the voice rows spin and pulse, so the screen never "settles".
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('the mic records, sends the words heard as a question and empties the text box', (tester) async {
    await pumpChat(tester);
    final heard = Completer<String>();
    voiceApi.onTranscribe = () => heard.future;
    final answer = Completer<TurnResult>();
    api.onTurn = (_) => answer.future;
    await tester.enterText(find.byKey(const Key('chat-input')), 'half typed');

    await tester.tap(find.byKey(const Key('chat-mic')));
    await frames(tester);
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsOneWidget);
    expect(find.text('बोलना समाप्त होने पर माइक्रोफोन दबाएं।'), findsOneWidget);
    expect(find.text('रद्द करें'), findsOneWidget);
    expect(find.byKey(const Key('chat-mic-recording')), findsOneWidget);

    now = now.add(const Duration(seconds: 3));
    await tester.tap(find.byKey(const Key('chat-mic')));
    await frames(tester);
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsNothing);
    expect(find.text('आवाज़ भेजी और समझी जा रही है…'), findsOneWidget);
    // Locked while the question is on its way: a chip does nothing.
    await tester.ensureVisible(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.tap(find.text('नजदीकी सरकारी अस्पताल'), warnIfMissed: false);
    await frames(tester);
    expect(api.turns, isEmpty);

    heard.complete('मेरी दवा कब लेनी है');
    await frames(tester);
    expect(find.text('आपका प्रश्न भेजा जा रहा है:'), findsOneWidget);
    expect(find.text('मेरी दवा कब लेनी है'), findsWidgets); // the row, and the question in the chat
    expect(api.turns.single.text, 'मेरी दवा कब लेनी है');
    expect(tester.widget<TextField>(find.byKey(const Key('chat-input'))).controller!.text, isEmpty);

    answer.complete(answerFor('दवा खाने के बाद लें।'));
    await tester.pumpAndSettle();
    expect(find.text('आपका प्रश्न भेजा जा रहा है:'), findsNothing);
    expect(find.text('दवा खाने के बाद लें।'), findsOneWidget);
    // Unlocked again.
    api.onTurn = null;
    await tester.ensureVisible(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.tap(find.text('नजदीकी सरकारी अस्पताल'));
    await tester.pumpAndSettle();
    expect(api.turns.map((turn) => turn.text), ['मेरी दवा कब लेनी है', 'नजदीकी सरकारी अस्पताल']);
  });

  testWidgets('"रद्द करें" throws the recording away', (tester) async {
    await pumpChat(tester);
    await tester.tap(find.byKey(const Key('chat-mic')));
    await frames(tester);
    await tester.tap(find.byKey(const Key('voice-cancel')));
    await tester.pumpAndSettle();
    expect(recorder.calls, ['start', 'cancel']);
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsNothing);
    expect(find.byKey(const Key('chat-mic-recording')), findsNothing);
    expect(voiceApi.transcribed, isEmpty);
  });

  testWidgets('recording stops by itself after two minutes and the question is sent', (tester) async {
    await pumpChat(tester);
    voiceApi.onTranscribe = () => 'is my sugar fine';
    await tester.tap(find.byKey(const Key('chat-mic')));
    await frames(tester);
    now = now.add(const Duration(seconds: 120));
    await tester.pump(const Duration(seconds: 119));
    expect(recorder.calls, ['start']);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(recorder.calls, ['start', 'stop']);
    expect(voiceApi.transcribed.single.durationMs, 120000);
    expect(api.turns.single.text, 'is my sugar fine');
  });

  testWidgets('a refused microphone shows the red message', (tester) async {
    await pumpChat(tester);
    recorder.startFailure = RecorderFailure.denied;
    await tester.tap(find.byKey(const Key('chat-mic')));
    await tester.pumpAndSettle();
    expect(find.text('माइक्रोफोन अनुमति नहीं मिली। कृपया लिखकर पूछें।'), findsOneWidget);
    // A typed question clears it, as in the PWA.
    await tester.enterText(find.byKey(const Key('chat-input')), 'BP?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('माइक्रोफोन अनुमति नहीं मिली। कृपया लिखकर पूछें।'), findsNothing);
  });

  testWidgets('"सुनें" reads a message: "preparing" until the sound starts, then "आवाज रोकें" stops it', (
    tester,
  ) async {
    await pumpChat(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), 'BP?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await tester.pumpAndSettle();
    expect(find.text('Answer: BP?'), findsOneWidget);
    expect(voiceApi.synthesized, isEmpty); // auto-voice is off here

    await tester.tap(find.text('सुनें (बोलकर पढ़ें)').last);
    await frames(tester);
    expect(voiceApi.synthesized.single.text, 'Answer: BP?');
    expect(find.text('आवाज रोकें'), findsOneWidget);
    expect(find.text('आवाज़ में जवाब तैयार हो रहा है…'), findsOneWidget);

    player.current.start();
    await frames(tester); // the button pulses while speaking
    expect(find.text('आवाज़ में जवाब तैयार हो रहा है…'), findsNothing);
    expect(find.text('आवाज रोकें'), findsOneWidget);

    await tester.tap(find.text('आवाज रोकें'));
    await tester.pumpAndSettle();
    expect(find.text('आवाज रोकें'), findsNothing);
    expect(player.stops, greaterThanOrEqualTo(1));
  });

  testWidgets('with auto-voice on a new answer is read by itself; the greeting is not', (tester) async {
    await pumpChat(tester, autoVoice: true);
    expect(voiceApi.synthesized, isEmpty);
    await tester.enterText(find.byKey(const Key('chat-input')), 'BP?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat-send')));
    await frames(tester);
    expect(voiceApi.synthesized.single.text, 'Answer: BP?');
    expect(find.text('आवाज रोकें'), findsOneWidget);
    player.current
      ..start()
      ..finish();
    await tester.pumpAndSettle();
    expect(find.text('आवाज रोकें'), findsNothing);
  });

  testWidgets('leaving the chat tab stops a recording', (tester) async {
    await pumpChat(tester);
    await tester.tap(find.byKey(const Key('chat-mic')));
    await frames(tester);
    await tester.pumpWidget(app(visible: false));
    await frames(tester);
    expect(recorder.calls, ['start', 'cancel']);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('सुन रहे हैं... कृपया बोलिए'), findsNothing);
    expect(find.byKey(const Key('chat-mic-recording')), findsNothing);
  });
}
