import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/presentation/chat_screen.dart';
import 'package:sehat_saathi/features/profile/presentation/profile_screen.dart';
import 'package:sehat_saathi/features/shell/presentation/tab_placeholder.dart';

/// The bottom tabs that patients can reach today (PWA App.tsx:1488-1573).
/// The Reports tab exists in the PWA but is switched off by a build flag, so it is not shown here either.
enum AppTab { vda, reminders, facilities, profile }

/// The main app after login, copied from the PWA (App.tsx:1350-1577):
/// optional banners on top, the active tab in the middle, the tab bar at the bottom.
///
/// Give it a key per patient (see AuthGate): changing account then resets every screen
/// and returns to the chat tab, as the PWA does (App.tsx:142-198).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.user});

  final UserProfile user;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  AppTab _active = AppTab.vda;

  void _select(AppTab tab) {
    ref.read(chimePlayerProvider).play('start'); // Every tab tap plays the start chime (App.tsx:1492).
    setState(() => _active = tab);
  }

  @override
  Widget build(BuildContext context) {
    final hi = ref.watch(languageProvider) == 'hi';
    final sessionPersisted = ref.read(authServiceProvider).isSessionPersisted;
    final insets = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: VdaColors.slate950,
      body: Padding(
        padding: EdgeInsets.only(top: insets.top, bottom: insets.bottom),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 576), // max-w-xl
            child: SizedBox.expand(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: VdaColors.slate950,
                  border: Border.symmetric(vertical: BorderSide(color: VdaColors.slate800.withValues(alpha: 0.8))),
                ),
                child: Column(
                  children: [
                    if (!sessionPersisted) const _SessionNotSavedBanner(),
                    // PARITY TODO: the green prescription status banner (App.tsx:1359-1367)
                    // arrives with the prescription feature.
                    Expanded(
                      child: IndexedStack(
                        index: _active.index,
                        children: [
                          ChatScreen(user: widget.user),
                          TabPlaceholder.medicines(hi: hi),
                          TabPlaceholder.facilities(hi: hi),
                          // Built only while open, so it starts fresh each time, as in the PWA (App.tsx:1470).
                          if (_active == AppTab.profile) ProfileScreen(user: widget.user) else const SizedBox.shrink(),
                        ],
                      ),
                    ),
                    _bottomBar(hi),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(bool hi) {
    // Labels from the PWA (utils/i18n.ts:8-11, 211-214; App.tsx:1534).
    final tabs = <(AppTab, IconData, String)>[
      (AppTab.vda, LucideIcons.sparkles, hi ? 'सेहत साथी' : 'Sehat Saathi'),
      (AppTab.reminders, LucideIcons.pill, hi ? 'दवाइयां' : 'Medicines'),
      (AppTab.facilities, LucideIcons.building2, hi ? 'अस्पताल व योजनाएं' : 'Facilities & Schemes'),
      (AppTab.profile, LucideIcons.user, hi ? 'प्रोफाइल' : 'ABHA Profile'),
    ];
    return Semantics(
      container: true,
      label: 'Main Navigation',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: VdaColors.slate900.withValues(alpha: 0.95),
          border: Border(top: BorderSide(color: VdaColors.slate800.withValues(alpha: 0.8))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final (tab, icon, label) in tabs) Expanded(child: _tabButton(tab, icon, label))],
        ),
      ),
    );
  }

  Widget _tabButton(AppTab tab, IconData icon, String label) {
    final active = _active == tab;
    final color = active ? VdaColors.emerald400 : VdaColors.slate400;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('tab-${tab.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(tab),
        child: AnimatedScale(
          scale: active ? 1.05 : 1, // scale-105 on the active tab
          duration: const Duration(milliseconds: 150),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: active ? VdaColors.emerald500.withValues(alpha: 0.2) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.25,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown when the login could only be kept in memory (secure storage failed). Hindi only, as in the PWA
/// (App.tsx:1354-1358).
class _SessionNotSavedBanner extends StatelessWidget {
  const _SessionNotSavedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: VdaColors.amber950,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: const Text(
        'इस फोन पर लॉग इन सुरक्षित रूप से सेव नहीं हो पाया। ऐप बंद करने पर दोबारा साइन इन करना पड़ सकता है।',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, height: 16 / 12, color: VdaColors.amber100),
      ),
    );
  }
}
