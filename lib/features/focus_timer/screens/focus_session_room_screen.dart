import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';
import '../providers/focus_session_provider.dart';

/// Read-only live view of one focus session.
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
  StreamSubscription<FocusSessionSnapshot>? _subscription;
  FocusSessionSnapshot? _snapshot;
  Object? _streamError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant FocusSessionRoomScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id ||
        oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.provider != widget.provider ||
        oldWidget.initialSnapshot.session.id !=
            widget.initialSnapshot.session.id) {
      _snapshot = null;
      _streamError = null;
      _isLoading = true;
      _subscribe();
    }
  }

  void _subscribe() {
    unawaited(_subscription?.cancel());
    _subscription = widget.provider
        .watchSession(
          widget.group.id,
          widget.initialSnapshot.session.id,
          userUid: widget.currentUserId,
        )
        .listen(
          (snapshot) {
            if (!mounted) return;
            setState(() {
              _snapshot = snapshot;
              _streamError = null;
              _isLoading = false;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!mounted) return;
            setState(() {
              _snapshot = null;
              _streamError = error;
              _isLoading = false;
            });
          },
          onDone: () {
            if (!mounted || _streamError != null) return;
            setState(() {
              _snapshot = null;
              _streamError = StateError('The focus session is unavailable.');
              _isLoading = false;
            });
          },
        );
  }

  void _retry() {
    if (!mounted) return;
    setState(() {
      _snapshot = null;
      _streamError = null;
      _isLoading = true;
    });
    _subscribe();
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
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
        child: _isLoading
            ? const _LoadingState()
            : snapshot == null
            ? _RoomErrorState(
                unauthorized: _streamError is FocusSessionUnauthorizedException,
                onRetry: _retry,
              )
            : _RoomContent(group: widget.group, snapshot: snapshot),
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
      key: const ValueKey('focus-session-room-content'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          group.name,
          key: const ValueKey('focus-session-room-group-name'),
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
        const SizedBox(height: 18),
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
              children: [
                _RoomDetail(label: 'Created by', value: session.creatorUid),
                _RoomDetail(
                  label: 'Focus duration',
                  value: _durationLabel(session.focusDuration),
                ),
                _RoomDetail(
                  label: 'Break duration',
                  value: _durationLabel(session.breakDuration),
                ),
                _RoomDetail(
                  label: 'Phase',
                  value: _phaseLabel(session.phase),
                  key: const ValueKey('focus-session-phase'),
                ),
                _RoomDetail(
                  label: 'Status',
                  value: _statusLabel(session.status),
                  key: const ValueKey('focus-session-status'),
                ),
                _RoomDetail(
                  label: 'Participants',
                  value: '${snapshot.activeParticipants.length}',
                  key: const ValueKey('focus-session-participant-count'),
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
        const _SampleNotice(),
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
  const _RoomDetail({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        SizedBox(
          width: 125,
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

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) => const Center(
    key: ValueKey('focus-session-room-loading'),
    child: CircularProgressIndicator(),
  );
}

class _RoomErrorState extends StatelessWidget {
  const _RoomErrorState({required this.unauthorized, required this.onRetry});

  final bool unauthorized;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            unauthorized
                ? Icons.lock_outline_rounded
                : Icons.timer_off_outlined,
            size: 42,
            color: const Color(0xFF1D4E78),
          ),
          const SizedBox(height: 12),
          Text(
            unauthorized
                ? 'Group member access required'
                : 'Session unavailable',
            key: const ValueKey('focus-session-room-error'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            unauthorized ? 'You are no longer a member of this study group.' : 'The focus session could not be loaded. Try again or return to the lobby.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('focus-session-room-retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

class _SampleNotice extends StatelessWidget {
  const _SampleNotice();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('focus-session-room-sample-notice'),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F1FF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text(
      'Sample timer data is held in memory only and is not persistent.',
      style: TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}

String _phaseLabel(FocusSessionPhase phase) => switch (phase) {
  FocusSessionPhase.waiting => 'Ready to focus',
  FocusSessionPhase.focus => 'Focus',
  FocusSessionPhase.breakTime => 'Break',
  FocusSessionPhase.completed => 'Completed',
  FocusSessionPhase.cancelled => 'Ended',
};

String _statusLabel(FocusSessionStatus status) => switch (status) {
  FocusSessionStatus.waiting => 'Waiting for the creator to start',
  FocusSessionStatus.running => 'Running',
  FocusSessionStatus.paused => 'Paused',
  FocusSessionStatus.completed => 'Session complete',
  FocusSessionStatus.cancelled => 'Ended by the creator',
};

String _durationLabel(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '$minutes minutes';
  if (minutes == 0) return '$hours hours';
  return '$hours hours $minutes minutes';
}
