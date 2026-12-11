import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/campus_room.dart';
import '../models/room_request.dart';
import '../models/room_request_draft.dart';
import '../providers/room_request_provider.dart';

/// Collects a nonbinding request for one selected room.
class CreateRoomRequestScreen extends StatefulWidget {
  const CreateRoomRequestScreen({
    super.key,
    required this.room,
    required this.requestProvider,
    this.isMockData = true,
    this.clock,
  });

  final CampusRoom room;
  final RoomRequestProvider requestProvider;
  final bool isMockData;
  final DateTime Function()? clock;

  @override
  State<CreateRoomRequestScreen> createState() =>
      _CreateRoomRequestScreenState();
}

class _CreateRoomRequestScreenState extends State<CreateRoomRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _purposeController = TextEditingController();
  late DateTime _selectedDate;
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);
  String? _scheduleError;
  bool _isSaving = false;

  DateTime get _now => (widget.clock?.call() ?? DateTime.now()).toLocal();

  @override
  void initState() {
    super.initState();
    final now = _now;
    _selectedDate = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _purposeController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = _now;
    final firstDate = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(firstDate)
          ? firstDate
          : _selectedDate,
      firstDate: firstDate,
      lastDate: DateTime(now.year + 3, 12, 31),
      helpText: 'Choose request date',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
      _scheduleError = null;
    });
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
      helpText: isStart ? 'Choose start time' : 'Choose end time',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _scheduleError = null;
    });
  }

  DateTime _combine(DateTime date, TimeOfDay time) {
    final localTime = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (localTime.year != date.year ||
        localTime.month != date.month ||
        localTime.day != date.day ||
        localTime.hour != time.hour ||
        localTime.minute != time.minute) {
      throw ArgumentError.value(
        time,
        'time',
        'Selected local time does not exist because of a daylight-saving transition.',
      );
    }
    return localTime;
  }

  Future<void> _submit() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;

    late final RoomRequestDraft draft;
    try {
      draft = RoomRequestDraft(
        roomId: widget.room.id,
        purpose: _purposeController.text,
        startsAt: _combine(_selectedDate, _startTime),
        endsAt: _combine(_selectedDate, _endTime),
      );
      draft.validateForCreation(now: _now);
    } on ArgumentError catch (error) {
      setState(() => _scheduleError = _messageFor(error));
      return;
    }

    setState(() {
      _isSaving = true;
      _scheduleError = null;
    });
    try {
      final request = await widget.requestProvider.createRequest(draft);
      if (mounted) {
        Navigator.of(context).pop<RoomRequest>(request);
      }
    } on ArgumentError catch (error) {
      if (mounted) {
        setState(() => _scheduleError = _messageFor(error));
      }
    } catch (error) {
      if (mounted) {
        _showError('The room request could not be submitted: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String _messageFor(ArgumentError error) {
    final message = error.message;
    if (message == 'Must be in the future.') {
      return 'Choose a start time in the future.';
    }
    if (message.toString().contains('same local date')) {
      return 'Requests must start and end on the same day.';
    }
    if (message.toString().contains('daylight-saving transition')) {
      return 'That local time does not exist because of a daylight-saving transition. Choose another time.';
    }
    if (message == 'Must be after startsAt.') {
      return 'End time must be later than start time.';
    }
    return message.toString();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Request a room')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  if (widget.isMockData) ...[
                    const _RequestDemoNotice(),
                    const SizedBox(height: 20),
                  ],
                  Text(
                    widget.room.name,
                    key: const ValueKey('request-room-name'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.room.building} · ${widget.room.roomType.label} · Capacity ${widget.room.capacity}',
                    style: const TextStyle(color: Color(0xFF626274)),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const ValueKey('request-purpose'),
                    controller: _purposeController,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Purpose',
                      hintText: 'What will the room be used for?',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a purpose for the request.'
                        : null,
                  ),
                  const SizedBox(height: 20),
                  _PickerRow(
                    label: 'Date',
                    value: localizations.formatMediumDate(_selectedDate),
                    keyValue: 'request-date',
                    icon: Icons.calendar_month_outlined,
                    onPressed: _isSaving ? null : _pickDate,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _PickerRow(
                          label: 'Start time',
                          value: localizations.formatTimeOfDay(_startTime),
                          keyValue: 'request-start-time',
                          icon: Icons.schedule_rounded,
                          onPressed: _isSaving
                              ? null
                              : () => _pickTime(isStart: true),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _PickerRow(
                          label: 'End time',
                          value: localizations.formatTimeOfDay(_endTime),
                          keyValue: 'request-end-time',
                          icon: Icons.schedule_outlined,
                          onPressed: _isSaving
                              ? null
                              : () => _pickTime(isStart: false),
                        ),
                      ),
                    ],
                  ),
                  if (_scheduleError case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      key: const ValueKey('request-schedule-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    key: const ValueKey('submit-room-request'),
                    onPressed: _isSaving ? null : _submit,
                    icon: _isSaving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(_isSaving ? 'Submitting…' : 'Submit request'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'A pending request does not reserve the room or change its availability.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF626274), height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.label,
    required this.value,
    required this.keyValue,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final String value;
  final String keyValue;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: ValueKey(keyValue),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: const Size(0, 60),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}

class _RequestDemoNotice extends StatelessWidget {
  const _RequestDemoNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F1FF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text(
      'SAMPLE REQUESTS · Stored in memory for this demo and not persistent.',
      style: TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}
