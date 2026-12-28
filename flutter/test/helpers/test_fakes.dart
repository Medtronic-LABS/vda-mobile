import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:sehat_saathi/app/language_controller.dart';
import 'package:sehat_saathi/core/audio/chime_player.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/application/auth_controller.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/data/token_storage.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';
import 'package:sehat_saathi/features/chat/data/session_store.dart';
import 'package:sehat_saathi/features/chat/domain/chat_models.dart';
import 'package:sehat_saathi/features/directions/data/directions_api.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/facilities/data/device_location.dart';
import 'package:sehat_saathi/features/facilities/data/facilities_api.dart';
import 'package:sehat_saathi/features/facilities/domain/facility_models.dart';
import 'package:sehat_saathi/features/prescriptions/application/rx_status_controller.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_api.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_camera.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_file_picker.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_status_store.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_api.dart';
import 'package:sehat_saathi/features/prescriptions/data/rx_approval_store.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_notifications.dart';
import 'package:sehat_saathi/features/reminders/data/reminder_store_storage.dart';
import 'package:sehat_saathi/features/voice/data/speech_player.dart';
import 'package:sehat_saathi/features/voice/data/voice_api.dart';
import 'package:sehat_saathi/features/voice/data/voice_recorder.dart';

/// Lets async work (microtasks and zero timers) finish in plain unit tests.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A fixed UI language for tests.
class FixedLanguageController extends LanguageController {
  FixedLanguageController(this.initial);

  final String initial;

  @override
  String build() => initial;
}

/// An auth controller that is already signed in, with no storage or network.
class SignedInAuthController extends AuthController {
  SignedInAuthController(this.user);

  final UserProfile user;

  @override
  AuthState build() => AuthState(AuthPhase.signedIn, user);
}

/// Keeps chat sessions in memory instead of phone storage.
class MemorySessionStore extends SessionStore {
  final Map<String, String> saved = {};

  @override
  Future<String?> read(String userId) async => saved[userId];

  @override
  Future<void> save(String userId, String sessionId) async => saved[userId] = sessionId;

  @override
  Future<void> remove(String userId) async => saved.remove(userId);
}

/// One recorded question sent to [FakeChatApi].
/// [prescriptionContext] is `prescription_context_required`.
typedef SentTurn = ({String text, String sessionId, String? key, String lang, bool prescriptionContext});

/// A chat server for tests: answers at once, records every call, and can be scripted per question.
class FakeChatApi extends ChatApi {
  FakeChatApi() : super(ApiClient(''));

  /// Session ids handed out by createPatientSession, in order.
  final List<String> sessionIds = ['session-1', 'session-2', 'session-3'];
  final List<String> sessionLocales = [];
  final List<SentTurn> turns = [];

  /// Decides each answer; the default is a normal answer that repeats the question.
  FutureOr<TurnResult> Function(SentTurn turn)? onTurn;

  @override
  Future<String?> createPatientSession(String locale) async {
    sessionLocales.add(locale);
    return sessionIds.removeAt(0);
  }

  @override
  Future<TurnResult> processQuery(
    String query, {
    required String lang,
    String? sessionId,
    bool prescriptionContextRequired = false,
    String? idempotencyKey,
  }) async {
    final turn = (
      text: query,
      sessionId: sessionId ?? '',
      key: idempotencyKey,
      lang: lang,
      prescriptionContext: prescriptionContextRequired,
    );
    turns.add(turn);
    return (onTurn ?? (t) => answerFor('Answer: ${t.text}'))(turn);
  }
}

/// A normal (or emergency, or clinical-review) answer for scripted tests.
TurnResult answerFor(
  String text, {
  String responseType = 'answer',
  bool escalation = false,
  String? provenance,
  List<ClinicalReviewFacility> facilities = const [],
}) => TurnResult(
  message: ChatMessage(
    id: 'turn-msg-${text.hashCode}',
    sender: 'vda',
    text: text,
    textHi: text,
    timestamp: '10:00 am',
    isEscalationTrigger: escalation,
    provenance: provenance,
    audioAvailable: true,
  ),
  escalationDetected: escalation,
  responseType: responseType,
  nearbyFacilities: facilities,
);

/// Answers HTTP calls without a network. The handler decides the reply for each request (it may wait).
class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions request) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return await handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonReply(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

/// Keeps credentials in memory instead of the phone's secure storage.
class MemoryTokenStorage extends TokenStorage {
  StoredCredentials? saved;

  @override
  Future<StoredCredentials?> getCredentials() async => saved;

  @override
  Future<void> setCredentials(StoredCredentials credentials) async => saved = credentials;

  @override
  Future<void> remove() async => saved = null;
}

class RecordingChimePlayer implements ChimePlayer {
  final List<String> played = [];

  @override
  void play(String type) => played.add(type);
}

/// A patient as `GET /rx/patient/me` sends it (made-up test data). The server's ids are numbers; [id] is sent as
/// given, so 'user-1' stays readable in tests.
Map<String, dynamic> userJson({Object id = 'user-1', String language = 'hi', bool profileComplete = true}) => {
  'id': id,
  'name': 'Test Patient',
  'phone': '9000000001',
  'age': 45,
  'gender': 'male',
  'state': 'Haryana',
  'district': 'Faridabad',
  'language': language,
  'abha_number': null,
  'profile_complete': profileComplete,
};

/// The answer to `POST /rx/patient/login` and `/signup`.
Map<String, dynamic> authJson({String token = 'access-1', Object? userId}) => {
  'token': token,
  'patient': userJson(id: userId ?? 'user-1'),
};

/// A login service for screen tests: answers at once, no network. Records what it was asked.
class FakeAuthService extends AuthService {
  FakeAuthService() : this._(ApiClient(''));

  FakeAuthService._(ApiClient client) : super(api: AuthApi(client), client: client, storage: MemoryTokenStorage());

  final List<(String phone, String mpin)> logins = [];
  final List<SignupRequest> signups = [];

  /// Set to false to test the "login not saved securely" banner.
  bool persisted = true;

  @override
  bool get isSessionPersisted => persisted;

  /// When set, login fails with this error (for example the server refusing a wrong MPIN).
  Object? loginError;

  @override
  Future<UserProfile> login(String phone, String mpin) async {
    logins.add((phone, mpin));
    final error = loginError;
    if (error != null) throw error;
    return UserProfile.fromJson(userJson());
  }

  /// When set, sign-up fails with this error (for example a number already registered).
  Object? signupError;

  @override
  Future<UserProfile> signup(SignupRequest request) async {
    signups.add(request);
    final error = signupError;
    if (error != null) throw error;
    return UserProfile.fromJson(userJson());
  }

  final List<(String current, String next)> mpinChanges = [];

  /// When set, changing the MPIN fails with this error.
  Object? changeMpinError;

  @override
  Future<void> changeMpin(String current, String next) async {
    mpinChanges.add((current, next));
    final error = changeMpinError;
    if (error != null) throw error;
  }

  /// True once something signed the patient out (for example after a 401).
  bool invalidated = false;

  @override
  Future<void> invalidateAuthentication() async => invalidated = true;

  final List<ProfileUpdate> profileUpdates = [];

  /// When set, a profile save fails with this error.
  Object? updateError;

  /// When set, a profile save waits for it (to see "Saving...").
  Completer<void>? updateGate;

  @override
  Future<UserProfile> updateProfile(ProfileUpdate update) async {
    profileUpdates.add(update);
    await updateGate?.future;
    final error = updateError;
    if (error != null) throw error;
    return UserProfile.fromJson({...userJson(), ...update.toJson()});
  }

  /// How often the profile was read again (the app came back to the front).
  int profileRefreshes = 0;

  /// When set, reading the profile again fails with this error.
  Object? refreshProfileError;

  @override
  Future<UserProfile?> refreshProfile() async {
    profileRefreshes++;
    final error = refreshProfileError;
    if (error != null) throw error;
    return null;
  }

  int logouts = 0;

  /// When set, logout fails with this error.
  Object? logoutError;

  @override
  Future<void> logout() async {
    logouts++;
    final error = logoutError;
    if (error != null) throw error;
  }
}

/// An AuthService wired to a fake network and in-memory storage.
class TestAuthSetup {
  TestAuthSetup(FutureOr<ResponseBody> Function(RequestOptions request) handler) : adapter = FakeHttpAdapter(handler) {
    client = ApiClient('http://test', dio: Dio()..httpClientAdapter = adapter);
    service = AuthService(
      api: AuthApi(client),
      client: client,
      storage: storage,
      suspendReminderAlarms: (patientId) async => suspendedAlarms.add((patientId, adapter.requests.length)),
    );
  }

  /// Each patient whose medicine alarms were stopped, with the number of server calls made before that.
  final List<(String, int)> suspendedAlarms = [];

  final FakeHttpAdapter adapter;
  final MemoryTokenStorage storage = MemoryTokenStorage();
  late final ApiClient client;
  late final AuthService service;
}

/// A prescription service with no network: records uploads and answers from [onUpload] / [onCurrent].
class FakePrescriptionApi extends PrescriptionApi {
  FakePrescriptionApi() : super(ApiClient(''));

  final List<({String sessionId, PrescriptionFile file})> uploads = [];
  PrescriptionRecord Function(PrescriptionFile file) onUpload = (_) =>
      const PrescriptionRecord(id: 'rec-1', extractionStatus: 'EXTRACTED', verificationStatus: 'PENDING_VERIFICATION');
  FutureOr<CurrentPrescriptionState> Function() onCurrent = () => const CurrentPrescriptionState();
  int statusChecks = 0;

  /// The session of each status check, in order.
  final List<String> statusSessionIds = [];

  @override
  Future<PrescriptionRecord> upload(String sessionId, PrescriptionFile file) async {
    uploads.add((sessionId: sessionId, file: file));
    return onUpload(file);
  }

  @override
  Future<CurrentPrescriptionState> current(String sessionId) async {
    statusChecks++;
    statusSessionIds.add(sessionId);
    return onCurrent();
  }

  /// Each `/prescription-context` call, in order.
  final List<
    ({String sessionId, String recordId, int planRevision, List<({String medicineName, List<String> times})> reminders})
  >
  contextCalls = [];

  /// Set to make `/prescription-context` fail.
  Object? contextError;

  @override
  Future<void> refreshContext(
    String sessionId,
    String recordId,
    int planRevision,
    List<({String medicineName, List<String> times})> reminders,
  ) async {
    contextCalls.add((sessionId: sessionId, recordId: recordId, planRevision: planRevision, reminders: reminders));
    final error = contextError;
    if (error != null) throw error;
  }
}

/// Keeps the reminder store in memory instead of phone storage.
class MemoryReminderStoreStorage extends ReminderStoreStorage {
  MemoryReminderStoreStorage([this.value]);

  String? value;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    writes++;
    this.value = value;
  }
}

/// Records alarms instead of scheduling them on a phone.
class FakeReminderNotifications implements ReminderNotifications {
  FakeReminderNotifications({this.supported = true, this.granted = true, this.grantOnRequest = true});

  @override
  final bool supported;
  bool granted;
  bool grantOnRequest;
  int permissionRequests = 0;

  /// Alarms waiting, by id.
  final Map<int, ReminderAlarm> scheduled = {};
  final List<List<int>> cancelCalls = [];
  final List<List<ReminderAlarm>> scheduleCalls = [];

  @override
  Future<bool> isPermissionGranted() async => granted;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    granted = grantOnRequest;
    return granted;
  }

  @override
  Future<void> cancel(List<int> ids) async {
    cancelCalls.add(ids);
    ids.forEach(scheduled.remove);
  }

  @override
  Future<void> schedule(List<ReminderAlarm> alarms) async {
    scheduleCalls.add(alarms);
    for (final alarm in alarms) {
      scheduled[alarm.id] = alarm;
    }
  }

  @override
  Future<List<PendingReminderAlarm>> pending() async => [
    for (final alarm in scheduled.values) PendingReminderAlarm(id: alarm.id, patientId: alarm.patientId),
  ];

  /// Who is listening for alarm taps, and how many times listening started.
  final List<void Function(ReminderAlarmResponse response)> listeners = [];
  int listenCalls = 0;

  /// Set to make [listen] fail, as when the phone's notification system cannot be set up.
  Object? listenError;

  @override
  Future<void Function()> listen(void Function(ReminderAlarmResponse response) onResponse) async {
    listenCalls++;
    if (listenError != null) throw listenError!;
    listeners.add(onResponse);
    return () => listeners.remove(onResponse);
  }

  /// The patient taps an alarm ([actionId] null) or one of its buttons.
  void tap(String? actionId, {required String patientId, required String reminderId, required String time}) {
    final response = ReminderAlarmResponse(
      actionId: actionId,
      patientId: patientId,
      reminderId: reminderId,
      scheduledTime: time,
    );
    for (final listener in [...listeners]) {
      listener(response);
    }
  }
}

/// A verified medicine as the backend sends it in a verified plan.
PrescriptionMedicine verifiedMedicine(
  String name, {
  String? strength = '5 mg',
  String? frequency = 'once daily',
  String? timing,
  String? confidence = 'WORKER_VERIFIED',
}) => PrescriptionMedicine(
  medicationName: name,
  strength: strength,
  frequency: frequency,
  timing: timing,
  confidence: confidence,
);

/// A verified, active plan as the status reply's `activePlan`.
PrescriptionRecord verifiedPlan({
  String id = 'rec-1',
  int planRevision = 1,
  String? updatedAt = '2026-12-09T10:00:00Z',
  List<PrescriptionMedicine>? medications,
}) => PrescriptionRecord(
  id: id,
  extractionStatus: 'EXTRACTED',
  verificationStatus: 'VERIFIED',
  activePlan: true,
  planRevision: planRevision,
  updatedAt: updatedAt,
  medications: medications ?? [verifiedMedicine('Amlodipine'), verifiedMedicine('Metformin', frequency: 'twice daily')],
);

/// Keeps the prescription status and notice in memory instead of phone storage.
class MemoryPrescriptionStatusStore extends PrescriptionStatusStore {
  final Map<String, String> cursors = {};
  final Map<String, String> notices = {};

  @override
  Future<String?> readCursor(String userId) async => cursors[userId];

  @override
  Future<void> saveCursor(String userId, String cursor) async => cursors[userId] = cursor;

  @override
  Future<String?> readNotice(String userId) async => notices[userId];

  @override
  Future<void> saveNotice(String userId, String notice) async => notices[userId] = notice;

  @override
  Future<void> removeNotice(String userId) async => notices.remove(userId);
}

/// A status reply whose newest submission has [status], for status-check tests.
CurrentPrescriptionState statusReply(
  String status, {
  String id = 'rec-1',
  String? updatedAt = '2026-12-09T10:00:00Z',
}) => CurrentPrescriptionState(
  latestSubmission: PrescriptionSubmission(
    id: id,
    extractionStatus: 'EXTRACTED',
    verificationStatus: status,
    updatedAt: updatedAt,
  ),
);

/// A file chooser that returns [next] instead of opening a dialog.
class FakePrescriptionFilePicker extends PrescriptionFilePicker {
  FakePrescriptionFilePicker();

  PickedPrescription? next;

  @override
  Future<PickedPrescription?> pick() async => next;
}

/// A valid 1 x 1 PNG, so image thumbnails can be drawn in widget tests.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// A picked file that reports [size] bytes. An image reads as [tinyPng]; anything else as [size] zero bytes.
PickedPrescription pickedFile(String name, String mimeType, {int size = 2048}) => PickedPrescription(
  name: name,
  mimeType: mimeType,
  size: size,
  readBytes: () async => mimeType.startsWith('image/') ? tinyPng : Uint8List(size),
);

/// A real JPEG of [width] x [height], as a phone camera would return it.
Uint8List cameraJpeg({int width = 40, int height = 30}) => img.encodeJpg(img.Image(width: width, height: height));

/// A camera that returns scripted results instead of opening the phone's camera app.
class FakePrescriptionCamera implements PrescriptionCamera {
  /// What the next photo is: photo bytes, null (the camera was closed without a photo), or an exception to throw.
  Object? next;

  /// What [retrieveLostPhoto] gives: photo bytes, null, or an exception to throw.
  Object? lost;

  /// When set, [takePhoto] waits for it, so a test can look at the "opening" state.
  Completer<Uint8List?>? pending;

  int takeCalls = 0;

  @override
  Future<Uint8List?> takePhoto() async {
    takeCalls++;
    if (pending case final wait?) return wait.future;
    return _result(next);
  }

  @override
  Future<Uint8List?> retrieveLostPhoto() async => _result(lost);

  static Uint8List? _result(Object? value) {
    if (value is Exception) throw value;
    return value as Uint8List?;
  }
}

/// Prepares a camera photo at once, without the background isolate, for widget tests.
/// The photo shows as [tinyPng] so the review screen can draw it.
Future<PrescriptionFile> instantPhotoFile(Uint8List photo) async =>
    PrescriptionFile(bytes: tinyPng, name: 'prescription-1700000000000.jpg', mimeType: 'image/jpeg');

/// A hospitals and schemes service with no network: answers from [onFacilities] / [onSchemes] and counts the calls.
class FakeFacilitiesApi extends FacilitiesApi {
  FakeFacilitiesApi() : super(ApiClient(''));

  FutureOr<FacilityDirectory> Function() onFacilities = () => const FacilityDirectory();
  FutureOr<SchemeDirectory> Function() onSchemes = () => const SchemeDirectory();
  int facilityCalls = 0;
  int schemeCalls = 0;

  /// The position sent with each facilities call (null: none).
  final List<RoundedPosition?> sentNear = [];

  @override
  Future<FacilityDirectory> facilities({RoundedPosition? near}) async {
    facilityCalls++;
    sentNear.add(near);
    return onFacilities();
  }

  @override
  Future<SchemeDirectory> schemes() async {
    schemeCalls++;
    return onSchemes();
  }
}

/// The phone's position for tests: [position] (null: none), and each call's `ask`.
class FakeDeviceLocation implements DeviceLocation {
  FakeDeviceLocation([this.position]);

  RoundedPosition? position;
  final List<bool> asks = [];

  /// Why there is no position while [position] is null (no permission yet, by default).
  LocationProblem without = LocationProblem.notAllowed;

  /// The patient says "Allow" when Android asks: [position] becomes this.
  RoundedPosition? onAllow;

  /// The settings screens opened, in order.
  final List<LocationProblem> settingsOpened = [];

  @override
  bool get asked => asks.contains(true);

  @override
  LocationProblem? get problem => position == null ? without : null;

  @override
  Future<RoundedPosition?> current({required bool ask}) async {
    asks.add(ask);
    if (ask && onAllow != null) position = onAllow;
    return position;
  }

  @override
  Future<void> openSettings(LocationProblem problem) async => settingsOpened.add(problem);
}

/// The microphone for tests. [stop] returns [audio]; [startFailure] makes [start] fail.
class FakeVoiceRecorder implements VoiceRecorder {
  final List<String> calls = [];
  RecorderFailure? startFailure;
  RecordedAudio? audio = (bytes: Uint8List(4096), mimeType: 'audio/mp4');

  /// When set, [start] waits for it (the permission question still open).
  Completer<void>? startGate;

  @override
  Future<void> start() async {
    calls.add('start');
    if (startGate case final gate?) await gate.future;
    if (startFailure case final reason?) throw VoiceRecorderException(reason);
  }

  @override
  Future<RecordedAudio?> stop() async {
    calls.add('stop');
    return audio;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');
}

/// One piece of audio given to [FakeSpeechPlayer].
class FakePlayback {
  FakePlayback(this.audio, this.rate, this.onPlaying);

  final Uint8List audio;
  final double rate;
  final void Function() onPlaying;
  final Completer<void> done = Completer<void>();

  /// The sound starts.
  void start() => onPlaying();

  /// The sound reaches its end.
  void finish() {
    if (!done.isCompleted) done.complete();
  }

  /// The player cannot play it.
  void fail() {
    if (!done.isCompleted) done.completeError(StateError('cannot play'));
  }
}

/// The audio player for tests: every piece waits until the test finishes it.
class FakeSpeechPlayer implements SpeechPlayer {
  final List<FakePlayback> playbacks = [];
  int stops = 0;

  FakePlayback get current => playbacks.last;

  @override
  Future<void> play(Uint8List audio, {required double rate, required void Function() onPlaying}) {
    final playback = FakePlayback(audio, rate, onPlaying);
    playbacks.add(playback);
    return playback.done.future;
  }

  @override
  void stop() {
    stops++;
    for (final playback in playbacks) {
      playback.finish();
    }
  }
}

/// The voice server for tests. Records every call; the handlers decide the replies.
class FakeVoiceApi extends VoiceApi {
  FakeVoiceApi() : super(ApiClient(''));

  final List<({int bytes, String mimeType, String lang, int? durationMs})> transcribed = [];
  final List<({String text, String lang})> synthesized = [];

  FutureOr<String> Function() onTranscribe = () => 'what is my dose';
  FutureOr<Uint8List> Function(String text) onSynthesize = (text) => Uint8List.fromList(utf8.encode(text));

  @override
  Future<String> transcribe(RecordedAudio audio, String lang, {int? durationMs}) async {
    transcribed.add((bytes: audio.bytes.length, mimeType: audio.mimeType, lang: lang, durationMs: durationMs));
    return onTranscribe();
  }

  @override
  Future<Uint8List> synthesize(String text, String lang) async {
    synthesized.add((text: text, lang: lang));
    return onSynthesize(text);
  }
}

/// The directions server for tests. Records every call; the handlers decide the replies.
class FakeDirectionsApi extends DirectionsApi {
  FakeDirectionsApi() : super(ApiClient('http://backend.test'));

  FutureOr<NearbyCentres> Function(String villageCode) onNearby = (villageCode) => const NearbyCentres();
  FutureOr<DirectionsAnswer> Function(DirectionsNeed need, String? facilityId) onDirections = (need, facilityId) =>
      throw StateError('no answer set');

  final List<String> nearbyAsked = [];

  /// The village at the phone's position (null: none found).
  FutureOr<DirectionsVillage?> Function(RoundedPosition position) onLocate = (position) => null;
  final List<RoundedPosition> located = [];

  @override
  Future<DirectionsVillage?> locate(RoundedPosition position) async {
    located.add(position);
    return onLocate(position);
  }

  final List<({DirectionsNeed need, String villageCode, String? facilityId, bool includePrivate})> asked = [];

  @override
  Future<NearbyCentres> nearby(String villageCode) async {
    nearbyAsked.add(villageCode);
    return onNearby(villageCode);
  }

  @override
  Future<DirectionsAnswer> directions({
    required DirectionsNeed need,
    required String villageCode,
    String? facilityId,
    bool includePrivate = false,
  }) async {
    asked.add((need: need, villageCode: villageCode, facilityId: facilityId, includePrivate: includePrivate));
    return onDirections(need, facilityId);
  }
}

/// The prescription reader with no network: answers from [onUpload] / [onStatus] (a value, or an exception to throw)
/// and records the calls.
class FakeRxApi extends RxApi {
  FakeRxApi({bool? approved = true}) : super(ApiClient('')) {
    onStatus = () => RxStatus(approved: approved, photos: const []);
  }

  final List<PrescriptionFile> uploads = [];
  FutureOr<RxUploadResult> Function(PrescriptionFile photo) onUpload = (_) => const RxUploaded(7);
  late FutureOr<RxStatus> Function() onStatus;

  /// When set, [upload] waits for it, so a test can look at the "sending" state.
  Completer<void>? pendingUpload;
  int statusCalls = 0;

  @override
  Future<RxUploadResult> upload(PrescriptionFile photo) async {
    uploads.add(photo);
    if (pendingUpload case final wait?) await wait.future;
    return onUpload(photo);
  }

  @override
  Future<RxStatus> status() async {
    statusCalls++;
    return onStatus();
  }
}

/// The approval flag in memory, per user.
class MemoryRxApprovalStore extends RxApprovalStore {
  MemoryRxApprovalStore([Set<String>? approved]) : approved = approved ?? {};

  final Set<String> approved;

  @override
  Future<bool> read(String userId) async => approved.contains(userId);

  @override
  Future<void> save(String userId) async => approved.add(userId);

  @override
  Future<void> remove(String userId) async => approved.remove(userId);
}

/// A prescription status that never asks the server, for screens whose tests are not about the approval lock.
class FixedRxStatusController extends RxStatusController {
  FixedRxStatusController({this.approved = true});

  final bool? approved;

  @override
  RxStatusState build() => RxStatusState(approved: approved);

  @override
  Future<void> start() async {}

  @override
  Future<void> loadRemembered() async {}

  @override
  Future<void> refresh() async {}
}
