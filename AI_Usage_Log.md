# AI Usage Log

## Shared Focus Timer Milestone 4, Commit 1 — Study Groups persistence contract

- **AI assistance:** Used for architecture inspection, implementation, test design, and verification support for the canonical Firestore Study Groups contract.
- **Accepted decisions:** Keep `StudyGroupProvider` as the feature boundary; add a Firestore-backed implementation; keep `SampleStudyGroupProvider` for demos/tests; store public group metadata separately from private per-user membership documents; perform create/join/leave through authenticated callable Functions; use transactions for capacity and member-count updates.
- **Rejected approaches:** Direct client writes to group or membership documents; exposing the full member UID roster to group discoverers; modifying Focus Timer persistence in this commit.
- **Verification:** Flutter full suite: 405 tests passed. `flutter analyze`: no issues. Dart formatting: clean. Firestore/Auth/Functions emulator security suite: 45/45 passed. Functions unit tests: 5/5 passed. Node syntax checks, Python compile check, and `git diff --check`: passed.
- **Human review:** Reviewed, committed as `6e08744450d14be8a12d0572c8c045db6473ec22`, and pushed to the feature branch.

## Shared Focus Timer Milestone 4, Commit 2 — Firestore session mapping and reads

- **AI assistance:** Used for inspecting the timer API, designing the Firestore read mapping, implementing the read-only provider, and adding mapper/provider/security tests.
- **Accepted decisions:** Keep the existing timestamp-based `FocusSession` model; split a read-only `FocusSessionReader` from mutation methods so this commit does not ship placeholder writes; store session documents under the canonical group path and participants in a nested subcollection; verify the caller UID and current Study Group membership before subscribing; rely on existing Firestore rules for continuing stream authorization.
- **Rejected approaches:** Client-side session writes, permission-rule relaxations, trusting a caller-supplied UID without matching Firebase Auth, and implementing create/join/leave or timer controls in this increment.
- **Verification:** Full Flutter suite: 421 tests passed. `flutter analyze`: no issues. Dart formatting: clean. Firestore/Auth/Functions Emulator security suite: 49/49 passed. Functions unit tests: 5/5 passed. Node syntax checks, Python compile check, and `git diff --check`: passed.
- **Human review:** Staged and committed locally for independent review; not pushed.

## Shared Focus Timer Milestone 4, Commit 3 — Authorized session membership Functions

- **AI assistance:** Used for inspecting the existing callable/transaction architecture, implementing authenticated Focus Session create/join/leave handlers, and adding transaction and emulator security coverage.
- **Accepted decisions:** Derive actor UID only from callable authentication; require active canonical Study Group membership on every mutation; create the creator participant atomically with the session; serialize participant count changes by updating the session document transactionally; keep client Firestore writes denied.
- **Review fix:** Study Group departure now transactionally marks the user's active Focus Session participant records as left and decrements their session counts. Focus membership operations increment a private membership revision so group departure conflicts/retries against concurrent join/leave transactions. Cleanup queries are indexed by group, UID, and active status and abort wholly when the 500-write transaction ceiling would be exceeded.
- **Rejected approaches:** Direct client writes, trusting requester identity in payloads, per-participant duplicate records, and including timer controls before Commit 4.
- **Verification:** Functions tests: 22/22 passed. Full Flutter suite: 421 tests passed. Flutter analysis: no issues. Dart formatting: clean. Firestore/Auth/Functions Emulator security suite: 97/97 passed, including group-leave cleanup, concurrent group-leave/session-join races, client-write denial, and capacity tests. Node syntax checks, Python compile check, and `git diff --check`: passed.
- **Human review:** The correction passed independent review with no blocking findings. The separate fix is ready for local commit; no push has been made.

## Shared Focus Timer Milestone 4, Commit 4 â€” Versioned timer controls

- **AI assistance:** Used for implementing authenticated transactional Start/Pause/Resume/End and synchronization callables, timestamp-based phase catch-up, tests, and verification.
- **Accepted decisions:** Keep writes in callable Functions; derive actors from `request.auth.uid`; check active canonical Study Group membership and creator identity inside every transaction; use server-side timestamps and expected versions; retain the existing session document shape and client-write-denying rules.
- **Rejected approaches:** Client timer-state writes, per-second Firestore writes, client-supplied time/identity, and replacing the existing timestamp-based transition model.
- **Verification:** Functions unit tests: 28/28 passed. Full Flutter suite: 421 tests passed. Firestore/Auth/Functions Emulator security suite: 106/106 passed. `flutter analyze`: no issues. Dart formatting: 145 files checked, 0 changed. Node syntax checks, Python compile check, and `git diff --check`: passed.
- **Human review:** Pending.

## Shared Focus Timer Milestone 4, Commit 5 â€” Expiring participant presence

- **AI assistance:** Used for implementing authenticated heartbeat and scheduled expiry operations, emulator configuration and test coverage, and verification.
- **Accepted decisions:** Use server-authenticated heartbeat writes throttled to at most once per 30 seconds; expire online participants after 90 seconds with a one-minute scheduled sweep; preserve participant records and counts on temporary disconnection; keep explicit leave as the only participation-ending operation.
- **Rejected approaches:** Deleting participant history, decrementing counts for temporary offline participants, incrementing timer versions for presence updates, and client Firestore writes.
- **Verification:** Functions unit tests: 33/33 passed. Full Flutter suite: 421 passed. Running Auth/Firestore/Functions Emulator security suite: 120 passed, 0 failed, 1 skipped because the existing emulator set does not include Pub/Sub; the scheduled expiry path is covered by unit tests and the Pub/Sub emulator is configured in `firebase.json`. Flutter analysis: no issues. Dart formatting: 145 files checked, 0 changed. Node/Python syntax checks, JSON validation, and `git diff --check`: passed.
- **Human review:** Pending.

## Shared Focus Timer Milestone 4, Commit 6 â€” Firebase application integration

- **AI assistance:** Used to connect the existing Focus Timer provider contract to Firestore reads and authenticated callable Functions, wire the production dashboard dependency, add live presence heartbeats, and expand provider and emulator verification.
- **Accepted decisions:** Production uses one Firestore-backed Focus Session provider sharing the current Study Group provider; sample mode remains explicit with `USE_SAMPLE_STUDY_GROUPS=true`; all session and presence writes go through authenticated callables; the countdown remains derived from persisted timestamp anchors, with the local ticker display-only.
- **Fixes found during verification:** The presence-state callable now validates only its documented key fields after validating the `online` field. Callable dependency construction is lazy so read-only provider tests do not require a configured Firebase app.
- **Rejected approaches:** Client Firestore writes, per-second timer persistence, and replacing the sample provider used by demo/test mode.
- **Verification:** Flutter full suite: 426 passed, including the heartbeat-error regression test; that focused test also passed independently. Focused Firestore provider tests: 14 passed. Functions tests: 35 passed. `flutter analyze`: no issues. `dart format --set-exit-if-changed lib test` reported 146 files, 0 changes; `git diff --check`, Node syntax checks, and Python compile check passed. The Auth/Firestore/Functions emulator suite reported 121 passed and 1 failed: the scheduled expiry event published successfully, but the participant remained online. The focused scheduled-expiry check also failed to observe expiry. The trigger is registered, but end-to-end scheduled invocation is not verified; see README and `docs/shared_focus_timer.md`. Emulator services were not restarted during this verification.
- **Human review:** Pending.
