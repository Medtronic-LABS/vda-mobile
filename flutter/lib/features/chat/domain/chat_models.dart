import 'dart:typed_data';

// Chat data shapes, matching the PWA (vda-mobile/src/types/index.ts ChatMessage, ClinicalReviewFacility).

/// One block of a structured answer: an optional title, body and bullet list (api.ts:514-534).
class ChatSection {
  const ChatSection({this.title, this.body, this.bullets = const []});

  final String? title;
  final String? body;
  final List<String> bullets;
}

/// A file shown inside the patient's own bubble (VdaTab.tsx:708-724). Filled by the prescription feature.
class ChatAttachment {
  const ChatAttachment({required this.name, required this.type, required this.isImage, this.previewBytes});

  final String name;

  /// e.g. "JPEG", "PDF"
  final String type;
  final bool isImage;

  /// The image itself, for the 48 px thumbnail (the PWA keeps an object URL). Null for a PDF.
  final Uint8List? previewBytes;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.textHi,
    required this.timestamp,
    this.agent = 'router',
    this.spokenSummary,
    this.spokenSummaryLang,
    this.isEscalationTrigger = false,
    this.provenance,
    this.sections = const [],
    this.audioAvailable = false,
    this.attachment,
  });

  final String id;

  /// 'user' or 'vda'
  final String sender;
  final String agent;
  final String text;
  final String textHi;
  final String? spokenSummary;
  final String? spokenSummaryLang;
  final String timestamp;
  final bool isEscalationTrigger;

  /// FHIR_R4 | PRESCRIPTION | REMINDER | KNOWLEDGE | PRESCRIPTION_AND_KNOWLEDGE
  final String? provenance;
  final List<ChatSection> sections;
  final bool audioAvailable;
  final ChatAttachment? attachment;

  bool get isUser => sender == 'user';

  /// PWA `getChatMessageText` (utils/vdaEngine.ts:12-20): Hindi text in the Hindi UI when there is one.
  String textFor(String lang) => lang == 'hi' && textHi.isNotEmpty ? textHi : text;
}

/// A hospital in the emergency card (api.ts:557-584).
class ClinicalReviewFacility {
  const ClinicalReviewFacility({
    required this.name,
    this.state,
    this.district,
    this.city,
    this.address,
    this.contactNumber,
    this.hospitalType,
    this.schemes = const [],
    this.emergencyCapabilityVerified = false,
    this.distanceKm,
    this.travelTimeMinutes,
  });

  final String name;
  final String? state;
  final String? district;
  final String? city;
  final String? address;
  final String? contactNumber;
  final String? hospitalType;
  final List<String> schemes;
  final bool emergencyCapabilityVerified;
  final double? distanceKm;
  final double? travelTimeMinutes;
}

/// What one question returns (PWA `VdaProcessResult`).
class TurnResult {
  const TurnResult({
    required this.message,
    required this.escalationDetected,
    this.responseType,
    this.nearbyFacilities = const [],
  });

  final ChatMessage message;
  final bool escalationDetected;
  final String? responseType;
  final List<ClinicalReviewFacility> nearbyFacilities;
}

/// Time label like the PWA's `toLocaleTimeString([], {hour: '2-digit', minute: '2-digit'})`
/// on an Indian-English phone, for example "02:05 pm".
String chatTimestamp(DateTime time) {
  final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  return '${hour12.toString().padLeft(2, '0')}:$minute ${time.hour < 12 ? 'am' : 'pm'}';
}
