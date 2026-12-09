// Login data shapes, matching the PWA types (vda-mobile/src/types/index.ts:5-16, services/api.ts:40-65).

/// UI language rule (PWA `toUiLang`, utils/i18n.ts:415): only 'en' stays English; anything else is Hindi.
String toUiLang(String? lang) => lang == 'en' ? 'en' : 'hi';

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
    this.createdAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: json['id'] as String,
    phone: json['phone'] as String? ?? '',
    fullName: json['fullName'] as String? ?? '',
    age: (json['age'] as num?)?.toInt() ?? 0,
    gender: json['gender'] as String? ?? 'other',
    state: json['state'] as String? ?? '',
    district: json['district'] as String? ?? '',
    language: json['language'] as String? ?? 'hi',
    abhaNumber: json['abhaNumber'] as String?,
    createdAt: json['createdAt'] as String?,
  );

  final String id;
  final String phone;
  final String fullName;
  final int age;

  /// 'male' | 'female' | 'other'
  final String gender;
  final String state;
  final String district;

  /// 'hi' | 'en' | 'ta' | 'kn'
  final String language;
  final String? abhaNumber;
  final String? createdAt;
}

/// What sign-up sends (PWA `SignupDto`). Optional values are left out, like JSON.stringify does.
class SignupRequest {
  const SignupRequest({
    required this.phone,
    required this.pin,
    required this.fullName,
    required this.age,
    required this.gender,
    required this.state,
    required this.district,
    required this.language,
    this.abhaNumber,
  });

  final String phone;
  final String pin;
  final String fullName;
  final int age;
  final String gender;
  final String state;
  final String district;
  final String language;
  final String? abhaNumber;

  SignupRequest copyWith({String? phone}) => SignupRequest(
    phone: phone ?? this.phone,
    pin: pin,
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
    'pin': pin,
    'fullName': fullName,
    'age': age,
    'gender': gender,
    'state': state,
    'district': district,
    'language': language,
    if (abhaNumber != null) 'abhaNumber': abhaNumber,
  };
}

/// What "परिवर्तन सहेजें / Save Changes" on the Profile tab sends (PWA ProfileTab.tsx:87-95).
/// The phone number cannot be changed. An empty ABHA number is left out, like JSON.stringify does.
class ProfileUpdate {
  const ProfileUpdate({
    required this.fullName,
    required this.age,
    required this.gender,
    required this.state,
    required this.district,
    required this.language,
    this.abhaNumber,
  });

  final String fullName;
  final int age;
  final String gender;
  final String state;
  final String district;

  /// The current screen language, not the saved one (ProfileTab.tsx:93).
  final String language;
  final String? abhaNumber;

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'age': age,
    'gender': gender,
    'state': state,
    'district': district,
    'language': language,
    if (abhaNumber != null) 'abhaNumber': abhaNumber,
  };
}

/// The server's answer to signup, login and refresh (PWA `AuthResponse`).
class AuthResponse {
  const AuthResponse({
    required this.token,
    required this.user,
    this.refreshToken,
    this.refreshExpiresAt,
    this.expiresAt,
    this.expiresInSeconds,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) => AuthResponse(
    token: json['token'] as String,
    user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
    refreshToken: json['refreshToken'] as String?,
    refreshExpiresAt: json['refreshExpiresAt'] as String?,
    expiresAt: json['expiresAt'] as String?,
    expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt(),
  );

  final String token;
  final UserProfile user;
  final String? refreshToken;

  /// Received but not used, as in the PWA (api.ts:60).
  final String? refreshExpiresAt;
  final String? expiresAt;
  final int? expiresInSeconds;
}

/// What is saved on the phone (PWA `StoredCredentials`, services/auth-token-storage.ts:5-10).
class StoredCredentials {
  const StoredCredentials({required this.accessToken, this.refreshToken, this.pendingRefreshToken, this.expiresAt});

  factory StoredCredentials.fromJson(Map<String, dynamic> json) => StoredCredentials(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String?,
    pendingRefreshToken: json['pendingRefreshToken'] as String?,
    expiresAt: json['expiresAt'] as String?,
  );

  final String accessToken;
  final String? refreshToken;
  final String? pendingRefreshToken;
  final String? expiresAt;

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    if (refreshToken != null) 'refreshToken': refreshToken,
    if (pendingRefreshToken != null) 'pendingRefreshToken': pendingRefreshToken,
    if (expiresAt != null) 'expiresAt': expiresAt,
  };
}
