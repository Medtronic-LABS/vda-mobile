import 'package:sehat_saathi/features/chat/domain/chat_models.dart';

// What Sehat Saathi reads aloud, copied from the PWA (vda-mobile/src/services/voice-spoken-text.ts and
// getChatMessageSpeechText in utils/vdaEngine.ts:23-33). The patterns below were copied from the PWA source by
// script; Dart reads them with the same JavaScript rules.

/// The longest text sent to text-to-speech in one call (:4).
const maxSpokenChunk = 2200;

/// Answers up to this length are always read aloud automatically (:5).
const autoSpeakLimit = 650;

/// Safety words: a long answer with one of these is read in full, never shortened (:7-9).
final _clinicalInstruction = RegExp(
  r'\b(emergency|urgent|immediately|ambulance|warning|severe|hospital|doctor|medicine|medication|prescription|tablet|dose|mg|do not|stop taking|seek care|call 112)\b|आपात|तुरंत|अस्पताल|डॉक्टर|दवा|खुराक|गोली|चेतावनी|गंभीर|मत लें|அவசர|மருந்து|ತುರ್ತು|ಔಷಧಿ',
  caseSensitive: false,
  unicode: true,
);
final _gloss = RegExp(
  r'\s*\(\s*(?:EHCPs?|AB[\s-]*PM[\s-]*JAY|PM[\s-]*JAY|BIS|CSC|PMAMs?|SECC(?:\s*2011)?|Eligibility|Empanelled\s+Hospitals?)\s*\)',
  caseSensitive: false,
  unicode: true,
);
final _spaceBeforePunctuation = RegExp(r'\s+([,.!?।॥;:])', unicode: true);
final _spaces = RegExp(r'\s+', unicode: true);
final _sentenceEnd = RegExp(r'[.!?।॥]\s+', unicode: true);
final _link = RegExp(r'https?:\/\/\S+');
final _devanagari = RegExp(r'[\u0900-\u097F]', unicode: true);
final _tamil = RegExp(r'[\u0B80-\u0BFF]', unicode: true);
final _kannada = RegExp(r'[\u0C80-\u0CFF]', unicode: true);

/// The pieces to speak, one text-to-speech call each. [summarized] is true when only a short summary is read.
typedef SpokenPlan = ({List<String> chunks, bool summarized});

/// The language to speak a piece in: the script it is written in, else the app language (:17-22). An answer
/// still in Hindi after switching the app to English is read in Hindi.
String speechLanguageForText(String text, String selected) {
  if (_devanagari.hasMatch(text)) return 'hi';
  if (_tamil.hasMatch(text)) return 'ta';
  if (_kannada.hasMatch(text)) return 'kn';
  return selected;
}

/// Leaves out bracketed office words like "(EHCP)", "(AB PM-JAY)" or "(Eligibility)" (:24-32).
String stripSpokenParentheticalGlosses(String value) =>
    value.replaceAll(_gloss, '').replaceAllMapped(_spaceBeforePunctuation, (match) => match.group(1)!);

/// Splits a long text at sentence ends, else at spaces, into pieces of at most [maxSpokenChunk]. Nothing is
/// left out (:34-52).
List<String> splitSpokenText(String value) {
  final text = stripSpokenParentheticalGlosses(value).replaceAll(_spaces, ' ').trim();
  final chunks = <String>[];
  var remaining = text;
  while (remaining.length > maxSpokenChunk) {
    final window = remaining.substring(0, maxSpokenChunk + 1);
    final sentences = _sentenceEnd.allMatches(window);
    final sentenceEnd = sentences.isEmpty ? null : sentences.last.start;
    final wordEnd = window.lastIndexOf(' ');
    final boundary = sentenceEnd != null && sentenceEnd > maxSpokenChunk / 2
        ? sentenceEnd + 1
        : wordEnd > 0
        ? wordEnd
        : maxSpokenChunk;
    // Even one very long word is kept, as a last resort.
    chunks.add(remaining.substring(0, boundary).trim());
    remaining = remaining.substring(boundary).trim();
  }
  if (remaining.isNotEmpty) chunks.add(remaining);
  return chunks;
}

/// The text to speak for a message (`getChatMessageSpeechText`, vdaEngine.ts:23-33): the server's spoken summary
/// when it is for this language; else the shown text and the sections' text. A section's title is read only when
/// the section has nothing else, links are left out, and lines that repeat the main text are skipped.
String speechTextFor(ChatMessage message, String lang) {
  final spoken = message.spokenSummary?.trim() ?? '';
  final spokenLang = message.spokenSummaryLang;
  if (spoken.isNotEmpty && (spokenLang == null || spokenLang.isEmpty || spokenLang == lang)) return spoken;
  final summary = message.textFor(lang);
  final sectionText = [
    for (final section in message.sections) ...[
      if ((section.body == null || section.body!.isEmpty) && section.bullets.isEmpty) section.title,
      section.body?.replaceAll(_link, ''),
      ...section.bullets,
    ],
  ].whereType<String>().where((value) => value.trim().isNotEmpty && value.trim() != summary.trim()).join('\n');
  return sectionText.isNotEmpty ? '$summary\n\n$sectionText' : summary;
}

/// What to read for [message] (`buildSpokenPlan`, :54-84).
///
/// - Tapping "सुनें" ([automatic] false): everything.
/// - Automatic read-aloud: everything up to [autoSpeakLimit] characters, or a longer answer about safety or the
///   prescription. A long scheme answer with sections reads only its short summary plus "पूरा जवाब स्क्रीन पर
///   पढ़ें।". Any other long answer is not read automatically (the button still reads it).
///
/// The PWA also checks `prescriptionScoped`, which nothing ever sets, so it is left out here.
SpokenPlan buildSpokenPlan(ChatMessage message, String lang, {required bool automatic}) {
  final full = speechTextFor(message, lang).trim();
  if (full.isEmpty) return (chunks: const [], summarized: false);
  if (!automatic || full.length <= autoSpeakLimit) return (chunks: splitSpokenText(full), summarized: false);

  final safetyCritical =
      message.agent == 'safety_gate' ||
      message.agent == 'clinician_escalation' ||
      message.isEscalationTrigger ||
      message.provenance == 'PRESCRIPTION' ||
      message.provenance == 'PRESCRIPTION_AND_KNOWLEDGE' ||
      _clinicalInstruction.hasMatch(full);
  if (safetyCritical) return (chunks: splitSpokenText(full), summarized: false);

  // Only the server's short scheme summary may be read instead of the whole answer.
  if (message.agent != 'scheme' || message.sections.isEmpty) return (chunks: const [], summarized: false);
  final summary = message.textFor(lang).trim();
  if (summary.isEmpty || summary.length > autoSpeakLimit) return (chunks: const [], summarized: false);
  final cue = switch (lang) {
    'hi' => 'पूरा जवाब स्क्रीन पर पढ़ें।',
    'ta' => 'முழு பதிலை திரையில் படிக்கவும்.',
    'kn' => 'ಸಂಪೂರ್ಣ ಉತ್ತರವನ್ನು ಪರದೆಯಲ್ಲಿ ಓದಿ.',
    _ => 'Read the full answer on screen.',
  };
  return (chunks: splitSpokenText('$summary $cue'), summarized: true);
}
