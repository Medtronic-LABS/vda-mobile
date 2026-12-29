// The sign-in rules the app checks before sending, the same as the backend's (`rx/auth.py`: `normalise_phone`,
// `check_mpin`; `rx/profile.py`: `clean`, `abha`), and why the server refused a sign-in call.

/// Why a sign-in, sign-up, profile or MPIN call failed. Each has its own translated message (`auth_texts.dart`);
/// the server's English `detail` is never shown.
enum AuthFailure {
  /// No answer: offline or timed out.
  network,

  /// Sign-in: wrong mobile number or MPIN (one message for both, as the server says).
  wrongNumberOrMpin,

  /// Sign-in: locked for 15 minutes after 5 wrong MPINs (HTTP 423).
  locked,

  /// Too many tries or new accounts from this network (HTTP 429).
  tooManyTries,

  /// Sign-up: this number already has an account (HTTP 409).
  alreadyRegistered,

  /// Change MPIN: the current MPIN is wrong.
  currentMpinWrong,

  /// A field the server refused (HTTP 400, named by its `detail`).
  phone,
  name,
  mpinLength,
  mpinWeak,
  age,
  gender,
  district,
  state,
  language,
  abha,

  /// Any other refused request (HTTP 400 or 422).
  invalid,

  /// The saved sign-in is no longer accepted (HTTP 401 outside sign-in): sign in again.
  signInAgain,

  /// The server could not answer (not found, server error, an answer the app cannot read).
  unavailable,
}

/// Thrown by the sign-in calls.
class AuthException implements Exception {
  const AuthException(this.failure, {this.status = 0});

  final AuthFailure failure;

  /// The HTTP status, or 0 when there was no answer or the app refused before sending.
  final int status;

  @override
  String toString() => 'AuthException(${failure.name}, $status)';
}

/// The backend's `detail` texts for a refused field (`rx/auth.py`, `rx/profile.py`, `rx/router.py`).
const _fieldDetails = <String, AuthFailure>{
  'Enter a 10-digit mobile number': AuthFailure.phone,
  'Enter your name': AuthFailure.name,
  'The MPIN must be 4 or 6 digits': AuthFailure.mpinLength,
  'Choose an MPIN that is harder to guess': AuthFailure.mpinWeak,
  'Enter your age (1 to 120)': AuthFailure.age,
  'Choose male, female or other': AuthFailure.gender,
  'Choose your district': AuthFailure.district,
  'Choose your state': AuthFailure.state,
  'Choose a language': AuthFailure.language,
  'The ABHA number has 14 digits': AuthFailure.abha,
  'The current MPIN is wrong': AuthFailure.currentMpinWrong,
};

/// The failure for a refused sign-in call. [signIn] is true for `POST /rx/patient/login` and `/signup`, where 401
/// means a wrong number or MPIN, not an expired sign-in.
AuthFailure authFailureFor(int status, Object? body, {bool signIn = false}) {
  final detail = body is Map ? body['detail'] : null;
  return switch (status) {
    0 => AuthFailure.network,
    401 => signIn ? AuthFailure.wrongNumberOrMpin : AuthFailure.signInAgain,
    403 => AuthFailure.signInAgain,
    409 => AuthFailure.alreadyRegistered,
    423 => AuthFailure.locked,
    429 => AuthFailure.tooManyTries,
    400 => (detail is String ? _fieldDetails[detail.trim()] : null) ?? AuthFailure.invalid,
    422 => AuthFailure.invalid,
    _ => AuthFailure.unavailable,
  };
}

/// The last 10 digits of a typed number, or null when they are not an Indian mobile number (10 digits, 6-9 first).
String? cleanPhone(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  final last10 = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  return RegExp(r'^[6-9]\d{9}$').hasMatch(last10) ? last10 : null;
}

/// Why an MPIN cannot be used, or null when it can: 4 or 6 digits, not all the same digit and not a straight run
/// up or down (1111, 1234, 4321, 123456), the server's own rule.
AuthFailure? mpinProblem(String mpin) {
  if (!RegExp(r'^(\d{4}|\d{6})$').hasMatch(mpin)) return AuthFailure.mpinLength;
  final digits = mpin.codeUnits;
  final steps = {for (var i = 1; i < digits.length; i++) digits[i] - digits[i - 1]};
  if (steps.length == 1 && (steps.first == 0 || steps.first == 1 || steps.first == -1)) return AuthFailure.mpinWeak;
  return null;
}

/// The ABHA number's digits when it has 14, '' when the box is empty, or null when it cannot be one.
String? cleanAbha(String value) {
  final digits = value.replaceAll(RegExp(r'[\s-]'), '');
  if (digits.isEmpty) return '';
  return RegExp(r'^\d{14}$').hasMatch(digits) ? digits : null;
}
