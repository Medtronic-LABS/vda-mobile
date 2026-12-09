# Known issues copied from the PWA (Story 1 = strict parity)

Story 1 copies the current app exactly ("same UI, no redesign"), bugs included.
Each bug is listed here with its PWA source line, so one follow-up story can fix them all right after parity.
In the Flutter code, each copied bug is marked with a `KNOWN ISSUE #n` comment.

Full details and evidence: `C:\Projects\SehatSaathi-VDA\flutter-story1\02 Patient app parity checklist.md`, section 13.1.

| # | Issue (in the PWA today) | PWA source | Copied in Flutter? |
|---|---|---|---|
| 1 | A turn with `response_type: clinical-review` shows no answer at all | `src/App.tsx:1140` | **Yes**: `lib/features/chat/application/chat_controller.dart` |
| 2 | Login, sign-up and profile errors read a top-level `message`, but the backend nests it under `error`. Patients see "Login failed with status 401" in English; a wrong PIN looks like the 15-minute lockout (429) | `src/services/api.ts:338-341, 363-366, 392-395` | **Yes**: `lib/features/auth/data/auth_api.dart` (`_topLevelMessage`), also used by the profile save. The prescription upload has the same problem (`prescription_api.dart`): when the backend cannot read a prescription, the patient sees "Upload failed with status 400" instead of the backend's message |
| 3 | `patient_safe_message` typed as a string, but the backend sends `{en, hi}` | `src/services/api.ts:114, 280` | **Yes**: `lib/core/network/api_exceptions.dart` (kept as received) |
| 4 | Errors play the success chime (`playChime('error')` falls to the default tone) | `AuthScreen.tsx:133`, `ProfileTab.tsx:102`, `utils/i18n.ts:476-483` | **Yes**: `lib/core/audio/chime_player.dart`, `auth_screen.dart`, `lib/features/profile/presentation/widgets/edit_profile_overlay.dart` |
| 5 | Every PM time is labelled "रात" (night) | `src/App.tsx:52-57` | Not built yet (reminders) |
| 6 | "Clear all reminders" only disables them; Taken on a disabled reminder throws | `src/App.tsx:1261-1266` and others | Partly: Profile's "clear local data" button, confirm and chime are built (`profile_screen.dart`); disabling reminders waits for the reminders feature |
| 7 | Snooze limit counts per medicine per day, not per dose | `medicine-reminder.service.ts:12, 1008` | Not built yet (reminders) |
| 8 | One unconfirmed medicine keeps the whole prescription inactive | `medicine-reminder.service.ts:338` and others | Not built yet (reminders) |
| 9 | Clearing a time picker deletes that dose slot | `MedicineRemindersModal.tsx:68-71` | Not built yet (reminders) |
| 10 | Reminders never end (prescription duration ignored) | `medicine-reminder.service.ts:89, 879` | Not built yet (reminders) |
| 11 | Alarms use phone time, day keys use India time | `medicine-reminder.service.ts:166-171, 822` | Not built yet (reminders) |
| 12 | Language change on the Profile tab is not saved | `ProfileTab.tsx:245-247` | **Yes**: `lib/features/profile/presentation/profile_screen.dart` (`_selectLanguage`) |
| 13 | `show_records_*` quick actions open a tab that does not exist | `VdaTab.tsx:46, 830-831` | Not built yet (chat) |
| 14 | `duration_ms` sent as a decimal string | `VdaTab.tsx:326`, `api.ts:675` | Not built yet (voice) |
| 15 | Sign-up says "PIN must be at least 4 digits" but exactly 4 are required | `AuthScreen.tsx:108-110` | **Yes**: `auth_screen.dart` |
| 16 | Saved conversation session id reused with no client check | `App.tsx:249-257` | **Yes**: `lib/features/chat/data/session_store.dart` |
| 17 | A PWA test claims a local fallback that does not exist (stale test) | `api.test.ts:50-65` | Not ported (test of dead behaviour) |
| 38 | Confirm dialogs are English only ("Are you sure you want to sign out?", "Clear all local prescriptions and medicine reminders from this phone?") | `ProfileTab.tsx:109, 124` | **Yes**: `lib/core/widgets/confirm_dialog.dart` (same English text, Cancel / OK) |
| 39 | Hard-coded state/district lists; fake district "Central"; defaults Male / Haryana / Gurugram although the pilot is in Faridabad | `AuthScreen.tsx:27-46, 64-66`; `ProfileTab.tsx:28-47, 66-67` | **Yes**: one shared list in `lib/features/auth/domain/location_options.dart`, used by sign-up and the profile edit form |
| 40 | Hindi-only and English-only texts. Every chat message the app writes after a prescription upload is Hindi only; "Ask about <file>..." and "Remove attachment" are English only. Profile edit form: labels (Full Name, Age, Gender, State, District, ABHA Number (Optional)), "Saving..." and the age error are English only | `ProfileTab.tsx:84, 312-389, 406` | **Yes** (profile): `edit_profile_overlay.dart`. Other screens: see checklist section 11.2 |
| 42 | If creating the first chat session fails (for example offline at login), the failed attempt is kept, so every later question fails silently: the patient's bubble appears with no answer or error | `App.tsx:251-258`, `:973-990` | **Yes**: `lib/features/chat/application/chat_controller.dart` |
| 43 | A patient cannot remove their ABHA number: an emptied ABHA box is left out of the profile save, and the backend keeps the old value when the field is missing. Found during the API contract review (7 Dec). | `ProfileTab.tsx:94`; backend `mobile-auth.service.ts:70` | **Yes**: `lib/features/profile/presentation/widgets/edit_profile_overlay.dart` |
| 44 | Text typed together with a prescription file is shown in the bubble but never sent to Sehat Saathi | `App.tsx:1036-1086` (returns at :1085) | **Yes**: `lib/features/chat/application/chat_controller.dart` (`sendPrescription`) |
| 45 | The file-type error names only PDF, JPG and PNG although WEBP is accepted; a rejected pick does not clear a file chosen earlier | `VdaTab.tsx:459-483` | **Yes**: `lib/features/prescriptions/domain/prescription_file_types.dart`, `chat_input_bar.dart` |
| 46 | Prescription uploads are never retried and never start a session recovery (a stale session gives "Upload failed with status 404/410"); a 401 on upload never signs out; the session id is not URL-encoded | `api.ts:775-805`; `App.tsx:996-1033` | **Yes**: `lib/features/prescriptions/data/prescription_api.dart`, `chat_controller.dart` |
| 47 | Prescription decision notice and banner: any language other than `hi` gets English; the banner is always green, its text is frozen in the language of first detection, and an old decision stays after a new upload until dismissed | `App.tsx:511-545`, `:1359-1367` | **Yes**: notice texts in `prescription_chat_texts.dart`; status checks in `lib/features/prescriptions/application/prescription_status_controller.dart`; banner in `lib/features/shell/presentation/app_shell.dart` |
| 48 | If a prescription status check fails during a chat session recovery, the whole recovery fails: the question gets "VDA service is unavailable" although the new session works (the next question uses it). Found while building the status checks (9 Dec). | `App.tsx:675` (inside the recovery at `:629-685`) | **Yes**: `lib/features/chat/application/chat_controller.dart` (`_recoverConversationSession`) |
