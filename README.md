# FocusNFlow

FocusNFlow is a Flutter study-planning application with Firebase-backed Study
Groups and shared focus sessions.

## Shared Focus Timer

The app uses `FirestoreFocusSessionProvider` by default. It shares the same
`FirestoreStudyGroupProvider` instance as Study Group discovery, and reads
sessions from `studyGroups/{groupId}/focusSessions/{sessionId}` with
participants under `participants/{authenticatedUid}`. Session creation,
membership changes, timer controls, synchronization, and presence updates are
authenticated callable Cloud Functions. Firestore rules deny direct client
writes to these session documents.

The live countdown is calculated from persisted phase timestamps. Its one-
second UI ticker does not write to Firestore. The foreground participant
heartbeat runs every 30 seconds; server-side expiry treats online participants
as stale after 90 seconds. Explicitly leaving a session relinquishes the seat;
temporary offline presence preserves participation. Leaving a Study Group
cleans up that user's active session participation.

To explicitly use the in-memory demonstration provider, launch Flutter with:

```powershell
flutter run --dart-define=USE_SAMPLE_STUDY_GROUPS=true
```

Sample mode is nonpersistent. Production mode requires Firebase initialization,
the deployed or emulated callable Functions, and canonical Study Group
membership documents.

## Calendar export (.ics)

The study planner can export a generated plan as a standard `.ics` calendar
file for Google Calendar, Apple Calendar or Outlook, so study blocks sit next
to classes and work in the calendar a student already uses.

To export: open **Study planner > Generate study plan**, tap **Generate
personalized plan**, then tap **Export to Calendar** in the card under the plan
summary. On Android a save dialog lets you choose where the file goes; on web
the browser downloads `focusnflow-study-plan-YYYYMMDD.ics`. Then import that
file in your calendar app (for example Google Calendar > Settings > Import &
export). Only scheduled study blocks are exported; unscheduled tasks, deadlines
and fixed commitments are not. Times are written in UTC and shown in your local
time zone by the calendar. The file contains task titles, times, course and
difficulty, and no account or profile details. Nothing is uploaded.

The export adds no dependency, backend call, or security-rule change. See
[Calendar export notes](docs/calendar_export.md) for the file format, the
repeatable demo and test procedure, and known limitations. Importing into the
calendar apps and saving on a physical device have not yet been verified.

## Local Firebase Emulator setup

The checked-in `firebase.json` configures Auth on `9099`, Firestore on `8080`,
Functions on `5001`, and Pub/Sub on `8085`. Keep these ports fixed. Android
emulators reach host services through `10.0.2.2` via `FirebaseEnvironment`.
Start the configured suite with:

```powershell
firebase emulators:start --only auth,firestore,functions,pubsub,storage
```

Run Flutter against local emulators with:

```powershell
flutter run --dart-define=USE_FIREBASE_EMULATORS=true
```

Security tests can run with `firebase emulators:exec` as described in [the
Shared Focus Timer notes](docs/shared_focus_timer.md).

### Scheduled expiry verification limitation

`expireStaleFocusParticipants` is registered by the Functions emulator and the
Pub/Sub emulator exposes its scheduled topic. The focused scheduled-expiry
emulator check currently publishes the scheduled event successfully but does
not observe the Functions handler marking the stale participant offline.
Scheduled invocation has **not** been verified end to end in the emulator.
The function logic is covered by Functions tests; those tests do not prove the
emulator delivered and executed the scheduled event.

## Development checks

```powershell
flutter test
flutter analyze
dart format --set-exit-if-changed lib test
git diff --check
```
