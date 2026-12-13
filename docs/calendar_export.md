# Calendar export (.ics)

An extra-credit feature that lets a student export the study blocks in their
generated study plan as a standard `.ics` (iCalendar) file and import it into
Google Calendar, Apple Calendar or Outlook.

## Why it matters

FocusNFlow already turns tasks, deadlines, weekly availability and fixed
commitments into a constraint-aware weekly plan (`ScheduleOptimizer`). Without
export, that plan only exists inside the app, so a student who lives in their
phone or laptop calendar has to retype every block by hand, and the plan
cannot sit next to classes, work shifts and other events or trigger the
calendar's own reminders.

Exporting extends the original project by making the planner's output portable.
It uses the open iCalendar format instead of a provider-specific integration,
so it needs no OAuth sign-in, no new Firebase permissions or rules and no
backend change, and the export step itself makes no network call (the plan it
exports is generated from tasks the screen has already loaded). This is the
design rationale; no user study or survey has been run for this feature.

## What is exported

Only the **scheduled study blocks** (`StudyBlock`) of the plan currently shown
on the "Smart study schedule" screen. Each block becomes one calendar event.

Not exported, because they are not scheduled study events:

- unscheduled tasks and constraint conflicts,
- task deadlines,
- fixed commitments,
- the "last saved plan" history snapshot (it is a past plan, not the one on
  screen),
- group study sessions (see [Known limitations](#known-limitations)).

## Where it appears and how to use it

1. Dashboard → **Study planner** → **Generate study plan**.
2. Tap **Generate personalized plan**.
3. Under the plan summary an **Export to calendar** card states how many study
   blocks will be exported and what is left out. Tap **Export to Calendar**.
4. Save the file.
   - **Android:** the system "save as" dialog opens; choose a folder.
   - **Web:** the browser downloads `focusnflow-study-plan-YYYYMMDD.ics`.
5. A message confirms the file name and how many blocks were exported, or says
   the export was cancelled, there was nothing to export, or it failed.
6. Import the file into a calendar app. Menu names vary by app version; these
   are the usual routes:
   - **Google Calendar (web):** Settings → Import & export → Import → choose the
     file and the destination calendar.
   - **Apple Calendar (macOS):** File → Import…, or double-click the file.
     On iPhone/iPad, open the file from Files and choose "Add All".
   - **Outlook:** File → Open & Export → Import/Export → "Import an iCalendar
     (.ics) or vCalendar file", or in Outlook on the web use Add calendar →
     Upload from file.

If the plan has no scheduled blocks the card says "No scheduled study blocks to
export yet." and the button is disabled.

## File contents

Each event contains:

| Property      | Value                                                              |
| ------------- | ------------------------------------------------------------------ |
| `UID`         | `<taskId>-<start in epoch ms>@focusnflow.invalid`                  |
| `DTSTAMP`     | when the file was generated, UTC                                   |
| `DTSTART`     | block start, UTC (`20261207T140000Z`)                              |
| `DTEND`       | block end, UTC                                                     |
| `SUMMARY`     | the task title                                                     |
| `DESCRIPTION` | "Study block planned in FocusNFlow.", plus course and difficulty   |
| `LOCATION`    | written only when an event has one; planner blocks do not          |

The calendar header is `VERSION:2.0`, `PRODID:-//FocusNFlow//Study Plan
Export//EN`, `CALSCALE:GREGORIAN`, `METHOD:PUBLISH`.

Format rules implemented in `IcsCalendarBuilder`:

- **Time zones:** every instant is written as a UTC date-time (`...Z`), which
  needs no `VTIMEZONE`; calendar apps display it in the viewer's local zone.
  Fractions of a second are dropped.
- **Escaping:** `\`, `;` and `,` are backslash-escaped, and every kind of
  line break (CRLF, LF, CR, U+0085, U+2028, U+2029) becomes `\n`. Other control
  characters and unpaired surrogates are removed, so a task title can never
  start a new property or event.
- **Line folding:** lines are folded at 75 octets of UTF-8, never inside a
  multi-byte character, with CRLF line endings.
- **UID:** deterministic from the task and block start, so exporting the same
  plan twice yields the same UIDs and calendar apps can update instead of
  duplicate. The `.invalid` domain is reserved (RFC 2606), so FocusNFlow does
  not claim a domain it does not own.
- **Skipped, not failed:** an event with a blank id or title (including one
  made only of control characters), an end that is not after its start, or a
  year outside 1000–9999 is skipped and counted. Events whose `UID` repeats an
  earlier one, or that repeat an earlier title (ignoring case) and time span,
  are skipped as duplicates; the first one wins. Both are compared as written
  to the file, so two ids that differ only in characters that are removed on
  output cannot end up sharing a `UID`.
- **Empty result:** if nothing valid remains no file is created.

## Privacy

The file contains task titles, times, the course name and a difficulty label.
It does not contain the student's name, email, program, contact details,
account id, deadlines or fixed commitments. The default file name has no
personal data. Nothing is uploaded, and no Firestore document is read or
written by the export itself; the file is only created when the student taps
the button and only saved where they choose.

## Implementation

| File | Role |
| ---- | ---- |
| `lib/features/calendar_export/models/calendar_event.dart` | Plain event value: id, title, start, end, optional description and location |
| `lib/features/calendar_export/logic/ics_calendar_builder.dart` | Pure Dart iCalendar generation, validation, de-duplication, escaping, folding |
| `lib/features/calendar_export/logic/study_plan_calendar_events.dart` | Converts the planner's `StudyBlock`s (and their `StudyTask`s) into events |
| `lib/features/calendar_export/services/calendar_file_saver.dart` | `CalendarFileSaver` interface and the `file_picker` implementation |
| `lib/features/calendar_export/services/calendar_export_service.dart` | Builds the file, names it, saves it, reports the outcome |
| `lib/features/calendar_export/widgets/calendar_export_card.dart` | The "Export to Calendar" card with loading, empty, success and error states |
| `lib/features/planner/screens/schedule_screen.dart` | Adds the card and keeps the loaded tasks (12 added lines) |

No dependency was added. `file_picker` was already in `pubspec.yaml`; its
`saveFile` writes through the system dialog on Android and starts a download on
web, which are the only two platform folders in this project (`android/`,
`web/`). A share-sheet package such as `share_plus` was considered and not
added: it would add a native plugin, and sharing files from a browser is
inconsistent.

`file_picker` returns `null` from `saveFile` both when an Android user cancels
and, always, on web after it starts the download. `FilePickerCalendarFileSaver`
therefore treats `null` as "cancelled" only off the web.

## Repeatable test procedure

### Automated

```powershell
flutter test test/features/calendar_export
flutter test
flutter analyze
dart format --set-exit-if-changed lib test
git diff --check
```

The tests in `test/features/calendar_export` check the generated text, not just
that a file was produced:

| Area | Test file |
| ---- | --------- |
| Single event (exact full-file comparison), multiple events and ordering, empty schedule, missing optional fields, special characters and injection attempts, folding, UTC/local time conversion, invalid events, duplicates | `logic/ics_calendar_builder_test.dart` |
| Planner blocks to events, stable ids, privacy, and a run through the real `ScheduleOptimizer` | `logic/study_plan_calendar_events_test.dart` |
| File name, saved bytes, empty/invalid/cancelled/failed outcomes, web-versus-Android `null` handling | `services/calendar_export_service_test.dart` |
| Button states, loading, double-tap protection, success, cancel, error and empty messages | `widgets/calendar_export_card_test.dart` |

The time zone tests use fixed UTC instants (including `.toLocal()` copies) so
they give the same result in any zone. They were also run against two
deliberately broken versions of the UTC conversion on a UTC-5 machine to
confirm they fail when the conversion is wrong.

### Manual demonstration

Prerequisite: the app running as described in "Local Firebase Emulator setup"
in the README (Android emulator or Chrome), signed in.

1. Profile → set weekly availability (days and a start/end time).
2. Study planner → **Add task** three times with different titles, a course,
   deadlines this week and durations. Give one title a comma and a semicolon,
   for example `Essay; draft, outline`.
3. Study planner → **Generate study plan** → **Generate personalized plan**.
4. Check the card reads "Exports N study blocks…" with N equal to the number
   of cards under "Scheduled study blocks".
5. Tap **Export to Calendar**, save the file, and note the confirmation.
6. Open the file in a text editor and confirm `BEGIN:VCALENDAR`, one
   `BEGIN:VEVENT` per block, `DTSTART`/`DTEND` ending in `Z`, and the title
   escaped as `Essay\; draft\, outline`.
7. Import the file into a calendar app (see above) and confirm each block
   appears at the same time shown in FocusNFlow, in the app's local time zone,
   with the course and difficulty in the description.
8. Import the same file again. Calendar apps match events on their UID, so the
   events should be updated rather than duplicated.
9. Empty state: mark every task completed (or delete them all), tap
   **Generate personalized plan** again, and confirm the card says there are no
   blocks and the button is disabled. (The profile screen does not allow
   saving zero available days, so removing availability is not a way to get an
   empty plan.)
10. Cancel path: tap **Export to Calendar** and dismiss the Android save dialog;
    the message should say the export was cancelled.

## Known limitations

- **Not yet verified on a device or in the calendar apps.** The automated
  tests cover the generated text and the app logic. Saving through the real
  Android dialog, the browser download, and importing into Google Calendar,
  Apple Calendar and Outlook must be confirmed with the manual procedure above.
  Step 8 (no duplicates on re-import) in particular depends on each app's
  handling of `UID`.
- **Group study sessions are not exported.** The dashboard always provides
  `SampleStudySessionProvider`, whose sessions are in memory only and not
  persistent, so exporting them would put demonstration data into a real
  calendar. `CalendarEvent` already supports a location and description, so a
  real session source could reuse the exporter.
- **Planner blocks have no location**, so `LOCATION` is omitted for them.
- **Regenerating a plan changes UIDs.** The UID includes the block's start, so
  a block that moves is a new event; the earlier export stays in the calendar
  and must be deleted by hand.
- **One-way and one-time.** Edits made in the calendar do not come back, and
  nothing is synchronised.
- **No reminders, recurrence or `VTIMEZONE`.** Blocks are single events with
  UTC times.
- **Past blocks are not filtered.** A plan left open long enough can include
  blocks whose start has already passed.
- **Web cancel cannot be detected;** the browser handles the download and
  `file_picker` always reports it as started.
