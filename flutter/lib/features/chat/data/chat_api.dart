import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:uuid/uuid.dart';

/// Chat calls, copied from the PWA (vda-mobile/src/services/api.ts):
/// create a session (407-429) and send a question (460-622), with the same answer rules.
class ChatApi {
  ChatApi(this._client, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final ApiClient _client;
  final Uuid _uuid;

  String _url(String path) => '${_client.baseUrl}$path';

  /// POST /api/v1/sessions. Returns the session id, or null if the backend is not configured.
  Future<String?> createPatientSession(String locale) async {
    if (!_client.isConfigured) return null;
    final response = await _client.send(
      'POST',
      _url('/api/v1/sessions'),
      headers: {..._client.jsonHeaders(), 'Idempotency-Key': 'mobile-session-${_uuid.v4()}'},
      body: {'speaker': 'self', 'locale_hint': locale, 'device_class': 'android-pilot'},
    );
    if (response.ok) {
      final data = response.data;
      return data is Map ? data['session_id'] as String? : null;
    }
    throw ApiClient.apiError(response, 'Session creation failed (${response.status})');
  }

  /// POST /api/v1/sessions/{id}/turns. One question, one complete answer (no streaming), 120 s limit.
  Future<TurnResult> processQuery(
    String query, {
    required String lang,
    String? sessionId,
    bool prescriptionContextRequired = false,
    String? idempotencyKey,
  }) async {
    if (!_client.isConfigured) throw AppException('VDA_BACKEND_UNAVAILABLE');
    var activeSession = sessionId;
    activeSession ??= await createPatientSession(lang);
    if (activeSession == null) throw AppException('VDA_SESSION_UNAVAILABLE');

    final response = await _client.send(
      'POST',
      _url('/api/v1/sessions/$activeSession/turns'),
      headers: {..._client.jsonHeaders(), 'Idempotency-Key': idempotencyKey ?? 'turn-${_uuid.v4()}'},
      body: {
        'input_text': query,
        'speaker': 'self',
        'language': lang,
        if (prescriptionContextRequired) 'prescription_context_required': true,
      },
    );
    if (!response.ok) throw ApiClient.apiError(response, 'Turn API error ${response.status}');
    return mapTurnResponse(response.data, activeSession, lang);
  }

  static final RegExp _devanagari = RegExp(r'[ऀ-ॿ]');

  /// Turns a backend answer into a chat bubble, exactly as the PWA does (api.ts:511-617).
  static TurnResult mapTurnResponse(Object? turnResult, String sessionId, String lang, {DateTime? now}) {
    final turn = turnResult is Map ? turnResult : const <String, Object?>{};
    final rawContent = turn['content'];
    // JavaScript `turnResult.content || {}`
    final Object content = (rawContent == null || rawContent == '' || rawContent == false) ? const {} : rawContent;
    final contentMap = content is Map ? content : const <String, Object?>{};

    final sections = <ChatSection>[];
    final rawSections = contentMap['sections'];
    if (rawSections is List) {
      for (final section in rawSections.whereType<Map>()) {
        final title = section['title'] is String ? (section['title'] as String).trim() : '';
        final body = section['body'] is String ? (section['body'] as String).trim() : '';
        final bullets = section['bullets'] is List
            ? (section['bullets'] as List).whereType<String>().map((b) => b.trim()).where((b) => b.isNotEmpty).toList()
            : const <String>[];
        if (title.isNotEmpty || body.isNotEmpty || bullets.isNotEmpty) {
          sections.add(
            ChatSection(title: title.isEmpty ? null : title, body: body.isEmpty ? null : body, bullets: bullets),
          );
        }
      }
    }

    String text(Object? value) => value is String ? value : '';
    final structuredSummary = text(contentMap['summary']).trim();
    final visualSummary = [
      structuredSummary,
      text(contentMap['patient_text']),
      text(contentMap['reason']),
      content is String ? content : '',
    ].firstWhere((candidate) => candidate.isNotEmpty, orElse: () => '');
    final englishCandidate = text(contentMap['en']).trim();
    final hindiCandidate = text(contentMap['hi']).trim();
    String localized(String candidate) =>
        rawSections is List &&
            sections.isNotEmpty &&
            structuredSummary.isNotEmpty &&
            candidate.startsWith(structuredSummary)
        ? structuredSummary
        : candidate;
    String or(String a, String b) => a.isNotEmpty ? a : b;

    final englishText = or(localized(englishCandidate), visualSummary);
    final textEn = _devanagari.hasMatch(englishText)
        ? 'English translation unavailable. Original answer:\n$englishText'
        : englishText;
    final hindiText = or(or(localized(hindiCandidate), visualSummary), englishCandidate);
    final textHi = hindiCandidate.isEmpty && hindiText.isNotEmpty && !_devanagari.hasMatch(hindiText)
        ? 'हिंदी अनुवाद उपलब्ध नहीं है। मूल उत्तर:\n$hindiText'
        : hindiText;

    final isEscalated =
        turn['response_type'] == 'escalation' &&
        turn['safety_status'] == 'ESCALATED_BY_RULE' &&
        turn['intent'] == 'safety-escalation';

    final facilities = <ClinicalReviewFacility>[];
    final rawFacilities = contentMap['facility_results'];
    if (rawFacilities is List) {
      for (final facility in rawFacilities.whereType<Map>()) {
        String? optional(String key) => facility[key] is String ? facility[key] as String : null;
        final name = optional('name') ?? '';
        if (name.isEmpty) continue;
        facilities.add(
          ClinicalReviewFacility(
            name: name,
            state: optional('state'),
            district: optional('district'),
            city: optional('city') ?? optional('locality'),
            address: optional('address'),
            contactNumber: optional('contactNumber'),
            hospitalType: optional('hospitalType'),
            schemes: facility['schemes'] is List
                ? (facility['schemes'] as List).whereType<String>().toList()
                : const [],
            emergencyCapabilityVerified:
                facility['emergencyCapabilityVerified'] == true ||
                facility['emergencyAvailable'] == true ||
                facility['emergencyCapability'] == 'SOURCE_REPORTED_CAPABLE',
            distanceKm: facility['distanceKm'] is num ? (facility['distanceKm'] as num).toDouble() : null,
            travelTimeMinutes: facility['travelTimeMinutes'] is num
                ? (facility['travelTimeMinutes'] as num).toDouble()
                : null,
          ),
        );
      }
    }

    final spoken = text(contentMap['spoken_summary']).trim();
    final time = now ?? DateTime.now();
    final turnNumber = turn['turn_number'];
    final agent = text(turn['selected_agent']);
    final provenance = text(contentMap['provenance']);

    final message = ChatMessage(
      // Turn numbers restart in each session, so the session keeps chat keys unique.
      id: 'turn-msg-$sessionId-${(turnNumber is num && turnNumber != 0) ? turnNumber : time.millisecondsSinceEpoch}',
      sender: 'vda',
      agent: agent.isEmpty ? 'router' : agent,
      text: or(textEn, textHi),
      textHi: textHi,
      spokenSummary: spoken.isEmpty ? null : spoken,
      spokenSummaryLang: spoken.isEmpty ? null : lang,
      timestamp: chatTimestamp(time),
      isEscalationTrigger: isEscalated,
      provenance:
          const ['FHIR_R4', 'PRESCRIPTION', 'REMINDER', 'KNOWLEDGE', 'PRESCRIPTION_AND_KNOWLEDGE'].contains(provenance)
          ? provenance
          : null,
      sections: sections,
      audioAvailable: true,
    );

    return TurnResult(
      message: message,
      escalationDetected: isEscalated,
      responseType: turn['response_type'] is String ? turn['response_type'] as String : null,
      nearbyFacilities: facilities,
    );
  }
}
