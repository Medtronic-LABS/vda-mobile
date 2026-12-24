# Expected differences from the PWA (cannot be avoided)

Only differences that cannot be avoided go here, each with the reason. Everything else that differs is a parity failure.
Known bugs are NOT differences: they are copied and listed in `known_issues.md`.

| Area | PWA | Flutter | Reason | Approved by |
|---|---|---|---|---|
| Empty required fields | The browser shows its own "Please fill out this field" bubble (HTML `required`) and does not submit | The app's own error box shows the PWA's validation message (for example "कृपया 10-अंकीय मोबाइल नंबर दर्ज करें"). The profile edit form has no message of its own, so its red error box shows the browser's wording "Please fill out this field." | Native apps have no browser form bubbles; the PWA's own messages are used instead | pending (Manoj) |
| Dropdowns (gender, state, district) on sign-up and profile edit | Native browser `<select>` popup | Flutter dropdown menu in the same dark style | No browser `<select>` in a native app | pending |
| Age field (sign-up and profile edit) | `type=number` accepts any typing; invalid values are rejected on submit | Only digits can be typed (max 3); same validation on submit | Same accepted values; prevents impossible input | pending |
| Monospace text (phone, PIN, splash) in the **web preview only** | Browser monospace font | Android uses the system monospace font. The Chrome preview falls back to the default font. | Flutter web cannot use system fonts; affects only the developer preview, not the Android app | pending |
| Confirm dialogs (log out, clear local data) | Browser `window.confirm` box | In-app dialog with the same English text and the same Cancel / OK buttons (`lib/core/widgets/confirm_dialog.dart`) | No browser confirm box in a native app. The English-only text is copied (known issue #38) | pending |
| Hover colours | Language pills and tabs turn white on mouse hover | No hover effect | Phones have no mouse hover | pending |
| Trace header | No trace header is sent | Every API call carries a W3C `traceparent` header with random IDs (`lib/core/network/trace_context.dart`) | Observability story AC1: one trace ID from the phone to the database. No patient data; the backend ignores it if tracing is off. | pending |
| Dead code | Fake local AI engine, fake client-side safety gate, unused components | Not ported | Not reachable by patients; contains made-up data | pending |
| Time picker (reminder window) | Browser `<input type=time>`; Android's picker has a Clear button | Flutter's time picker (`showTimePicker`), which has no Clear button, so known issue #9 cannot happen | No browser inputs in a native app | pending |
| Reminder alarm icon | The notification plugin's default small icon (no `smallIcon` is set in `capacitor.config.ts`) | A white pill icon (`android/app/src/main/res/drawable/ic_stat_medicine.xml`) | The Flutter alarm package needs an icon inside the app; it cannot use the Capacitor plugin's default | pending |
| Alarm package | `@capacitor/local-notifications` | `flutter_local_notifications` 23 with `timezone` and `flutter_timezone`; the app is built against Android SDK 37 and uses Java library desugaring, as that package requires. It also adds the `VIBRATE` permission. Same channel, texts, buttons, ids, inexact timing and boot restore | Native app; the Capacitor plugin cannot be used | pending |
