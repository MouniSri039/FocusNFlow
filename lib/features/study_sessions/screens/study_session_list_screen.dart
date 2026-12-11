import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../logic/study_session_filter.dart';
import '../models/study_session.dart';
import '../providers/study_session_provider.dart';
import '../widgets/study_session_card.dart';
import 'create_study_session_screen.dart';
import 'study_session_details_screen.dart';

class StudySessionListScreen extends StatefulWidget {
  const StudySessionListScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
  });

  final StudyGroup group;
  final String currentUserId;
  final StudySessionProvider provider;

  @override
  State<StudySessionListScreen> createState() => _StudySessionListScreenState();
}

class _StudySessionListScreenState extends State<StudySessionListScreen> {
  StudySessionPeriod _period = StudySessionPeriod.upcoming;
  late Stream<List<StudySession>> _sessionsStream;

  bool get _isMember => widget.group.memberIds.contains(widget.currentUserId);

  @override
  void initState() {
    super.initState();
    _sessionsStream = _createStream();
  }

  Stream<List<StudySession>> _createStream() => widget.provider.watchSessions(
    widget.group.id,
    userId: widget.currentUserId,
  );

  void _retry() => setState(() => _sessionsStream = _createStream());

  Future<void> _createSession() async {
    if (!_isMember) return;
    final created = await Navigator.of(context).push<StudySession>(
      MaterialPageRoute<StudySession>(
        builder: (_) => CreateStudySessionScreen(
          group: widget.group,
          currentUserId: widget.currentUserId,
          provider: widget.provider,
        ),
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Session created.')));
    }
  }

  Future<void> _openDetails(StudySession session) async {
    await Navigator.of(context).push<StudySession>(
      MaterialPageRoute<StudySession>(
        builder: (_) => StudySessionDetailsScreen(
          group: widget.group,
          session: session,
          currentUserId: widget.currentUserId,
          provider: widget.provider,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Study sessions')),
      floatingActionButton: _isMember
          ? FloatingActionButton.extended(
              key: const ValueKey('study-session-create'),
              onPressed: _createSession,
              backgroundColor: const Color(0xFF1D4E78),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Create session'),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.group.name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: const Color(0xFF18344C),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2F9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Sample sessions are stored in memory only and are not persistent.',
                      key: ValueKey('study-session-sample-disclaimer'),
                      style: TextStyle(color: Color(0xFF1D4E78)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<StudySessionPeriod>(
                    key: const ValueKey('study-session-period-filter'),
                    segments: const [
                      ButtonSegment(
                        value: StudySessionPeriod.upcoming,
                        label: Text('Upcoming'),
                      ),
                      ButtonSegment(
                        value: StudySessionPeriod.past,
                        label: Text('Past'),
                      ),
                      ButtonSegment(
                        value: StudySessionPeriod.cancelled,
                        label: Text('Cancelled'),
                      ),
                    ],
                    selected: {_period},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        setState(() => _period = selection.first),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<StudySession>>(
                key: const ValueKey('study-session-stream'),
                stream: _sessionsStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(
                        key: ValueKey('study-session-loading'),
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    final isUnauthorized =
                        snapshot.error is StudySessionUnauthorizedException;
                    return _StateMessage(
                      key: const ValueKey('study-session-error'),
                      icon: isUnauthorized
                          ? Icons.lock_outline_rounded
                          : Icons.cloud_off_outlined,
                      title: isUnauthorized
                          ? 'Group member access required'
                          : 'Could not load sessions',
                      message: isUnauthorized
                          ? 'Only current group members can view study sessions.'
                          : 'Check your access and try again.',
                      action: OutlinedButton.icon(
                        key: const ValueKey('study-session-retry'),
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    );
                  }
                  final allSessions = snapshot.data ?? const <StudySession>[];
                  final filtered = filterStudySessions(
                    allSessions,
                    filters: StudySessionFilters(period: _period),
                  );
                  if (filtered.isEmpty) {
                    return _StateMessage(
                      key: const ValueKey('study-session-empty'),
                      icon: Icons.event_busy_outlined,
                      title: allSessions.isEmpty
                          ? 'No sessions yet'
                          : _emptyTitle(_period),
                      message: allSessions.isEmpty
                          ? 'Create a session for your group to get started.'
                          : 'There are no sessions in this category.',
                    );
                  }
                  return ListView.separated(
                    key: const ValueKey('study-session-list'),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => StudySessionCard(
                      session: filtered[index],
                      onTap: () => _openDetails(filtered[index]),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _emptyTitle(StudySessionPeriod period) => switch (period) {
    StudySessionPeriod.upcoming => 'No upcoming sessions',
    StudySessionPeriod.past => 'No past sessions',
    StudySessionPeriod.cancelled => 'No cancelled sessions',
    StudySessionPeriod.all => 'No sessions',
  };
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppTheme.primary),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
