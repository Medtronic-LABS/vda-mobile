import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/profile/presentation/profile_texts.dart';
import 'package:sehat_saathi/features/profile/presentation/widgets/edit_profile_overlay.dart';

/// Shown once, before the app, for an account made before profiles (`profile_complete: false`): the backend's chat,
/// directions and schemes answer 401 until the profile is sent. Saving it opens the app; signing out is the only
/// other way out.
class CompleteProfileScreen extends ConsumerWidget {
  const CompleteProfileScreen({super.key, required this.user});

  final UserProfile user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = profileTextsFor(ref.watch(languageProvider));
    final insets = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: VdaColors.slate950,
      body: Padding(
        padding: EdgeInsets.only(top: insets.top, bottom: insets.bottom),
        child: EditProfileOverlay(
          key: const Key('complete-profile'),
          user: user,
          texts: t,
          onClose: null,
          title: t['completeTitle'],
          intro: t['completeIntro'],
          saveLabel: t['completeSave'],
          footer: Semantics(
            button: true,
            child: GestureDetector(
              key: const Key('complete-profile-sign-out'),
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(
                ref.read(authControllerProvider.notifier).logout().then<void>((_) {}, onError: (Object _) {}),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  t['signOut']!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.slate400),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
