import 'package:flutter/material.dart';

import '../models/fixed_commitment.dart';
import '../services/commitment_service.dart';

class CommitmentsScreen extends StatefulWidget {
  const CommitmentsScreen({super.key});

  @override
  State<CommitmentsScreen> createState() => _CommitmentsScreenState();
}

class _CommitmentsScreenState extends State<CommitmentsScreen> {
  final _service = CommitmentService();
  late final Stream<List<FixedCommitment>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = _service.watch();
  }

  String _format(DateTime value) {
    return '${MaterialLocalizations.of(context).formatMediumDate(value)} '
        '${TimeOfDay.fromDateTime(value).format(context)}';
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit([FixedCommitment? item]) async {
    final result = await Navigator.of(context).push<FixedCommitment>(
      MaterialPageRoute(builder: (_) => _CommitmentEditor(item: item)),
    );

    if (result == null || !mounted) return;

    try {
      await _service.save(result);
      _message('Commitment saved.');
    } catch (_) {
      _message('Unable to save commitment.');
    }
  }

  Future<void> _delete(FixedCommitment item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete commitment?'),
        content: Text('Remove "${item.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _service.delete(item.id);
      _message('Commitment deleted.');
    } catch (_) {
      _message('Unable to delete commitment.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fixed commitments')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Add commitment'),
      ),
      body: StreamBuilder<List<FixedCommitment>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load commitments.'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final items = snapshot.data!;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            children: [
              Text(
                'Protect your existing commitments',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Classes, meetings, work shifts and other fixed events '
                'will not be overwritten by the study scheduler.',
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No commitments added yet.'),
                  ),
                ),
              ...items.map(
                (item) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_busy_outlined),
                    title: Text(item.title),
                    subtitle: Text(
                      '${_format(item.start)}\n${_format(item.end)}',
                    ),
                    isThreeLine: true,
                    onTap: () => _edit(item),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') {
                          _edit(item);
                        } else {
                          _delete(item);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CommitmentEditor extends StatefulWidget {
  final FixedCommitment? item;

  const _CommitmentEditor({this.item});

  @override
  State<_CommitmentEditor> createState() => _CommitmentEditorState();
}

class _CommitmentEditorState extends State<_CommitmentEditor> {
  final _form = GlobalKey<FormState>();

  late final TextEditingController _title;
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();

    _title = TextEditingController(text: widget.item?.title ?? '');
    _start = widget.item?.start ?? DateTime.now().add(const Duration(hours: 1));
    _end = widget.item?.end ?? _start.add(const Duration(hours: 1));
  }

  Future<void> _pick(bool start) async {
    final current = start ? _start : _end;
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );

    if (time == null || !mounted) return;

    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );

    setState(() {
      if (start) {
        _start = value;
        if (!_end.isAfter(_start)) {
          _end = _start.add(const Duration(hours: 1));
        }
      } else {
        _end = value;
      }
    });
  }

  String _format(DateTime value) =>
      '${MaterialLocalizations.of(context).formatMediumDate(value)} '
      '${TimeOfDay.fromDateTime(value).format(context)}';

  void _save() {
    if (!_form.currentState!.validate()) return;

    if (!_end.isAfter(_start)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('End must be after start.')));
      return;
    }

    Navigator.pop(
      context,
      FixedCommitment(
        id: widget.item?.id ?? '',
        title: _title.text.trim(),
        start: _start,
        end: _end,
      ),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'New commitment' : 'Edit commitment'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Commitment title',
                hintText: 'Class, meeting or work shift',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a title.'
                  : null,
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                title: const Text('Start'),
                subtitle: Text(_format(_start)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: () => _pick(true),
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('End'),
                subtitle: Text(_format(_end)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: () => _pick(false),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save commitment'),
            ),
          ],
        ),
      ),
    );
  }
}
