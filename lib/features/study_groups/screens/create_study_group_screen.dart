import 'package:flutter/material.dart';

import '../models/study_group_draft.dart';
import '../models/study_group_location.dart';
import '../models/study_group_meeting_schedule.dart';
import '../providers/study_group_provider.dart';

/// Form for creating a study group through an injected provider.
///
/// On success, the created group is returned to the caller with
/// [Navigator.pop]. This screen does not depend on Firebase.
class CreateStudyGroupScreen extends StatefulWidget {
  const CreateStudyGroupScreen({
    super.key,
    required this.provider,
    required this.creatorId,
  });

  final StudyGroupProvider provider;
  final String creatorId;

  @override
  State<CreateStudyGroupScreen> createState() => _CreateStudyGroupScreenState();
}

class _CreateStudyGroupScreenState extends State<CreateStudyGroupScreen> {
  static const _academicBlue = Color(0xFF1D4E78);
  static const _supportedSubjects = [
    'Mobile Application Development (MAD)',
    'Web Development',
    'Data Structures and Algorithms',
    'AI/ML',
    'Database Management Systems',
    'Computer Networks',
    'Operating Systems',
    'Software Engineering',
    'Cloud Computing',
    'Cybersecurity',
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _capacityController = TextEditingController(text: '4');
  final _locationController = TextEditingController();

  String? _subject;
  DateTime? _meetingDate;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  String? _scheduleError;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _capacityController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _meetingDate ?? DateTime(now.year, now.month, now.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) {
      setState(() {
        _meetingDate = selected;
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
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;

    final hasSchedulePart =
        _meetingDate != null || _startTime != null || _endTime != null;
    if (hasSchedulePart &&
        (_meetingDate == null || _startTime == null || _endTime == null)) {
      setState(() {
        _scheduleError = 'Choose a meeting date, start time, and end time.';
      });
      return;
    }

    StudyGroupMeetingSchedule? schedule;
    if (hasSchedulePart) {
      final date = _meetingDate!;
      final start = _startTime!;
      final end = _endTime!;
      final startsAt = DateTime(
        date.year,
        date.month,
        date.day,
        start.hour,
        start.minute,
      );
      final endsAt = DateTime(
        date.year,
        date.month,
        date.day,
        end.hour,
        end.minute,
      );
      if (!endsAt.isAfter(startsAt)) {
        setState(() {
          _scheduleError = 'End time must be later than start time.';
        });
        return;
      }
      schedule = StudyGroupMeetingSchedule(startsAt: startsAt, endsAt: endsAt);
    }

    final locationText = _locationController.text.trim();
    final draft = StudyGroupDraft(
      name: _nameController.text.trim(),
      subject: _subject!,
      description: _descriptionController.text.trim(),
      maxMembers: int.parse(_capacityController.text.trim()),
      meetingLocation: locationText.isEmpty
          ? null
          : StudyGroupLocation(label: locationText),
      meetingSchedule: schedule,
    );

    setState(() => _isSubmitting = true);
    try {
      final created = await widget.provider.createGroup(
        draft,
        creatorId: widget.creatorId,
      );
      if (mounted) Navigator.pop(context, created);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not create the study group. Please try again.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Create study group')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Text(
                'Start a study group',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: const Color(0xFF18344C),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Share what you are studying and how classmates can meet.',
                style: TextStyle(color: Color(0xFF626274), height: 1.45),
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const ValueKey('create-group-name'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Group name'),
                validator: (value) => _requiredValidator(value, 'Group name'),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: const ValueKey('create-group-subject'),
                initialValue: _subject,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Subject'),
                hint: const Text('Choose a subject'),
                items: _supportedSubjects
                    .map(
                      (subject) => DropdownMenuItem(
                        value: subject,
                        child: Text(subject, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: _isSubmitting
                    ? null
                    : (value) => setState(() => _subject = value),
                validator: (value) =>
                    value == null ? 'Choose a subject.' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('create-group-description'),
                controller: _descriptionController,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
                validator: (value) => _requiredValidator(value, 'Description'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('create-group-capacity'),
                controller: _capacityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Maximum members',
                  helperText: 'Includes you as the group creator.',
                ),
                validator: (value) {
                  final capacity = int.tryParse(value?.trim() ?? '');
                  if (capacity == null) return 'Enter a whole number.';
                  if (capacity < 1) return 'Capacity must be at least 1.';
                  return null;
                },
              ),
              const SizedBox(height: 22),
              Text(
                'Meeting information (optional)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: const Color(0xFF18344C),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('create-group-location'),
                controller: _locationController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Meeting location',
                  hintText: 'For example, Main Library, Room 204',
                ),
              ),
              const SizedBox(height: 12),
              _PickerButton(
                key: const ValueKey('create-group-date'),
                label: 'Meeting date',
                value: _meetingDate == null
                    ? null
                    : localizations.formatFullDate(_meetingDate!),
                onPressed: _isSubmitting ? null : _chooseDate,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _PickerButton(
                      key: const ValueKey('create-group-start-time'),
                      label: 'Start time',
                      value: _startTime == null
                          ? null
                          : localizations.formatTimeOfDay(_startTime!),
                      onPressed: _isSubmitting
                          ? null
                          : () => _chooseTime(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickerButton(
                      key: const ValueKey('create-group-end-time'),
                      label: 'End time',
                      value: _endTime == null
                          ? null
                          : localizations.formatTimeOfDay(_endTime!),
                      onPressed: _isSubmitting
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
                  key: const ValueKey('create-group-schedule-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton.icon(
                key: const ValueKey('create-group-submit'),
                onPressed: _isSubmitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _academicBlue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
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
                    : const Icon(Icons.group_add_outlined),
                label: Text(_isSubmitting ? 'Creating group…' : 'Create group'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _requiredValidator(String? value, String label) {
    if (value == null || value.trim().isEmpty) return '$label is required.';
    return null;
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
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        foregroundColor: const Color(0xFF1D4E78),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: Icon(
        label == 'Meeting date'
            ? Icons.calendar_month_outlined
            : Icons.access_time,
        size: 19,
      ),
      label: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value ?? 'Choose',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
