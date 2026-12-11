import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';
import '../providers/focus_session_provider.dart';

/// Participant room for Milestone 2. The synchronized countdown and controls
/// are intentionally deferred to the next milestone.
class FocusSessionRoomScreen extends StatefulWidget {
  const FocusSessionRoomScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
    required this.initialSnapshot,
  });

  final StudyGroup group;
  final String currentUserId;
  final FocusSessionProvider provider;
  final FocusSessionSnapshot initialSnapshot;

  @override
  State<FocusSessionRoomScreen> createState() => _FocusSessionRoomScreenState();
}

class _FocusSessionRoomScreenState extends State<FocusSessionRoomScreen> {
  late Stream<FocusSessionSnapshot> _session;

  @override
  void initState() {
    super.initState();
    _session = _createStream();
  }

  Stream<FocusSessionSnapshot> _createStream() => widget.provider.watchSession(
    widget.group.id,
    widget.initialSnapshot.session.id,
    userUid: widget.currentUserId,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('focus-session-room-back'),
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Focus session'),
      ),
      body: SafeArea(
        child: StreamBuilder<FocusSessionSnapshot>(
          stream: _session,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(
                key: ValueKey('focus-session-room-loading'),
                child: CircularProgressIndicator(),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return const _RoomErrorState();
            }
            return _RoomContent(group: widget.group, snapshot: snapshot.data!);
          },
        ),
      ),
    );
  }
}

class _RoomContent extends StatelessWidget {
  const _RoomContent({required this.group, required this.snapshot});

  final StudyGroup group;
  final FocusSessionSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final session = snapshot.session;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          group.name,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: const Color(0xFF1D4E78),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          session.name,
          key: const ValueKey('focus-session-room-name'),
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: AppTheme.ink, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE5EAF0)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RoomDetail(label: 'Created by', value: session.creatorUid),
                _RoomDetail(
                  label: 'Focus',
                  value: _durationLabel(session.focusDuration),
                ),
                _RoomDetail(
                  label: 'Break',
                  value: _durationLabel(session.breakDuration),
                ),
                _RoomDetail(label: 'Status', value: _statusLabel(session)),
                _RoomDetail(
                  label: 'Participants',
                  value: '${snapshot.activeParticipants.length}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Participants',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ...snapshot.participants.map(_ParticipantTile.new),
        const SizedBox(height: 18),
        const _MilestoneNotice(),
      ],
    );
  }
}

class _ParticipantTile extends StatelessWidget {
  const _ParticipantTile(this.participant);

  final FocusParticipant participant;

  @override
  Widget build(BuildContext context) {
    final detail = !participant.isMember
        ? 'Left session'
        : participant.presence == FocusParticipantPresence.online
        ? 'Online'
        : 'Temporarily offline';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFEAF2F9),
        foregroundColor: const Color(0xFF1D4E78),
        child: Icon(
          participant.presence == FocusParticipantPresence.online
              ? Icons.person_outline_rounded
              : Icons.person_off_outlined,
        ),
      ),
      title: Text(participant.userUid),
      subtitle: Text(detail),
    );
  }
}

class _RoomDetail extends StatelessWidget {
  const _RoomDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: const TextStyle(color: Colors.black54)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

String _statusLabel(FocusSession session) => switch (session.status) {
  FocusSessionStatus.waiting => 'Waiting for the creator to start',
  FocusSessionStatus.running =>
    session.phase == FocusSessionPhase.focus
        ? 'Focus in progress'
        : 'Break in progress',
  FocusSessionStatus.paused => 'Paused',
  FocusSessionStatus.completed => 'Completed',
  FocusSessionStatus.cancelled => 'Ended',
};

String _durationLabel(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '${duration.inMinutes} minutes';
  if (minutes == 0) return '$hours hours';
  return '$hours hours $minutes minutes';
}

class _MilestoneNotice extends StatelessWidget {
  const _MilestoneNotice();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('focus-session-room-timer-notice'),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F1FF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text(
      'This is the session lobby. The synchronized countdown and controls are coming in the next milestone.',
      style: TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}

class _RoomErrorState extends StatelessWidget {
  const _RoomErrorState();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Text(
        'This session is unavailable or you no longer have group access.',
        textAlign: TextAlign.center,
      ),
    ),
  );
}
