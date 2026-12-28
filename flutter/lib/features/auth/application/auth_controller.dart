import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/core/config/app_config.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/data/token_storage.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(AppConfig.apiBaseUrl));
final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(apiClientProvider);
  return AuthService(
    api: AuthApi(client),
    client: client,
    storage: ref.watch(tokenStorageProvider),
    suspendReminderAlarms: (patientId) => ref.read(medicineReminderServiceProvider).suspendNotifications(patientId),
  );
});

/// Which screen the app shows before the main app (PWA App.tsx:1303-1348).
enum AuthPhase {
  /// Splash while the saved login is checked.
  checking,

  /// The check failed (offline, timeout, server error); the saved login is kept. Shows "try again".
  sessionCheckFailed,

  /// No valid login: the login screen.
  signedOut,

  /// Signed in: the main app.
  signedIn,
}

class AuthState {
  const AuthState(this.phase, [this.user]);

  final AuthPhase phase;
  final UserProfile? user;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final unsubscribe = ref.watch(authServiceProvider).subscribe(_onUserChanged);
    ref.onDispose(unsubscribe);
    Future.microtask(restore);
    return const AuthState(AuthPhase.checking);
  }

  AuthService get _service => ref.read(authServiceProvider);

  /// Called by the service when the patient changes, e.g. signed out because the server refused the token.
  void _onUserChanged(UserProfile? user) {
    if (user != null) {
      state = AuthState(AuthPhase.signedIn, user);
    } else if (state.phase == AuthPhase.signedIn) {
      state = const AuthState(AuthPhase.signedOut);
    }
  }

  /// Checks the saved login (also used by the "फिर कोशिश करें" retry button).
  Future<void> restore() async {
    state = const AuthState(AuthPhase.checking);
    try {
      final user = await _service.init();
      state = user == null ? const AuthState(AuthPhase.signedOut) : AuthState(AuthPhase.signedIn, user);
    } catch (_) {
      state = const AuthState(AuthPhase.sessionCheckFailed);
    }
  }

  void signedIn(UserProfile user) => state = AuthState(AuthPhase.signedIn, user);

  Future<void> logout() async {
    await _service.logout();
    state = const AuthState(AuthPhase.signedOut);
  }

  /// Saves profile changes. The service then reports the new profile, which updates [state].
  Future<UserProfile> updateProfile(ProfileUpdate update) => _service.updateProfile(update);

  /// Changes the MPIN and signs in again with it (see [AuthService.changeMpin]).
  Future<void> changeMpin(String current, String next) => _service.changeMpin(current, next);
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
