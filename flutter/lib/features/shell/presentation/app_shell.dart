import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/presentation/chat_screen.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/facilities/application/patient_directory_controller.dart';
import 'package:sehat_saathi/features/facilities/application/service_selection.dart';
import 'package:sehat_saathi/features/facilities/presentation/facilities_tab.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_photo_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/presentation/rx_prescription_home.dart';
import 'package:sehat_saathi/features/profile/presentation/profile_screen.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicine_reminders_screen.dart';
import 'package:sehat_saathi/features/reminders/presentation/medicines_tab.dart';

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

  /// The full-screen reminder window over everything, tab bar included (`isMedicineRemindersOpen`, App.tsx:1378-1391).
  bool _remindersOpen = false;

  // Prescription status checks (App.tsx:722-748): once per patient and session, every 60 s while the app is
  // visible, and each time it becomes visible again. The PWA has no other trigger yet (push comes later).
  static const _statusInterval = Duration(seconds: 60);
  Timer? _statusTimer;
  String? _checkedSessionKey;

  /// While no prescription is approved, the reader is asked every minute (app visible), so the app opens by itself
  /// soon after the CHO approves. Push notifications will replace this later.
  Timer? _rxTimer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _onAppShown);
    ref.listenManual(
      chatControllerProvider.select((chat) => chat.sessionId),
      (_, sessionId) => _onSessionChanged(sessionId),
      fireImmediately: true,
    );
    // The hospitals and schemes load at sign-in and when the patient's area changes, even while the tab is closed
    // (App.tsx:337-342). Listening keeps that running.
    ref.listenManual(patientDirectoryControllerProvider, (_, _) {});
    // "See all on the map" under a chat reply: the Hospitals tab, on the service the patient asked for.
    ref.listenManual(openHospitalsProvider, (_, _) => _select(AppTab.facilities));
    // Not in the PWA: the phone's location when the app opens, like other apps (21 Dec 2026, Harish), for the
    // nearest hospitals everywhere: the chat's cards and the Hospitals tab. Android asks "allow location?" once.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(directionsControllerProvider.notifier).locate(ask: true));
    });
    // The prescription-first rule (23 Dec 2026, Manoj): medicines, reminders and the chat open only after a CHO
    // approves the patient's prescription; hospitals, schemes, 108 and the profile are open from the start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_startPrescriptionCheck());
    });
    _rxTimer = Timer.periodic(_statusInterval, (_) {
      if (_appVisible && ref.read(rxStatusControllerProvider).locked) {
        unawaited(ref.read(rxStatusControllerProvider.notifier).refresh());
      }
    });
  }

  /// The approval remembered on the phone first (no network), then the server; meanwhile a prescription photo
  /// taken just before Android closed the app comes back on the prescription screen.
  Future<void> _startPrescriptionCheck() async {
    final status = ref.read(rxStatusControllerProvider.notifier);
    await status.loadRemembered();
    if (!mounted) return;
    unawaited(status.refresh());
    final restored = await ref.read(rxPhotoControllerProvider.notifier).restoreLostPhoto();
    if (!restored || !mounted) return;
    if (ref.read(rxStatusControllerProvider).locked) {
      _select(lockChatUntilApproved ? AppTab.vda : AppTab.reminders);
    } else {
      unawaited(openRxPhotoScreen(context));
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _rxTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _onSessionChanged(String? sessionId) {
    _statusTimer?.cancel();
    _statusTimer = null;
    if (sessionId == null) return;
    final key = '${widget.user.id}:$sessionId';
    if (_checkedSessionKey != key) {
      _checkedSessionKey = key;
      _checkPrescriptionStatus();
    }
    _statusTimer = Timer.periodic(_statusInterval, (_) {
      if (_appVisible) _checkPrescriptionStatus();
    });
  }

  /// Like the PWA's `document.visibilityState === 'visible'`: on screen, even with a dialog over it.
  static bool get _appVisible {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed || lifecycle == AppLifecycleState.inactive;
  }

  /// The app came back to the front: check the prescription (App.tsx:729-738) and read the profile again
  /// (App.tsx:750-762), so a name or area changed elsewhere shows. A failed profile read is ignored.
  void _onAppShown() {
    _checkPrescriptionStatus();
    unawaited(ref.read(rxStatusControllerProvider.notifier).refresh());
    // Back from the phone's settings (location turned on, say), or after a while: where the phone is now.
    unawaited(ref.read(directionsControllerProvider.notifier).locate());
    unawaited(ref.read(authServiceProvider).refreshProfile().then<void>((_) {}, onError: (Object _) {}));
  }

  /// A failed check is ignored; the next one tries again (App.tsx:742).
  void _checkPrescriptionStatus() {
    unawaited(
      ref.read(prescriptionStatusControllerProvider.notifier).refresh().then<void>((_) {}, onError: (Object _) {}),
    );
  }

  void _select(AppTab tab) {
    ref.read(chimePlayerProvider).play('start'); // Every tab tap plays the start chime (App.tsx:1492).
    setState(() => _active = tab);
  }

  /// `openMedicineReminderConfiguration` (App.tsx:764-788): decides what the reminder screen shows, then opens it.
  void _openReminders() {
    unawaited(
      ref.read(medicineRemindersControllerProvider.notifier).openReminderConfiguration().then<void>((open) {
        if (open && mounted) setState(() => _remindersOpen = true);
      }, onError: (Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hi = ref.watch(languageProvider) == 'hi';
    final sessionPersisted = ref.read(authServiceProvider).isSessionPersisted;
    final statusNotice = ref.watch(prescriptionStatusControllerProvider.select((status) => status.notice));
    final unlocked = !ref.watch(rxStatusControllerProvider.select((status) => status.locked));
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
                child: Stack(
                  children: [
                    Column(
                      children: [
                        if (!sessionPersisted) const _SessionNotSavedBanner(),
                        if (statusNotice != null && statusNotice.isNotEmpty)
                          _PrescriptionStatusBanner(
                            notice: statusNotice,
                            hi: hi,
                            onDismiss: () => ref.read(prescriptionStatusControllerProvider.notifier).dismiss(),
                          ),
                        Expanded(
                          child: IndexedStack(
                            index: _active.index,
                            children: [
                              if (unlocked || !lockChatUntilApproved)
                                ChatScreen(
                                  user: widget.user,
                                  visible: _active == AppTab.vda,
                                  onOpenMedicineReminders: _openReminders,
                                )
                              else
                                const RxPrescriptionHome(locked: true),
                              if (unlocked)
                                MedicinesTab(
                                  onOpenReminders: _openReminders,
                                  onSendPrescription: () => unawaited(openRxPhotoScreen(context)),
                                )
                              else if (lockChatUntilApproved)
                                RxLockedTab(onOpenPrescription: () => _select(AppTab.vda))
                              else
                                const RxPrescriptionHome(locked: true),
                              // Built only while open, so it starts fresh each time, as in the PWA (App.tsx:1455).
                              if (_active == AppTab.facilities) const FacilitiesTab() else const SizedBox.shrink(),
                              // Built only while open, so it starts fresh each time, as in the PWA (App.tsx:1470).
                              if (_active == AppTab.profile)
                                ProfileScreen(user: widget.user)
                              else
                                const SizedBox.shrink(),
                            ],
                          ),
                        ),
                        _bottomBar(hi),
                      ],
                    ),
                    if (_remindersOpen)
                      Positioned.fill(
                        child: MedicineRemindersScreen(onClose: () => setState(() => _remindersOpen = false)),
                      ),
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

/// The green banner after a health worker's decision, with the same text as the chat message (App.tsx:1359-1367).
/// KNOWN ISSUE #47 (copied): always green, even for a rejection. The button follows the current language;
/// the notice keeps the language it was created in.
class _PrescriptionStatusBanner extends StatelessWidget {
  const _PrescriptionStatusBanner({required this.notice, required this.hi, required this.onDismiss});

  final String notice;
  final bool hi;
  final VoidCallback onDismiss;

  static const _style = TextStyle(fontSize: 14, height: 20 / 14, color: Colors.white); // text-sm text-white

  @override
  Widget build(BuildContext context) {
    // role="status": screen readers announce it when it appears.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const Key('prescription-status-banner'),
        width: double.infinity,
        color: VdaColors.emerald900,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(child: Text(notice, style: _style)),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              child: GestureDetector(
                key: const Key('prescription-status-dismiss'),
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: Text(
                  hi ? 'ठीक है' : 'Dismiss',
                  style: _style.copyWith(decoration: TextDecoration.underline, decorationColor: Colors.white),
                ),
              ),
            ),
          ],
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
