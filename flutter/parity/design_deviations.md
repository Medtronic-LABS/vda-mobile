# New design: where the Flutter app looks different from the PWA on purpose

Story 1 is strict parity. The exception is the Medicines tab and the reminder window, which are built in the new
look from the research document "Sehat Saathi (VDA) - Gaps 4 - Patient App (Frontend) v0.2" while the product
owner decides. **Status: pending approval (Manoj).**

What stays exactly as in the PWA:

- which cards show and when, every text, every button's action, and every reminder rule
- the copied bugs, which are listed in `known_issues.md`

Only the look changes. The rules live in `lib/features/reminders/application` and `domain`; the look lives in
`lib/features/reminders/presentation`. If the new look is not approved, only the widgets are replaced: the
controllers, the reminder engine and their tests stay. Each change below is marked `NEW DESIGN` in the code.

| # | Where | PWA | Flutter (new design) | Gaps 4 row | Code |
|---|---|---|---|---|---|
| 1 | Medicines tab and reminder window: text and buttons | 10-14 px text, small buttons (about 24-32 px high) | Body text 18 sp, secondary 16 sp; buttons at least 56 dp high, dose buttons 64 dp | 51 | `widgets/medicines_ui.dart` (`MedStyles`, `MedButton`) |
| 2 | Each dose time | Clock icon and "08:00" | A picture and a word for the part of the day: sunrise सुबह (04:00-11:59), sun दोपहर (12:00-15:59), sunset शाम (16:00-19:59), moon रात (20:00-03:59); 12-hour time, plus AM/PM in English | 25, 28 | `medicines_view.dart` (`dosePeriodOf`, `clockText`), `widgets/medicines_ui.dart` (`DosePeriodBadge`) |
| 3 | Taken / Not taken / Later | Small text buttons; ✓ only on Taken | Three big buttons, each with an icon and a word; the saved choice is filled (green for Taken, red for Not taken); the row's border shows it too | 51, 54 | `widgets/reminder_medicine_card.dart` |
| 4 | Progress card | "X / Y" and a bar, flame + streak | Same numbers and texts, bigger; plus the **next dose** ("अगली खुराक: रात 9:00" and the medicine) | 6 | `widgets/today_card.dart`, `medicines_view.dart` (`nextDoseOf`) |
| 5 | Week strip (new) | Only the streak | "इस हफ़्ते": the last 7 days with a circle each: ✓ all taken, count for some taken, ✗ none taken, – nothing due, and today open. Counted with the streak's own rules; nothing is rewarded for extra doses. | 33 | `MedicineReminderProgress.week` (read only, in `medicine_reminder_service.dart`), `widgets/today_card.dart` |
| 6 | Above the reminder list (new line) | Nothing | Shield icon + "स्वास्थ्यकर्मी द्वारा सत्यापित दवाइयाँ" (the PWA's own text from the verified card). Only verified plans can have reminders. The verifier's role and date (for example "ANM ने जाँचा, 12 जनवरी") need fields the patient API does not send yet. | 25 | `medicines_tab.dart` |
| 7 | Switched-off reminder in the list | Looks the same as one that is on | An "बंद / Off" tag with a bell-off icon | 54 | `widgets/reminder_medicine_card.dart` |
| 8 | Delete button | Trash icon only (English title "Delete reminder") | Trash icon + "हटाएँ / Remove" (the reminder window's own word), 56 dp | 51, 54 | `widgets/reminder_medicine_card.dart` |
| 9 | Status cards (rejected, pending, verified, empty, notifications, sync note) | Same texts, small | Same texts, bigger, each with an icon | 51, 54 | `widgets/medicines_state_cards.dart` |
| 10 | Reminder window: switches | Small checkboxes | Big on/off buttons with a bell icon and the word (रिमाइंडर, चालू / बंद) | 51, 54 | `medicine_reminders_screen.dart` (`_ToggleButton`) |
| 11 | Reminder window: dose times | Browser time box ("--:--" when empty) | A 64 dp row: label (समय 1), the time with its picture and word, or "समय चुनें / Choose time" in amber when empty; a tap opens the phone's time picker | 28, 51 | `medicine_reminders_screen.dart` (`_TimeRow`) |
| 12 | Reminder window: close button | X icon, no label | X icon, 56 dp, read out as "बंद करें / Close" | 51, 52 | `medicine_reminders_screen.dart` |
| 13 | New colours | — | amber200, orange400, indigo300, red200 for the pictures and states | — | `lib/app/theme.dart` |

Not done (would change more than the Medicines screens; need a decision first):

- Light high-contrast theme (row 53): the whole app is dark, so this tab stays dark to match.
- Medicine photo, "यह दवा किसलिए है?" and a Listen button (row 25): Listen needs the voice step; the others need backend support.
- Reminder reliability screen (row 29) and grouped alerts (row 30): with the phone-alarm step.
- Correct period words in the chat's reminder messages (known issue #5): the chat copy stays as the PWA until Manoj decides.
