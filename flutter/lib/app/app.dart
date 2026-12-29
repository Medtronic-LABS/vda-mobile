import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/auth/presentation/auth_screen.dart';
import 'package:sehat_saathi/features/auth/presentation/complete_profile_screen.dart';
import 'package:sehat_saathi/features/auth/presentation/session_check_failed_screen.dart';
import 'package:sehat_saathi/features/auth/presentation/splash_screen.dart';
import 'package:sehat_saathi/features/shell/presentation/app_shell.dart';

class SehatSaathiApp extends StatelessWidget {
  const SehatSaathiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sehat Saathi',
      debugShowCheckedModeBanner: false,
      theme: buildVdaTheme(),
      home: const AuthGate(),
    );
  }
}

/// Chooses the first screen, like the PWA's App.tsx:1303-1348:
/// splash → (login check failed) → login screen → (profile form, once, for an account made before profiles) → app.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // When a patient signs in or is restored, use their saved language (App.tsx:195, 1344).
    ref.listen(authControllerProvider, (previous, next) {
      final user = next.user;
      if (user != null && previous?.user?.id != user.id) {
        ref.read(languageProvider.notifier).set(toUiLang(user.language));
      }
    });

    final auth = ref.watch(authControllerProvider);
    final lang = ref.watch(languageProvider);
    final controller = ref.read(authControllerProvider.notifier);

    return switch (auth.phase) {
      AuthPhase.checking => const SplashScreen(),
      AuthPhase.sessionCheckFailed => SessionCheckFailedScreen(onRetry: controller.restore),
      AuthPhase.signedOut => AuthScreen(
        currentLang: lang,
        onLangChange: ref.read(languageProvider.notifier).set,
        onAuthenticated: controller.signedIn,
      ),
      // Chat, directions and schemes refuse an account without a profile: it is asked for first.
      AuthPhase.signedIn when !auth.user!.profileComplete => CompleteProfileScreen(user: auth.user!),
      // A key per patient: switching account resets every screen to the chat tab (PWA App.tsx:142-198).
      AuthPhase.signedIn => AppShell(key: ValueKey(auth.user!.id), user: auth.user!),
    };
  }
}
