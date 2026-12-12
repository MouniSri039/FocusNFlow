# AI Usage Log

## Shared Focus Timer Milestone 4, Commit 1 — Study Groups persistence contract

- **AI assistance:** Used for architecture inspection, implementation, test design, and verification support for the canonical Firestore Study Groups contract.
- **Accepted decisions:** Keep `StudyGroupProvider` as the feature boundary; add a Firestore-backed implementation; keep `SampleStudyGroupProvider` for demos/tests; store public group metadata separately from private per-user membership documents; perform create/join/leave through authenticated callable Functions; use transactions for capacity and member-count updates.
- **Rejected approaches:** Direct client writes to group or membership documents; exposing the full member UID roster to group discoverers; modifying Focus Timer persistence in this commit.
- **Verification:** Flutter full suite: 405 tests passed. `flutter analyze`: no issues. Dart formatting: clean. Firestore/Auth/Functions emulator security suite: 45/45 passed. Functions unit tests: 5/5 passed. Node syntax checks, Python compile check, and `git diff --check`: passed.
- **Human review:** Implementation is staged for review; no commit or push was made.
