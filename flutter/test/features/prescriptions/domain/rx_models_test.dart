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

  group('status (rx/router.py link_status, PATIENT_STATUS)', () {
    test('reads each photo; unknown states count as received; non-objects are skipped', () {
      final status = RxStatus.fromJson({
        'uploads': [
          {'id': 3, 'at': '2026-12-26T10:02:11+05:30', 'state': 'send_clearer'},
          {'at': 'not a date', 'state': 'talk_to_anm'},
          'junk',
          {'state': 'new_state_from_a_later_server'},
        ],
      });
      expect(status.photos.map((p) => p.state), [
        RxPhotoState.sendClearer,
        RxPhotoState.talkToAnm,
        RxPhotoState.received,
      ]);
      expect(status.latest!.id, 3);
      expect(status.latest!.uploadedAt, DateTime.utc(2026, 12, 26, 4, 32, 11));
      expect(status.photos[1].uploadedAt, isNull);
      expect(status.approved, isNull, reason: 'nothing approved in sight, and the server did not say');
    });

    test('the server\'s own "approved" wins', () {
      expect(RxStatus.fromJson({'approved': true, 'uploads': <Object>[]}).approved, isTrue);
      expect(
        RxStatus.fromJson({
          'approved': false,
          'uploads': [
            {'state': 'checked'},
          ],
        }).approved,
        isFalse,
      );
    });

    test('until the server sends "approved", a checked photo counts as approved', () {
      final status = RxStatus.fromJson({
        'ok': true,
        'uploads': [
          {'state': 'received'},
          {'state': 'checked'},
        ],
      });
      expect(status.approved, isTrue);
    });

    test('no uploads list is an unexpected answer', () {
      expect(() => RxStatus.fromJson({'ok': true}), throwsFormatException);
      expect(() => RxStatus.fromJson(<Object>[]), throwsFormatException);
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
