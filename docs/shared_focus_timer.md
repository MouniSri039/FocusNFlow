# Shared Focus Timer

The application uses the `FocusSessionProvider` interface so the same lobby and
live room can run with an in-memory demo provider or the production Firestore
provider. The Dashboard selects the in-memory provider only when
`USE_SAMPLE_STUDY_GROUPS=true` is supplied as a Dart define. Otherwise it
shares one `FirestoreStudyGroupProvider` with `FirestoreFocusSessionProvider`.

## Persisted contract

Sessions are stored under
`studyGroups/{groupId}/focusSessions/{sessionId}`. Participant history is stored
under each session at `participants/{authenticatedUid}`. Flutter reads those
documents as real-time streams. Session creation, participation, timer state,
and presence writes are callable Cloud Functions; direct client document writes
remain denied by the Firestore rules.

The provider checks that its requested UID matches Firebase Authentication and
checks current group membership before opening streams or requesting a write.
Cloud Functions repeat authorization using `request.auth.uid` and the canonical
Study Groups membership document. Callable mutations return only after the
provider reloads the committed Firestore session and participant documents.

## Timer and presence behavior

The timer UI derives its display from the session's persisted phase timestamp
and duration. Its one-second ticker only repaints; it does not write to
Firestore. Creator controls use authenticated callable transactions and the
expected session version. Synchronization applies elapsed phase transitions
from the timestamp anchors, including delayed reconnects.

An active participant sends an authenticated heartbeat every 30 seconds while
the room is foregrounded. Going offline marks presence offline without ending
participation. The scheduled `expireStaleFocusParticipants` function marks
online participants offline after 90 seconds without changing participant
history, count, or timer version. Explicit leave is separate and relinquishes
the session seat. Leaving the Study Group also cleans up active session
participation transactionally.

## Local emulator checks

`firebase.json` configures Auth (`9099`), Firestore (`8080`), Functions (`5001`),
Storage (`9199`), and Pub/Sub (`8085`). Run the security suite with all of them
enabled for callable authorization and the scheduled-expiry check:

```powershell
firebase emulators:exec --only auth,firestore,functions,pubsub,storage "python scripts/test_firestore_security.py"
```

The security script reads optional `FIREBASE_TEST_PROJECT`,
`FIREBASE_AUTH_EMULATOR`, `FIREBASE_FIRESTORE_EMULATOR`,
`FIREBASE_FUNCTIONS_EMULATOR`, and `FIREBASE_PUBSUB_EMULATOR` environment
variables for isolated emulator ports. Do not infer scheduled-expiry emulator
coverage from a run that reports the scheduled expiry case as skipped.

The Functions emulator registers `expireStaleFocusParticipants` and the Pub/Sub
emulator exposes its scheduled topic. However, the current focused invocation
test published an event successfully without observing the participant become
offline. End-to-end scheduled invocation is therefore **not verified** in the
emulator; the 90-second expiry handler is covered by Functions unit tests only.
