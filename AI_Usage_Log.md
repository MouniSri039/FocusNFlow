# AI Usage Log

## FocusNFlow

During the development of FocusNFlow, we used ChatGPT as a supporting resource for technical guidance, implementation assistance, and troubleshooting.

### Areas of Assistance

- Clarifying Flutter, Dart, and Firebase concepts.
- Exploring implementation approaches and refining code.
- Resolving build errors and testing issues.
- Improving technical documentation.

### Verification and Ownership

We reviewed and tested AI-assisted suggestions before integrating them into the project. We take responsibility for the final implementation, design decisions, and submitted work.

### Validation

- 426 Flutter tests passed.
- 35 Firebase Functions tests passed.
- Flutter static analysis completed without issues.
- GitHub Actions checks passed during integration.

The personalized scheduling engine operates using a deterministic heuristic and does not require an external generative AI service at runtime.

### Calendar Export (.ics) Extra Credit

- **Tool and role:** Claude Code (Anthropic's Claude) was used to inspect the existing planner code, choose the schedule source and save mechanism, implement the iCalendar exporter, planner adapter, export service and Export to Calendar card, write the automated tests, debug problems found during verification, and draft the README section and `docs/calendar_export.md`. The ChatGPT assistance described above is project-wide; this entry does not attribute any of this feature's code, tests or documentation to ChatGPT.
- **Decisions made:** Export only the planner's scheduled study blocks from the plan on screen; write UTC times so no time zone definitions are needed; derive each event identifier from the task and block start so re-exporting the same plan can update rather than duplicate; escape text and fold lines as the iCalendar format requires; skip and count invalid or duplicate events; save through the existing `file_picker` dependency (Android save dialog, web download).
- **Rejected approaches:** Exporting group study sessions (the app provides them only as in-memory sample data), adding a share-sheet dependency, exporting deadlines or fixed commitments, including profile or account details, and any backend or security-rule change.
- **Problems found and fixed:** Two test fixtures were built incorrectly and were corrected. An unused constructor parameter triggered an analyzer lint and was removed. A review found that two different event ids could be written with the same identifier, and an id made only of control characters produced an empty one; regression tests were written first and failed, then the exporter was fixed. A demo step that could not be performed in the app was corrected.
- **Verification:** After merging the latest `origin/main`, the full Flutter suite passed with 498 tests (the 426 existing tests plus 72 new calendar export tests), `flutter analyze` reported no issues, `dart format --set-exit-if-changed lib test` reported no changes, and `flutter build web --debug` succeeded. A generated file, including a randomized run of 600 events with special characters, multi-byte text and long lines, was parsed back by the independent Python `icalendar` library with no mismatches.
- **Not verified:** Saving on a physical Android device or through a browser download, and importing the file into Google Calendar, Apple Calendar or Outlook.
