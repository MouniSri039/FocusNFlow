import '../planner/screens/planner_screen.dart';
import '../profile/screens/profile_screen.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../campus_rooms/providers/sample_campus_room_provider.dart';
import '../campus_rooms/providers/sample_room_request_provider.dart';
import '../campus_rooms/screens/campus_room_discovery_screen.dart';
import '../group_chat/providers/sample_group_chat_provider.dart';
import '../focus_timer/providers/sample_focus_session_provider.dart';
import '../focus_timer/providers/firestore_focus_session_provider.dart';
import '../focus_timer/providers/focus_session_provider.dart';
import '../study_groups/providers/sample_study_group_provider.dart';
import '../study_groups/providers/firestore_study_group_provider.dart';
import '../study_groups/providers/study_group_provider.dart';
import '../study_groups/screens/study_group_discovery_screen.dart';
import '../study_sessions/providers/sample_study_session_provider.dart';

const _defaultUseSampleStudyGroups = bool.fromEnvironment(
  'USE_SAMPLE_STUDY_GROUPS',
  defaultValue: false,
);

class DashboardScreen extends StatelessWidget {
  final User user;
  final Stream<String?>? authenticatedUserIds;
  final bool useSampleStudyGroups;

  const DashboardScreen({
    super.key,
    required this.user,
    this.authenticatedUserIds,
    this.useSampleStudyGroups = _defaultUseSampleStudyGroups,
  });

  @override
  Widget build(BuildContext context) {
    final name = user.displayName?.trim();
    final displayName = name == null || name.isEmpty
        ? user.email?.split('@').first ?? 'Student'
        : name;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'FocusNFlow',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              try {
                await AuthService().logout();
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Unable to complete sign-out.'),
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.waving_hand_rounded,
                  color: Colors.white,
                  size: 32,
                ),
                const SizedBox(height: 16),
                Text(
                  'Welcome, $displayName!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your productive study journey starts here.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Your workspace',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Account connected'),
              subtitle: Text('You are securely signed in.'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('My profile'),
              subtitle: const Text('Courses, availability and preferences'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_month_outlined),
              title: const Text('Study planner'),
              subtitle: const Text('Manage tasks, deadlines and workload'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PlannerScreen()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.meeting_room_outlined),
              title: const Text('Campus room discovery'),
              subtitle: const Text('Browse sample campus study spaces.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final roomProvider = const SampleCampusRoomProvider();
                final requestProvider = SampleRoomRequestProvider(
                  roomProvider: roomProvider,
                  requesterId: user.uid,
                );
                final authUserIds =
                    authenticatedUserIds ??
                    FirebaseAuth.instance.userChanges().map(
                      (authenticatedUser) => authenticatedUser?.uid,
                    );
                final navigator = Navigator.of(context);
                try {
                  await navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => CampusRoomDiscoveryScreen(
                        provider: roomProvider,
                        requestProvider: requestProvider,
                        authenticatedUserIds: authUserIds,
                      ),
                    ),
                  );
                } finally {
                  await requestProvider.dispose();
                }
              },
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('Study groups'),
              subtitle: Text(
                useSampleStudyGroups
                    ? 'Browse sample study groups.'
                    : 'Discover study groups and join classmates.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final StudyGroupProvider studyGroupProvider =
                    useSampleStudyGroups
                    ? SampleStudyGroupProvider()
                    : FirestoreStudyGroupProvider();
                final groupChatProvider = SampleGroupChatProvider(
                  studyGroupProvider: studyGroupProvider,
                );
                final studySessionProvider = SampleStudySessionProvider(
                  studyGroupProvider: studyGroupProvider,
                );
                final FocusSessionProvider focusSessionProvider =
                    useSampleStudyGroups
                    ? SampleFocusSessionProvider(
                        studyGroupProvider: studyGroupProvider,
                      )
                    : FirestoreFocusSessionProvider(
                        studyGroupProvider: studyGroupProvider,
                      );
                final navigator = Navigator.of(context);
                try {
                  await navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => StudyGroupDiscoveryScreen(
                        provider: studyGroupProvider,
                        chatProvider: groupChatProvider,
                        sessionProvider: studySessionProvider,
                        focusSessionProvider: focusSessionProvider,
                        currentUserId: user.uid,
                        isMockData: useSampleStudyGroups,
                      ),
                    ),
                  );
                } finally {
                  if (focusSessionProvider is SampleFocusSessionProvider) {
                    await focusSessionProvider.dispose();
                  }
                }
              },
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.email_outlined),
              title: const Text('Email address'),
              subtitle: Text(user.email ?? 'Not available'),
            ),
          ),
        ],
      ),
    );
  }
}
