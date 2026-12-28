import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/widgets/confirm_dialog.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/profile/presentation/profile_texts.dart';
import 'package:sehat_saathi/features/profile/presentation/widgets/change_mpin_overlay.dart';
import 'package:sehat_saathi/features/profile/presentation/widgets/edit_profile_overlay.dart';
import 'package:sehat_saathi/features/profile/presentation/widgets/language_selector_card.dart';
import 'package:sehat_saathi/features/profile/presentation/widgets/profile_summary_card.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';

/// The Profile tab, copied from the PWA (vda-mobile/src/components/ProfileTab.tsx):
/// header with "प्रोफ़ाइल बदलें", the patient card, the language card, "MPIN बदलें", "clear local data", and log out.
///
/// The PWA builds this tab afresh each time it is opened (App.tsx:1470), so AppShell does the same.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, required this.user});

  final UserProfile user;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _showEditModal = false;
  bool _showChangeMpin = false;
  bool _mpinChanged = false;
  String? _logoutError;

  /// The screen language changes at once and is saved to the profile, so the chat answers in it and it stays at
  /// the next sign-in (it was screen-only in the PWA, KNOWN ISSUE #12). A failed save changes nothing else.
  void _selectLanguage(String lang) {
    ref.read(languageProvider.notifier).set(lang);
    ref.read(chimePlayerProvider).play('start');
    if (widget.user.language == lang) return;
    unawaited(
      ref
          .read(authControllerProvider.notifier)
          .updateProfile(ProfileUpdate.language(lang))
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  /// ProfileTab.tsx:123-128. KNOWN ISSUE #38 (copied): English-only confirm text.
  Future<void> _handleClearData() async {
    final confirmed = await showConfirmDialog(
      context,
      'Clear all local prescriptions and medicine reminders from this phone?',
    );
    if (!confirmed || !mounted) return;
    ref.read(chimePlayerProvider).play('start');
    // KNOWN ISSUE #6 (copied): despite the label, the PWA only switches the patient's medicine reminders off
    // (App.tsx:1261-1266, 1480-1482). A failure shows nothing, as in the PWA.
    unawaited(
      ref.read(medicineRemindersControllerProvider.notifier).disableAll().then<void>((_) {}, onError: (Object _) {}),
    );
  }

  /// ProfileTab.tsx:108-121. KNOWN ISSUE #38 (copied): English-only confirm text.
  Future<void> _handleLogout() async {
    final confirmed = await showConfirmDialog(context, 'Are you sure you want to sign out?');
    if (!confirmed || !mounted) return;
    final hi = ref.read(languageProvider) == 'hi';
    final chime = ref.read(chimePlayerProvider); // read now: this screen closes once signed out
    setState(() => _logoutError = null);
    try {
      await ref.read(authControllerProvider.notifier).logout();
      chime.play('start');
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _logoutError = hi
            ? 'साइन आउट नहीं हो पाया। कृपया फिर कोशिश करें।'
            : 'Could not sign out. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    final t = profileTextsFor(lang);
    final logoutError = _logoutError;

    return ColoredBox(
      color: VdaColors.slate950,
      child: Stack(
        children: [
          Column(
            children: [
              _ProfileHeader(
                title: t['profileTab']!,
                editLabel: t['editProfile']!,
                onEdit: () => setState(() => _showEditModal = true),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
                  children: [
                    ProfileSummaryCard(user: widget.user, texts: t),
                    const SizedBox(height: 16),
                    LanguageSelectorCard(title: t['language']!, selected: lang, onSelect: _selectLanguage),
                    const SizedBox(height: 16),
                    _ProfileActionButton(
                      key: const Key('profile-change-mpin'),
                      icon: LucideIcons.keyRound,
                      iconColor: VdaColors.emerald400,
                      label: t['changeMpin']!,
                      onTap: () => setState(() {
                        _mpinChanged = false;
                        _showChangeMpin = true;
                      }),
                    ),
                    if (_mpinChanged) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          t['mpinChanged']!,
                          key: const Key('profile-mpin-changed'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, height: 1.4, color: VdaColors.emerald300),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _ProfileActionButton(
                      key: const Key('profile-clear-data'),
                      icon: LucideIcons.trash2,
                      iconColor: VdaColors.slate500,
                      label: t['clearLocalData']!,
                      onTap: _handleClearData,
                    ),
                    const SizedBox(height: 16),
                    _ProfileActionButton(
                      key: const Key('profile-logout'),
                      icon: LucideIcons.logOut,
                      iconColor: VdaColors.red400,
                      label: t['signOut']!,
                      onTap: _handleLogout,
                    ),
                    if (logoutError != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          logoutError,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.red300),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          // The form stays built while the tab is open, so typed values and its error survive Cancel and
          // reopening, as in the PWA, where that state belongs to the tab (ProfileTab.tsx:57-68).
          Positioned.fill(
            child: Offstage(
              offstage: !_showEditModal,
              child: TickerMode(
                enabled: _showEditModal,
                child: EditProfileOverlay(
                  user: widget.user,
                  texts: t,
                  onClose: () => setState(() => _showEditModal = false),
                ),
              ),
            ),
          ),
          if (_showChangeMpin)
            Positioned.fill(
              child: ChangeMpinOverlay(
                texts: t,
                onClose: () => setState(() => _showChangeMpin = false),
                onChanged: () => setState(() => _mpinChanged = true),
              ),
            ),
        ],
      ),
    );
  }
}

/// ProfileTab.tsx:170-186.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.title, required this.editLabel, required this.onEdit});

  final String title;
  final String editLabel;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: VdaColors.slate900.withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: VdaColors.slate800)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.user, size: 16, color: VdaColors.emerald400),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35, // tracking-tight
                color: Colors.white,
              ),
            ),
          ),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const Key('profile-edit'),
              onTap: onEdit,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: VdaColors.slate800, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.edit3, size: 14, color: VdaColors.emerald400),
                    const SizedBox(width: 4),
                    Text(
                      editLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w700,
                        color: VdaColors.slate200,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The full-width "clear local data" and "log out" buttons (ProfileTab.tsx:263-280).
class _ProfileActionButton extends StatelessWidget {
  const _ProfileActionButton({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: VdaColors.slate900,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: VdaColors.slate800),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w600,
                    color: VdaColors.slate400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
