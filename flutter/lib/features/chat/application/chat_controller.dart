import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_exceptions.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';
import 'package:sehat_saathi/features/chat/data/session_store.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/medicines/application/medicine_questions.dart';
import 'package:sehat_saathi/features/medicines/application/medicines_controller.dart';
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

    // "Which medicine is pending?" and the like are answered by the app from the server's Today view, with no
    // question to Sehat Saathi and no session needed (the PWA answered them from the phone's reminders).
    final medicineQuestion = classifyMedicineQuestion(userText);
    if (medicineQuestion != null) {
      await _answerMedicineQuestion(medicineQuestion, userText, lang, generation);
      return;
    }

    final session = await _sessionForSend(user, lang, generation);
    if (session.failed) return;
    final sessionId = session.sessionId;

    try {
      // The PWA flagged medicine questions so Sehat Saathi answered from the prescription it was told about
      // (`prescription_context_required`, App.tsx:1112-1118). The chat server reads only the earlier prescription
      // feature, which this app no longer uses, so the flag is never sent: it would answer "not in your
      // prescription". Answering from the approved plan needs a server change (28 Dec 2026, to raise).
      if (sessionId == null) throw AppException('VDA_SESSION_UNAVAILABLE');
      final pending = _pendingRetry;
      final key =
          pending != null && pending.userId == user.id && pending.sessionId == sessionId && pending.text == userText
          ? pending.key
          : 'turn-${const Uuid().v4()}';
      attemptedKey = key;
      final result = await _processSafeTextTurn(userText, sessionId, key, lang, user, generation);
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

  int _localMessageSequence = 0;

  /// Answers a medicine question from the server's Today view (loaded again first for "pending").
  Future<void> _answerMedicineQuestion(MedicineQuestion question, String userText, String lang, int generation) async {
    try {
      if (question == MedicineQuestion.pending || question == MedicineQuestion.schedule) {
        await ref.read(medicinesControllerProvider.notifier).load();
      }
      if (generation != _generation) return;
      final medicines = ref.read(medicinesControllerProvider);
      final answer = answerMedicineQuestion(
        question,
        userText,
        lang: lang,
        plan: medicines.plan,
        today: medicines.today,
      );
      _localMessageSequence++;
      final now = DateTime.now();
      // Read aloud automatically when auto-voice is on, like every new Sehat Saathi message (VoiceController).
      final message = ChatMessage(
        id: 'local-medicine-${now.millisecondsSinceEpoch}-$_localMessageSequence',
        sender: 'vda',
        agent: 'medication',
        text: answer,
        textHi: answer,
        timestamp: chatTimestamp(now),
        audioAvailable: true,
      );
      state = state.copyWith(messages: [...state.messages, message]);
    } finally {
      if (generation == _generation) state = state.copyWith(isProcessing: false);
    }
  }

  /// One question with exactly one retry, using the same key, after an expired session (App.tsx:691-719).
  Future<TurnResult> _processSafeTextTurn(
    String text,
    String sessionId,
    String key,
    String lang,
    UserProfile user,
    int generation,
  ) async {
    try {
      return await _api.processQuery(text, lang: lang, sessionId: sessionId, idempotencyKey: key);
    } on VdaApiError catch (error) {
      if (error.status == 401) {
        await ref.read(authServiceProvider).invalidateAuthentication();
        rethrow;
      }
      if (!_recoverableSessionCodes.contains(error.code)) rethrow;
      final replacement = await _recoverConversationSession(sessionId, user, generation);
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      return _api.processQuery(text, lang: lang, sessionId: replacement, idempotencyKey: key);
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
      final replacement = await _api.createPatientSession(user.language);
      if (replacement == null) throw AppException('VDA_SESSION_UNAVAILABLE');
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      await _store.save(user.id, replacement);
      if (generation != _generation) throw AppException('AUTH_OPERATION_SUPERSEDED');
      state = state.copyWith(sessionId: () => replacement);
      _sessionInit = Future.value(replacement);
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
