// Live check of the calls backend_live_test.dart does not cover: sign-up, profile read and save, token renewal,
// prescription upload, its status, a doctor's approval and the medicine context. It signs up a NEW made-up patient
// every run (phone 90000xxxxx, Faridabad) through the app's own code, so it works on an empty database too.
//
// Skipped unless a backend is given. Local backend only:
//   flutter test test/live/journey_live_test.dart --dart-define=LIVE_BACKEND=http://127.0.0.1:8000 \
//       --dart-define=LIVE_DOCTOR_TOKEN=<DEV_AUTH_TOKEN from the backend .env> \
//       --dart-define=LIVE_RX_FILE=<a made-up prescription image (.png)>
// The doctor's approval is not an app call: it stands in for the portal (POST /admin/prescriptions/{id}/verify).
// Never point it at the live server or use a real patient's prescription.
// ignore_for_file: avoid_print
@Tags(['live'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sehat_saathi/core/network/api_client.dart';
import 'package:sehat_saathi/features/auth/application/auth_service.dart';
import 'package:sehat_saathi/features/auth/data/auth_api.dart';
import 'package:sehat_saathi/features/auth/domain/auth_models.dart';
import 'package:sehat_saathi/features/chat/data/chat_api.dart';
import 'package:sehat_saathi/features/prescriptions/data/prescription_api.dart';
import 'package:sehat_saathi/features/prescriptions/domain/prescription_models.dart';

import '../helpers/test_fakes.dart';

const _backend = String.fromEnvironment('LIVE_BACKEND');
const _doctorToken = String.fromEnvironment('LIVE_DOCTOR_TOKEN');
const _rxFile = String.fromEnvironment('LIVE_RX_FILE');

void main() {
  test(
    'live: sign up, profile, token renewal, prescription upload, doctor approval, medicine context, logout',
    () async {
      final random = Random();
      final phone = '90000${List.generate(5, (_) => random.nextInt(10)).join()}';
      final pin = (List.generate(10, (i) => i)..shuffle(random)).take(4).join();
      final client = ApiClient(_backend);
      final storage = MemoryTokenStorage();
      final auth = AuthService(api: AuthApi(client), client: client, storage: storage);

      // 1. Sign-up (POST /auth/signup)
      final user = await auth.signup(
        SignupRequest(
          phone: phone,
          pin: pin,
          fullName: 'Test Patient Journey',
          age: 52,
          gender: 'male',
          state: 'Haryana',
          district: 'Faridabad',
          language: 'hi',
        ),
      );
      expect(user.id, isNotEmpty);
      expect(user.district, 'Faridabad');
      print('SIGNUP ok: new patient ${user.id.substring(0, 8)}..., ${user.district}, ${user.state}');

      // 2. Profile read (GET /auth/profile)
      final profile = await auth.refreshProfile();
      expect(profile?.id, user.id);
      print('PROFILE READ ok: ${profile?.fullName}, age ${profile?.age}');

      // 3. Profile save (PUT /auth/profile)
      final updated = await auth.updateProfile(
        const ProfileUpdate(
          fullName: 'Test Patient Journey Two',
          age: 53,
          gender: 'male',
          state: 'Haryana',
          district: 'Faridabad',
          language: 'hi',
        ),
      );
      expect(updated.fullName, 'Test Patient Journey Two');
      expect(updated.age, 53);
      print('PROFILE SAVE ok: ${updated.fullName}, age ${updated.age}');

      // 4. Token renewal (POST /auth/refresh)
      final before = storage.saved?.accessToken;
      expect(await auth.renewSession(), isTrue);
      expect(storage.saved?.accessToken, isNotNull);
      expect(storage.saved?.accessToken, isNot(before));
      print('TOKEN RENEWAL ok: new access token saved');

      // 5. Prescription upload (POST /sessions, POST /sessions/{id}/prescriptions)
      final sessionId = await ChatApi(client).createPatientSession('hi');
      expect(sessionId, isNotNull);
      final prescriptions = PrescriptionApi(client);
      final uploaded = await prescriptions.upload(
        sessionId!,
        PrescriptionFile(bytes: File(_rxFile).readAsBytesSync(), name: 'prescription.png', mimeType: 'image/png'),
      );
      expect(uploaded.id, isNotEmpty);
      print(
        'UPLOAD ok: reading ${uploaded.extractionStatus}, check ${uploaded.verificationStatus}, '
        '${uploaded.medications.length} medicine(s) read',
      );

      // 6. Status before approval (GET /sessions/{id}/prescriptions/current)
      final pending = await prescriptions.current(sessionId);
      expect(pending.latestSubmission?.id, uploaded.id);
      expect(pending.activePlan, isNull);
      print('STATUS ok: waiting for the doctor (${pending.latestSubmission?.verificationStatus})');

      // 7. The doctor approves it (portal call, not the app's)
      final http = HttpClient();
      final request = await http.postUrl(Uri.parse('$_backend/api/v1/admin/prescriptions/${uploaded.id}/verify'));
      request.headers.set('Authorization', 'Bearer $_doctorToken:medical-officer');
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'medications': [
            {'medicationName': 'Amlodipine 5 mg', 'frequency': 'once daily', 'timing': 'morning'},
          ],
          'investigations': <Object>[],
        }),
      );
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      http.close();
      expect(response.statusCode, 201, reason: body);
      print('DOCTOR APPROVAL ok');

      // 8. Status after approval: the app now sees an active plan
      final verified = await prescriptions.current(sessionId);
      final plan = verified.activePlan;
      expect(plan, isNotNull);
      expect(plan!.medications, isNotEmpty);
      print(
        'STATUS AFTER APPROVAL ok: plan revision ${plan.planRevision}, '
        '${plan.medications.map((m) => m.medicationName).join(', ')}',
      );

      // 9. Medicine context for the chat (POST /sessions/{id}/prescription-context)
      await prescriptions.refreshContext(sessionId, plan.id, plan.planRevision ?? 1, [
        (medicineName: 'Amlodipine 5 mg', times: ['08:00']),
      ]);
      print('MEDICINE CONTEXT ok');

      // 10. Logout (POST /auth/logout)
      await auth.logout();
      expect(storage.saved, isNull);
      print('LOGOUT ok');
    },
    skip: _backend.isEmpty || _doctorToken.isEmpty || _rxFile.isEmpty
        ? 'Set LIVE_BACKEND, LIVE_DOCTOR_TOKEN and LIVE_RX_FILE to run against a real backend'
        : null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
