import 'package:flutter/material.dart';

import '../models/study_task.dart';
import '../services/planner_service.dart';

class TaskEditorScreen extends StatefulWidget {
  final StudyTask? task;
  final List<String> courses;
  final List<StudyTask> existingTasks;

  const TaskEditorScreen({
    super.key,
    this.task,
    required this.courses,
    required this.existingTasks,
  });

  @override
  State<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends State<TaskEditorScreen> {
  final _form = GlobalKey<FormState>();
  final _service = PlannerService();

  late final TextEditingController _title;
  late final TextEditingController _duration;
  late final TextEditingController _course;

  late DateTime _deadline;
  late int _difficulty;

  final Set<String> _prerequisites = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    final task = widget.task;

    _title = TextEditingController(text: task?.title ?? '');
    _duration = TextEditingController(text: '${task?.durationMinutes ?? 60}');
    _course = TextEditingController(
      text:
          task?.course ??
          (widget.courses.isNotEmpty ? widget.courses.first : ''),
    );

    _deadline = task?.deadline ?? DateTime.now().add(const Duration(days: 1));

    _difficulty = task?.difficulty ?? 2;
    _prerequisites.addAll(task?.prerequisites ?? []);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1);
    final last = DateTime(now.year + 5);

    final date = await showDatePicker(
      context: context,
      initialDate: _deadline.isBefore(first) || _deadline.isAfter(last)
          ? now
          : _deadline,
      firstDate: first,
      lastDate: last,
    );

    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadline),
    );

    if (time == null || !mounted) return;

    setState(() {
      _deadline = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  bool _createsCycle(String candidate) {
    final currentId = widget.task?.id;
    if (currentId == null) return false;

    final tasks = {for (final task in widget.existingTasks) task.id: task};

    final visited = <String>{};

    bool visit(String id) {
      if (id == currentId) return true;
      if (!visited.add(id)) return false;

      return (tasks[id]?.prerequisites ?? []).any(visit);
    }

    return visit(candidate);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;

    if (_prerequisites.any(_createsCycle)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Circular task dependencies are not allowed.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      await _service.saveTask(
        StudyTask(
          id: widget.task?.id ?? '',
          title: _title.text.trim(),
          course: _course.text.trim(),
          deadline: _deadline,
          durationMinutes: int.parse(_duration.text.trim()),
          difficulty: _difficulty,
          completed: widget.task?.completed ?? false,
          prerequisites: _prerequisites.toList(),
        ),
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to save task. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _duration.dispose();
    _course.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context).formatMediumDate(_deadline);

    final time = TimeOfDay.fromDateTime(_deadline).format(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? 'New task' : 'Edit task'),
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
                labelText: 'Task title',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a task title.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _course,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Course',
                border: OutlineInputBorder(),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a course.'
                  : null,
            ),
            if (widget.courses.isNotEmpty)
              Wrap(
                spacing: 8,
                children: widget.courses.map((course) {
                  return ActionChip(
                    label: Text(course),
                    onPressed: () {
                      setState(() => _course.text = course);
                    },
                  );
                }).toList(),
              ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_outlined),
                title: const Text('Deadline'),
                subtitle: Text('$date, $time'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _pickDeadline,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _duration,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Estimated duration (minutes)',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final duration = int.tryParse(value?.trim() ?? '');
                if (duration == null || duration < 5 || duration > 2400) {
                  return 'Enter a duration between 5 and 2400 minutes.';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            Text(
              'Task difficulty',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Easy')),
                ButtonSegment(value: 2, label: Text('Medium')),
                ButtonSegment(value: 3, label: Text('Hard')),
              ],
              selected: {_difficulty},
              onSelectionChanged: (value) {
                setState(() => _difficulty = value.first);
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'Difficulty is your personal workload estimate, '
              'not a medical or psychological assessment.',
            ),
            const SizedBox(height: 24),
            Text(
              'Prerequisites',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('Tasks that must be completed before this task.'),
            const SizedBox(height: 8),
            if (widget.existingTasks
                .where((task) => task.id != widget.task?.id)
                .isEmpty)
              const Text('No other tasks available.'),
            ...widget.existingTasks
                .where((task) => task.id != widget.task?.id)
                .map(
                  (task) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(task.title),
                    subtitle: Text(task.course),
                    value: _prerequisites.contains(task.id),
                    onChanged: _createsCycle(task.id)
                        ? null
                        : (selected) {
                            setState(() {
                              if (selected == true) {
                                _prerequisites.add(task.id);
                              } else {
                                _prerequisites.remove(task.id);
                              }
                            });
                          },
                  ),
                ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving...' : 'Save task'),
            ),
          ],
        ),
      ),
    );
  }
}
