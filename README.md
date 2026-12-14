# FocusNFlow

### Plan Smarter. Study Better. Stay Connected.

By:
Mouni Sri Nallapaneni (003013851)
Akshitha Sainath Sanagarapu (003027780)

FocusNFlow is a student-focused study planning and campus collaboration application developed using Flutter and Firebase.

As students, we know how difficult it can be to manage assignments, deadlines, study schedules, and group activities at the same time. We wanted to build something that brings these activities together in one place and makes organizing academic work easier.

Our goal was to create an application that helps students plan their work, collaborate with classmates, discover campus study spaces, and stay focused during study sessions.


## Final Project Deliverables

- [Final Demo Video](https://youtu.be/Nxxbssllmgc)
- [Final Project Presentation](https://github.com/MouniSri039/FocusNFlow/releases/download/v1.0.1/FocusNFlow_Akshitha_MouniSri.pptx)
- [Android Release APK](https://github.com/MouniSri039/FocusNFlow/releases/download/v1.0.1/FocusNFlow-v1.0.1.apk)
- [Emulator Demo APK](https://github.com/MouniSri039/FocusNFlow/releases/download/v1.0.1/FocusNFlow-Emulator-Demo.apk)
- [Final GitHub Release](https://github.com/MouniSri039/FocusNFlow/releases/tag/v1.0.1)

The standard Android APK connects to Firebase cloud services.
The emulator demo APK supports local Cloud Functions and Storage
workflows using the Firebase Emulator Suite.

## What Can You Do With FocusNFlow?

### 1. User Authentication
Students can create accounts, sign in, and securely access their personal application experience.

### 2. Study Groups
Students can create study groups, discover existing groups, and join or leave groups based on their interests and courses.

### 3. Group Messaging
Group members can communicate with one another through shared conversations, making it easier to discuss assignments and coordinate their work.

### 4. Campus Room Discovery
Students can explore available campus study spaces, search by building, and filter rooms based on capacity and facilities.

### 5. Study Sessions
Group members can coordinate study sessions and organize their study activities together.

### 6. Shared Focus Timer
The Shared Focus Timer allows members of a Study Group to participate in the same focus session. Participants can see synchronized timer updates, manage their session participation, and monitor one another's presence.

The timer supports configurable focus and break durations, pause and resume controls, and timestamp-based synchronization.

### 7. Study Planning
FocusNFlow also brings academic planning into the same application, helping students organize their tasks and study activities.

Generated study plans can also be exported as an `.ics` calendar file for Google Calendar, Apple Calendar or Outlook (see [Calendar Export](#calendar-export-ics)).


## Personalized Study Planning

FocusNFlow provides a personalized academic planning workspace where students can:

- Maintain private academic profiles and course preferences.
- Configure study availability, focus durations, and recovery breaks.
- Create, edit, complete, and delete academic tasks.
- Specify deadlines, estimated durations, difficulty, and prerequisites.
- Manage fixed commitments.
- Generate and save personalized study schedules.
- Compare personalized schedules against a deadline-first baseline.
- Export a generated study plan as an `.ics` calendar file.

## Calendar Export (.ics)

Generated study plans can be exported as a standard `.ics` calendar file and imported into Google Calendar, Apple Calendar or Outlook, so study blocks appear alongside classes and work in the calendar a student already uses. This is an extra-credit feature.

**How to export:** open **Study planner > Generate study plan**, tap **Generate personalized plan**, then tap **Export to Calendar** in the card under the plan summary. On Android a save dialog lets you choose where the file is stored; on web the browser downloads `focusnflow-study-plan-YYYYMMDD.ics`. Then import the file in your calendar app (for example Google Calendar > Settings > Import & export).

**What is exported:** only the scheduled study blocks of the plan shown on screen. Unscheduled tasks, deadlines, fixed commitments and group study sessions are not exported. Times are written in UTC and displayed in the viewer's local time zone. The file contains task titles, times, course and difficulty. It contains no account or profile details, and nothing is uploaded.

**Limitations:** saving on a physical Android device and importing into Google Calendar, Apple Calendar and Outlook have not been verified; the automated tests check the generated file contents. Regenerating a plan can change event identifiers, so a previously imported copy may need to be deleted by hand. Group study sessions are not exported because the app currently provides them only as in-memory sample data.

The export adds no dependency, backend call or security-rule change. See [Calendar export notes](docs/calendar_export.md) for the file format, the repeatable demo and test procedure, and further limitations.

## Graduate Feature: Conflict-Aware Recovery Engine

The scheduling engine uses a bounded heuristic to construct personalized study schedules while respecting hard constraints.

The engine considers:

- Student availability and fixed commitments.
- Task deadlines and prerequisite ordering.
- Estimated task duration and difficulty.
- Study block lengths and recovery preferences.
- Daily workload distribution and deadline risk.

When a complete schedule cannot be generated, the engine identifies unscheduled tasks, explains conflicts, and presents advisory recovery alternatives.

Recovery recommendations do not automatically change deadlines or student preferences. Difficulty and recovery settings represent non-medical study preferences.

The heuristic does not guarantee a globally optimal schedule.

## Scheduling Evaluation

The personalized scheduler is evaluated against a deadline-first baseline using reproducible scenarios covering:

- Feasible academic workloads.
- Competing deadlines and insufficient study time.
- Prerequisite ordering.
- Missing availability and duration information.
- Conflicting fixed commitments.
- Sudden reductions in availability.
- Workload distribution and recovery preferences.

Evaluation metrics include schedule feasibility, deadline risk, unscheduled tasks, workload imbalance, and execution time.

Detailed results:

- [Optimizer evaluation](evidence/evaluation/optimizer_test_results.txt)
- [Final planner evaluation](evidence/evaluation/final_planner_evaluation.txt)

## Firebase Services

| Service | Implementation |
|---|---|
| Authentication | Email/password and Google Sign-In |
| Cloud Firestore | Private profiles, tasks, commitments, saved plans, groups and focus session state |
| Cloud Storage | Private study material upload, retrieval, deletion and progress tracking |
| Cloud Functions | Study summaries, automatic statistics updates and collaborative session operations |
| Cloud Messaging | Topic subscriptions and planner notification routing |
| Analytics | Screen tracking and custom study plan generation events |
| Crashlytics | Android crash reporting |
| Remote Config | Remotely configurable application announcements |

## Security and Reliability

- Authentication-based ownership checks protect private student records.
- Storage rules restrict file access, supported content types and file sizes.
- Server-side functions validate collaborative operations.
- Shared focus sessions use authoritative backend state and versioned transitions.
- Automated GitHub Actions checks validate Flutter analysis and regression tests.
- Firebase security scripts exercise authorized and unauthorized access scenarios.

## Verification and Testing

The Shared Focus Timer integration reported:

- 426 passing Flutter tests.
- 35 passing Firebase Functions tests.
- No Flutter static analysis issues.

After the calendar export was added, the full Flutter suite reported 498 passing tests (the 426 above plus 72 calendar export tests), `flutter analyze` reported no issues, and `flutter build web --debug` completed successfully.

Earlier Firebase integration testing included 13 Firestore and 11 Storage security scenarios.

Final manual integration testing confirmed application installation, study group creation, focus session creation, timer startup, participant presence and session termination.

Evidence is available in the [evidence directory](evidence/).

## APK and Demonstration Modes

Two Android APK variants are prepared for the final project.

- **FocusNFlow-v1.0.1.apk:** Standard release build configured for live Firebase services.
- **FocusNFlow-Emulator-Demo.apk:** Debug demonstration build configured for the local Firebase Emulator Suite.

The emulator demonstration build requires a running Firebase Emulator Suite and an Android emulator capable of reaching the host computer.

Cloud Storage and Cloud Functions are demonstrated locally because the project uses Firebase's free Spark plan. Backend-dependent features requiring undeployed functions are not fully available in the standard release build.

The campus room catalog contains sample data rather than verified real-time university occupancy information.

## Technology Stack

| Area | Technologies |
|---|---|
| Mobile application | Flutter, Dart |
| Authentication | Firebase Authentication |
| Database | Cloud Firestore |
| Backend operations | Firebase Cloud Functions |
| Notifications | Firebase Cloud Messaging |
| File storage | Cloud Storage for Firebase |
| Monitoring | Firebase Analytics, Crashlytics |
| Configuration | Firebase Remote Config |
| Development tools | Android Studio, VS Code, Git, GitHub |
| Testing | Flutter Test, Firebase Emulator Suite |

## How the Application Works

FocusNFlow uses Flutter for its mobile interface and Firebase for authentication, data storage, and backend operations.

The application follows a feature-based structure, keeping different parts of the application organized independently.

Firebase Authentication manages user identity. Cloud Firestore stores application data, while Cloud Functions handle operations that require server-side validation and authorization.

For features such as the Shared Focus Timer, the backend maintains the authoritative session state so that participants can see consistent updates across devices.

## Download FocusNFlow

- [Standard Android APK](https://github.com/MouniSri039/FocusNFlow/releases/download/v1.0.1/FocusNFlow-v1.0.1.apk)
- [Firebase Emulator Demo APK](https://github.com/MouniSri039/FocusNFlow/releases/download/v1.0.1/FocusNFlow-Emulator-Demo.apk)
- [Release Notes](https://github.com/MouniSri039/FocusNFlow/releases/tag/v1.0.1)

The emulator demo requires the local Firebase Emulator Suite for Cloud Functions and Storage workflows.

## Getting Started

### Prerequisites

Make sure you have the following installed:

- Flutter SDK
- Dart SDK
- Android Studio or Visual Studio Code
- Firebase CLI
- Node.js and npm

### Installation

Clone the repository:

```bash
git clone https://github.com/MouniSri039/FocusNFlow.git
```

Navigate to the project:

```bash
cd FocusNFlow
```

Install Flutter dependencies:

```bash
flutter pub get
```

Make sure the Firebase project configuration is available before running the application.

Run the application:

```bash
flutter run
```

### Firebase Emulator Setup

The project includes a Firebase Emulator configuration for local development.

Start the configured services:

```powershell
cd functions
npm ci
cd ..
firebase emulators:start --project focusnflow-gsu-as-ms-2026 --only auth,firestore,functions,pubsub,storage
```

To run the application using the local emulators:

```powershell
flutter run --dart-define=USE_FIREBASE_EMULATORS=true
```

For demonstration mode using sample Study Group data:

```powershell
flutter run --dart-define=USE_SAMPLE_STUDY_GROUPS=true
```

Sample mode is intended for demonstrations and does not provide persistent Study Group data.

## Running Tests

Run the Flutter test suite:

```bash
flutter test
```

Run static analysis:

```bash
flutter analyze
```

Check Dart formatting:

```bash
dart format --set-exit-if-changed lib test
```

For additional Firebase security and backend test instructions, refer to the project documentation.

## Project Structure

```text
FocusNFlow/
├── lib/
│   ├── features/
│   │   ├── auth/
│   │   ├── dashboard/
│   │   ├── focus_timer/
│   │   ├── study_groups/
│   │   └── ...
│   └── main.dart
├── functions/
│   ├── index.js
│   └── test/
├── test/
├── scripts/
├── docs/
├── firebase.json
├── firestore.rules
├── firestore.indexes.json
└── README.md
```

## Our Team

**Mouni Sri Nallapaneni**

- Campus room discovery and study groups.
- Group membership, messaging and study sessions.
- Shared focus timer, backend synchronization and participant presence.
- Collaborative feature testing and documentation.

**Akshitha Sainath Sanagarapu**

- Application foundation and Firebase authentication.
- Private academic profiles and task management.
- Personalized scheduling and graduate recovery engine.
- Baseline evaluation and scheduling regression tests.
- Firebase Storage, Functions, Messaging, Analytics, Crashlytics and Remote Config integrations.
- Firebase security testing, CI automation and final integration testing.

We worked together on FocusNFlow, contributing to the application's features, backend integration, testing, and documentation.

## Acknowledgment

This project was developed as part of our graduate coursework. Building FocusNFlow gave us an opportunity to work with mobile application development, Firebase, real-time collaboration, backend security, and software testing.

We hope FocusNFlow makes organizing student life a little easier!
