# FocusNFlow

### Plan Smarter. Study Better. Stay Connected.

FocusNFlow is a student-focused study planning and campus collaboration application developed using Flutter and Firebase.

As students, we know how difficult it can be to manage assignments, deadlines, study schedules, and group activities at the same time. We wanted to build something that brings these activities together in one place and makes organizing academic work easier.

Our goal was to create an application that helps students plan their work, collaborate with classmates, discover campus study spaces, and stay focused during study sessions.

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

## Technology Stack

| Area | Technologies |
|---|---|
| Mobile application | Flutter, Dart |
| Authentication | Firebase Authentication |
| Database | Cloud Firestore |
| Backend operations | Firebase Cloud Functions |
| Notifications | Firebase Cloud Messaging |
| Development tools | Android Studio, VS Code, Git, GitHub |
| Testing | Flutter Test, Firebase Emulator Suite |

## How the Application Works

FocusNFlow uses Flutter for its mobile interface and Firebase for authentication, data storage, and backend operations.

The application follows a feature-based structure, keeping different parts of the application organized independently.

Firebase Authentication manages user identity. Cloud Firestore stores application data, while Cloud Functions handle operations that require server-side validation and authorization.

For features such as the Shared Focus Timer, the backend maintains the authoritative session state so that participants can see consistent updates across devices.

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
firebase emulators:start --only auth,firestore,functions,pubsub,storage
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

**Akshitha Sainath Sanagarapu**

We worked together on FocusNFlow, contributing to the application's features, backend integration, testing, and documentation.

## Acknowledgment

This project was developed as part of our graduate coursework. Building FocusNFlow gave us an opportunity to work with mobile application development, Firebase, real-time collaboration, backend security, and software testing.

We hope FocusNFlow makes organizing student life a little easier!