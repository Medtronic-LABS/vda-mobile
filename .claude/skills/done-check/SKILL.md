---
name: done-check
description: Run the Flutter patient app's done checklist before saying a change is finished - format, analyze, all tests, and a review of the changed files for secrets, patient data, the live server, Hindi and English texts and parity notes. Use after any code change in flutter/.
---

# Done check

Run inside `flutter/`. Report every step honestly, including failures. Do not commit or push.

## 1. Tools

1. `dart format lib test`: if it changed files, list them.
2. `flutter analyze`: must report "No issues found!". Fix what it reports.
3. `flutter test`: all must pass. Report the passed and skipped counts. If a test fails, fix the cause; change the test only if the test itself is wrong, and say so.

## 2. Review the changed files

Look at `git status` and `git diff` (staged and unstaged), and check:

- **Live server:** `vda-api.mdtlabs.org` appears nowhere in the change.
- **Secrets:** no keys, tokens, passwords, mPINs or real phone numbers in code, tests or assets.
- **Patient data:** nothing patient-related is printed, logged or sent to analytics.
- **Texts:** every new word the patient sees is in a `*_texts.dart`, in Hindi and English.
- **Tests:** every new or changed file in `lib/` has a matching test in `test/`.
- **Structure:** no feature imports another feature's `data/`; no direct `dio` use outside `ApiClient`.
- **TODOs:** none left without `PARITY TODO:` and a source line.
- **Packages:** any new package in `pubspec.yaml` has a one-line reason.
- **Parity notes:** if behaviour now differs from the React app, the right file in `flutter/parity/` is updated.

## 3. Report

A short list with one line per check: passed, fixed, or open (with the reason). End with whether the change is ready for the developer to review.
