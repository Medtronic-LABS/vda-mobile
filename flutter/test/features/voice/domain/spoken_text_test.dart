import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/voice/domain/spoken_text.dart';

ChatMessage _message(
  String text, {
  String textHi = '',
  String agent = 'router',
  String? spokenSummary,
  String? spokenSummaryLang,
  List<ChatSection> sections = const [],
  String? provenance,
}) => ChatMessage(
  id: 'voice-test',
  sender: 'vda',
  text: text,
  textHi: textHi,
  timestamp: '12:00',
  agent: agent,
  spokenSummary: spokenSummary,
  spokenSummaryLang: spokenSummaryLang,
  sections: sections,
  provenance: provenance,
);

void main() {
  // The PWA's own tests (vda-mobile/src/services/__tests__/voice-spoken-text.test.ts).
  group('spoken answer safety (the PWA tests)', () {
    test('uses the original answer language for speech after a language switch', () {
      expect(speechLanguageForText('English translation unavailable. Original answer: बीपी जाँच कराएँ।', 'en'), 'hi');
      expect(speechLanguageForText('Check your blood pressure.', 'en'), 'en');
    });

    test('uses the dedicated speech text without visual section titles or repeated bullets', () {
      final reply = _message(
        'आयुष्मान भारत योजना पात्र लोगों की मदद करती है।',
        textHi: 'आयुष्मान भारत योजना पात्र लोगों की मदद करती है।',
        spokenSummary: 'आयुष्मान भारत योजना की पात्रता पहले जाँच लें।',
        spokenSummaryLang: 'hi',
        sections: const [
          ChatSection(title: 'पात्रता', bullets: ['आयुष्मान भारत योजना पात्र लोगों की मदद करती है।']),
        ],
      );
      expect(buildSpokenPlan(reply, 'hi', automatic: false).chunks, ['आयुष्मान भारत योजना की पात्रता पहले जाँच लें।']);
      expect(buildSpokenPlan(reply, 'en', automatic: false).chunks.join(' '), isNot(contains('पात्रता पहले जाँच लें')));
    });

    test('keeps older section details while skipping duplicate visual headings', () {
      final reply = _message(
        'Check your eligibility.',
        sections: const [
          ChatSection(title: 'Eligibility', body: 'Check your eligibility.', bullets: ['Ask at the help desk.']),
        ],
      );
      expect(
        buildSpokenPlan(reply, 'en', automatic: false).chunks.join(' '),
        'Check your eligibility. Ask at the help desk.',
      );
    });

    test('uses a concise automatic summary for a long non-clinical structured answer', () {
      final reply = _message(
        'Here is a short overview.',
        agent: 'scheme',
        sections: [ChatSection(body: 'Background information. ' * 90)],
      );
      final plan = buildSpokenPlan(reply, 'en', automatic: true);
      expect(plan.summarized, isTrue);
      expect(plan.chunks.join(' '), contains('Here is a short overview.'));
      expect(plan.chunks.join(' '), contains('Read the full answer on screen.'));
      expect(plan.chunks.join(' '), isNot(contains('Background information.')));
    });

    test('reads all urgent English and Hindi advice without a character cut', () {
      final english = _message('Seek urgent care immediately. ${'Call 112 if breathing worsens. ' * 100}');
      final hindi = _message(
        'अभी अस्पताल जाएँ।',
        textHi: 'तुरंत अस्पताल जाएँ। ${'सांस लेने में तकलीफ हो तो तुरंत मदद लें। ' * 80}',
      );
      for (final (reply, lang) in [(english, 'en'), (hindi, 'hi')]) {
        final plan = buildSpokenPlan(reply, lang, automatic: true);
        expect(plan.summarized, isFalse);
        expect(plan.chunks.length, greaterThan(1));
        expect(plan.chunks.every((chunk) => chunk.length <= 2200), isTrue);
        final space = RegExp(r'\s+');
        expect(plan.chunks.join(' ').replaceAll(space, ' '), reply.textFor(lang).trim().replaceAll(space, ' '));
      }
    });

    test('keeps the complete manual Read Aloud text and skips unsafe automatic cuts', () {
      final longUnpunctuated = 'information ' * 240;
      final reply = _message(longUnpunctuated);
      expect(buildSpokenPlan(reply, 'en', automatic: true).chunks, isEmpty);
      expect(buildSpokenPlan(reply, 'en', automatic: false).chunks.join(' '), longUnpunctuated.trim());
      expect(splitSpokenText('unbroken' * 400).join(), 'unbroken' * 400);
    });

    test('keeps prescription instructions and Hindi summary cues in their intended mode', () {
      // The PWA test marks the message `prescriptionScoped`, which nothing sets in the app; the prescription
      // provenance takes its place here.
      final clinical = _message(
        'Summary.',
        provenance: 'PRESCRIPTION',
        sections: [ChatSection(body: 'Take the medicine after food. ' * 40)],
      );
      expect(buildSpokenPlan(clinical, 'en', automatic: true).summarized, isFalse);
      final hindi = _message(
        'Overview.',
        agent: 'scheme',
        textHi: 'यह संक्षिप्त जानकारी है।',
        sections: [ChatSection(body: 'सामान्य जानकारी। ' * 90)],
      );
      expect(buildSpokenPlan(hindi, 'hi', automatic: true).chunks.join(' '), contains('पूरा जवाब स्क्रीन पर पढ़ें।'));
    });

    test('does not shorten a long clinical answer without explicit safety metadata', () {
      final reply = _message('General guidance. ' * 70, agent: 'triage');
      expect(buildSpokenPlan(reply, 'en', automatic: true).chunks, isEmpty);
      expect(buildSpokenPlan(reply, 'en', automatic: false).chunks.join(' '), reply.text.trim());
    });

    test('strips bracketed bureaucratic glosses like (EHCP) and (AB PM-JAY) from spoken chunks', () {
      final reply = _message('आयुष्मान भारत (AB PM-JAY) में अधिकृत अस्पतालों (EHCP) और पात्रता (Eligibility) देखें।');
      final spoken = buildSpokenPlan(reply, 'hi', automatic: false).chunks.join(' ');
      expect(spoken, isNot(contains('(EHCP)')));
      expect(spoken, isNot(contains('(AB PM-JAY)')));
      expect(spoken, isNot(contains('(Eligibility)')));
    });
  });

  // The same answers run through the PWA's own code in Node (scratch script pwa_spoken.ts); this file holds
  // the sample answers and what the PWA said for each.
  group('same results as the PWA code for 22 sample answers', () {
    final data = jsonDecode(File('test/features/voice/domain/pwa_spoken_text_cases.json').readAsStringSync()) as Map;
    final specs = (data['specs'] as List).cast<Map<String, dynamic>>();
    final results = (data['results'] as List).cast<Map<String, dynamic>>();

    ChatMessage fromSpec(Map<String, dynamic> spec) => ChatMessage(
      id: spec['name'] as String,
      sender: 'vda',
      text: spec['text'] as String,
      textHi: spec['textHi'] as String? ?? '',
      timestamp: '12:00',
      agent: spec['agent'] as String? ?? 'router',
      spokenSummary: spec['spokenSummary'] as String?,
      spokenSummaryLang: spec['spokenSummaryLang'] as String?,
      isEscalationTrigger: spec['isEscalationTrigger'] as bool? ?? false,
      provenance: spec['provenance'] as String?,
      sections: [
        for (final section in (spec['sections'] as List? ?? const []).cast<Map<String, dynamic>>())
          ChatSection(
            title: section['title'] as String?,
            body: section['body'] as String?,
            bullets: (section['bullets'] as List? ?? const []).cast<String>(),
          ),
      ],
    );

    Map<String, Object> plan(SpokenPlan plan) => {'chunks': plan.chunks, 'summarized': plan.summarized};

    for (final (index, spec) in specs.indexed) {
      test(spec['name'], () {
        final message = fromSpec(spec);
        final expected = results[index];
        expect(speechTextFor(message, 'en'), expected['speechEn']);
        expect(speechTextFor(message, 'hi'), expected['speechHi']);
        expect(plan(buildSpokenPlan(message, 'en', automatic: true)), expected['autoEn']);
        expect(plan(buildSpokenPlan(message, 'hi', automatic: true)), expected['autoHi']);
        expect(plan(buildSpokenPlan(message, 'en', automatic: false)), expected['manualEn']);
        expect(plan(buildSpokenPlan(message, 'hi', automatic: false)), expected['manualHi']);
      });
    }

    test('speech language, glosses and a very long word', () {
      final extra = data['extra'] as Map<String, dynamic>;
      for (final row in (extra['languages'] as List).cast<Map<String, dynamic>>()) {
        expect(speechLanguageForText(row['text'] as String, row['lang'] as String), row['result'], reason: row['text']);
      }
      for (final row in (extra['glosses'] as List).cast<Map<String, dynamic>>()) {
        expect(stripSpokenParentheticalGlosses(row['text'] as String), row['result']);
      }
      expect(splitSpokenText('unbroken' * 400), extra['unbroken']);
    });
  });
}
