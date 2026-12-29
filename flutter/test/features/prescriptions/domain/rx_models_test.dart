import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/features/prescriptions/domain/rx_models.dart';

void main() {
  group('upload answer (rx/router.py upload)', () {
    test('uploaded, with the id as a number or text', () {
      expect((RxUploadResult.fromJson({'status': 'uploaded', 'id': 12}) as RxUploaded).id, 12);
      expect((RxUploadResult.fromJson({'status': 'uploaded', 'id': '13'}) as RxUploaded).id, 13);
      expect((RxUploadResult.fromJson({'status': 'uploaded'}) as RxUploaded).id, isNull);
    });

    test('retake: known problems once each, in order; unknown ones dropped', () {
      final result = RxUploadResult.fromJson({
        'status': 'retake',
        'problems': ['blurred', 'glare', 'too_dark', 'blurred'],
      });
      expect((result as RxRetake).problems, [RxPhotoProblem.blurred, RxPhotoProblem.tooDark]);
      expect((RxUploadResult.fromJson({'status': 'retake'}) as RxRetake).problems, isEmpty);
    });

    test('anything else is not shown as a success', () {
      expect(() => RxUploadResult.fromJson({'status': 'ok'}), throwsFormatException);
      expect(() => RxUploadResult.fromJson(null), throwsFormatException);
      expect(() => RxUploadResult.fromJson('uploaded'), throwsFormatException);
    });
  });

  group('status (rx/router.py patient_prescriptions, PATIENT_STATUS)', () {
    test('reads each photo; unknown states count as received; non-objects are skipped', () {
      final status = RxStatus.fromJson([
        {
          'id': 3,
          'uploaded_at': '2026-12-26T10:02:11+05:30',
          'state': 'send_clearer',
          'note': '  Top half is cut off  ',
          'active': false,
        },
        {'uploaded_at': 'not a date', 'state': 'talk_to_anm', 'note': '   '},
        'junk',
        {'state': 'new_state_from_a_later_server', 'note': 7},
      ]);
      expect(status.photos.map((p) => p.state), [
        RxPhotoState.sendClearer,
        RxPhotoState.talkToAnm,
        RxPhotoState.received,
      ]);
      expect(status.latest!.id, 3);
      expect(status.latest!.uploadedAt, DateTime.utc(2026, 12, 26, 4, 32, 11));
      expect(status.latest!.note, 'Top half is cut off');
      expect(status.photos[1].uploadedAt, isNull);
      expect(status.photos[1].note, isNull, reason: 'a blank note is no note');
      expect(status.photos[2].note, isNull);
      expect(status.photos.any((p) => p.active), isFalse);
    });

    test('an active photo (the current plan) means approved', () {
      final status = RxStatus.fromJson([
        {'id': 9, 'state': 'received', 'active': false},
        {'id': 8, 'state': 'checked', 'active': true},
      ]);
      expect(status.approved, isTrue);
      expect(status.photos[1].active, isTrue);
    });

    test('a checked photo that is not the plan does not approve on its own', () {
      // Only an approved prescription is ever active; a checked one that is not active was replaced by a newer plan.
      final status = RxStatus.fromJson([
        {'id': 8, 'state': 'checked', 'active': false},
      ]);
      expect(status.approved, isFalse);
    });

    test('no photos, or a short list without the plan: not approved', () {
      expect(RxStatus.fromJson(<Object>[]).approved, isFalse);
      expect(
        RxStatus.fromJson([
          {'id': 1, 'state': 'received'},
        ]).approved,
        isFalse,
      );
    });

    test('a full list of 20 without the plan cannot tell (the plan may be older)', () {
      final status = RxStatus.fromJson([
        for (var i = 0; i < RxStatus.listLimit; i++) {'id': 100 - i, 'state': 'received', 'active': false},
      ]);
      expect(status.approved, isNull);
      expect(status.withApproved(true).approved, isTrue);
      expect(status.withApproved(true).photos, hasLength(RxStatus.listLimit));
    });

    test('an answer that is not a list is unexpected', () {
      expect(() => RxStatus.fromJson({'uploads': <Object>[]}), throwsFormatException);
      expect(() => RxStatus.fromJson(null), throwsFormatException);
    });
  });

  test('HTTP statuses become the patient-facing failures', () {
    expect(RxApiException.failureForStatus(0), RxFailure.network);
    expect(RxApiException.failureForStatus(400), RxFailure.notAPhoto);
    expect(RxApiException.failureForStatus(401), RxFailure.signIn);
    expect(RxApiException.failureForStatus(403), RxFailure.signIn);
    expect(RxApiException.failureForStatus(404), RxFailure.unavailable);
    expect(RxApiException.failureForStatus(413), RxFailure.tooLarge);
    expect(RxApiException.failureForStatus(429), RxFailure.tooManyToday);
    expect(RxApiException.failureForStatus(503), RxFailure.unavailable);
  });

  test('times are shown in India time, whatever the phone says', () {
    expect(rxIndiaDateTime(DateTime.utc(2026, 12, 26, 4, 32)), '26/12 10:02');
    expect(rxIndiaDateTime(DateTime.utc(2026, 12, 31, 20)), '01/01 01:30');
  });
}
