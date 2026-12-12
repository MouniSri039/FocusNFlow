import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';
import '../providers/focus_session_provider.dart';
import 'create_focus_session_screen.dart';
import 'focus_session_room_screen.dart';

class FocusSessionLobbyScreen extends StatefulWidget {
  const FocusSessionLobbyScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
    this.isDemoData = true,
  });

  final StudyGroup group;
  final String currentUserId;
  final FocusSessionProvider provider;
  final bool isDemoData;

  @override
  State<FocusSessionLobbyScreen> createState() =>
      _FocusSessionLobbyScreenState();
}

class _FocusSessionLobbyScreenState extends State<FocusSessionLobbyScreen> {
  late Stream<List<FocusSessionSnapshot>> _sessions;
  String? _joiningSessionId;
  bool _isCreating = false;

  bool get _isMember => widget.group.memberIds.contains(widget.currentUserId);

  @override
  void initState() {
    super.initState();
    _sessions = _createStream();
  }

  Stream<List<FocusSessionSnapshot>> _createStream() => widget.provider
      .watchSessions(widget.group.id, userUid: widget.currentUserId);

  void _retry() => setState(() => _sessions = _createStream());

  Future<void> _createSession() async {
    if (!_isMember || _isCreating || _joiningSessionId != null) return;
    setState(() => _isCreating = true);
    try {
      final created = await Navigator.of(context).push<FocusSessionSnapshot>(
        MaterialPageRoute<FocusSessionSnapshot>(
          builder: (_) => CreateFocusSessionScreen(
            group: widget.group,
            currentUserId: widget.currentUserId,
            provider: widget.provider,
          ),
        ),
      );
      if (!mounted || created == null) return;
      setState(() => _isCreating = false);
      await _openSession(created);
      if (!mounted) return;
      _showMessage('Session created. You joined automatically.');
    } catch (error) {
      if (!mounted) return;
      _showError(_accessError(error));
    } finally {
      if (mounted && _isCreating) setState(() => _isCreating = false);
    }
  }

  Future<void> _joinOrOpen(FocusSessionSnapshot snapshot) async {
    if (!_isMember || _isCreating || _joiningSessionId != null) return;
    final session = snapshot.session;
    final isParticipant = snapshot.activeParticipants.any(
      (participant) => participant.userUid == widget.currentUserId,
    );
    if (session.isTerminal && !isParticipant) return;

    setState(() => _joiningSessionId = session.id);
    try {
      final destination = isParticipant
          ? snapshot
          : await widget.provider.joinSession(
              widget.group.id,
              session.id,
              userUid: widget.currentUserId,
            );
      if (!mounted) return;
      await _openSession(destination);
    } catch (error) {
      if (!mounted) return;
      _showError(_accessError(error));
    } finally {
      if (mounted && _joiningSessionId == session.id) {
        setState(() => _joiningSessionId = null);
      }
    }
  }

  Future<void> _openSession(FocusSessionSnapshot snapshot) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => FocusSessionRoomScreen(
            group: widget.group,
            currentUserId: widget.currentUserId,
            provider: widget.provider,
            initialSnapshot: snapshot,
            isDemoData: widget.isDemoData,
          ),
        ),
      );

  String _accessError(Object error) {
    if (error is FocusSessionUnauthorizedException ||
        error is FocusSessionGroupNotFoundException) {
      return 'You no longer have access to this study group.';
    }
    if (error is FocusSessionNotFoundException ||
        error is FocusSessionInvalidTransitionException) {
      return 'This focus session is no longer available to join.';
    }
    if (error is FocusSessionFullException) {
      return 'This focus session is full.';
    }
    if (error is FocusSessionOfflineException) {
      return 'You appear to be offline. The session will reconnect when your connection returns.';
    }
    return 'Could not open the focus session. Please try again.';
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('focus-session-lobby-back'),
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Focus sessions'),
      ),
      floatingActionButton: _isMember
          ? FloatingActionButton.extended(
              key: const ValueKey('focus-session-create-action'),
              onPressed: _isCreating || _joiningSessionId != null
                  ? null
                  : _createSession,
              backgroundColor: const Color(0xFF1D4E78),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create session'),
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.group.name,
                    key: const ValueKey('focus-session-group-name'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: const Color(0xFF1D4E78),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Join a shared focus block or start one for your group.',
                    style: TextStyle(color: Color(0xFF626274), height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  widget.isDemoData
                      ? const _SampleNotice()
                      : const _LiveSyncNotice(),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<FocusSessionSnapshot>>(
                stream: _sessions,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const _LoadingState();
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return _ErrorState(
                      unauthorized:
                          snapshot.error is FocusSessionUnauthorizedException,
                      offline: snapshot.error is FocusSessionOfflineException,
                      onRetry: _retry,
                    );
                  }
                  final sessions = snapshot.data!;
                  if (sessions.isEmpty) return const _EmptyState();
                  return ListView.separated(
                    key: const ValueKey('focus-session-list'),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = sessions[index];
                      final id = item.session.id;
                      final isParticipant = item.activeParticipants.any(
                        (participant) =>
                            participant.userUid == widget.currentUserId,
                      );
                      return _SessionCard(
                        snapshot: item,
                        isParticipant: isParticipant,
                        isBusy: _joiningSessionId == id,
                        onPressed:
                            _isMember &&
                                !_isCreating &&
                                _joiningSessionId == null
                            ? () => _joinOrOpen(item)
                            : null,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.snapshot,
    required this.isParticipant,
    required this.isBusy,
    required this.onPressed,
  });

  final FocusSessionSnapshot snapshot;
  final bool isParticipant;
  final bool isBusy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final session = snapshot.session;
    final isTerminal = session.isTerminal;
    final actionLabel = isBusy
        ? 'Joining…'
        : isParticipant
        ? 'Open session'
        : isTerminal
        ? 'Ended'
        : 'Join session';
    final phaseLabel = _phaseLabel(session);

    return Card(
      key: ValueKey('focus-session-card-${session.id}'),
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    session.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF18344C),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _StatusBadge(label: phaseLabel, terminal: isTerminal),
              ],
            ),
            const SizedBox(height: 12),
            _InfoLine(
              icon: Icons.person_outline_rounded,
              label: 'Created by ${session.creatorUid}',
            ),
            const SizedBox(height: 7),
            _InfoLine(
              icon: Icons.timer_outlined,
              label:
                  '${_durationLabel(session.focusDuration)} focus  ·  '
                  '${_durationLabel(session.breakDuration)} break',
            ),
            const SizedBox(height: 7),
            _InfoLine(
              icon: Icons.groups_outlined,
              label: '${snapshot.activeParticipants.length} participants',
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                key: ValueKey('focus-session-action-${session.id}'),
                onPressed: isTerminal && !isParticipant ? null : onPressed,
                child: isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(actionLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: const Color(0xFF55718A)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(label, style: const TextStyle(color: AppTheme.ink)),
      ),
    ],
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.terminal});

  final String label;
  final bool terminal;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: terminal ? const Color(0xFFF1F2F4) : const Color(0xFFEAF2F9),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: terminal ? const Color(0xFF68727A) : const Color(0xFF1D4E78),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

String _phaseLabel(FocusSession session) => switch (session.status) {
  FocusSessionStatus.waiting => 'Waiting',
  FocusSessionStatus.running =>
    session.phase == FocusSessionPhase.focus ? 'Focus' : 'Break',
  FocusSessionStatus.paused =>
    session.phase == FocusSessionPhase.focus
        ? 'Paused · Focus'
        : 'Paused · Break',
  FocusSessionStatus.completed => 'Completed',
  FocusSessionStatus.cancelled => 'Cancelled',
};

String _durationLabel(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '${duration.inMinutes} min';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

class _SampleNotice extends StatelessWidget {
  const _SampleNotice();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('focus-session-sample-notice'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F1FF),
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Row(
      children: [
        Icon(Icons.science_outlined, color: AppTheme.primary, size: 20),
        SizedBox(width: 9),
        Expanded(
          child: Text(
            'SAMPLE SESSIONS · Stored in memory only; not persistent.',
            style: TextStyle(color: AppTheme.ink, height: 1.35),
          ),
        ),
      ],
    ),
  );
}

class _LiveSyncNotice extends StatelessWidget {
  const _LiveSyncNotice();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('focus-session-live-notice'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF2F9),
      borderRadius: BorderRadius.circular(14),
    ),
    child: const Row(
      children: [
        Icon(Icons.cloud_sync_outlined, color: Color(0xFF1D4E78), size: 20),
        SizedBox(width: 9),
        Expanded(child: Text('Session updates sync live with your group.')),
      ],
    ),
  );
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) => const Center(
    key: ValueKey('focus-session-loading'),
    child: CircularProgressIndicator(),
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    required this.unauthorized,
    required this.offline,
    required this.onRetry,
  });

  final bool unauthorized;
  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            unauthorized
                ? Icons.lock_outline_rounded
                : Icons.cloud_off_outlined,
            size: 42,
            color: const Color(0xFF1D4E78),
          ),
          const SizedBox(height: 12),
          Text(
            unauthorized
                ? 'Group member access required'
                : offline
                ? 'Connection unavailable'
                : 'Sessions unavailable',
            key: const ValueKey('focus-session-error'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            unauthorized
                ? 'Only current study group members can view these sessions.'
                : offline
                ? 'The timer will reconnect when your connection returns.'
                : 'Could not load focus sessions. Check access and try again.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('focus-session-retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_outlined, size: 42, color: Color(0xFF1D4E78)),
          SizedBox(height: 12),
          Text(
            'No focus sessions yet',
            key: ValueKey('focus-session-empty'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text('Create a session for your group to get started.'),
        ],
      ),
    ),
  );
}
