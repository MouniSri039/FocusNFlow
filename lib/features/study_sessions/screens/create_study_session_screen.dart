import 'package:flutter/material.dart';

import '../../study_groups/models/study_group.dart';
import '../models/study_session.dart';
import '../models/study_session_draft.dart';
import '../providers/study_session_provider.dart';

/// Creates or edits a group session using the injected provider.
class CreateStudySessionScreen extends StatefulWidget {
  const CreateStudySessionScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
    this.session,
  });

  final StudyGroup group;
  final String currentUserId;
  final StudySessionProvider provider;
  final StudySession? session;

  bool get isEditing => session != null;

  @override
  State<CreateStudySessionScreen> createState() =>
      _CreateStudySessionScreenState();
}

class _CreateStudySessionScreenState extends State<CreateStudySessionScreen> {
  static const _blue = Color(0xFF1D4E78);
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _locationController;
  DateTime? _date;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  String? _scheduleError;
  bool _isSubmitting = false;

  bool get _editAllowed {
    final session = widget.session;
    return session != null &&
        session.createdById == widget.currentUserId &&
        widget.group.memberIds.contains(widget.currentUserId) &&
        !session.isCancelled &&
        session.schedule.startsAt.isAfter(DateTime.now().toUtc());
  }

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    _titleController = TextEditingController(text: session?.title ?? '');
    _descriptionController = TextEditingController(
      text: session?.description ?? '',
    );
    _locationController = TextEditingController(
      text: session?.location?.label ?? '',
    );
    if (session != null) {
      final start = session.schedule.startsAt.toLocal();
      final end = session.schedule.endsAt.toLocal();
      _date = DateTime(start.year, start.month, start.day);
      _startTime = TimeOfDay.fromDateTime(start);
      _endTime = TimeOfDay.fromDateTime(end);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = await showDatePicker(
      context: context,
      initialDate: _date != null && !_date!.isBefore(today) ? _date! : today,
      firstDate: today,
      lastDate: DateTime(now.year + 5),
    );
    if (selected != null && mounted) {
      setState(() {
        _date = DateTime(selected.year, selected.month, selected.day);
        _scheduleError = null;
      });
    }
  }

  Future<void> _chooseTime({required bool isStart}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: isStart
          ? (_startTime ?? const TimeOfDay(hour: 9, minute: 0))
          : (_endTime ?? const TimeOfDay(hour: 10, minute: 0)),
      initialEntryMode: TimePickerEntryMode.input,
    );
    if (selected != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = selected;
        } else {
          _endTime = selected;
        }
        _scheduleError = null;
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_isSubmitting) return;
    if (widget.isEditing && !_editAllowed) {
      _showError('Only the creator can edit an upcoming session.');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_date == null || _startTime == null || _endTime == null) {
      setState(
        () => _scheduleError = 'Choose a date, start time, and end time.',
      );
      return;
    }

    final date = _date!;
    final startsAt = DateTime(
      date.year,
      date.month,
      date.day,
      _startTime!.hour,
      _startTime!.minute,
    );
    final endsAt = DateTime(
      date.year,
      date.month,
      date.day,
      _endTime!.hour,
      _endTime!.minute,
    );
    final now = DateTime.now();
    if (!startsAt.isAfter(now)) {
      setState(() => _scheduleError = 'Choose a future date and start time.');
      return;
    }
    if (!endsAt.isAfter(startsAt)) {
      setState(
        () => _scheduleError = 'End time must be later than start time.',
      );
      return;
    }

    late final StudySessionDraft draft;
    try {
      draft = StudySessionDraft(
        title: _titleController.text,
        description: _descriptionController.text,
        startsAt: startsAt,
        endsAt: endsAt,
        location: _locationController.text,
      );
      draft.validateForCreation(now: now);
    } on ArgumentError catch (error) {
      setState(() => _scheduleError = _validationMessage(error));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final session = widget.session == null
          ? await widget.provider.createSession(
              widget.group.id,
              draft,
              userId: widget.currentUserId,
            )
          : await widget.provider.updateSession(
              widget.group.id,
              widget.session!.id,
              draft,
              userId: widget.currentUserId,
            );
      if (mounted) Navigator.pop(context, session);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showError(_providerError(error));
    }
  }

  String _validationMessage(ArgumentError error) {
    if (error.name == 'endsAt') {
      return 'Sessions must start and end on the same date.';
    }
    return 'Check the session date and time.';
  }

  String _providerError(Object error) {
    if (error is StudySessionUnauthorizedException ||
        error is StudySessionCreatorOnlyException) {
      return 'You are not authorized to change this session.';
    }
    if (error is StudySessionPastException ||
        error is StudySessionCancelledException) {
      return 'This session can no longer be edited.';
    }
    if (error is StudySessionGroupNotFoundException) {
      return 'This study group is no longer available.';
    }
    return widget.isEditing
        ? 'Could not update the session. Please try again.'
        : 'Could not create the session. Please try again.';
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final canEdit = !widget.isEditing || _editAllowed;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit study session' : 'Create session'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Text(
                widget.group.name,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF18344C),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              if (!canEdit)
                const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: Text(
                    'Only the creator can edit an upcoming session.',
                    key: ValueKey('study-session-edit-unavailable'),
                    style: TextStyle(color: Color(0xFFB3261E)),
                  ),
                ),
              TextFormField(
                key: const ValueKey('study-session-title'),
                controller: _titleController,
                enabled: canEdit && !_isSubmitting,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Title is required.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('study-session-description'),
                controller: _descriptionController,
                enabled: canEdit && !_isSubmitting,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Description is required.'
                    : null,
              ),
              const SizedBox(height: 18),
              _PickerButton(
                key: const ValueKey('study-session-date'),
                label: 'Date',
                value: _date == null
                    ? null
                    : localizations.formatFullDate(_date!),
                onPressed: !canEdit || _isSubmitting ? null : _chooseDate,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _PickerButton(
                      key: const ValueKey('study-session-start-time'),
                      label: 'Start time',
                      value: _startTime == null
                          ? null
                          : localizations.formatTimeOfDay(_startTime!),
                      onPressed: !canEdit || _isSubmitting
                          ? null
                          : () => _chooseTime(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickerButton(
                      key: const ValueKey('study-session-end-time'),
                      label: 'End time',
                      value: _endTime == null
                          ? null
                          : localizations.formatTimeOfDay(_endTime!),
                      onPressed: !canEdit || _isSubmitting
                          ? null
                          : () => _chooseTime(isStart: false),
                    ),
                  ),
                ],
              ),
              if (_scheduleError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _scheduleError!,
                  key: const ValueKey('study-session-schedule-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('study-session-location'),
                controller: _locationController,
                enabled: canEdit && !_isSubmitting,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Location (optional)',
                ),
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                key: const ValueKey('study-session-submit'),
                onPressed: !canEdit || _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                ),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        widget.isEditing
                            ? Icons.save_outlined
                            : Icons.event_available_outlined,
                      ),
                label: Text(
                  _isSubmitting
                      ? 'Saving…'
                      : widget.isEditing
                      ? 'Save changes'
                      : 'Create session',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerButton extends StatelessWidget {
  const _PickerButton({
    super.key,
    required this.label,
    required this.value,
    required this.onPressed,
  });

  final String label;
  final String? value;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      foregroundColor: const Color(0xFF1D4E78),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    icon: Icon(
      label == 'Date' ? Icons.calendar_month_outlined : Icons.access_time,
      size: 19,
    ),
    label: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 2),
        Text(value ?? 'Choose', maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ),
  );
}
