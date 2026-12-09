import 'dart:math';

final Random _random = Random.secure();

String _hex(int byteCount) {
  final out = StringBuffer();
  for (var i = 0; i < byteCount; i++) {
    out.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// A W3C trace context header (`traceparent`) for one request: `00-<trace id>-<span id>-01`.
///
/// The backend's OpenTelemetry joins it, so one trace ID follows a request from the phone
/// through the API to the database (observability story, AC1).
///
/// NOT sent by the PWA: an approved addition, listed in parity/expected_differences.md.
/// It carries random IDs only, never patient data.
String newTraceparent() {
  var traceId = _hex(16);
  while (traceId == '0' * 32) {
    traceId = _hex(16);
  }
  var spanId = _hex(8);
  while (spanId == '0' * 16) {
    spanId = _hex(8);
  }
  return '00-$traceId-$spanId-01';
}
