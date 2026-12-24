// Errors shown to the patient. Messages are copied from the PWA so the app says the same things.

/// An error from the server or the network (PWA: `VdaApiError`, vda-mobile/src/services/api.ts:109-119).
class VdaApiError implements Exception {
  VdaApiError(this.message, this.status, {this.code, this.patientSafeMessage});

  final String message;

  /// HTTP status, or 0 when the request never got an answer (timeout, offline).
  final int status;
  final String? code;

  /// The backend sends `{en, hi}`; the PWA types it as a string (known issue #3). Kept as-is.
  final Object? patientSafeMessage;

  @override
  String toString() => message;
}

/// A plain error with a message (PWA: `throw new Error(message)`).
class AppException implements Exception {
  AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The text the PWA shows for a caught error: `err.message || fallback`.
/// Most screens use 'An error occurred. Please try again.'; the Profile tab uses 'Failed to update profile'.
String userMessageOf(Object error, {String fallback = 'An error occurred. Please try again.'}) {
  final message = switch (error) {
    VdaApiError e => e.message,
    AppException e => e.message,
    _ => '',
  };
  return message.isNotEmpty ? message : fallback;
}

/// KNOWN ISSUE #2 (copied on purpose for parity): sign-up, login, profile update and prescription upload read
/// `message` from the top level of the error body (api.ts:339-340, 364-365, 393-394, 794-797). The backend nests it
/// under `error`, so the patient usually sees "Login failed with status 401" or "Upload failed with status 400" in
/// English, and a wrong PIN looks like the lockout.
String? topLevelErrorMessage(Object? data) {
  if (data is! Map) return null;
  final message = data['message'];
  if (message is String && message.isNotEmpty) return message;
  if (message is List && message.isNotEmpty) return message.join(','); // like JavaScript's String(array)
  return null;
}
