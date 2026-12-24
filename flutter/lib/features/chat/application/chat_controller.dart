import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';
import 'package:sehat_saathi/features/chat/data/session_store.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_chat_texts.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_providers.dart';
import 'package:sehat_saathi/features/prescriptions/application/prescription_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/reminders/application/medicine_reminders_controller.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_models.dart';
import 'package:sehat_saathi/features/reminders/domain/reminder_rules.dart';
import 'package:uuid/uuid.dart';

final chatApiProvider = Provider<ChatApi>((ref) => ChatApi(ref.watch(apiClientProvider)));
final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());
final chatControllerProvider = NotifierProvider<ChatController, ChatState>(ChatController.new);

/// The red emergency card shown under the patient's message that triggered it (PWA App.tsx:1141-1146).
class EmergencyFallback {
  const EmergencyFallback({required this.messageId, required this.facilities});

  final String messageId;
  final List<ClinicalReviewFacility> facilities;
}

class ChatState {
  const ChatState({required this.messages, this.isProcessing = false, this.emergency, this.sessionId});

  final List<ChatMessage> messages;
  final bool isProcessing;
  final EmergencyFallback? emergency;
  final String? sessionId;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? isProcessing,
    EmergencyFallback? Function()? emergency,
    String? Function()? sessionId,
  }) => ChatState(
    messages: messages ?? this.messages,
    isProcessing: isProcessing ?? this.isProcessing,
    emergency: emergency != null ? emergency() : this.emergency,
    sessionId: sessionId != null ? sessionId() : this.sessionId,
  );
}

/// The greeting that opens every chat. It is not from the server and not read aloud (PWA App.tsx:73-79).
ChatMessage welcomeMessage(UserProfile? user, DateTime now) {
  final name = user?.fullName ?? '';
  return ChatMessage(
    id: 'welcome-01',
    sender: 'vda',
    text: name.isNotEmpty
        ? 'Namaste $name ji. I am Sehat Saathi, your health companion. How can I help you today?'
        : 'Namaste ji. I am Sehat Saathi, your health companion. How can I help you today?',
    textHi: name.isNotEmpty
        ? 'नमस्ते $name जी। मैं आपकी सेहत साथी हूँ। आज मैं आपकी क्या मदद कर सकती हूँ?'
        : 'नमस्ते जी। मैं आपकी सेहत साथी हूँ। आज मैं आपकी क्या मदद कर सकती हूँ?',
    timestamp: chatTimestamp(now),
    audioAvailable: true,
  );
}

/// The error bubble after a failed question, with the PWA's exact texts (App.tsx:1161-1177).
ChatMessage turnErrorMessage(Object error, DateTime now) {
  final code = error is VdaApiError ? error.code : null;
  return ChatMessage(
    id: 'backend-unavailable-${now.millisecondsSinceEpoch}',
    sender: 'vda',
    text: switch (code) {
      'REQUEST_TIMEOUT' => 'The connection timed out. Please retry your question.',
      'NETWORK_UNAVAILABLE' => 'The connection was lost. Please retry when connected.',
      _ => 'VDA service is unavailable. Please try again.',
    },
    textHi: switch (code) {
      'REQUEST_TIMEOUT' => 'कनेक्शन का समय समाप्त हो गया। कृपया अपना सवाल फिर पूछें।',
      'NETWORK_UNAVAILABLE' => 'कनेक्शन टूट गया। इंटरनेट आने पर अपना सवाल फिर पूछें।',
      _ => 'VDA सेवा अभी उपलब्ध नहीं है। कृपया फिर प्रयास करें।',
    },
    timestamp: chatTimestamp(now),
  );
}

/// A question that failed on the network, so its Idempotency-Key is reused if the patient sends it again.
class _PendingRetry {
  const _PendingRetry({required this.userId, required this.sessionId, required this.text, required this.key});

  final String userId;
  final String sessionId;
  final String text;
  final String key;
}

/// The chat's logic, copied from the PWA's App.tsx (session start 247-277, recovery 629-719,
/// sending a question 913-1183). One instance per signed-in patient: a new patient resets everything.
class ChatController extends Notifier<ChatState> {
  /// Changes whenever the patient changes, so answers that arrive late for an old patient are dropped.
  int _generation = 0;
  _PendingRetry? _pendingRetry;
  Future<String?>? _sessionInit;
  Future<String>? _recovery;
  String? _recoveryFor;

  static const _recoverableSessionCodes = {'SESSION_EXPIRED', 'SESSION_CLOSED', 'SESSION_NOT_FOUND'};
  static const _retryableCodes = {'REQUEST_TIMEOUT', 'NETWORK_UNAVAILABLE', 'TURN_IN_PROGRESS'};

  @override
  ChatState build() {
    ref.watch(authControllerProvider.select((auth) => auth.user?.id));
    _generation++;
    _pendingRetry = null;
    _sessionInit = null;
    _recovery = null;
    _recoveryFor = null;

    // Keep the greeting's name up to date after a profile edit (App.tsx:312-329).
    ref.listen(authControllerProvider.select((auth) => auth.user?.fullName), (_, _) => _refreshGreeting());

    final user = ref.read(authControllerProvider).user;
    if (user != null) {
      final generation = _generation;
      Future.microtask(() => _initUserSession(user, generation));
    }
    return ChatState(messages: [welcomeMessage(user, DateTime.now())]);
  }

  ChatApi get _api => ref.read(chatApiProvider);
  SessionStore get _store => ref.read(sessionStoreProvider);

  void _refreshGreeting() {
    final user = ref.read(authControllerProvider).user;
    if (state.messages.isEmpty || state.messages.first.id != 'welcome-01') return;
    final greeting = welcomeMessage(user, DateTime.now());
    state = state.copyWith(messages: [greeting, ...state.messages.skip(1)]);
  }

  /// Reuse the saved session, or create one in the patient's language (App.tsx:247-277).
  Future<void> _initUserSession(UserProfile user, int generation) async {
    try {
      final saved = await _store.read(user.id);
      _sessionInit ??= saved != null ? Future.value(saved) : _api.createPatientSession(user.language);
      final sessionId = await _sessionInit!;
      if (generation != _generation || sessionId == null) return;
      await _store.save(user.id, sessionId);
      if (generation != _generation) return;
      state = state.copyWith(sessionId: () => sessionId);
    } catch (error) {
      if (generation != _generation) return;
      if (error is VdaApiError && error.status == 401) {
        await ref.read(authServiceProvider).invalidateAuthentication();
      }
      // KNOWN ISSUE #42 (copied): the failed attempt stays in _sessionInit, so later questions reuse it,
      // fail again and get no answer bubble (App.tsx:251-258, 973-990).
    }
  }

  /// Hides the emergency card ("वापस जाएं").
  void dismissEmergency() => state = state.copyWith(emergency: () => null);

  /// Sends one typed (or chip) question (App.tsx:913-1183).
  Future<void> sendMessage(String userText) async {
    if (state.isProcessing) return;
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final generation = _generation;
    final lang = ref.read(languageProvider);
    String? attemptedKey;

    ref.read(chimePlayerProvider).play('start');
    final now = DateTime.now();
    final userMessage = ChatMessage(
      id: 'user-${now.millisecondsSinceEpoch}',
      sender: 'user',
      text: userText,
      textHi: userText,
      timestamp: chatTimestamp(now),
    );
    // A new question never inherits an earlier emergency card (App.tsx:921-923).
    state = state.copyWith(isProcessing: true, emergency: () => null, messages: [...state.messages, userMessage]);

    // KNOWN ISSUE #56 (not built): here the PWA first lets its reminder set-up conversation answer (App.tsx:948-967).
    // That conversation never starts in the PWA, so nothing is answered here.

    final session = await _sessionForSend(user, lang, generation);
    if (session.failed) return;
    final sessionId = session.sessionId;

    try {
      // After a message the app wrote about the prescription, a short follow-up ("ye kab lena hai?") is a
      // prescription question too (App.tsx:1095-1099).
      ChatMessage? latestAssistant;
      for (final message in state.messages.reversed) {
        if (message.sender == 'vda') {
          latestAssistant = message;
          break;
        }
      }
      final followsLocalPrescriptionAnswer =
          (latestAssistant?.id.startsWith('local-prescription-') ?? false) && isPrescriptionMedicineFollowUp(userText);
      final localSnapshot = await ref.read(medicineRemindersControllerProvider.notifier).reload(user.id);
      if (generation != _generation) return;
      // "Which medicine is pending?", "my streak" and the like are answered from the phone (App.tsx:1103-1111).
      final adherenceAnswer = await ref
          .read(medicineReminderServiceProvider)
          .answerAdherenceQuestion(user.id, userText, lang);
      if (generation != _generation) return;
      if (adherenceAnswer != null) {
        _appendSaathiMessage(adherenceAnswer);
        return;
      }
      // A medicine question asks Sehat Saathi to answer from the verified prescription (App.tsx:1112-1118).
      final prescriptionQuestion =
          classifyPrescriptionMedicineQuery(userText, localSnapshot) != 'NONE' || followsLocalPrescriptionAnswer;
      if (sessionId == null) throw AppException('VDA_SESSION_UNAVAILABLE');
      final pending = _pendingRetry;
      final key =
          pending != null && pending.userId == user.id && pending.sessionId == sessionId && pending.text == userText
          ? pending.key
          : 'turn-${const Uuid().v4()}';
      attemptedKey = key;
      final result = await _processSafeTextTurn(
        userText,
        sessionId,
        key,
        lang,
        user,
        generation,
        prescriptionContextRequired: prescriptionQuestion,
      );
      if (_pendingRetry?.key == key) _pendingRetry = null;
      if (generation != _generation) return;

      // KNOWN ISSUE #1 (copied): a "clinical-review" answer is not shown at all (App.tsx:1140).
      final messages = result.responseType != 'clinical-review' ? [...state.messages, result.message] : state.messages;
      state = state.copyWith(
        messages: messages,
        emergency: () => result.escalationDetected
            ? EmergencyFallback(messageId: userMessage.id, facilities: result.nearbyFacilities)
            : state.emergency,
      );
    } catch (error) {
      if (generation != _generation) return;
      if (error is VdaApiError && error.status == 401) {
        await ref.read(authServiceProvider).invalidateAuthentication();
        return;
      }
      if (attemptedKey != null && sessionId != null && error is VdaApiError && _retryableCodes.contains(error.code)) {
        _pendingRetry = _PendingRetry(userId: user.id, sessionId: sessionId, text: userText, key: attemptedKey);
      } else if (attemptedKey != null) {
        _pendingRetry = null;
      }
      state = state.copyWith(messages: [...state.messages, turnErrorMessage(error, DateTime.now())]);
    } finally {
      if (generation == _generation) state = state.copyWith(isProcessing: false);
    }
  }

  /// The session for a question or an upload, created when there is none yet (App.tsx:969-992).
  /// `failed` means creating it failed: the caller stops with no message, as the PWA does (KNOWN ISSUE #42).
  /// A null `sessionId` without `failed` means the backend address is not configured.
  Future<({bool failed, String? sessionId})> _sessionForSend(UserProfile user, String lang, int generation) async {
    final existing = state.sessionId;
    if (existing != null) return (failed: false, sessionId: existing);
    try {
      _sessionInit ??= _api.createPatientSession(lang);
      final created = await _sessionInit!;
      if (created != null) {
        if (generation != _generation) return (failed: true, sessionId: null);
        await _store.save(user.id, created);
        state = state.copyWith(sessionId: () => created);
      }
      return (failed: false, sessionId: created);
    } catch (error) {
      if (error is VdaApiError && error.status == 401) {
        await ref.read(authServiceProvider).invalidateAuthentication();
      }
      if (generation == _generation) state = state.copyWith(isProcessing: false);
      return (failed: true, sessionId: null);
    }
  }

  /// Sends a prescription photo or file (App.tsx:913-1086, the attachment path).
  ///
  /// The patient's bubble shows the file, then "मैं आपकी पर्ची देख रही हूँ…", the upload (90 s), ONE status check,
  /// and the message for this upload. An upload is never retried and never starts a session recovery.
  /// KNOWN ISSUE #44 (copied): [userText] is shown in the bubble but never sent to Sehat Saathi.
  Future<void> sendPrescription(PrescriptionFile file, String userText) async {
    if (state.isProcessing) return;
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    final generation = _generation;
    final lang = ref.read(languageProvider);

    ref.read(chimePlayerProvider).play('start');
    final now = DateTime.now();
    final userMessage = ChatMessage(
      id: 'user-${now.millisecondsSinceEpoch}',
      sender: 'user',
      text: userText,
      textHi: userText,
      timestamp: chatTimestamp(now),
      attachment: ChatAttachment(
        name: file.name,
        type: file.typeLabel,
        isImage: file.isImage,
        previewBytes: file.isImage ? file.bytes : null,
      ),
    );
    state = state.copyWith(isProcessing: true, emergency: () => null, messages: [...state.messages, userMessage]);
    // An attachment skips the reminder set-up conversation (App.tsx:951-967).

    final session = await _sessionForSend(user, lang, generation);
    if (session.failed) return;
    final sessionId = session.sessionId;

    final prescriptions = ref.read(prescriptionApiProvider);
    final reminders = ref.read(medicineRemindersControllerProvider.notifier);
    PrescriptionRecord? upload;
    PrescriptionReminderDraft? uploadDraft;
    CurrentPrescriptionState? uploadState;
    if (sessionId != null) {
      try {
        // A PROCESSING record on the phone while the upload runs (App.tsx:998-1001).
        await reminders.beginUpload(user.id);
        if (generation != _generation) return;
        _appendSaathiMessage(prescriptionReadingText);
        upload = await prescriptions.upload(sessionId, file);
        if (generation != _generation) return;
        uploadDraft = reminders.draftForUpload(user.id, upload);
        try {
          // The full status check, so it also updates the decision banner (App.tsx:1011).
          uploadState = await ref.read(prescriptionStatusControllerProvider.notifier).refresh(sessionId: sessionId);
        } catch (_) {
          // A failed status check is ignored; the upload message below still shows (App.tsx:1010-1014).
        }
        if (generation != _generation) return;
      } catch (error) {
        try {
          // The PROCESSING record becomes EXTRACTION_FAILED (App.tsx:1017-1020).
          await reminders.uploadFailed(user.id);
        } catch (_) {
          // Not in the PWA: there a failure here leaves the chat waiting forever; here the error still shows.
        }
        if (generation != _generation) return;
        final texts = uploadErrorTexts(error);
        final failedAt = DateTime.now();
        final errorMessage = ChatMessage(
          id: 'upload-err-${failedAt.millisecondsSinceEpoch}',
          sender: 'vda',
          text: texts.text,
          textHi: texts.textHi,
          timestamp: chatTimestamp(failedAt),
        );
        state = state.copyWith(isProcessing: false, messages: [...state.messages, errorMessage]);
        return;
      }
    }

    if (upload == null || uploadDraft == null) {
      _appendSaathiMessage('पर्ची से दवा की जानकारी की पुष्टि नहीं हो सकी। कृपया साफ़ फोटो या PDF फिर से अपलोड करें।');
    } else {
      try {
        // Save the prescription on the phone, then explain the result (App.tsx:1039-1081).
        final snapshot = await reminders.saveUpload(uploadDraft);
        if (generation != _generation) return;
        final content = uploadOutcomeContent(upload, uploadState);
        _appendSaathiMessage(content.text, sections: content.sections);
        if (uploadDraft.verificationStatus == 'VERIFIED' && sessionId != null) {
          await reminders.syncContext(sessionId, snapshot);
          // KNOWN ISSUE #56 (not built): here the PWA offers its reminder set-up conversation (App.tsx:1069-1079).
          // An upload never comes back VERIFIED, so it never does.
        }
      } catch (_) {
        if (generation != _generation) return;
        _appendSaathiMessage('पर्ची की जानकारी अभी समझाई नहीं जा सकी। कृपया थोड़ी देर बाद फिर प्रयास करें।');
      }
    }
    if (generation != _generation) return;
    state = state.copyWith(isProcessing: false);
  }

  /// The chat message when a health worker decides on a prescription, with the banner's text (App.tsx:528-537).
  /// [cursor] is `<id>:<status>:<updatedAt>`, so the message id is the PWA's `prescription-status-<cursor>`.
  /// Read aloud automatically when auto-voice is on, like every new Sehat Saathi message (VoiceController).
  void addPrescriptionStatusMessage(String cursor, String notice) {
    final message = ChatMessage(
      id: 'prescription-status-$cursor',
      sender: 'vda',
      agent: 'medication',
      text: notice,
      textHi: notice,
      timestamp: chatTimestamp(DateTime.now()),
      audioAvailable: true,
    );
    state = state.copyWith(messages: [...state.messages, message]);
  }

  int _localMessageSequence = 0;

  /// A Sehat Saathi message the app writes itself, Hindi in every language (App.tsx:365-387).
  /// Read aloud automatically when auto-voice is on, like every new Sehat Saathi message (VoiceController).
  void _appendSaathiMessage(String textHi, {List<ChatSection> sections = const []}) {
    _localMessageSequence++;
    final now = DateTime.now();
    final kind = sections.isNotEmpty ? 'local-unverified-extraction' : 'local-prescription';
    final message = ChatMessage(
      id: '$kind-${now.millisecondsSinceEpoch}-$_localMessageSequence',
      sender: 'vda',
      agent: 'medication',
      text: textHi,
      textHi: textHi,
      timestamp: chatTimestamp(now),
      audioAvailable: true,
      sections: sections,
    );
    state = state.copyWith(messages: [...state.messages, message]);
  }

  /// One question with exactly one retry, using the same key, after an expired session (App.tsx:691-719).
  /// The retry keeps [prescriptionContextRequired].
  Future<TurnResult> _processSafeTextTurn(
    String text,
    String sessionId,
    String key,
    String lang,
    UserProfile user,
    int generation, {
    bool prescriptionContextRequired = false,
  }) async {
    try {
      return await _api.processQuery(
        text,
        lang: lang,
        sessionId: sessionId,
        prescriptionContextRequired: prescriptionContextRequired,
        idempotencyKey: key,
      );
    } on VdaApiError catch (error) {
      if (error.status == 401) {
        await ref.read(authServiceProvider).invalidateAuthentication();
        rethrow;
      }
      if (!_recoverableSessionCodes.contains(error.code)) rethrow;
      final replacement = await _recoverConversationSession(sessionId, user, generation);
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      return _api.processQuery(
        text,
        lang: lang,
        sessionId: replacement,
        prescriptionContextRequired: prescriptionContextRequired,
        idempotencyKey: key,
      );
    }
  }

  /// Finds or creates a working session after the server rejected [failedSessionId] (App.tsx:629-685).
  Future<String> _recoverConversationSession(String failedSessionId, UserProfile user, int generation) {
    final running = _recovery;
    if (running != null && _recoveryFor == failedSessionId) return running;

    Future<String> recover() async {
      final stored = await _store.read(user.id);
      if (stored != null && stored != failedSessionId) {
        if (generation == _generation) state = state.copyWith(sessionId: () => stored);
        return stored;
      }
      await _store.remove(user.id);
      if (generation == _generation && state.sessionId == failedSessionId) {
        state = state.copyWith(sessionId: () => null);
      }
      // The new session must be told about the verified plan again (App.tsx:655-656).
      ref.read(medicineRemindersControllerProvider.notifier).resetContextSync();
      final replacement = await _api.createPatientSession(user.language);
      if (replacement == null) throw AppException('VDA_SESSION_UNAVAILABLE');
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      await _store.save(user.id, replacement);
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      state = state.copyWith(sessionId: () => replacement);
      _sessionInit = Future.value(replacement);
      // Check the prescription status for the new session (App.tsx:675).
      // KNOWN ISSUE #48 (copied): if this check fails, the whole recovery fails, so the question gets an error
      // bubble although the new session works (the next question uses it).
      await ref.read(prescriptionStatusControllerProvider.notifier).refresh(sessionId: replacement);
      return replacement;
    }

    final recovery = recover();
    _recovery = recovery;
    _recoveryFor = failedSessionId;
    return recovery.whenComplete(() {
      if (identical(_recovery, recovery)) {
        _recovery = null;
        _recoveryFor = null;
      }
    });
  }
}
