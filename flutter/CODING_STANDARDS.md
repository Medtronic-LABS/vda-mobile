# Coding standards: Sehat Saathi (VDA) Flutter app

These rules apply to every change. They mirror the FastAPI team's standards, so both repositories work the same way.

## 1. Enforced by tools (CI fails if broken)

- `flutter analyze` reports **no issues**. Lints come from `flutter_lints` plus the project rules in `analysis_options.yaml`:
  - `always_use_package_imports`
  - `directives_ordering`
  - `prefer_single_quotes`

  `very_good_analysis` is planned (Story 1, decision 4).
- `dart format lib test` with a **line width of 120** (set in `analysis_options.yaml`). Format before every commit.
- Coverage of **at least 80%** overall. Login, token storage and the emergency (safety) paths need **at least 90%**, because a bug there locks patients out or hides an emergency.

## 2. Structure and naming

Feature-first folders, and every feature has the same four layers:

```
lib/
  app/                 app widget, theme, language
  core/                code shared by every feature
    config/            app_config.dart
    network/           api_client.dart, api_exceptions.dart, trace_context.dart
    audio/             chime_player.dart
  features/<feature>/
    data/              server calls and storage           (*_api.dart, *_storage.dart, *_store.dart)
    domain/            data shapes                        (*_models.dart)
    application/       logic and state                    (*_service.dart, *_controller.dart)
    presentation/      screens and widgets                (*_screen.dart, widgets/*.dart)
```

- **File names** use `snake_case.dart`, with **one main class per file**, named after that class (`ChatController` → `chat_controller.dart`).
- **Suffixes** say what a file is: `_screen`, `_controller`, `_service`, `_api`, `_store`, `_models`; reusable widgets go in `presentation/widgets/`.
- **Imports** inside `lib/` always use `package:sehat_saathi/...`, never relative paths.
- A feature never imports another feature's `data/` layer. Shared code goes in `core/`.
- Functions stay under about 50 lines and files under about 500. Large screens are split into widgets.

## 3. State

- Riverpod `Notifier` / `NotifierProvider`, with providers declared next to the controller that owns them.
- Screens read state and call controller methods. They do not call APIs directly.

## 4. Network

- Every server call goes through `ApiClient`. Never use `dio` directly in a feature. `ApiClient` provides:
  - the PWA's per-call timeouts
  - token refresh and the safe retry rule
  - `Idempotency-Key` handling
  - the `traceparent` header
  - the PWA's error messages
- Request and response shapes follow the frozen API contract (`openapi.v1.json` from Story 2).

## 5. Parity with the PWA (Story 1)

- **Copy behaviour exactly.** Each class or function names its PWA source in its doc comment, for example `(PWA App.tsx:1303-1312)`.
- **Copied bugs** are marked `KNOWN ISSUE #n (copied)` in the code and listed in `parity/known_issues.md` with the PWA source line. They are fixed together in the follow-up story, never silently.
- **Unavoidable differences** are listed in `parity/expected_differences.md`, with the reason.
- **Unbuilt PWA behaviour** that a later step adds is marked `PARITY TODO:` with the PWA source line.

## 6. Privacy and security

- **Never log, trace or send to analytics** any patient data: names, phone numbers, mPINs, tokens, chat text, prescription content or images. Log IDs only (DPDP).
- Tokens are stored **only** through `TokenStorage` (encrypted secure storage). No plain-text fallback.
- No secrets in code, tests or assets. Configuration comes from `--dart-define`.
- Release builds use HTTPS only. Plain HTTP is allowed in debug builds for `10.0.2.2` and `127.0.0.1` only.

## 7. Tests

- Test files mirror `lib/`. For example, `lib/features/auth/application/auth_service.dart` → `test/features/auth/application/auth_service_test.dart`.
- Every test name says what it checks, for example `'a 401 forgets the saved login'`.
- No real network or device plugins in unit and widget tests. Use the fakes in `test/helpers/test_fakes.dart`.
- Every bug fix starts with a test that reproduces the bug.
- Ported PWA tests name the original test file in a comment.

## 8. Done checklist (run before saying a change is finished)

1. `dart format lib test` makes no changes, `flutter analyze` reports no issues, and `flutter test` passes.
2. The screen's items in the parity checklist are ticked.
3. `parity/known_issues.md` and `parity/expected_differences.md` are up to date.
4. No `TODO` is left without the `PARITY TODO:` tag and a PWA source line.
5. No new package is added without a one-line reason in the change description.
