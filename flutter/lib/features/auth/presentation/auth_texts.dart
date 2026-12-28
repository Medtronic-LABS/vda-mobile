import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/domain/auth_rules.dart';

/// The patient's message for each sign-in failure, in Hindi or English. DRAFT wording, to be checked by
/// Dr. Garima with the other patient texts.
///
/// [signUp] picks the sign-up wording for "too many tries" (new accounts, not wrong MPINs).
String authFailureText(AuthFailure failure, {required bool hi, bool signUp = false}) => switch (failure) {
  AuthFailure.network =>
    hi ? 'इंटरनेट नहीं मिल रहा। कनेक्शन जाँचकर फिर कोशिश करें।' : 'No internet connection. Check it and try again.',
  AuthFailure.wrongNumberOrMpin => hi ? 'मोबाइल नंबर या MPIN गलत है।' : 'Wrong mobile number or MPIN.',
  AuthFailure.locked =>
    hi ? 'कई बार गलत MPIN डाला गया। 15 मिनट बाद फिर कोशिश करें।' : 'Too many wrong MPINs. Try again in 15 minutes.',
  AuthFailure.tooManyTries when signUp =>
    hi
        ? 'इस नेटवर्क से बहुत से नए खाते बने हैं। थोड़ी देर बाद फिर कोशिश करें।'
        : 'Too many new accounts from this network. Please try again later.',
  AuthFailure.tooManyTries =>
    hi
        ? 'इस नेटवर्क से बहुत बार कोशिश हुई। 15 मिनट बाद फिर कोशिश करें।'
        : 'Too many attempts from this network. Try again in 15 minutes.',
  AuthFailure.alreadyRegistered =>
    hi
        ? 'यह मोबाइल नंबर पहले से रजिस्टर है। अपने MPIN से साइन इन करें।'
        : 'This mobile number is already registered. Sign in with your MPIN.',
  AuthFailure.currentMpinWrong => hi ? 'अभी वाला MPIN गलत है।' : 'The current MPIN is wrong.',
  AuthFailure.phone => hi ? 'कृपया सही 10-अंकीय मोबाइल नंबर दर्ज करें' : 'Please enter a valid 10-digit mobile number',
  AuthFailure.name =>
    hi ? 'कृपया अपना पूरा नाम दर्ज करें (कम से कम 2 अक्षर)' : 'Please enter your full name (at least 2 letters)',
  AuthFailure.mpinLength => hi ? 'MPIN 4 या 6 अंकों का होना चाहिए' : 'The MPIN must be 4 or 6 digits',
  AuthFailure.mpinWeak =>
    hi
        ? 'यह MPIN आसानी से पता लग सकता है (जैसे 1111 या 1234)। कोई दूसरा MPIN चुनें।'
        : 'This MPIN is easy to guess (like 1111 or 1234). Choose another one.',
  AuthFailure.age => hi ? 'कृपया सही उम्र दर्ज करें (1-120)' : 'Please enter a valid age (1-120)',
  AuthFailure.gender => hi ? 'कृपया लिंग चुनें' : 'Please choose a gender',
  AuthFailure.district => hi ? 'कृपया अपना ज़िला चुनें' : 'Please choose your district',
  AuthFailure.state => hi ? 'कृपया अपना राज्य चुनें' : 'Please choose your state',
  AuthFailure.language => hi ? 'कृपया भाषा चुनें' : 'Please choose a language',
  AuthFailure.abha => hi ? 'ABHA नंबर 14 अंकों का होता है' : 'The ABHA number has 14 digits',
  AuthFailure.invalid =>
    hi
        ? 'कुछ जानकारी सही नहीं है। कृपया जाँचकर फिर कोशिश करें।'
        : 'Some details are not right. Please check and try again.',
  AuthFailure.signInAgain => hi ? 'कृपया फिर से साइन इन करें।' : 'Please sign in again.',
  AuthFailure.unavailable =>
    hi
        ? 'सेवा अभी उपलब्ध नहीं है। थोड़ी देर बाद फिर कोशिश करें।'
        : 'The service is not available right now. Please try again later.',
};

/// The message for any error from a sign-in screen: the failure's own text, or a general one.
String authErrorText(Object error, {required bool hi, bool signUp = false}) => switch (error) {
  AuthException(:final failure) => authFailureText(failure, hi: hi, signUp: signUp),
  AppException(:final message) when message.isNotEmpty => message,
  _ => hi ? 'कुछ गड़बड़ हो गई। कृपया फिर कोशिश करें।' : 'Something went wrong. Please try again.',
};

/// Under the sign-in button: a forgotten MPIN is reset by the ANM (there is no self-service reset).
String forgotMpinText({required bool hi}) => hi
    ? 'MPIN भूल गए? अपनी ANM से संपर्क करें, वे नया MPIN बता देंगी।'
    : 'Forgot your MPIN? Contact your ANM; they will give you a new one.';
