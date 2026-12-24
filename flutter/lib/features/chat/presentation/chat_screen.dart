import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/core/network/network_status.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/application/auto_voice_controller.dart';
import 'package:sehat_saathi/features/chat/application/chat_controller.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_header.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/emergency_card.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/message_bubble.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/offline_banner.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/prescription_photo_review.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/processing_indicator.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/sos_dial_sheet.dart';
import 'package:sehat_saathi/features/chat/presentation/widgets/todays_medicines_card.dart';
import 'package:sehat_saathi/features/directions/application/directions_controller.dart';
import 'package:sehat_saathi/features/directions/application/place_reply.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/nearest_centre_card.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/centre_actions.dart';
import 'package:sehat_saathi/features/facilities/presentation/widgets/service_answer_card.dart';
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

  /// Keep the newest message in view, as the PWA does on every change (VdaTab.tsx:113-117). The list builds its rows
  /// as they come into view, so its end is only an estimate until it has laid them out on the way: when the end moved
  /// meanwhile (a tall card under the newest reply), it goes on, a few times at most. Only the newest call scrolls:
  /// several in one frame would stop each other.
  void _scrollToBottom() {
    final call = ++_scrollCall;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (var step = 0; step < 3; step++) {
        if (call != _scrollCall || !mounted || !_scroll.hasClients) return;
        final position = _scroll.position;
        if ((position.maxScrollExtent - position.pixels).abs() <= 1) return;
        await _scroll.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  int _scrollCall = 0;

  /// A card under the newest message grew once its data came (the way to the nearest centre, "Call 108"): keep it in
  /// view, as a new message is. Not when the patient scrolled up to read: then the list stays where they are.
  bool _followGrowth(SizeChangedLayoutNotification _) {
    if (_scroll.hasClients && _scroll.position.maxScrollExtent - _scroll.position.pixels < _followWithin) {
      _scrollToBottom();
    }
    return true;
  }

  static const _followWithin = 600.0;

  /// The hospital card under a Sehat Saathi reply (not in the PWA), from the rule the voice uses too
  /// ([placeReplyFor]): the centres with a service the patient asked for, a centre they named, or the nearest one the
  /// reply sends them to, each with "Call" and "Show way". Not under an emergency reply: the emergency card has its own.
  Widget? _directionsFor(ChatMessage message, PlaceReply? reply, String lang) {
    final key = ValueKey('directions-${message.id}');
    final card = switch (reply) {
      ServicePlace(:final serviceId) => ServiceAnswerCard(key: key, serviceId: serviceId),
      NamedPlace(:final centre) => NearestCentreHero(
        key: key,
        centre: centre,
        hi: lang == 'hi',
        title: namedCentreTitle(hi: lang == 'hi'),
      ),
      NearestPlace(:final need) => NearestCentreCard(key: key, need: need),
      null => null,
    };
    return card == null ? null : SizeChangedLayoutNotifier(child: card);
  }

  Widget _bubble(
    ChatMessage message,
    int index,
    List<ChatMessage> messages,
    String lang,
    VoiceState voice,
    DirectionsState directions,
  ) {
    final chat = ref.read(chatControllerProvider);
    final emergency = chat.emergency;
    if (message.isUser && emergency?.messageId == message.id) {
      return MessageBubble(
        key: ValueKey(message.id),
        message: message,
        lang: lang,
        isSpeaking: voice.speakingMessageId == message.id,
        onReadAloud: () => _voice.readAloud(message),
        below: EmergencyCard(
          facilities: emergency!.facilities,
          lang: lang,
          onBack: ref.read(chatControllerProvider.notifier).dismissEmergency,
          directions: const SizeChangedLayoutNotifier(child: NearestCentreCard(need: DirectionsNeed.emergency)),
        ),
      );
    }
    final question = index > 0 ? messages[index - 1] : null;
    final reply = placeReplyFor(message, question, nearby: directions.nearby, village: directions.village);
    final below = _directionsFor(message, reply, lang);
    // "सुनें" says what the bubble and the card show (VoiceController.readAloud).
    return MessageBubble(
      key: ValueKey(message.id),
      message: message,
      lang: lang,
      isSpeaking: voice.speakingMessageId == message.id,
      onReadAloud: () => _voice.readAloud(message),
      below: below,
      shortText: below != null && isPlaceList(message) ? placeListLine(lang, named: reply is NamedPlace) : null,
    );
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
    final directions = ref.watch(directionsControllerProvider);
    final medicines = ref.watch(medicineRemindersControllerProvider.select((state) => state.snapshot));
    final reminders = ref.read(medicineRemindersControllerProvider.notifier);
    ref.listen(chatControllerProvider, (_, _) => _scrollToBottom());
    ref.listen(voiceControllerProvider.select((voice) => voice.phase), (_, _) => _scrollToBottom());
    ref.listen(networkStatusProvider, (_, _) => _scrollToBottom());

    final wide = MediaQuery.sizeOf(context).width >= 640;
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
      for (final (index, message) in chat.messages.indexed)
        _bubble(message, index, chat.messages, lang, voice, directions),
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
                child: NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: _followGrowth,
                  child: ListView.separated(
                    controller: _scroll,
                    padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 14, vertical: 14),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 14), // space-y-3.5
                    itemBuilder: (_, index) => items[index],
                  ),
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
