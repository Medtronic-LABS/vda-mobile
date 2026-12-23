# Sehat Saathi patient app (Flutter)

Instructions for the AI coding assistant, read at the start of every session. People can read it too.

## What this is

- The patient app for Sehat Saathi (VDA), a Medtronic LABS pilot in Ballabgarh block, Faridabad, Haryana.
- Users are everyday patients with diabetes or high blood pressure, many with little schooling. Hindi comes first, then English. Plain words, one clear next step.
- The code is in `flutter/`. The server is the FastAPI backend in the `vda-health-backend` repo (`backend-fastapi/`).
- It replaces the React app, which is kept on the `feature/sehat-saathi-clinical-review` branch. Code comments that point to `vda-mobile/src/...` refer to that branch.

## Commands (run inside `flutter/`)

```
flutter pub get
dart format lib test          # line width 120
flutter analyze               # must report no issues
flutter test                  # tests tagged `live` are skipped unless LIVE_* values are passed
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000    # Android emulator -> FastAPI on this laptop
```

## Rules that are never broken

- **Never point the app, a test or a script at the live server (`vda-api.mdtlabs.org`).** Use the local FastAPI or a test server the team has approved.
- **No secrets anywhere in git.** Key and signing files such as `android/local.properties` and `android/key.properties` are git-ignored and stay on your own machine. Never print or log mPINs, tokens, phone numbers, keys or passwords. Test accounts are made up.
- **No patient data in logs, traces or analytics.** Log IDs only (DPDP).
- **Clinical content is not ours to change.** Medicine, diagnosis and service data come from the backend, and the clinical lead's lists are the source of truth. The app never makes a clinical decision; emergency paths always lead to the standard referral.

## How code is written

`flutter/CODING_STANDARDS.md` is the rulebook. Read it before changing code. In short:

- Feature-first folders: `lib/features/<feature>/{data,domain,application,presentation}`. Shared code goes in `lib/core/`.
- State in Riverpod `Notifier`s. Screens never call the server directly. Every server call goes through `ApiClient`.
- Every word the patient sees is in the feature's `*_texts.dart`, in Hindi and English.
- Tests mirror `lib/`. Use the fakes in `test/helpers/test_fakes.dart`; no real network or device plugins. Every bug fix starts with a test that shows the bug.
- Parity with the React app: copied bugs are marked `KNOWN ISSUE #n (copied)` and listed in `flutter/parity/known_issues.md`. Unavoidable differences go in `flutter/parity/expected_differences.md`, and design changes in `flutter/parity/design_deviations.md`.

## How a change is made

1. **Understand.** Read the request, the related code and the parity notes. Ask when something is unclear. Do not guess clinical or product behaviour.
2. **Plan.** For anything bigger than a small fix, write a short plan: what changes, which files, which tests, and the risks. Wait for the developer's OK before coding.
3. **Build** in small steps, with a test for each behaviour.
4. **Check.** Run the `/done-check` skill. For a screen change, also run the app on the emulator and look at it in both Hindi and English.
5. **Hand over.** Summarise what changed, what was checked and anything left open. The developer reviews the diff.

## Git

- Work on a feature branch, never directly on `feature/flutter-app`.
- Commit messages: `feat(flutter): ...`, `fix(flutter): ...`, `test(flutter): ...`, `docs(flutter): ...`. The author is the developer; no AI co-author or "generated with" lines.
- Never commit, push or open a pull request unless the developer asks for it.
