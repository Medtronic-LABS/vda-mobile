import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/domain/directions_rules.dart';
import 'package:sehat_saathi/features/directions/presentation/directions_texts.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/location_card.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/place_card.dart';

/// The hospital card a Sehat Saathi reply carries in the chat (not in the PWA). One rule for the screen and for the
/// voice, so the patient hears the same centre they see (21 Dec 2026: the voice read the backend's own list while
/// the screen showed our card).
sealed class PlaceReply {
  const PlaceReply();
}

/// The patient asked where to get a service ("एक्स-रे कहाँ होगा?"): the centres that offer it.
final class ServicePlace extends PlaceReply {
  const ServicePlace(this.serviceId);

  final String serviceId;
}

/// The patient named a centre ("BK Civil kaise jaun?", "CHC Kurali ka number?"): that centre.
final class NamedPlace extends PlaceReply {
  const NamedPlace(this.centre);

  final CentreTrip centre;
}

/// The reply sends the patient to the nearest hospital, doctor or health centre: the nearest one of that kind.
final class NearestPlace extends PlaceReply {
  const NearestPlace(this.need);

  final DirectionsNeed need;
}

/// The card under [message], or null. [question] is the message before it; [nearby] the centres near the village,
/// nearest first; [village] the patient's. Not under an emergency reply: the emergency card has its own.
///
/// A service first ("nearest hospital for an X-ray" needs a centre that has one), then a centre named in the
/// question, then a centre near the patient when they ask for one ("paas ka sarkari aspatal": the Hospitals tab's
/// "Nearest to you"), then the kind of centre the reply sends the patient to.
PlaceReply? placeReplyFor(
  ChatMessage message,
  ChatMessage? question, {
  required List<CentreTrip> nearby,
  DirectionsVillage? village,
}) {
  if (message.isUser || message.isEscalationTrigger) return null;
  final asked = question != null && question.isUser ? question.text : '';
  if (serviceInQuestion(asked) case final service?) return ServicePlace(service);
  if (centreNamedIn(asked, nearby, village: village) case final centre?) return NamedPlace(centre);
  if (asksForNearbyCentre(asked)) return const NearestPlace(DirectionsNeed.doctor);
  if (needForReply('$asked\n${message.text}\n${message.textHi}') case final need?) return NearestPlace(need);
  return null;
}

/// The backend's own list of hospitals, one "Phone:" line each. Over our card with the same centres the two lists
/// did not agree (other names, no distances), so the bubble then says [placeListLine] and the card gives the answer.
/// Counted in each language's text by itself: they are often the same text. Also its "I could not find a hospital"
/// (23 Dec test: "PHC Chhainsa kab khulta hai" got "मुझे Faridabad के लिए कोई अस्पताल नहीं मिला" over our card
/// showing PHC Chhainsa open now): under our card, that line is never right.
bool isPlaceList(ChatMessage message) =>
    _phoneLine.allMatches(message.text).length >= 2 ||
    _phoneLine.allMatches(message.textHi).length >= 2 ||
    _foundNone.hasMatch(message.text) ||
    _foundNone.hasMatch(message.textHi);

final _phoneLine = RegExp(r'^\s*(phone|फ़ोन|फोन|फ़ोन नंबर)\s*:', multiLine: true, caseSensitive: false);

/// The backend's chat found no hospital ("मुझे Faridabad के लिए कोई अस्पताल नहीं मिला", "सही अस्पताल नहीं मिला",
/// "I could not find a hospital for ...", "... the right hospital for ...").
final _foundNone = RegExp(r'(कोई|सही) अस्पताल नहीं मिला|could not find (a|the right) hospital', caseSensitive: false);

/// Said in the bubble instead of the backend's list.
/// The title of the card for a centre the patient named.
String namedCentreTitle({required bool hi}) => hi ? 'आपका पूछा हुआ केंद्र' : 'The centre you asked about';

/// The card is about one centre the patient named when [named]: the line says that one.
String placeListLine(String lang, {bool named = false}) => named
    ? (lang == 'hi' ? 'आपने जिस केंद्र के बारे में पूछा, वह नीचे है।' : 'The centre you asked about is below.')
    : (lang == 'hi' ? 'आपके पास के सरकारी केंद्र नीचे दिए हैं।' : 'The government centres near you are below.');

/// A centre near the village that the patient named in [question], when they ask about it (where, how to get there,
/// how far, its number): "BK Civil kaise jaun?", "सीएचसी कुराली कितनी दूर है?", "CHC Kurali ka number". Matched by
/// the words of its name that are not the kind of place ("Kurali", "BK"); the best match, nearer first. A centre
/// called after the patient's own village ("PHC Mohna", from Mohna) only when the question also says the kind of
/// place, and any other centre named wins: "Mohna se BK Civil kaise jaun?" is about BK Civil.
CentreTrip? centreNamedIn(String question, List<CentreTrip> centres, {DirectionsVillage? village}) {
  if (question.trim().isEmpty || !(asksAboutAPlace(question) || _numberAsk.hasMatch(question))) return null;
  final words = _words(question).toSet();
  final villageWords = {if (village != null) ..._words(village.name), if (village != null) ..._words(village.nameHi)};
  final saysKind = _kindWord.hasMatch(question);
  CentreTrip? best;
  var bestScore = 0.0;
  for (final centre in centres) {
    for (final name in [centre.name, centre.nameHi]) {
      final own = _ownWordsOrNumber(name);
      if (own.isEmpty || !words.containsAll(own)) continue;
      // Called after the village: the village's name is in many questions ("Mohna se ..."), so any other match wins.
      final village = villageWords.containsAll(own);
      if (village && !saysKind) continue;
      final score = own.length - (village ? 0.5 : 0.0);
      if (score > bestScore) {
        best = centre;
        bestScore = score;
      }
    }
  }
  if (best != null) return best;
  // "civil hospital": BK Civil, when it is the only civil hospital near the village (its own word "BK" left out).
  if (_civil.hasMatch(question)) {
    final civil = [
      for (final centre in centres)
        if (_civil.hasMatch(centre.name)) centre,
    ];
    if (civil.length == 1) return civil.single;
  }
  return null;
}

final _civil = RegExp(r'\bcivil\b|सिविल', caseSensitive: false);

final _numberAsk = RegExp(r'number|नंबर|नम्बर|phone|फ़ोन|फोन|contact|सम्पर्क|संपर्क', caseSensitive: false);

final _kindWord = RegExp(
  r'\b(?:phc|chc|sdh|dh|shc|hwc|uphc|fru)\b|hospital|aspatal|civil|dispensary|sub.?cent(?:re|er)|'
  r'अस्पताल|हॉस्पिटल|केंद्र|केन्द्र|सिविल|डिस्पेंसरी',
  caseSensitive: false,
);

/// The words of a name that say what kind of place it is, not which one.
const _kindWords = {
  'hospital',
  'hospitals',
  'civil',
  'general',
  'government',
  'govt',
  'chc',
  'phc',
  'uphc',
  'sdh',
  'dh',
  'shc',
  'hwc',
  'fru',
  'community',
  'primary',
  'health',
  'healthcare',
  'centre',
  'center',
  'sub',
  'subcentre',
  'divisional',
  'district',
  'sector',
  'aspatal',
  'clinic',
  'dispensary',
  'urban',
  'rural',
  'wellness',
  'the',
  'of',
  'and',
  'अस्पताल',
  'हॉस्पिटल',
  'सरकारी',
  'प्राथमिक',
  'सामुदायिक',
  'स्वास्थ्य',
  'केंद्र',
  'केन्द्र',
  'उप',
  'मंडल',
  'उपमंडल',
  'ज़िला',
  'जिला',
  'नागरिक',
  'सिविल',
  'का',
  'की',
  'के',
  'में',
  'से',
};

/// A name with no word of its own ("FRU-2 Sector 3"): its kind and number ("fru", "2"), as people say it ("FRU 2").
Set<String> _ownWordsOrNumber(String name) {
  final own = _ownWords(name);
  if (own.isNotEmpty) return own;
  final numbered = RegExp(r'^([a-z]{2,})\s*-?\s*(\d+)\b').firstMatch(name.toLowerCase());
  return numbered == null ? const {} : {numbered.group(1)!, numbered.group(2)!};
}

/// A name's own words ("BK", "Kurali"), at least two letters, not numbers.
Set<String> _ownWords(String name) => {
  for (final word in _words(name))
    if (word.length >= 2 && !_kindWords.contains(word) && !RegExp(r'^\d+$').hasMatch(word)) word,
};

/// Lower-case words without dots and brackets; single letters run together ("B.K." and "B K" are "bk").
List<String> _words(String text) {
  final out = <String>[];
  var letters = '';
  for (final word in text.toLowerCase().split(RegExp(r"[\s.,'’()/\-?!:;।|]+"))) {
    if (word.isEmpty) continue;
    if (RegExp(r'^[a-z]$').hasMatch(word)) {
      letters += word;
      continue;
    }
    if (letters.isNotEmpty) {
      out.add(letters);
      letters = '';
    }
    out.add(word);
  }
  if (letters.isNotEmpty) out.add(letters);
  return out;
}

/// What the voice says about the card, after or instead of the reply ([SpokenPlace.replace]: the bubble shows
/// [placeListLine] instead of the backend's list, so the list is not read either).
typedef SpokenPlace = ({String text, bool replace});

/// For the voice: what to say about the card under [message] ([question] is the message before it), or null when
/// it has none. The nearest centre's name and distance, as the card shows them, with the buttons under it; before
/// the village is known, to tell it. An emergency reply gets the nearest hospital, as the emergency card does.
final spokenPlaceProvider = Provider<Future<SpokenPlace?> Function(ChatMessage message, ChatMessage? question)>(
  (ref) =>
      (message, question) => _spokenPlace(ref, message, question),
);

/// How long the voice waits for the nearest centre before it says the reply without it.
const spokenPlaceWait = Duration(seconds: 8);

Future<SpokenPlace?> _spokenPlace(Ref ref, ChatMessage message, ChatMessage? question) async {
  if (message.isUser || !_mayHavePlace(message, question)) return null;
  final lang = ref.read(languageProvider);
  final hi = lang == 'hi';
  final directions = ref.read(directionsControllerProvider);
  final place = message.isEscalationTrigger
      ? const NearestPlace(DirectionsNeed.emergency)
      : placeReplyFor(message, question, nearby: directions.nearby, village: directions.village);
  if (place == null) return null;
  final replace = !message.isEscalationTrigger && isPlaceList(message);
  final text = DirectionsTexts.of(lang);

  String? said;
  if (directions.village == null) {
    // The card says why the village is not known, with its button: the voice says the same. Still finding it: the
    // reply as it is.
    if (directions.location != LocationStatus.finding) said = LocationTexts(hi: hi).spoken(directions.location);
  } else {
    final (centre, title) = switch (place) {
      ServicePlace(:final serviceId) => (
        directions.nearby.where((centre) => centre.offers(serviceId)).firstOrNull,
        switch (directions.catalogue.byId(serviceId)) {
          final service? =>
            hi ? '${service.label(hi: true)} के लिए सबसे पास' : 'Nearest for ${service.label(hi: false)}',
          null => null,
        },
      ),
      NamedPlace(:final centre) => (centre, namedCentreTitle(hi: hi)),
      NearestPlace(:final need) => (await _nearest(ref, need), text.nearestTitles[need]),
    };
    if (centre != null) {
      final kind = CareKind.of(level: centre.level, government: centre.government, name: centre.name);
      final about = placeSpeech(
        name: centre.label(hi: hi),
        kind: kind,
        hi: hi,
        distance: centre.distance(hi: hi),
        text: text,
      );
      final buttons = hi ? 'नीचे कॉल करने और रास्ता देखने के बटन हैं।' : 'The Call and Show way buttons are below.';
      said = [if (title != null) '$title:', about, buttons].join(' ');
    }
  }
  if (said == null) return replace ? (text: placeListLine(lang), replace: true) : null;
  return (text: said, replace: replace);
}

/// Whether [message] can have a card at all, from its words only: most replies have none, and the voice then does not
/// wait for the directions.
bool _mayHavePlace(ChatMessage message, ChatMessage? question) {
  if (message.isEscalationTrigger) return true;
  final asked = question != null && question.isUser ? question.text : '';
  return serviceInQuestion(asked) != null ||
      asksAboutAPlace(asked) ||
      asksForNearbyCentre(asked) ||
      _numberAsk.hasMatch(asked) ||
      needForReply('$asked\n${message.text}\n${message.textHi}') != null;
}

/// The nearest centre for [need], the same answer the card shows (asked once for both), or null.
Future<CentreTrip?> _nearest(Ref ref, DirectionsNeed need) async {
  try {
    final answer = await ref.read(directionsControllerProvider.notifier).answer(need: need).timeout(spokenPlaceWait);
    return answer.centre;
  } catch (_) {
    return null;
  }
}
