/// What the backend's prescription reader (`app/modules/rx`, `/api/v1/rx/...`) tells the patient app.
///
/// The patient only ever sees a photo's state, never the prescription's contents: names and medicines are shown
/// to the ANM / MO on the review screen, not to the patient (`rx/router.py` `PATIENT_STATUS`).
library;

/// A photo's state as the patient sees it (`PATIENT_STATUS` in `rx/router.py`).
enum RxPhotoState {
  /// Received and being read or checked (`uploaded`, `masking`, `reading`, `awaiting_verification`, `not_sent`,
  /// `failed`): for the patient these all mean "waiting to be checked".
  received,

  /// The ANM / MO approved it (`verified`).
  checked,

  /// The ANM / MO asked for a clearer photo (`clearer_photo_requested`).
  sendClearer,

  /// The prescription could not be used (`rejected`): the patient should talk to their ANM.
  talkToAnm;

  /// An unknown or missing state counts as [received]: still with the health team, nothing for the patient to do.
  static RxPhotoState parse(Object? value) => switch (value) {
    'checked' => checked,
    'send_clearer' => sendClearer,
    'talk_to_anm' => talkToAnm,
    _ => received,
  };
}

/// Why the server refused a photo before storing it (`_quality` in `rx/pipeline.py`).
enum RxPhotoProblem {
  tooSmall,
  tooDark,
  tooBright,
  blurred;

  /// Null for a problem this app version does not know; the general "not clear" message still shows.
  static RxPhotoProblem? parse(Object? value) => switch (value) {
    'too_small' => tooSmall,
    'too_dark' => tooDark,
    'too_bright' => tooBright,
    'blurred' => blurred,
    _ => null,
  };
}

/// The answer to a photo upload (`POST /api/v1/rx/uploads`).
sealed class RxUploadResult {
  const RxUploadResult();

  /// `{"status": "uploaded", "id": 123}` or `{"status": "retake", "problems": ["blurred"]}`.
  /// Throws [FormatException] for anything else, so a changed answer is never shown as a success.
  factory RxUploadResult.fromJson(Object? json) {
    if (json is Map) {
      final status = json['status'];
      if (status == 'uploaded') return RxUploaded(_intOrNull(json['id']));
      if (status == 'retake') {
        final raw = json['problems'];
        final problems = <RxPhotoProblem>[
          if (raw is List)
            for (final item in raw) ?RxPhotoProblem.parse(item),
        ];
        return RxRetake(problems.toSet().toList());
      }
    }
    throw const FormatException('Unexpected answer to the prescription photo upload');
  }
}

/// The photo was stored and queued for reading and checking.
class RxUploaded extends RxUploadResult {
  const RxUploaded(this.id);

  /// The prescription's id on the server, used to find this photo in the status list. Null if the server left it out.
  final int? id;
}

/// The photo was not clear enough and was not stored: the patient takes it again.
class RxRetake extends RxUploadResult {
  const RxRetake(this.problems);

  /// The known problems, each once, in the server's order. May be empty.
  final List<RxPhotoProblem> problems;
}

/// One of the patient's recent photos in the status list.
class RxRecentPhoto {
  const RxRecentPhoto({required this.state, this.id, this.uploadedAt, this.note, this.active = false});

  /// The prescription's id, when the server sends it (needed to match the photo just sent).
  final int? id;

  /// When it was uploaded, as the server says (never the phone's clock).
  final DateTime? uploadedAt;
  final RxPhotoState state;

  /// The ANM's note, only when the photo could not be used or a clearer one was asked for. Never empty.
  final String? note;

  /// This prescription is the patient's current plan (the newest one the ANM approved).
  final bool active;
}

/// The patient's prescription status: whether a CHO has approved a prescription, and the recent photos.
class RxStatus {
  const RxStatus({required this.approved, required this.photos});

  /// The server lists at most this many photos ([RxStatus.fromJson]).
  static const listLimit = 20;

  /// True when one of the patient's prescriptions is the current plan (approved by the ANM): the medicines,
  /// reminders and chat open. Null when it cannot be told from the list alone (see [RxStatus.fromJson]).
  final bool? approved;

  /// Newest first.
  final List<RxRecentPhoto> photos;

  RxRecentPhoto? get latest => photos.isEmpty ? null : photos.first;

  RxStatus withApproved(bool approved) => RxStatus(approved: approved, photos: photos);

  /// `GET /api/v1/rx/patient/prescriptions`: the patient's last 20 photos, newest first,
  /// `[{"id": 41, "uploaded_at": "2026-12-28T10:02:11+05:30", "state": "received", "note": null, "active": false}]`.
  ///
  /// Only an approved prescription is ever `active` (the newest approved one is the plan, `_verify` in
  /// `rx/router.py`), so an `active` photo means approved, and a shorter list with none means not approved. A full
  /// list with none `active` gives null: the plan may be an older photo past the last 20, so [RxApi.status] asks
  /// `/rx/patient/plan`. Items that are not objects are skipped.
  /// Throws [FormatException] when the answer is not a list.
  factory RxStatus.fromJson(Object? json) {
    if (json is! List) throw const FormatException('Unexpected answer to the prescription photo status');
    final photos = [
      for (final item in json)
        if (item is Map)
          RxRecentPhoto(
            id: _intOrNull(item['id']),
            uploadedAt: item['uploaded_at'] is String ? DateTime.tryParse(item['uploaded_at'] as String) : null,
            state: RxPhotoState.parse(item['state']),
            note: switch (item['note']) {
              final String note when note.trim().isNotEmpty => note.trim(),
              _ => null,
            },
            active: item['active'] == true,
          ),
    ];
    final approved = photos.any((photo) => photo.active) ? true : (json.length < listLimit ? false : null);
    return RxStatus(approved: approved, photos: photos);
  }
}

/// Why an upload or a status check failed, each with its own message for the patient.
enum RxFailure {
  /// No connection, or the call timed out.
  network,

  /// The server could not open the file as a photo (HTTP 400).
  notAPhoto,

  /// The photo is over the server's limit (HTTP 413), or still over 10 MB after the app shrank it.
  tooLarge,

  /// The patient's daily photo limit is reached (HTTP 429).
  tooManyToday,

  /// The login was not accepted (HTTP 401 / 403).
  signIn,

  /// The reader is switched off or not reachable (HTTP 404 or a server error).
  unavailable,

  /// No camera, or camera access was refused.
  cameraUnavailable,

  /// The camera gave no usable photo.
  photoFailed,
}

/// Thrown by the reader's API calls.
class RxApiException implements Exception {
  const RxApiException(this.failure, {this.status = 0});

  final RxFailure failure;

  /// The HTTP status, or 0 when there was no answer.
  final int status;

  /// The failure for an HTTP status that is not a success.
  static RxFailure failureForStatus(int status) => switch (status) {
    0 => RxFailure.network,
    400 || 415 || 422 => RxFailure.notAPhoto,
    401 || 403 => RxFailure.signIn,
    413 => RxFailure.tooLarge,
    429 => RxFailure.tooManyToday,
    _ => RxFailure.unavailable,
  };

  @override
  String toString() => 'RxApiException(${failure.name}, $status)';
}

/// "26/12 10:02": the day, month and time in India (IST, UTC+05:30), whatever the phone's own time zone.
String rxIndiaDateTime(DateTime moment) {
  final india = moment.toUtc().add(const Duration(hours: 5, minutes: 30));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(india.day)}/${two(india.month)} ${two(india.hour)}:${two(india.minute)}';
}

int? _intOrNull(Object? value) => switch (value) {
  final int n => n,
  final String s => int.tryParse(s),
  _ => null,
};
