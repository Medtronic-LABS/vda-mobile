import 'package:sehat_saathi/features/auth/domain/auth_models.dart';

/// Texts from ProfileTab.tsx:130-165. The PWA also defines `viewQr`, `phone` and `abhaNumber`, but never shows
/// them (there is no QR screen), so they are not copied.
const _profileTexts = <String, Map<String, String>>{
  'hi': {
    'profileTab': 'मेरी प्रोफ़ाइल',
    'editProfile': 'प्रोफ़ाइल बदलें',
    'ageGender': 'उम्र / लिंग',
    'location': 'स्थान',
    'language': 'पसंदीदा भाषा',
    'clearLocalData': 'स्थानीय दवा व पर्ची डेटा साफ़ करें',
    'signOut': 'लॉग आउट (Sign Out)',
    'saveChanges': 'परिवर्तन सहेजें',
    'cancel': 'रद्द करें',
    'genderMale': 'पुरुष',
    'genderFemale': 'महिला',
    'genderOther': 'अन्य',
  },
  'en': {
    'profileTab': 'My Profile',
    'editProfile': 'Edit Profile',
    'ageGender': 'Age / Gender',
    'location': 'Location',
    'language': 'Language',
    'clearLocalData': 'Clear Local Prescription & Reminder Data',
    'signOut': 'Sign Out',
    'saveChanges': 'Save Changes',
    'cancel': 'Cancel',
    'genderMale': 'Male',
    'genderFemale': 'Female',
    'genderOther': 'Other',
  },
};

/// The Profile tab's texts for [lang], with the PWA rule that only 'en' is English (`toUiLang`).
Map<String, String> profileTextsFor(String lang) => _profileTexts[toUiLang(lang)]!;
