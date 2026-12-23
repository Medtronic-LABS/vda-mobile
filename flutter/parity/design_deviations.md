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

## Directions to the nearest centre (branch `feature/directions-demo`, not in the PWA)

**Status: demo for review (Manoj, Sunitha). Not part of Story 1 parity.** Asked for in the 10 Dec meeting: say how far
the nearest government centre is and how to reach it, in a conversational style, public facilities by default with a
switch for private ones. Manoj decided on 14 Dec: no Google; the phone and our own map data only.

What the patient sees:

- **The village question, asked once** (`village_picker_sheet.dart`): "आप किस गाँव से हैं?" with a search box that
  forgives spelling (हरफला, harfla, Harphla). Only the village is kept, per patient, on the phone; logout removes it
  (`PatientCache.directionsVillageKey`). The phone's GPS is not used.
- **Hospitals tab**: a "अपना गाँव बताएँ" card until the village is known, then "हरफला से दूरी · बदलें"; each card shows
  "📍 12 किमी · ऑटो से 25 मिनट" and "रास्ता देखें"; the list is nearest first. **Government hospitals only by
  default**; the switch "निजी (प्राइवेट) अस्पताल भी दिखाएँ (N)" shows the private ones too. (The PWA shows all,
  government first.)
- **Emergency card**: under "नजदीकी अस्पताल", the nearest government hospital with its distance and the way. The
  108 button stays first, and the directions sheet itself opens with "108 पर कॉल करें" on top, shown before the way
  has even loaded.
- **Chat**: under a Sehat Saathi reply that sends the patient to the "nearest hospital" or "nearest health centre",
  a small card with the place, distance and "रास्ता देखें" (`needForReply` in `directions_rules.dart`: an interim
  rule from the reply's words until the backend says this itself). Not under an emergency reply.
- **The directions sheet**: the place, big distance and time chips, a map of the road from the village (OpenStreetMap
  tiles; only the village and the centre are on it), at most 5 numbered steps from our own data (villages on the way,
  main road, railway or canal crossings, the landmark from the official address), an amber line when the exact gate
  is not confirmed, other places nearby, and large "सुनें" and "कॉल करें" buttons. "सुनें" reads the answer with the
  app's own voice.
- **"सेहत साथी से पूछें" (the directions agent)** in the sheet, after the steps: suggested questions ("इसका फ़ोन
  नंबर?", "कब खुलता है?", "कोई और पास में?", "कितना खर्च होगा?") and a box for the patient's own words. The answer
  comes from the agent (`POST /api/v1/directions/ask`), from our own data only: it says plainly what it does not know
  (timings, fees, services) and gives the number; a phone answer has a call button; an answer about another centre
  has "रास्ता देखें: …"; emergency signs put a red "108" button first. "हमारे डेटा से जाँचा" and "कैसे जाँचा" show
  each step it took (safety check, what it understood, the tool it used, the final check). It keeps the
  conversation: "इसका नंबर?" after "कोई और पास में?" is about the new centre, and "कोई और?" twice gives two new
  ones. A microphone next to the box asks by voice (the app's own speech-to-text); the answer to a spoken question
  is read aloud, with phone numbers digit by digit. When the voice service is down the sheet says so ("आवाज़ चलाने
  में समस्या हुई…", "अभी बोलकर पूछना नहीं हो पा रहा…") instead of staying silent; the chat keeps the PWA's
  behaviour (KNOWN ISSUE #58).
- **Chat, with the agent**: the card under a reply now answers the patient's own question ("BK Civil kaise jaun?"
  shows BK Civil, not just the nearest centre; "सीकरी वाले अस्पताल का नंबर" shows the number). A question about a
  place that the reply did not pick up (`asksAboutAPlace`) also gets a card, but only if the agent answers it.

Where the answers come from: the FastAPI backend's directions module (`/api/v1/directions/villages`, `/nearby`,
`/directions`, `/directions/ask`; backend-fastapi/docs/directions.md), with the patient's login like every other
call. No separate address.

Open points before this can leave the demo branch:

- The backend owner reviews the directions module (local branch `feature/directions-module` in the backend repo).
- Map tiles: the public OpenStreetMap tile server is fine for a demo, not for patients at scale. Use our own tiles or
  a paid OSM-based provider before release.
- Dr. Garima signs off the Hindi wording and which centre to send each need to (questionnaire Q57 to Q61).
