import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../logic/focus_timer_state.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';
import '../providers/focus_session_provider.dart';
import '../widgets/focus_timer_display.dart';

/// Live view of one shared session. The visible countdown is derived from the
/// session's timestamp anchors; the local ticker only requests a repaint.
class FocusSessionRoomScreen extends StatefulWidget {
  const FocusSessionRoomScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
    required this.initialSnapshot,
    this.isDemoData = true,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final StudyGroup group;
  final String currentUserId;
  final FocusSessionProvider provider;
  final FocusSessionSnapshot initialSnapshot;
  final bool isDemoData;
  final DateTime Function() clock;

  @override
  State<FocusSessionRoomScreen> createState() => _FocusSessionRoomScreenState();
}

class _FocusSessionRoomScreenState extends State<FocusSessionRoomScreen>
    with WidgetsBindingObserver {
  StreamSubscription<FocusSessionSnapshot>? _subscription;
  Timer? _displayTicker;
  Timer? _presenceTicker;
  FocusSessionSnapshot? _snapshot;
  Object? _streamError;
  bool _isLoading = true;
  bool _isActing = false;
  bool _presenceUpdatePending = false;
  bool _presenceOffline = false;
  bool _hasExplicitlyLeft = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscribe();
    _startDisplayTicker();
  }

  @override
  void didUpdateWidget(covariant FocusSessionRoomScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id ||
        oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.provider != widget.provider ||
        oldWidget.initialSnapshot.session.id !=
            widget.initialSnapshot.session.id) {
      _stopPresenceHeartbeat(markOffline: true);
      _hasExplicitlyLeft = false;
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
              _presenceOffline = false;
              _isLoading = false;
            });
            _syncPresenceHeartbeat(snapshot);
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

  void _startDisplayTicker() {
    _displayTicker?.cancel();
    _displayTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _syncPresenceHeartbeat(FocusSessionSnapshot snapshot) {
    FocusParticipant? currentParticipant;
    for (final participant in snapshot.activeParticipants) {
      if (participant.userUid == widget.currentUserId) {
        currentParticipant = participant;
        break;
      }
    }
    if (currentParticipant == null) {
      _stopPresenceHeartbeat();
      return;
    }
    if (snapshot.session.isTerminal) {
      _stopPresenceHeartbeat();
      if (currentParticipant.presence == FocusParticipantPresence.online) {
        unawaited(_updatePresence(online: false));
      }
      return;
    }
    if (_displayTicker == null ||
        _presenceTicker != null ||
        _hasExplicitlyLeft) {
      return;
    }
    unawaited(_updatePresence(online: true));
    _presenceTicker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_updatePresence(online: true)),
    );
  }

  Future<void> _updatePresence({required bool online}) async {
    if (_presenceUpdatePending || _hasExplicitlyLeft) return;
    _presenceUpdatePending = true;
    try {
      await widget.provider.updatePresence(
        widget.group.id,
        widget.initialSnapshot.session.id,
        userUid: widget.currentUserId,
        online: online,
      );
      if (mounted && _presenceOffline) {
        setState(() => _presenceOffline = false);
      }
    } catch (error) {
      if (!mounted) return;
      if (error is FocusSessionOfflineException) {
        setState(() => _presenceOffline = true);
      } else if (error is FocusSessionUnauthorizedException ||
          error is FocusSessionGroupNotFoundException ||
          error is FocusSessionNotParticipantException) {
        _markUnavailable(error);
      }
    } finally {
      _presenceUpdatePending = false;
    }
  }

  void _stopPresenceHeartbeat({bool markOffline = false}) {
    _presenceTicker?.cancel();
    _presenceTicker = null;
    if (markOffline && !_hasExplicitlyLeft) {
      unawaited(_updatePresence(online: false));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startDisplayTicker();
      if (mounted) setState(() {});
      unawaited(_synchronizeAfterResume());
    } else {
      _displayTicker?.cancel();
      _displayTicker = null;
      _stopPresenceHeartbeat(markOffline: true);
    }
  }

  Future<void> _synchronizeAfterResume() async {
    final current = _snapshot;
    if (current == null || current.session.isTerminal) return;
    try {
      final refreshed = await widget.provider.synchronizeSession(
        widget.group.id,
        current.session.id,
        userUid: widget.currentUserId,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = refreshed;
        _streamError = null;
        _presenceOffline = false;
        _isLoading = false;
      });
      _syncPresenceHeartbeat(refreshed);
    } catch (error) {
      if (mounted) _markUnavailable(error);
    }
  }

  Future<void> _runControl(_TimerAction action) async {
    final current = _snapshot;
    if (_isActing || current == null || !_isCreator(current.session)) return;
    setState(() => _isActing = true);
    try {
      final session = current.session;
      final updated = switch (action) {
        _TimerAction.start => await widget.provider.startSession(
          widget.group.id,
          session.id,
          userUid: widget.currentUserId,
          expectedVersion: session.version,
        ),
        _TimerAction.pause => await widget.provider.pauseSession(
          widget.group.id,
          session.id,
          userUid: widget.currentUserId,
          expectedVersion: session.version,
        ),
        _TimerAction.resume => await widget.provider.resumeSession(
          widget.group.id,
          session.id,
          userUid: widget.currentUserId,
          expectedVersion: session.version,
        ),
        _TimerAction.end => await widget.provider.endSession(
          widget.group.id,
          session.id,
          userUid: widget.currentUserId,
          expectedVersion: session.version,
        ),
      };
      if (!mounted) return;
      setState(() => _snapshot = updated);
      _showFeedback(switch (action) {
        _TimerAction.start => 'Focus session started.',
        _TimerAction.pause => 'Focus session paused.',
        _TimerAction.resume => 'Focus session resumed.',
        _TimerAction.end => 'Focus session ended.',
      });
    } catch (error) {
      if (!mounted) return;
      if (error is FocusSessionStaleVersionException ||
          error is FocusSessionInvalidTransitionException) {
        await _refreshAfterConflict();
        if (!mounted) return;
        _showFeedback(
          'The session changed elsewhere. The latest timer state was loaded.',
          isError: true,
        );
      } else if (error is FocusSessionUnauthorizedException ||
          error is FocusSessionGroupNotFoundException ||
          error is FocusSessionNotFoundException) {
        _markUnavailable(error);
      } else if (error is FocusSessionCreatorOnlyException) {
        _showFeedback(
          'Only the session creator can control this timer.',
          isError: true,
        );
      } else {
        _showFeedback(
          'Could not update the timer. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _refreshAfterConflict() async {
    final current = _snapshot;
    if (current == null) return;
    try {
      final latest = await widget.provider.synchronizeSession(
        widget.group.id,
        current.session.id,
        userUid: widget.currentUserId,
      );
      if (!mounted) return;
      setState(() => _snapshot = latest);
    } catch (error) {
      if (mounted) _markUnavailable(error);
    }
  }

  Future<void> _leaveSession() async {
    final current = _snapshot;
    if (_isActing || current == null || !_isActiveParticipant(current)) return;
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave focus session?'),
        content: const Text(
          'You can rejoin this session while it is available.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave session'),
          ),
        ],
      ),
    );
    if (shouldLeave != true || !mounted) return;

    setState(() => _isActing = true);
    try {
      await widget.provider.leaveSession(
        widget.group.id,
        current.session.id,
        userUid: widget.currentUserId,
      );
      _hasExplicitlyLeft = true;
      _stopPresenceHeartbeat();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      if (error is FocusSessionUnauthorizedException ||
          error is FocusSessionGroupNotFoundException ||
          error is FocusSessionNotFoundException) {
        _markUnavailable(error);
      } else {
        _showFeedback(
          'Could not leave the focus session. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  bool _isCreator(FocusSession session) =>
      session.creatorUid == widget.currentUserId;

  bool _isActiveParticipant(FocusSessionSnapshot snapshot) => snapshot
      .activeParticipants
      .any((participant) => participant.userUid == widget.currentUserId);

  void _markUnavailable(Object error) {
    _stopPresenceHeartbeat();
    setState(() {
      _snapshot = null;
      _streamError = error;
      _isLoading = false;
    });
  }

  void _showFeedback(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  Future<void> _retry() async {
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
    WidgetsBinding.instance.removeObserver(this);
    _displayTicker?.cancel();
    _stopPresenceHeartbeat(markOffline: true);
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
                offline: _streamError is FocusSessionOfflineException,
                onRetry: _retry,
              )
            : _RoomContent(
                group: widget.group,
                snapshot: snapshot,
                timer: calculateFocusTimerState(
                  snapshot.session,
                  now: widget.clock(),
                ),
                currentUserId: widget.currentUserId,
                isActing: _isActing,
                isDemoData: widget.isDemoData,
                presenceOffline: _presenceOffline,
                onControl: _runControl,
                onLeave: _leaveSession,
              ),
      ),
    );
  }
}

enum _TimerAction { start, pause, resume, end }

class _RoomContent extends StatelessWidget {
  const _RoomContent({
    required this.group,
    required this.snapshot,
    required this.timer,
    required this.currentUserId,
    required this.isActing,
    required this.isDemoData,
    required this.presenceOffline,
    required this.onControl,
    required this.onLeave,
  });

  final StudyGroup group;
  final FocusSessionSnapshot snapshot;
  final FocusTimerState timer;
  final String currentUserId;
  final bool isActing;
  final bool isDemoData;
  final bool presenceOffline;
  final ValueChanged<_TimerAction> onControl;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final session = snapshot.session;
    final isCreator = session.creatorUid == currentUserId;
    final isActiveParticipant = snapshot.activeParticipants.any(
      (participant) => participant.userUid == currentUserId,
    );
    final creatorAction = isCreator ? _creatorAction(session, timer) : null;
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
        const SizedBox(height: 16),
        if (presenceOffline) ...[
          const _LiveSyncNotice(offline: true),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 6),
        FocusTimerDisplay(timerState: timer, sessionStatus: session.status),
        const SizedBox(height: 18),
        if (creatorAction != null) ...[
          _CreatorControls(
            action: creatorAction,
            enabled: !isActing,
            isBusy: isActing,
            onAction: onControl,
          ),
          const SizedBox(height: 18),
        ],
        if (isActiveParticipant && !session.isTerminal) ...[
          OutlinedButton.icon(
            key: const ValueKey('focus-session-leave'),
            onPressed: isActing ? null : onLeave,
            icon: const Icon(Icons.exit_to_app_rounded),
            label: const Text('Leave session'),
          ),
          const SizedBox(height: 18),
        ],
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
                  label: 'Focus duration',
                  value: _durationLabel(session.focusDuration),
                ),
                _RoomDetail(
                  label: 'Break duration',
                  value: _durationLabel(session.breakDuration),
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
        if (isDemoData)
          const _SampleNotice()
        else if (!presenceOffline)
          const _LiveSyncNotice(offline: false),
      ],
    );
  }

  _TimerAction? _creatorAction(FocusSession session, FocusTimerState timer) {
    if (timer.phase == FocusSessionPhase.completed ||
        timer.phase == FocusSessionPhase.cancelled) {
      return null;
    }
    return switch (session.status) {
      FocusSessionStatus.waiting => _TimerAction.start,
      FocusSessionStatus.running => _TimerAction.pause,
      FocusSessionStatus.paused => _TimerAction.resume,
      FocusSessionStatus.completed || FocusSessionStatus.cancelled => null,
    };
  }
}

class _CreatorControls extends StatelessWidget {
  const _CreatorControls({
    required this.action,
    required this.enabled,
    required this.isBusy,
    required this.onAction,
  });

  final _TimerAction action;
  final bool enabled;
  final bool isBusy;
  final ValueChanged<_TimerAction> onAction;

  @override
  Widget build(BuildContext context) {
    final label = switch (action) {
      _TimerAction.start => 'Start focus',
      _TimerAction.pause => 'Pause',
      _TimerAction.resume => 'Resume',
      _TimerAction.end => 'End session',
    };
    final icon = switch (action) {
      _TimerAction.start => Icons.play_arrow_rounded,
      _TimerAction.pause => Icons.pause_rounded,
      _TimerAction.resume => Icons.play_arrow_rounded,
      _TimerAction.end => Icons.stop_rounded,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: ValueKey('focus-session-control-${action.name}'),
          onPressed: enabled ? () => onAction(action) : null,
          icon: isBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(icon),
          label: Text(label),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF1D4E78),
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(50),
          ),
        ),
        if (action != _TimerAction.end) ...[
          const SizedBox(height: 9),
          OutlinedButton.icon(
            key: const ValueKey('focus-session-control-end'),
            onPressed: enabled ? () => onAction(_TimerAction.end) : null,
            icon: const Icon(Icons.stop_rounded),
            label: const Text('End session'),
          ),
        ],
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
  const _RoomErrorState({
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
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            unauthorized
                ? Icons.lock_outline_rounded
                : offline
                ? Icons.cloud_off_outlined
                : Icons.timer_off_outlined,
            size: 42,
            color: const Color(0xFF1D4E78),
          ),
          const SizedBox(height: 12),
          Text(
            unauthorized
                ? 'Group member access required'
                : offline
                ? 'Connection unavailable'
                : 'Session unavailable',
            key: const ValueKey('focus-session-room-error'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            unauthorized
                ? 'You are no longer a member of this study group.'
                : offline
                ? 'Timer data will reconnect when your connection returns.'
                : 'The focus session could not be loaded. Try again or return to the lobby.',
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

class _LiveSyncNotice extends StatelessWidget {
  const _LiveSyncNotice({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('focus-session-room-live-notice'),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF2F9),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      offline
          ? 'Connection unavailable. Presence will update automatically when the connection returns.'
          : 'Timer and participant updates sync live with this group.',
      style: const TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}

String _durationLabel(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours == 0) return '$minutes minutes';
  if (minutes == 0) return '$hours hours';
  return '$hours hours $minutes minutes';
}
