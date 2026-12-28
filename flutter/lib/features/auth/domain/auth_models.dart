// The patient's account, as the backend's patient sign-in sends it (`/api/v1/rx/patient/...`, Akash's API
// reference of 28 Dec 2026). Mobile number + MPIN is the app's only sign-in.

/// UI language rule (PWA `toUiLang`, utils/i18n.ts:415): only 'en' stays English; anything else is Hindi.
String toUiLang(String? lang) => lang == 'en' ? 'en' : 'hi';

/// The signed-in patient with the profile (`patient` in the sign-up and sign-in answers, `GET /rx/patient/me`).
class UserProfile {
  const UserProfile({
    required this.id,
    required this.phone,
    required this.fullName,
    required this.age,
    required this.gender,
    required this.state,
    required this.district,
    required this.language,
    this.abhaNumber,
    this.profileComplete = true,
  });

  /// `{"id": 7, "name": "Lakshmi Devi", "phone": "9876543210", "age": 54, "gender": "female", "state": "Haryana",
  /// "district": "Faridabad", "language": "hi", "abha_number": "12-3456-7890-1234", "profile_complete": true}`.
  /// The id is a number on the server; the app keeps it as text (it names the patient's cached data).
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id == null) throw const FormatException('The patient has no id');
    return UserProfile(
      id: '$id',
      phone: json['phone'] as String? ?? '',
      fullName: json['name'] as String? ?? '',
      age: (json['age'] as num?)?.toInt() ?? 0,
      gender: json['gender'] as String? ?? '',
      state: json['state'] as String? ?? '',
      district: json['district'] as String? ?? '',
      language: json['language'] as String? ?? 'hi',
      abhaNumber: json['abha_number'] as String?,
      // Only an explicit false asks for the profile; a missing flag never blocks the patient.
      profileComplete: json['profile_complete'] != false,
    );
  }

  final String id;
  final String phone;
  final String fullName;

  /// 0 when the server has none yet (an account made before profiles).
  final int age;

  /// 'male' | 'female' | 'other', or '' when not given yet.
  final String gender;
  final String state;
  final String district;

  /// 'hi' | 'en' | 'ta' | 'kn': the chat's reply language.
  final String language;

  /// XX-XXXX-XXXX-XXXX, or null.
  final String? abhaNumber;

  /// False for an account made before profiles: the app asks for the profile once, before anything else
  /// (chat, directions and schemes answer 401 until it is sent).
  final bool profileComplete;
}

/// What sign-up sends (`POST /rx/patient/signup`). An empty ABHA number is left out.
class SignupRequest {
  const SignupRequest({
    required this.phone,
    required this.mpin,
    required this.fullName,
    required this.age,
    required this.gender,
    required this.state,
    required this.district,
    required this.language,
    this.abhaNumber,
  });

  final String phone;
  final String mpin;
  final String fullName;
  final int age;
  final String gender;
  final String state;
  final String district;
  final String language;
  final String? abhaNumber;

  SignupRequest copyWith({String? phone}) => SignupRequest(
    phone: phone ?? this.phone,
    mpin: mpin,
    fullName: fullName,
    age: age,
    gender: gender,
    state: state,
    district: district,
    language: language,
    abhaNumber: abhaNumber,
  );

  Map<String, dynamic> toJson() => {
    'phone': phone,
    'name': fullName,
    'mpin': mpin,
    'age': age,
    'gender': gender,
    'state': state,
    'district': district,
    'language': language,
    'abha_number': ?abhaNumber,
  };
}

/// A profile change (`POST /rx/patient/profile`): only the fields given are sent, and only those change.
///
/// The ABHA number is sent only with [setAbha]; then null removes it (the edit form sends what the box holds).
class ProfileUpdate {
  const ProfileUpdate({
    this.fullName,
    this.age,
    this.gender,
    this.state,
    this.district,
    this.language,
    this.abhaNumber,
    this.setAbha = false,
  });

  /// Only the language (the Profile tab's language card).
  const ProfileUpdate.language(String this.language)
    : fullName = null,
      age = null,
      gender = null,
      state = null,
      district = null,
      abhaNumber = null,
      setAbha = false;

  final String? fullName;
  final int? age;
  final String? gender;
  final String? state;
  final String? district;
  final String? language;
  final String? abhaNumber;
  final bool setAbha;

  Map<String, dynamic> toJson() => {
    'name': ?fullName,
    'age': ?age,
    'gender': ?gender,
    'state': ?state,
    'district': ?district,
    'language': ?language,
    if (setAbha) 'abha_number': abhaNumber,
  };
}

/// The answer to sign-up and sign-in: `{"token": "<30-day token>", "patient": {...}}`.
class AuthResponse {
  const AuthResponse({required this.token, required this.user});

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final token = json['token'];
    final patient = json['patient'];
    if (token is! String || token.isEmpty || patient is! Map<String, dynamic>) {
      throw const FormatException('Unexpected sign-in answer');
    }
    return AuthResponse(token: token, user: UserProfile.fromJson(patient));
  }

  final String token;
  final UserProfile user;
}

/// What is saved on the phone (encrypted): the sign-in token only.
class StoredCredentials {
  const StoredCredentials({required this.accessToken});

  /// Older builds also saved refresh tokens; those are ignored (their sign-in is no longer accepted anyway).
  factory StoredCredentials.fromJson(Map<String, dynamic> json) =>
      StoredCredentials(accessToken: json['accessToken'] as String);

  final String accessToken;

  Map<String, dynamic> toJson() => {'accessToken': accessToken};
}
