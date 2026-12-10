import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/voice/data/voice_api.dart';

import '../../../helpers/test_fakes.dart';

void main() {
  late FakeHttpAdapter adapter;
  late VoiceApi api;
  late ResponseBody Function(RequestOptions request) reply;
  final recording = (bytes: Uint8List.fromList(List.filled(600, 7)), mimeType: 'audio/mp4');
  List<(String, String)> fieldsOf(FormData form) => [for (final field in form.fields) (field.key, field.value)];

  setUp(() {
    reply = (request) => jsonReply(200, {'transcript': ' मेरी दवा कब लेनी है ', 'provider': 'sarvam'});
    adapter = FakeHttpAdapter((request) => reply(request));
    final client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter)..setAuthToken('token-1');
    api = VoiceApi(client);
  });

  test('language codes and voices are the PWA ones', () {
    expect(['hi', 'en', 'ta', 'kn'].map(VoiceApi.languageCode), ['hi-IN', 'en-IN', 'ta-IN', 'kn-IN']);
    expect(['hi', 'en', 'ta', 'kn'].map(VoiceApi.voiceId), ['priya', 'ishita', 'ishita', 'neha']);
  });

  test('transcribe: POST /voice/stt as a form with the recording, language and duration', () async {
    final transcript = await api.transcribe(recording, 'hi', durationMs: 2350);

    expect(transcript, ' मेरी दवा कब लेनी है '); // trimmed by the voice controller, as in the PWA
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, 'http://test/api/v1/voice/stt');
    expect(request.headers['Authorization'], 'Bearer token-1');
    expect(request.headers['Content-Type'], startsWith('multipart/form-data'));
    final form = request.data as FormData;
    expect(fieldsOf(form), [('language_code', 'hi-IN'), ('duration_ms', '2350')]);
    final file = form.files.single;
    expect(file.key, 'audio');
    expect(file.value.filename, 'vda-recording.m4a');
    expect(file.value.contentType.toString(), 'audio/mp4');
    expect(file.value.length, 600);
  });

  test('transcribe: the file name follows the recording type; no duration when unknown', () async {
    await api.transcribe((bytes: recording.bytes, mimeType: 'audio/webm;codecs=opus'), 'en');
    await api.transcribe((bytes: recording.bytes, mimeType: 'audio/ogg'), 'en');
    final forms = adapter.requests.map((request) => request.data as FormData).toList();
    expect(forms.map((form) => form.files.single.value.filename), ['vda-recording.webm', 'vda-recording.ogg']);
    expect(fieldsOf(forms.first), [('language_code', 'en-IN')]);
  });

  test('transcribe: a server error is "Voice STT error <status>"', () async {
    reply = (request) => jsonReply(502, {'error': 'upstream'});
    await expectLater(
      api.transcribe(recording, 'hi'),
      throwsA(isA<AppException>().having((error) => error.message, 'message', 'Voice STT error 502')),
    );
  });

  test('synthesize: POST /voice/tts with the text, language, voice and pace; returns the audio bytes', () async {
    reply = (request) => ResponseBody.fromBytes(
      [1, 2, 3, 4],
      200,
      headers: {
        Headers.contentTypeHeader: ['audio/mpeg'],
      },
    );
    final audio = await api.synthesize('Take it after food.', 'en');

    expect(audio, [1, 2, 3, 4]);
    final request = adapter.requests.single;
    expect(request.path, 'http://test/api/v1/voice/tts');
    expect(request.headers['Authorization'], 'Bearer token-1');
    expect(request.responseType, ResponseType.bytes);
    final body = request.data is String ? jsonDecode(request.data as String) : request.data;
    expect(body, {'text': 'Take it after food.', 'language_code': 'en-IN', 'voice_id': 'ishita', 'pace': 0.9});
  });

  test('synthesize: a server error is "Voice TTS error <status>"', () async {
    reply = (request) => jsonReply(503, {'error': 'busy'});
    await expectLater(
      api.synthesize('नमस्ते', 'hi'),
      throwsA(isA<AppException>().having((error) => error.message, 'message', 'Voice TTS error 503')),
    );
  });

  test('without a server address nothing is sent', () async {
    final offline = VoiceApi(ApiClient(''));
    await expectLater(offline.synthesize('x', 'hi'), throwsA(isA<AppException>()));
    await expectLater(offline.transcribe(recording, 'hi'), throwsA(isA<AppException>()));
  });
}
