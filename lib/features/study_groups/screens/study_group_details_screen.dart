import 'package:flutter/material.dart';

import '../../group_chat/providers/group_chat_provider.dart';
import '../../group_chat/screens/group_chat_screen.dart';
import '../../focus_timer/providers/focus_session_provider.dart';
import '../../focus_timer/screens/focus_session_lobby_screen.dart';
import '../../study_sessions/providers/study_session_provider.dart';
import '../../study_sessions/screens/study_session_list_screen.dart';
import '../models/study_group.dart';
import '../models/study_group_meeting_schedule.dart';
import '../providers/study_group_provider.dart';

/// Shows a group snapshot and lets the signed-in user manage membership.
class StudyGroupDetailsScreen extends StatefulWidget {
  const StudyGroupDetailsScreen({
    super.key,
    required this.group,
    required this.provider,
    required this.chatProvider,
    required this.sessionProvider,
    required this.focusSessionProvider,
    required this.currentUserId,
    this.isDemoData = true,
    this.onMembershipChanged,
  });

  final StudyGroup group;
  final StudyGroupProvider provider;
  final GroupChatProvider chatProvider;
  final StudySessionProvider sessionProvider;
  final FocusSessionProvider focusSessionProvider;
  final String currentUserId;
  final bool isDemoData;
  final VoidCallback? onMembershipChanged;

  static const academicBlue = Color(0xFF1D4E78);
  static const paleBlue = Color(0xFFEAF2F9);

  @override
  State<StudyGroupDetailsScreen> createState() =>
      _StudyGroupDetailsScreenState();
}

class _StudyGroupDetailsScreenState extends State<StudyGroupDetailsScreen> {
  late StudyGroup _group;
  bool _isSaving = false;
  bool _isCheckingChatAccess = false;
  bool _isCheckingSessionAccess = false;
  bool _isCheckingFocusAccess = false;

  @override
  void initState() {
    super.initState();
    _group = widget.group;
  }

  bool get _isCreator => _group.creatorId == widget.currentUserId;
  bool get _isMember => _group.memberIds.contains(widget.currentUserId);
  bool get _isFull => _group.memberCount >= _group.maxMembers;

  Future<void> _changeMembership() async {
    if (_isSaving || _isCreator || (!_isMember && _isFull)) return;

    final wasMember = _isMember;
    setState(() => _isSaving = true);
    try {
      final updatedGroup = wasMember
          ? await widget.provider.leaveGroup(
              _group.id,
              userId: widget.currentUserId,
            )
          : await widget.provider.joinGroup(
              _group.id,
              userId: widget.currentUserId,
            );
      if (!mounted) return;

      setState(() {
        _group = updatedGroup;
        _isSaving = false;
      });
      widget.onMembershipChanged?.call();
      _showFeedback(
        wasMember
            ? 'You left "${updatedGroup.name}".'
            : 'You joined "${updatedGroup.name}".',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showFeedback(_errorMessage(error, wasMember: wasMember), isError: true);
    }
  }

  String _errorMessage(Object error, {required bool wasMember}) {
    if (error is StudyGroupNotFoundException) {
      return 'This study group could not be found. Refresh and try again.';
    }
    if (error is StudyGroupFullException) {
      return 'This study group is full.';
    }
    if (error is StudyGroupNotMemberException) {
      return 'You are no longer a member of this study group.';
    }
    if (error is StudyGroupCreatorCannotLeaveException) {
      return 'The group creator cannot leave this study group.';
    }
    return wasMember
        ? 'Could not leave the study group. Please try again.'
        : 'Could not join the study group. Please try again.';
  }

  Future<void> _openGroupChat() async {
    if (_isCheckingChatAccess || _isSaving || !_isMember) return;
    setState(() => _isCheckingChatAccess = true);
    try {
      final latestGroup = await widget.provider.getGroupById(_group.id);
      if (!mounted) return;
      setState(() {
        _isCheckingChatAccess = false;
        if (latestGroup != null) _group = latestGroup;
      });

      if (latestGroup == null) {
        _showFeedback(
          'This study group is no longer available.',
          isError: true,
        );
        return;
      }
      if (!latestGroup.memberIds.contains(widget.currentUserId)) {
        _showFeedback(
          'You are no longer a member of this study group.',
          isError: true,
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => GroupChatScreen(
            group: latestGroup,
            currentUserId: widget.currentUserId,
            provider: widget.chatProvider,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCheckingChatAccess = false);
      _showFeedback(
        'Could not verify group membership. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _openStudySessions() async {
    if (_isCheckingSessionAccess || _isSaving || !_isMember) return;
    setState(() => _isCheckingSessionAccess = true);
    try {
      final latestGroup = await widget.provider.getGroupById(_group.id);
      if (!mounted) return;
      setState(() {
        _isCheckingSessionAccess = false;
        if (latestGroup != null) _group = latestGroup;
      });

      if (latestGroup == null) {
        _showFeedback(
          'This study group is no longer available.',
          isError: true,
        );
        return;
      }
      if (!latestGroup.memberIds.contains(widget.currentUserId)) {
        _showFeedback(
          'You are no longer a member of this study group.',
          isError: true,
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => StudySessionListScreen(
            group: latestGroup,
            currentUserId: widget.currentUserId,
            provider: widget.sessionProvider,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCheckingSessionAccess = false);
      _showFeedback(
        'Could not verify group membership. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _openFocusSessions() async {
    if (_isCheckingFocusAccess || _isSaving || !_isMember) return;
    setState(() => _isCheckingFocusAccess = true);
    try {
      final latestGroup = await widget.provider.getGroupById(_group.id);
      if (!mounted) return;
      setState(() {
        _isCheckingFocusAccess = false;
        if (latestGroup != null) _group = latestGroup;
      });

      if (latestGroup == null) {
        _showFeedback(
          'This study group is no longer available.',
          isError: true,
        );
        return;
      }
      if (!latestGroup.memberIds.contains(widget.currentUserId)) {
        _showFeedback(
          'You are no longer a member of this study group.',
          isError: true,
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => FocusSessionLobbyScreen(
            group: latestGroup,
            currentUserId: widget.currentUserId,
            provider: widget.focusSessionProvider,
            isDemoData: widget.isDemoData,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCheckingFocusAccess = false);
      _showFeedback(
        'Could not verify group membership. Please try again.',
        isError: true,
      );
    }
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final availableSeats = _group.maxMembers - _group.memberCount;
    final buttonLabel = _isCreator
        ? 'Creator'
        : _isMember
        ? 'Leave Group'
        : 'Join Group';
    final buttonEnabled = !_isSaving && !_isCreator && (_isMember || !_isFull);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('study-group-details-back'),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text('Group details'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: StudyGroupDetailsScreen.paleBlue,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      _group.subject,
                      style: const TextStyle(
                        color: StudyGroupDetailsScreen.academicBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _group.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: const Color(0xFF18344C),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _group.description.isEmpty
                        ? 'No description has been provided.'
                        : _group.description,
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(color: const Color(0xFF405568), height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _DetailsSection(
              title: 'Membership',
              icon: Icons.groups_outlined,
              children: [
                _DetailRow(label: 'Created by', value: _group.creatorId),
                _DetailRow(
                  label: 'Members',
                  value: '${_group.memberCount} of ${_group.maxMembers}',
                  key: const ValueKey('study-group-detail-member-count'),
                ),
                _DetailRow(
                  label: 'Available seats',
                  value: '$availableSeats',
                  key: const ValueKey('study-group-detail-available-seats'),
                  valueColor: availableSeats == 0 ? colorScheme.error : null,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _DetailsSection(
              title: 'Meeting information',
              icon: Icons.event_note_outlined,
              children: [
                _DetailRow(
                  label: 'Location',
                  value: _group.meetingLocation?.label ?? 'Not provided',
                  key: const ValueKey('study-group-detail-location'),
                ),
                _ScheduleRow(schedule: _group.meetingSchedule),
              ],
            ),
            const SizedBox(height: 20),
            if (_isMember) ...[
              OutlinedButton.icon(
                key: const ValueKey('study-group-open-focus-sessions'),
                onPressed: _isSaving || _isCheckingFocusAccess
                    ? null
                    : _openFocusSessions,
                icon: _isCheckingFocusAccess
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.bolt_rounded),
                label: Text(
                  _isCheckingFocusAccess
                      ? 'Checking access…'
                      : 'Shared Focus Timer',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('study-group-open-sessions'),
                onPressed: _isSaving || _isCheckingSessionAccess
                    ? null
                    : _openStudySessions,
                icon: _isCheckingSessionAccess
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.event_note_outlined),
                label: Text(
                  _isCheckingSessionAccess
                      ? 'Checking access…'
                      : 'Study Sessions',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const ValueKey('study-group-open-chat'),
                onPressed: _isSaving || _isCheckingChatAccess
                    ? null
                    : _openGroupChat,
                icon: _isCheckingChatAccess
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chat_bubble_outline_rounded),
                label: Text(
                  _isCheckingChatAccess
                      ? 'Checking access…'
                      : 'Open Group Chat',
                ),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton.icon(
              key: const ValueKey('study-group-membership-action'),
              onPressed: buttonEnabled ? _changeMembership : null,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _isMember || _isCreator
                          ? Icons.group_outlined
                          : Icons.group_add_outlined,
                    ),
              label: Text(_isSaving ? 'Updating membership…' : buttonLabel),
            ),
            if (!_isCreator && !_isMember && _isFull) ...[
              const SizedBox(height: 8),
              Text(
                'This group is full.',
                key: const ValueKey('study-group-full-message'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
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
            Row(
              children: [
                Icon(icon, color: StudyGroupDetailsScreen.academicBlue),
                const SizedBox(width: 9),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF18344C),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 126,
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF667788)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? const Color(0xFF263D50),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.schedule});

  final StudyGroupMeetingSchedule? schedule;

  @override
  Widget build(BuildContext context) {
    if (schedule == null) {
      return const _DetailRow(label: 'Schedule', value: 'Not scheduled');
    }

    final localizations = MaterialLocalizations.of(context);
    final localStart = schedule!.startsAt.toLocal();
    final localEnd = schedule!.endsAt.toLocal();
    final startTime = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localStart),
    );
    final endTime = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localEnd),
    );
    final date = localizations.formatFullDate(localStart);

    return _DetailRow(
      label: 'Schedule',
      value: '$date \u00B7 $startTime – $endTime',
      key: const ValueKey('study-group-detail-schedule'),
    );
  }
}
