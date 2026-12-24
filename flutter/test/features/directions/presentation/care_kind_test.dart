import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/listen_button.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/place_card.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';

import '../directions_samples.dart';

/// "सुनें" for tests: records what was read and marks it as speaking.
class _FakeVoice extends VoiceController {
  final List<String> read = [];

  /// False: the voice service is down, so nothing is heard.
  bool plays = true;

  @override
  VoiceState build() => const VoiceState();

  @override
  Future<bool> readText(String id, String text) async {
    read.add(text);
    state = VoiceState(speakingMessageId: state.speakingMessageId == id || !plays ? null : id);
    return plays;
  }
}

void main() {
  group('the kind of place', () {
    test('from the level in our own list; a private place is private whatever its level', () {
      CareKind of(String level, {bool government = true}) => CareKind.of(level: level, government: government);
      expect(of('SHC'), CareKind.subCentre);
      expect(of('PHC'), CareKind.primary);
      expect(of('CHC'), CareKind.community);
      expect(of('SDH'), CareKind.subDivisional);
      expect(of('DH'), CareKind.district);
      expect(of('PHC', government: false), CareKind.private);
    });

    test('guessed from the name when the level is not known (the district list has none)', () {
      CareKind named(String name) => CareKind.of(level: '', government: true, name: name);
      expect(named('P.H.C. Mohna'), CareKind.primary);
      expect(named('PHC Mohna'), CareKind.primary);
      expect(named('uphcdabua'), CareKind.primary);
      expect(named('CHC Kurali'), CareKind.community);
      expect(named('B K Civil Hospital'), CareKind.district);
      expect(named('Sub-Divisional Hospital Ballabgarh'), CareKind.subDivisional);
      expect(named('Sub Centre Bhanakpur'), CareKind.subCentre);
      // Not known: said plainly, without claiming a level.
      expect(named('ESIC Hospital'), CareKind.hospital);
      expect(CareKind.hospital.label(hi: true), 'अस्पताल');
    });

    test('each kind people tell apart has its own colour', () {
      final colours = {
        for (final kind in [CareKind.subCentre, CareKind.primary, CareKind.community, CareKind.district]) kind.color,
      };
      expect(colours, hasLength(4));
    });
  });

  test('distances are said in full words: the voice reads short forms letter by letter', () {
    expect(spokenDistance('3 किमी'), '3 किलोमीटर');
    expect(spokenDistance('ढाई किमी'), 'ढाई किलोमीटर');
    expect(spokenDistance('800 मी · पैदल 10 मिनट'), '800 मीटर · पैदल 10 मिनट');
    expect(spokenDistance('12 km'), '12 kilometres');
    expect(spokenDistance('800 m · 10 min on foot'), '800 metres · 10 min on foot');
  });

  test('a card says its name, its kind (unless the name says it) and how far it is', () {
    String say(String name, String distance, {bool hi = true}) => placeSpeech(
      name: name,
      kind: CareKind.primary,
      hi: hi,
      distance: distance,
      text: DirectionsTexts.of(hi ? 'hi' : 'en'),
    );
    expect(say('मोहना प्राथमिक स्वास्थ्य केंद्र', '1.3 किमी'), 'मोहना प्राथमिक स्वास्थ्य केंद्र। 1.3 किलोमीटर दूर।');
    expect(say('पी.एच.सी. मोहना', '1.3 किमी'), 'पी.एच.सी. मोहना। प्राथमिक स्वास्थ्य केंद्र। 1.3 किलोमीटर दूर।');
    expect(say('मोहना प्राथमिक स्वास्थ्य केंद्र', 'पास में'), 'मोहना प्राथमिक स्वास्थ्य केंद्र। पास में।');
    expect(say('PHC Mohna', '1.3 km', hi: false), 'PHC Mohna. Primary Health Centre. 1.3 kilometres away.');
  });

  group('the nearest centre card', () {
    late _FakeVoice voice;

    setUp(() => voice = _FakeVoice());

    Future<void> pumpCard(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [voiceControllerProvider.overrideWith(() => voice)],
          child: MaterialApp(
            home: Scaffold(
              body: NearestCentreHero(
                centre: CentreTrip.fromJson(
                  centreJson(
                    id: 'FBD-072',
                    name: 'PHC Seekri',
                    nameHi: 'सीकरी प्राथमिक स्वास्थ्य केंद्र',
                    level: 'PHC',
                  ),
                ),
                hi: true,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('says it is the nearest, shows its kind\'s picture, and सुनें reads it, then can stop', (tester) async {
      await pumpCard(tester);
      expect(find.text('सबसे पास'), findsOneWidget);
      expect(tester.widget<KindTile>(find.byType(KindTile)).kind, CareKind.primary);
      expect(find.textContaining('12 किमी'), findsOneWidget);
      // The name says "प्राथमिक स्वास्थ्य केंद्र": not said again after the distance.
      expect(find.textContaining('·'), findsNothing);

      await tester.tap(find.byKey(const Key('hero-listen-FBD-072')));
      await tester.pump();
      expect(voice.read.single, 'सीकरी प्राथमिक स्वास्थ्य केंद्र। 12 किलोमीटर दूर।');
      expect(find.text('आवाज रोकें'), findsOneWidget);
      expect(voice.state.speakingMessageId, placeSpeechId('FBD-072'));
    });

    testWidgets('a failed voice is said', (tester) async {
      voice.plays = false;
      await pumpCard(tester);
      await tester.tap(find.byKey(const Key('hero-listen-FBD-072')));
      await tester.pumpAndSettle();
      expect(find.text(DirectionsTexts.hindi.speechFailed), findsOneWidget);
    });
  });
}
