import 'package:sehat_saathi/features/directions/domain/directions_models.dart';

/// Which directions a Sehat Saathi reply should carry, from its words: a reply that sends the patient to the
/// "nearest hospital" gets the way to the nearest hospital, one that sends them to the "nearest doctor" gets the
/// nearest centre with a doctor, and one that sends them to the "nearest (health) centre" gets the nearest centre.
/// Other replies get none. Dr. Garima's answers (Q16, Q52, Q53, Q54) send patients to the nearest health centre.
///
/// Interim rule: the backend does not yet say this itself. When it sends a field for it, that field replaces
/// this guess. Emergencies are not handled here: the emergency card has its own directions.
DirectionsNeed? needForReply(String text) {
  if (_nearestHospital.hasMatch(text)) return DirectionsNeed.hospital;
  if (_nearestDoctor.hasMatch(text)) return DirectionsNeed.doctor;
  if (_nearestCentre.hasMatch(text)) return DirectionsNeed.routine;
  return null;
}

/// The patient asks for a government place near them, in everyday words: "paas ka sarkari aspatal kahan hai", "mere
/// paas koi hospital hai kya", "पास का सरकारी अस्पताल कहाँ है". Villagers call any government centre "sarkari aspatal",
/// so the answer is the nearest centre with a doctor: the "Nearest to you" of the Hospitals tab, where the referral
/// chain starts. (The chat's button "नजदीकी सरकारी अस्पताल" still gets the nearest hospital: [needForReply].)
///
/// Also a place with what the patient wants to know about it (23 Dec 2026 test: "hospitals near by home?" and "open
/// and close time of my near by hospital" got no card): near ("near me", "nazdeek", "नज़दीकी"), where, which, its
/// times ("timing", "kab khulta", "कितने बजे"), how far, the way, its number, the ones in my area; or only the
/// place ("hospital?"). Not a hospital the patient was at ("kal hospital gaya tha"), nor its report or bill.
/// Or where to go for treatment: "where should I go for treatment", "ilaaj ke liye kahan jaun", "इलाज के लिए कहाँ
/// जाऊँ" ("diabetes ka ilaaj kya hai" is for the chat).
bool asksForNearbyCentre(String question) {
  if (_nearbyCentreAsked.hasMatch(question)) return true;
  // "Nearest hospital" in the words of the chat's own button gets the nearest hospital ([needForReply]).
  if (_notAPlaceAsk.hasMatch(question) || needForReply(question) != null) return false;
  if (_treatmentWord.hasMatch(question) && _whereToGo.hasMatch(question)) return true;
  if (!_placeWord.hasMatch(question)) return false;
  return _onlyThePlace.hasMatch(question) || _aboutThePlace.hasMatch(question);
}

final _treatmentWord = RegExp(r'treatment|\bila+j\b|इलाज|check\s*-?\s*up|चेकअप', caseSensitive: false);
final _whereToGo = RegExp(
  r'where|\bkaha+n?\b|\bkidhar\b|कहाँ|कहां|किधर|go\s+(?:to|for)|\bjaa?u?n?\b|\bjaa?na\b|जाऊँ|जाऊं|जाना|जाएँ|जाएं',
  caseSensitive: false,
);

/// A centre in the patient's words. Not "doctor": "my doctor said ..." is not about a place (a doctor is a service:
/// [serviceInQuestion]).
final _placeWord = RegExp(
  r'hospital|hospitl|hosptal|aspatal|aspataal|asptal|haspatal|clinic|dispensary|dawakhana|davakhana|\bphc\b|'
  r'\bchc\b|health\s*(?:centre|center|kendra)|\bopd\b|अस्पताल|हॉस्पिटल|हस्पताल|क्लिनिक|दवाखाना|डिस्पेंसरी|'
  r'स्वास्थ्य\s+(?:केंद्र|केन्द्र)|ओपीडी',
  caseSensitive: false,
);

/// What the patient wants to know about the place: near, where, which, when it is open, how far, the way, its
/// number, the ones around.
final _aboutThePlace = RegExp(
  r'near|closest|close\s+by|around\s+me|\bpaas\b|\bna[jz]d(?:i|ee|ii)ki?\b|\bna[jz]d(?:i|ee|ii)k\b|पास|नज़दीक|नजदीक|'
  r'निकट|where|\bkaha+n?\b|\bkidhar\b|कहाँ|कहां|किधर|which\s+(?:\w+\s+)?(?:hospital|clinic|cent|aspatal|phc|chc)|'
  r'\bk(?:a|o)u?n\s*sa\b|कौन\s*सा|कौनसा|'
  r'\btime|timing|\bopen|\bclos(?:e|es|ed|ing)\b|\bkhul|\bband\b|\bbaje\b|\bsamay\b|sunday|\bravivar\b|holiday|'
  r'\bchutti\b|समय|टाइम|खुल|बंद|बजे|रविवार|छुट्टी|how\s+far|distance|\bdoo?r\b|\bkm\b|kilomet|दूर|दूरी|किलोमीटर|\bway\b|route|'
  r'\bra+sta\b|\breach\b|go\s+to|\bjaa?u?n?\b|\bjaa?na\b|pahunch|पहुँच|पहुंच|रास्ता|जाऊँ|जाऊं|जाना|जाएँ|जाएं|'
  r'number|phone|contact|नंबर|नम्बर|फ़ोन|फोन|संपर्क|\blist\b|\barea\b|\bilaa?ke?\b|इलाके|इलाका|सूची',
  caseSensitive: false,
);

/// The question is the place and nothing else: "hospital?", "nearest govt hospital", "सरकारी अस्पताल".
final _onlyThePlace = RegExp(
  r'^[\s?.!,।]*(?:(?:nearest|nearby|near\s+by|sarkari|sarkaari|govt|government|सरकारी|नज़दीकी|नजदीकी)\s+){0,2}'
  r'(?:hospitals?|aspatal|aspataal|clinic|phc|chc|अस्पताल|हॉस्पिटल)[\s?.!,।]*$',
  caseSensitive: false,
);

/// A question for the chat, not for a card: a hospital the patient was at, or its papers; private hospitals (the
/// card shows government centres only); a scheme or the Ayushman card (the chat's scheme answer lists its hospitals);
/// an appointment or token. What to answer there, and where to send the patient, is the chat's (ASHA guidelines);
/// when its reply sends them to the nearest doctor or centre, the card comes from the reply ([needForReply]).
final _notAPlaceAsk = RegExp(
  r'\b(?:gaya|gayi|gaye|went|was|admitted|discharged)\b|गया\s+था|गई\s+थी|गए\s+थे|भर्ती\s+था|report|result|'
  r'रिपोर्ट|रिजल्ट|रिज़ल्ट|\bbill\b|बिल(?=[\s?.!,।]|$)|private|प्राइवेट|निजी|\bniji\b|a+yushman|आयुष्मान|'
  r'pm-?jay|golden\s+card|गोल्डन\s+कार्ड|\byojana\b|योजना|scheme|appointment|अपॉइंटमेंट|अपॉइन्टमेंट|\btoken\b|टोकन',
  caseSensitive: false,
);

final _nearbyCentreAsked = RegExp(
  r'पास(?:\s+(?:का|के|की|वाला|वाले|में))?\s+(?:कोई\s+)?(?:बड़े\s+|बड़ा\s+|सरकारी\s+)?(?:अस्पताल|हॉस्पिटल)|'
  r'सरकारी\s+(?:अस्पताल|हॉस्पिटल)\s+(?:\S+\s+){0,2}?(?:कहाँ|कहां|किधर)|'
  r'\b(?:paas|pass|pas)\s+(?:(?:ka|ke|ki|wala|wale|vala|vale|mein|me|mai|koi)\s+){0,2}'
  r'(?:(?:sarkari|sarkaari|bada|bade|govt|government)\s+)?(?:aspatal|aspataal|asptal|haspatal|hospital)\b|'
  r'\b(?:sarkari|sarkaari|govt|government)\s+(?:aspatal|aspataal|asptal|haspatal|hospital)\s+(?:\S+\s+){0,2}?'
  r'(?:kaha+n?|kidhar)\b',
  caseSensitive: false,
);

/// The patient asked where to go or how to get there, in their own words ("BK Civil kaise jaun?", "सीकरी वाले
/// अस्पताल का नंबर"): the directions agent may answer it under Sehat Saathi's reply. The agent decides; a question
/// that is not about a place gets nothing.
bool asksAboutAPlace(String question) => _placeQuestion.hasMatch(question);

/// The service the patient asks where to get, in their own words, for "find a service" under the chat reply (17 Dec
/// meeting, Dr. Garima: "if they ask where that service is, we show them the facility"): "एक्स-रे कहाँ होगा?",
/// "aankh ka doctor kab milega", "गर्भावस्था की जाँच कहाँ होगी". An id of the service list (services.json, from Dr.
/// Garima's list of 23 Dec 2026), or null.
///
/// Only when the patient asks where, or to get it done ("मेरा BP 150 है" is a question for the chat, not a map).
/// Emergencies are not handled here: the emergency card comes first, with 108.
String? serviceInQuestion(String question) {
  final text = question.toLowerCase();
  // About a report, a medicine or how often to check ("my blood test report", "BP ki dawai kis time"): for the chat.
  if (_notAPlaceAsk.hasMatch(text) || _medicineWord.hasMatch(text) || _howOften.hasMatch(text)) return null;
  for (final (id, pattern) in _serviceWords) {
    if (!pattern.hasMatch(text)) continue;
    return _wantsIt.hasMatch(text) ? id : null;
  }
  return null;
}

/// The most specific first: "ऑपरेशन से डिलीवरी" is a C-section, not surgery; "गर्भ में बच्चे का अल्ट्रासाउंड" an
/// ultrasound; a doctor is the last.
final _serviceWords = <(String, RegExp)>[
  (
    'csection',
    RegExp(
      r'सिजेरियन|सीजेरियन|ऑपरेशन\s+से\s+(?:डिलीवरी|बच्चा)|\bc[\s-]?section|ca?esarean|\bsi[sz]erian|'
      r'operation\s+se\s+(?:delivery|bachcha)',
      caseSensitive: false,
    ),
  ),
  ('delivery', RegExp(r'डिलीवरी|\bdelivery|प्रसव|\bprasav|जचगी|\bjachgi', caseSensitive: false)),
  ('ultrasound', RegExp(r'अल्ट्रासाउंड|\bultra\s?sound|सोनोग्राफी|sonograph|\busg\b', caseSensitive: false)),
  ('xray', RegExp(r'एक्स[\s-]?रे|\bx[\s-]?ray', caseSensitive: false)),
  ('mri', RegExp(r'\bmri\b|एमआरआई', caseSensitive: false)),
  ('ecg', RegExp(r'\becg\b|\bekg\b|ईसीजी|दिल\s+की\s+जा[ँं]च|heart\s+test', caseSensitive: false)),
  (
    'blood_bank',
    RegExp(r'खून\s+चढ़|ब्लड\s+बैंक|blood\s+(?:bank|transfusion|chadh)|\bkhoon\s+chadh', caseSensitive: false),
  ),
  (
    'pregnancy',
    RegExp(r'गर्भ|प्रेग्नें|प्रेगनें|\bpregnan|\banc\b|\bgarbh|पेट\s+से\s+(?:है|हूँ|हूं)', caseSensitive: false),
  ),
  (
    'women',
    RegExp(
      r'स्त्री\s+रोग|महिला\s+(?:रोग\s+)?(?:डॉक्टर|डाक्टर)|लेडी\s+डॉक्टर|गायनी|\blady\s+doctor|\bgyn|\bgaine?|'
      r'\bmahila\s+doctor|माहवारी|पीरियड|\bperiods?\b',
      caseSensitive: false,
    ),
  ),
  (
    'child',
    RegExp(
      r'बच्चों\s+के\s+(?:डॉक्टर|डाक्टर)|बच्चे\s+(?:का|के)\s+(?:डॉक्टर|डाक्टर)|शिशु\s+रोग|'
      r'\bba(?:ch|cch|chch|chh)on?\s+ke\s+(?:doctor|daktar)|\bba(?:ch|cch|chch|chh)e\s+(?:ka|ke)\s+(?:doctor|daktar)|'
      r'\bchild(?:ren)?\s*(?:doctor|specialist)|pa?ediatric',
      caseSensitive: false,
    ),
  ),
  ('eye', RegExp(r'आ[ँं]ख|\baa?nkh|\beyes?\b|चश्म|\bchashm|मोतियाबिंद|motiyabind|cataract', caseSensitive: false)),
  ('teeth', RegExp(r'दा[ँं]त|\bdaa?nt|\btooth|\bteeth|dental|dentist', caseSensitive: false)),
  (
    'ent',
    RegExp(
      r'कान[\s,-]+नाक|नाक[\s,-]+कान|कान\s+के\s+(?:डॉक्टर|डाक्टर)|\bent\b|\bear\s*,?\s*nose|\bkaa?n\s+ke\s+doctor|'
      r'\bnaa?k\s*,?\s*kaa?n',
      caseSensitive: false,
    ),
  ),
  ('skin', RegExp(r'त्वचा|चमड़ी|चर्म\s+रोग|\bskin\b|dermat|\bcharm\s+rog', caseSensitive: false)),
  ('bones', RegExp(r'हड्डी|\bhaddi|fracture|फ्रैक्चर|\bortho', caseSensitive: false)),
  ('mental', RegExp(r'मानसिक|मनोरोग|डिप्रेशन|\bmental|depress|psychiat', caseSensitive: false)),
  ('physio', RegExp(r'फ़िज़ियो|फिजियो|\bphysio', caseSensitive: false)),
  ('nutrition', RegExp(r'पोषण|\bnutrition|कुपोषण|malnutrition|डाइट|\bdiet\b', caseSensitive: false)),
  ('surgery', RegExp(r'सर्जरी|ऑपरेशन|\bsurgery|\bsurgeon|\boperation', caseSensitive: false)),
  (
    'tests',
    RegExp(
      r'खून\s+की\s+जा[ँं]च|पेशाब\s+की\s+जा[ँं]च|लैब|हीमोग्लोबिन|मलेरिया|टाइफाइड|टीबी|बलगम|थायराइड|डेंगू|'
      r'\bblood\s+test|\burine\s+test|\bcbc\b|\blab\b|h(?:a)?emoglobin|\bkhoon\s+ki\s+jaa?nch|malaria|typhoid|\btb\b|'
      r'thyroid|dengue|\bhiv\b',
      caseSensitive: false,
    ),
  ),
  (
    'bp_sugar',
    RegExp(r'\bbp\b|बीपी|ब्लड\s+प्रेशर|blood\s+pressure|शुगर|\bsugar\b|diabet|डायबिटीज', caseSensitive: false),
  ),
  ('doctor', RegExp(r'डॉक्टर|डाक्टर|\bdoctor|\bdaktar', caseSensitive: false)),
];

/// Asks where, or to get it done: "कहाँ", "होगा", "कराना है", "जाँच", "kaha", "milega", "test", "near".
final _wantsIt = RegExp(
  r'कहाँ|कहां|किधर|\bkaha+n?\b|\bkidhar\b|where|\bnear|पास|नज़दीक|नजदीक|'
  r'होगा|होगी|होता|होती|मिलेगा|मिलेगी|मिलता|मिलती|लगेगा|लगेगी|लगता|कराना|करानी|करवाना|करवानी|कराने|करवाने|दिखाना|दिखाने|'
  r'\bhoga\b|\bhogi\b|\bhota\b|\bhoti\b|\bmilega\b|\bmilta\b|\blagega\b|\bkarana\b|\bkarani\b|\bkarwana\b|\bdikhana\b|'
  r'\bmilegi\b|\bmilti\b|\blagegi\b|\bkarwani\b|\bkarwane\b|\bkarane\b|\bdikhane\b|'
  r'जा[ँं]च|\bjaa?nch\b|\btest\b|\bcheck|centre|center|केंद्र|अस्पताल|hospital|\baspatal|'
  // Its times ("x ray ka time"): the card shows them.
  r'\btime|timing|\bsamay\b|समय|टाइम|\bbaje\b|बजे|\bopen|\bkhul|खुल',
  caseSensitive: false,
);

/// When or how often to check ("when should I check my sugar", "kitni baar BP check karun"): for the chat.
final _howOften = RegExp(
  r'when\s+should|how\s+often|kitni\s+baa?r|kab\s+(?:check|karu|karun|karna|karni|karwau|karwaun)|कितनी\s+बार|'
  r'कब\s+(?:चेक|जांच|जाँच|करूँ|करूं|करें|करना|करनी)',
  caseSensitive: false,
);

/// A medicine: "dawai", "दवा", "tablet". A question about a medicine is for the chat (what to answer and what to send
/// on is the chat's, from the ASHA guidelines), not for a card.
final _medicineWord = RegExp(
  r'\bda?wa(?:i|ai|ee)?\b|\bdavai\b|\bdava\b|medicine|tablet|\bgoli\b|\bdose\b|दवा|दवाई|दवाइयाँ|दवाइयां|गोली|'
  r'टैबलेट|खुराक',
  caseSensitive: false,
);

final _placeQuestion = RegExp(
  r'कहाँ|कहां|\bkaha+n?\b|where|कैसे\s+जा|kaise\s+ja|कितनी\s+दूर|kitni\s+d(?:u+|oo)r|how\s+far|रास्ता|rasta|route|'
  r'\btime|timing|\bkhul|\bbaje\b|समय|खुल|बजे|'
  r'अस्पताल|हॉस्पिटल|hospital|aspatal|स्वास्थ्य\s+केंद्र|health\s*(?:centre|center)|\b(?:phc|chc)\b',
  caseSensitive: false,
);

/// "Nearest hospital" in the words of the chat's own button ("नजदीकी सरकारी अस्पताल"), also typed in English letters
/// ("najdiki sarkari aspatal"), or in a reply that sends the patient to a hospital.
final _nearestHospital = RegExp(
  r'(?:nearest|nearby|near)\s+(?:large\s+|big\s+|government\s+|abdm\s+)?hospital|(?:नज़दीकी|नजदीकी|निकटतम|पास\s+के)\s+(?:बड़े\s+|सरकारी\s+)?अस्पताल|'
  r'\b(?:najdi*ki|nazdi*ki|najdee?ki|nazdee?ki|najdee?k|nazdee?k|najdi+k|nazdi+k)\s+(?:(?:sarkari|sarkaari|bada|bade|govt|government)\s+)?'
  r'(?:aspatal|aspataal|asptal|haspatal|hospital)\b',
  caseSensitive: false,
);
final _nearestDoctor = RegExp(
  r'(?:nearest|nearby)\s+doctor|(?:नज़दीकी|नजदीकी|निकटतम|पास\s+के)\s+(?:डॉक्टर|डाक्टर)',
  caseSensitive: false,
);
final _nearestCentre = RegExp(
  r'(?:nearest|nearby)\s+(?:government\s+)?(?:health\s*)?(?:centre|center)|'
  r'(?:नज़दीकी|नजदीकी|निकटतम|पास\s+के)\s+(?:सरकारी\s+)?(?:स्वास्थ्य\s+)?केंद्र',
  caseSensitive: false,
);

/// Finds the trip for a hospital card of the backend's list: by its PM-JAY id first, else by its name.
class TripIndex {
  TripIndex(List<CentreTrip> trips)
    : _byId = {
        for (final trip in trips) ...{if (trip.pmjayId != null) trip.pmjayId!: trip, trip.id: trip},
      },
      // Her spelling and the census one ("Sub-centre Nariyala", "Sub-centre Naryala"): the district list may use either.
      _byName = {
        for (final trip in trips) ...{
          for (final alias in trip.aliases) _nameKey(alias): trip,
          _nameKey(trip.name): trip,
        },
      };

  final Map<String, CentreTrip> _byId;
  final Map<String, CentreTrip> _byName;

  bool get isEmpty => _byId.isEmpty;

  CentreTrip? find({required String id, required String name}) => _byId[id] ?? _byName[_nameKey(name)];

  static String _nameKey(String name) => name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

/// Nearest first: by road distance (what the card shows), then travel time. Items without a trip keep their order,
/// at the end.
List<T> nearestFirst<T>(List<T> items, CentreTrip? Function(T item) tripOf) {
  final indexed = [for (final (index, item) in items.indexed) (index, item, tripOf(item))];
  indexed.sort((a, b) {
    final (ta, tb) = (a.$3, b.$3);
    if (ta == null || tb == null) return ta == null && tb == null ? a.$1 - b.$1 : (ta == null ? 1 : -1);
    final byKm = ta.roadKm.compareTo(tb.roadKm);
    if (byKm != 0) return byKm;
    final byTime = (ta.minutes ?? 0).compareTo(tb.minutes ?? 0);
    return byTime != 0 ? byTime : a.$1 - b.$1;
  });
  return [for (final entry in indexed) entry.$2];
}
