---
name: plan-change
description: Plan a feature, gap or bug fix in the Flutter patient app before writing code. Reads the related code and parity notes, writes a short plan, and waits for the developer's OK. Use when asked to build or change anything bigger than a small fix.
---

# Plan a change

Do not write or edit code until the developer approves the plan.

## 1. Understand the request

- Restate it in one or two sentences.
- List what is unclear. Clinical or product behaviour (medicines, readings, emergencies, what a patient may see) is never guessed: ask.

## 2. Read before planning

- The feature's folder in all four layers (`data`, `domain`, `application`, `presentation`) and its tests.
- `flutter/parity/known_issues.md`, `expected_differences.md` and `design_deviations.md` for anything on this screen.
- The server calls in `data/*_api.dart`. If the change needs a field or endpoint the server does not have, it is a backend task: say so and name it in the plan.

## 3. Write the plan (in the chat, about 20–25 lines)

- **What the patient will see**, in Hindi and English.
- **Files** to add or change, by layer.
- **Server:** the existing endpoint used, or the backend change needed.
- **Tests** to add, each named by what it checks.
- **Risks:** patient data and privacy, the emergency path, differences from the React app to record in the parity notes.
- **How it will be checked:** `/done-check`, plus the emulator in Hindi and English for a screen change.

## 4. Stop and wait

Ask: "Shall I go ahead with this plan?" Change the plan if the developer asks.

## 5. After the OK

Build in small steps with a test for each behaviour, run `/done-check`, then hand over a short summary: what changed, what was checked, what is left open. Do not commit or push unless asked.
