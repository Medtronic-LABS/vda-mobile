import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/network/network_status.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/auto_voice_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_header.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/emergency_card.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/message_bubble.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/offline_banner.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/prescription_photo_review.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/processing_indicator.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/sos_dial_sheet.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/todays_medicines_card.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_photo_controller.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/voice/application/voice_controller.dart';
import 'package:sehat_saathi/features/voice/presentation/voice_status_rows.dart';

/// The Sehat Saathi chat tab, copied from the PWA (VdaTab.tsx): header, message list, input deck,
/// the prescription photo review over the chat, and the SOS dial over everything. While the active prescription
/// has reminders, the "Today's medicines" card sits above the messages.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.user, this.visible = true, this.onOpenMedicineReminders});

  final UserProfile user;

  /// The chat tab is the one open. The screen is kept while another tab is open, but voice behaves as if it
  /// had closed, as in the PWA, which removes the chat tab (see VoiceController).
  final bool visible;

  /// The "Today's medicines" card's "दवा रिमाइंडर / Manage": opens the reminder window, as the Medicines tab
  /// does (`onOpenMedicineReminders`, App.tsx:1412).
  final VoidCallback? onOpenMedicineReminders;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scroll = ScrollController();
  bool _showSos = false;

  /// Changes each time the chat tab is shown or hidden, so the medicines card starts fresh on each visit, as the
  /// PWA builds the chat tab again (App.tsx:1394).
  int _visit = 0;
  late final VoiceController _voice;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(voiceControllerProvider.notifier);
    if (widget.visible) _tellVoice();
    // A photo taken just before Android closed the app comes back for review (VdaTab.tsx:533-544).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(prescriptionPhotoControllerProvider.notifier).restoreLostPhoto(lang: ref.read(languageProvider));
    });
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      _tellVoice();
      _visit++;
    }
  }

  /// Providers cannot change while the screen is being built, so voice hears about it just after.
  void _tellVoice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.visible ? _voice.chatShown() : _voice.chatHidden();
    });
  }

  @override
  void dispose() {
    final voice = _voice;
    Future.microtask(voice.chatHidden);
    _scroll.dispose();
    super.dispose();
  }

  /// Keep the newest message in view, as the PWA does on every change (VdaTab.tsx:113-117).
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatControllerProvider);
    final lang = ref.watch(languageProvider);
    final network = ref.watch(networkStatusProvider);
    final autoVoice = ref.watch(autoVoiceControllerProvider);
    final controller = ref.read(chatControllerProvider.notifier);
    final camera = ref.watch(prescriptionPhotoControllerProvider);
    final photos = ref.read(prescriptionPhotoControllerProvider.notifier);
    final voice = ref.watch(voiceControllerProvider);
    final medicines = ref.watch(medicineRemindersControllerProvider.select((state) => state.snapshot));
    final reminders = ref.read(medicineRemindersControllerProvider.notifier);
    ref.listen(chatControllerProvider, (_, _) => _scrollToBottom());
    ref.listen(voiceControllerProvider.select((voice) => voice.phase), (_, _) => _scrollToBottom());
    ref.listen(networkStatusProvider, (_, _) => _scrollToBottom());

    final wide = MediaQuery.sizeOf(context).width >= 640;
    final emergency = chat.emergency;
    final items = <Widget>[
      // Only prescription-confirmed reminders saved on this phone appear here (VdaTab.tsx:638-639).
      if (TodaysMedicinesCard.remindersOf(medicines).isNotEmpty)
        TodaysMedicinesCard(
          key: ValueKey('todays-medicines-$_visit'),
          snapshot: medicines,
          lang: lang,
          onManage: () => widget.onOpenMedicineReminders?.call(),
          onRecord: reminders.recordAdherence,
          onSnooze: reminders.snooze,
        ),
      for (final message in chat.messages)
        MessageBubble(
          key: ValueKey(message.id),
          message: message,
          lang: lang,
          isSpeaking: voice.speakingMessageId == message.id,
          onReadAloud: () => _voice.readAloud(message),
          below: message.isUser && emergency?.messageId == message.id
              ? EmergencyCard(facilities: emergency!.facilities, lang: lang, onBack: controller.dismissEmergency)
              : null,
        ),
      if (network != NetworkState.online) OfflineBanner(state: network, lang: lang),
      ...voiceStatusRows(voice, lang, onCancelRecording: _voice.cancelRecording),
      if (chat.isProcessing) ProcessingIndicator(lang: lang),
    ];

    return ColoredBox(
      color: VdaColors.slate950,
      child: Stack(
        children: [
          Column(
            children: [
              ChatHeader(
                patientName: widget.user.fullName,
                lang: lang,
                autoVoiceEnabled: autoVoice,
                onToggleAutoVoice: ref.read(autoVoiceControllerProvider.notifier).toggle,
                onOpenSos: () => setState(() => _showSos = !_showSos),
              ),
              Expanded(
                child: ListView.separated(
                  controller: _scroll,
                  padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 14, vertical: 14),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14), // space-y-3.5
                  itemBuilder: (_, index) => items[index],
                ),
              ),
              ChatInputBar(
                lang: lang,
                enabled: !chat.isProcessing && !voice.busy,
                onSend: controller.sendMessage,
                onMicTap: _voice.toggleListening,
                recording: voice.phase == VoicePhase.recording,
                inputClears: voice.inputClears,
                onTypedSend: _voice.typedQuestionSent,
                onTakePhoto: () => photos.takePhoto(lang: lang),
                cameraOpening: camera.opening,
                cameraError: camera.error,
                onCloseCameraError: photos.clearError,
                reviewPhoto: camera.photo,
                onPickPrescription: ref.read(prescriptionFilePickerProvider).pick,
                onSendPrescription: controller.sendPrescription,
              ),
            ],
          ),
          if (camera.photo case final photo?)
            Positioned.fill(
              child: PrescriptionPhotoReview(
                photo: photo,
                lang: lang,
                uploading: camera.uploading,
                chatBusy: chat.isProcessing,
                onRetake: () => photos.takePhoto(lang: lang),
                onCancel: photos.cancel,
                onConfirm: () => photos.confirm(controller.sendPrescription, chatBusy: chat.isProcessing),
              ),
            ),
          if (_showSos)
            Positioned.fill(
              child: SosDialSheet(lang: lang, onClose: () => setState(() => _showSos = false)),
            ),
        ],
      ),
    );
  }
}
