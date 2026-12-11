import 'package:flutter/material.dart';

import '../../study_groups/models/study_group.dart';
import '../models/study_session.dart';
import '../providers/study_session_provider.dart';
import 'create_study_session_screen.dart';

class StudySessionDetailsScreen extends StatefulWidget {
  const StudySessionDetailsScreen({
    super.key,
    required this.group,
    required this.session,
    required this.currentUserId,
    required this.provider,
  });

  final StudyGroup group;
  final StudySession session;
  final String currentUserId;
  final StudySessionProvider provider;

  @override
  State<StudySessionDetailsScreen> createState() =>
      _StudySessionDetailsScreenState();
}

class _StudySessionDetailsScreenState extends State<StudySessionDetailsScreen> {
  late StudySession _session;
  bool _isSaving = false;
  bool _isLoading = true;
  Object? _loadError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _loadSession();
  }

  @override
  void didUpdateWidget(covariant StudySessionDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        oldWidget.group != widget.group ||
        oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.provider != widget.provider) {
      _session = widget.session;
      _isLoading = true;
      _loadError = null;
      _loadSession();
    }
  }

  Future<void> _loadSession() async {
    final generation = ++_loadGeneration;
    final provider = widget.provider;
    final groupId = widget.group.id;
    final sessionId = widget.session.id;
    final userId = widget.currentUserId;
    try {
      final latest = await provider.getSessionById(
        groupId,
        sessionId,
        userId: userId,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _session = latest ?? widget.session;
        _loadError = latest == null
            ? StudySessionNotFoundException(sessionId)
            : null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  bool get _isCreator =>
      _session.createdById == widget.currentUserId &&
      widget.group.memberIds.contains(widget.currentUserId);
  bool get _isUpcoming =>
      !_session.isCancelled &&
      !_session.schedule.startsAt.isBefore(DateTime.now().toUtc());
  bool get _canManage => _isCreator && _isUpcoming && !_isSaving;

  Future<void> _edit() async {
    if (!_canManage) return;
    final updated = await Navigator.of(context).push<StudySession>(
      MaterialPageRoute<StudySession>(
        builder: (_) => CreateStudySessionScreen(
          group: widget.group,
          currentUserId: widget.currentUserId,
          provider: widget.provider,
          session: _session,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _session = updated);
      _showFeedback('Session updated.');
    }
  }

  Future<void> _cancel() async {
    if (!_canManage) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this session?'),
        content: const Text(
          'The session will remain in the group history as cancelled.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('study-session-cancel-dismiss'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep session'),
          ),
          FilledButton(
            key: const ValueKey('study-session-cancel-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel session'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);
    try {
      final cancelled = await widget.provider.cancelSession(
        widget.group.id,
        _session.id,
        userId: widget.currentUserId,
      );
      if (!mounted) return;
      setState(() {
        _session = cancelled;
        _isSaving = false;
      });
      _showFeedback('Session cancelled.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showFeedback(_cancelError(error), isError: true);
    }
  }

  String _status() {
    if (_session.isCancelled) return 'Cancelled';
    return _isUpcoming ? 'Upcoming' : 'Past';
  }

  String _cancelError(Object error) {
    if (error is StudySessionUnauthorizedException ||
        error is StudySessionCreatorOnlyException) {
      return 'You are not authorized to cancel this session.';
    }
    if (error is StudySessionAlreadyCancelledException ||
        error is StudySessionCancelledException) {
      return 'This session has already been cancelled.';
    }
    if (error is StudySessionPastException) {
      return 'Past sessions cannot be cancelled.';
    }
    return 'Could not cancel the session. Please try again.';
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
    final localizations = MaterialLocalizations.of(context);
    final start = _session.schedule.startsAt.toLocal();
    final end = _session.schedule.endsAt.toLocal();
    final startTime = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
    );
    final endTime = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(end));
    final canManage = _canManage;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('study-session-details-back'),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context, _session),
        ),
        title: const Text('Session details'),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  key: ValueKey('study-session-details-loading'),
                ),
              )
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadErrorMessage(),
                        key: const ValueKey('study-session-details-error'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const ValueKey('study-session-details-retry'),
                        onPressed: () {
                          setState(() => _isLoading = true);
                          _loadSession();
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2F9),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StatusBadge(status: _status()),
                        const SizedBox(height: 14),
                        Text(
                          _session.title,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: const Color(0xFF18344C),
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _session.description,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: const Color(0xFF405568),
                                height: 1.5,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DetailSection(
                    title: 'Session information',
                    children: [
                      _DetailRow(
                        label: 'Study group',
                        value: widget.group.name,
                      ),
                      _DetailRow(
                        label: 'Created by',
                        value: _session.createdById,
                      ),
                      _DetailRow(
                        label: 'Date',
                        value: localizations.formatFullDate(start),
                      ),
                      _DetailRow(label: 'Start time', value: startTime),
                      _DetailRow(label: 'End time', value: endTime),
                      _DetailRow(
                        label: 'Location',
                        value: _session.location?.label ?? 'Not provided',
                      ),
                    ],
                  ),
                  if (canManage) ...[
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      key: const ValueKey('study-session-edit'),
                      onPressed: _edit,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit session'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4E78),
                        foregroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const ValueKey('study-session-cancel'),
                      onPressed: _cancel,
                      icon: const Icon(Icons.event_busy_outlined),
                      label: const Text('Cancel session'),
                    ),
                  ],
                  if (_isSaving) ...[
                    const SizedBox(height: 16),
                    const Center(child: CircularProgressIndicator()),
                  ],
                ],
              ),
      ),
    );
  }

  String _loadErrorMessage() {
    if (_loadError is StudySessionUnauthorizedException) {
      return 'You are not authorized to view this session.';
    }
    if (_loadError is StudySessionNotFoundException ||
        _loadError is StudySessionGroupNotFoundException) {
      return 'This session is no longer available.';
    }
    return 'Could not load session details. Please retry.';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final isCancelled = status == 'Cancelled';
    return Container(
      key: const ValueKey('study-session-detail-status'),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: isCancelled ? const Color(0xFFFFE9E7) : Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: isCancelled
              ? const Color(0xFFB3261E)
              : const Color(0xFF1D4E78),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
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
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: const Color(0xFF18344C),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: const TextStyle(color: Color(0xFF667788))),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF263D50),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
