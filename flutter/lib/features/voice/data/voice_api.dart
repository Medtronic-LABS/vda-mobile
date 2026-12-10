import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';

/// A finished voice recording.
typedef RecordedAudio = ({Uint8List bytes, String mimeType});

/// The two voice calls (PWA `api.ts`: transcribeVoice 655-692, synthesizeVoice 694-720).
class VoiceApi {
  VoiceApi(this._client);

  final ApiClient _client;

  /// The language codes the voice service expects (api.ts:722-730). Anything else is spoken as English.
  static String languageCode(String lang) => switch (lang) {
    'hi' => 'hi-IN',
    'ta' => 'ta-IN',
    'kn' => 'kn-IN',
    _ => 'en-IN',
  };

  /// The voice for each language (api.ts:702).
  static String voiceId(String lang) => switch (lang) {
    'hi' => 'priya',
    'kn' => 'neha',
    _ => 'ishita',
  };

  /// Sends a recording to `POST /voice/stt` and returns the words heard (not trimmed).
  ///
  /// Like the PWA: one multipart part `audio` named `vda-recording` with the extension for its type, then
  /// `language_code` and `duration_ms`; only the login header; 45 s (ApiClient.timeoutFor). The PWA sends the
  /// duration with decimals; whole milliseconds are sent here, which the server rounds to anyway.
  Future<String> transcribe(RecordedAudio audio, String lang, {int? durationMs}) async {
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final mimeType = audio.mimeType.split(';').first.toLowerCase();
    final extension = switch (mimeType) {
      'audio/mp4' || 'audio/x-m4a' => '.m4a',
      'audio/mpeg' => '.mp3',
      'audio/ogg' => '.ogg',
      'audio/wav' || 'audio/x-wav' => '.wav',
      _ => '.webm',
    };
    final form = FormData.fromMap({
      'audio': MultipartFile.fromBytes(
        audio.bytes,
        filename: 'vda-recording$extension',
        contentType: DioMediaType.parse(mimeType),
      ),
      'language_code': languageCode(lang),
      'duration_ms': ?durationMs?.toString(),
    });
    // The multipart boundary sets the content type.
    final headers = _client.jsonHeaders()..remove('Content-Type');
    final response = await _client.send('POST', '${_client.baseUrl}/api/v1/voice/stt', headers: headers, body: form);
    if (!response.ok) throw AppException('Voice STT error ${response.status}');
    final result = response.data;
    final transcript = result is Map ? result['transcript'] : null;
    if (transcript is! String) throw AppException('Voice transcription returned no text.');
    return transcript;
  }

  /// Asks `POST /voice/tts` to speak [text] and returns the audio (MP3 or WAV, as the server chooses).
  /// 150 s (ApiClient.timeoutFor). The PWA asks for a slightly slow pace, 0.9.
  Future<Uint8List> synthesize(String text, String lang) async {
    if (!_client.isConfigured) throw AppException('API_BASE_URL_NOT_CONFIGURED');
    final response = await _client.send(
      'POST',
      '${_client.baseUrl}/api/v1/voice/tts',
      headers: _client.jsonHeaders(),
      body: {'text': text, 'language_code': languageCode(lang), 'voice_id': voiceId(lang), 'pace': 0.9},
      responseType: ResponseType.bytes,
    );
    if (!response.ok) throw AppException('Voice TTS error ${response.status}');
    final data = response.data;
    if (data is Uint8List) return data;
    if (data is List<int>) return Uint8List.fromList(data);
    throw AppException('Voice TTS returned no audio.');
  }
}
