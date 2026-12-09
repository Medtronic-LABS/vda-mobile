import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  group('reading an answer (PWA api.ts:511-617)', () {
    test('uses the summary, keeps sections, drops empty ones, and keeps a known source label', () {
      final result = ChatApi.mapTurnResponse(
        {
          'turn_number': 3,
          'selected_agent': 'scheme-agent',
          'response_type': 'answer',
          'content': {
            'summary': 'Eat less salt.',
            'en': 'Eat less salt.',
            'hi': 'नमक कम खाएं।',
            'provenance': 'KNOWLEDGE',
            'sections': [
              {
                'title': ' Tips ',
                'body': 'See https://example.org',
                'bullets': [' Walk daily ', ''],
              },
              {'title': '   '},
            ],
          },
        },
        'session-1',
        'hi',
      );

      expect(result.message.id, 'turn-msg-session-1-3');
      expect(result.message.agent, 'scheme-agent');
      expect(result.message.text, 'Eat less salt.');
      expect(result.message.textHi, 'नमक कम खाएं।');
      expect(result.message.provenance, 'KNOWLEDGE');
      expect(result.message.sections, hasLength(1));
      expect(result.message.sections.single.title, 'Tips');
      expect(result.message.sections.single.bullets, ['Walk daily']);
      expect(result.escalationDetected, isFalse);
    });

    test('adds the Hindi note when there is no Hindi text, and the English note when English is Hindi', () {
      final noHindi = ChatApi.mapTurnResponse(
        {
          'content': {'summary': 'Only English'},
        },
        's',
        'hi',
      );
      expect(noHindi.message.textHi, 'हिंदी अनुवाद उपलब्ध नहीं है। मूल उत्तर:\nOnly English');

      final hindiAsEnglish = ChatApi.mapTurnResponse(
        {
          'content': {'summary': 'केवल हिंदी'},
        },
        's',
        'en',
      );
      expect(hindiAsEnglish.message.text, 'English translation unavailable. Original answer:\nकेवल हिंदी');
    });

    test('an emergency needs all three fields, exactly as the PWA checks', () {
      Map<String, Object?> turn(String safety) => {
        'response_type': 'escalation',
        'safety_status': safety,
        'intent': 'safety-escalation',
        'content': {'summary': 'Go to hospital'},
      };
      expect(ChatApi.mapTurnResponse(turn('ESCALATED_BY_RULE'), 's', 'en').escalationDetected, isTrue);
      expect(ChatApi.mapTurnResponse(turn('SAFE'), 's', 'en').message.isEscalationTrigger, isFalse);
    });

    test('reads emergency hospitals: locality fallback, capability flags, nameless ones dropped', () {
      final result = ChatApi.mapTurnResponse(
        {
          'content': {
            'summary': 'Help',
            'facility_results': [
              {'name': 'CHC Ballabgarh', 'locality': 'Ballabgarh', 'emergencyAvailable': true, 'distanceKm': 2},
              {'name': 'District Hospital', 'emergencyCapability': 'SOURCE_REPORTED_CAPABLE'},
              {'name': ''},
            ],
          },
        },
        's',
        'en',
      );
      expect(result.nearbyFacilities, hasLength(2));
      expect(result.nearbyFacilities.first.city, 'Ballabgarh');
      expect(result.nearbyFacilities.first.emergencyCapabilityVerified, isTrue);
      expect(result.nearbyFacilities.first.distanceKm, 2.0);
      expect(result.nearbyFacilities.last.emergencyCapabilityVerified, isTrue);
    });

    test('ignores an unknown source label', () {
      final result = ChatApi.mapTurnResponse(
        {
          'content': {'summary': 'x', 'provenance': 'SOMETHING_ELSE'},
        },
        's',
        'en',
      );
      expect(result.message.provenance, isNull);
    });
  });

  group('requests (PWA api.ts:407-505)', () {
    late FakeHttpAdapter adapter;
    late ChatApi api;

    setUp(() {
      adapter = FakeHttpAdapter((request) {
        if (request.path.endsWith('/sessions')) return jsonReply(201, {'session_id': 'session-9'});
        return jsonReply(200, {
          'turn_number': 1,
          'response_type': 'answer',
          'content': {'summary': 'ok'},
        });
      });
      api = ChatApi(ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter));
    });

    test('a session is created with the PWA body and a mobile-session key', () async {
      expect(await api.createPatientSession('hi'), 'session-9');
      final request = adapter.requests.single;
      expect(request.data, {'speaker': 'self', 'locale_hint': 'hi', 'device_class': 'android-pilot'});
      expect(request.headers['Idempotency-Key'], startsWith('mobile-session-'));
    });

    test('a question sends the PWA body, a turn- key and a W3C traceparent header', () async {
      await api.processQuery('BP kitna?', lang: 'hi', sessionId: 's1');
      final request = adapter.requests.single;
      expect(request.path, 'http://test/api/v1/sessions/s1/turns');
      expect(request.data, {'input_text': 'BP kitna?', 'speaker': 'self', 'language': 'hi'});
      expect(request.headers['Idempotency-Key'], startsWith('turn-'));
      expect(request.headers['traceparent'], matches(RegExp(r'^00-[0-9a-f]{32}-[0-9a-f]{16}-01$')));
    });

    test('a retry key is sent unchanged', () async {
      await api.processQuery('x', lang: 'en', sessionId: 's1', idempotencyKey: 'turn-same');
      expect(adapter.requests.single.headers['Idempotency-Key'], 'turn-same');
    });
  });
}
