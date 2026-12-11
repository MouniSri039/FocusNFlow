import 'study_summary_screen.dart';
import 'schedule_screen.dart';
import 'commitments_screen.dart';

import 'package:flutter/material.dart';

import '../../profile/services/profile_service.dart';
import '../models/study_task.dart';
import '../services/planner_service.dart';
import 'task_editor_screen.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({super.key});

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  final _service = PlannerService();

  late final Stream<List<StudyTask>> _stream;
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _stream = _service.watchTasks();
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor(List<StudyTask> tasks, {StudyTask? task}) async {
    try {
      final profile = await ProfileService().load();

      if (!mounted) return;

      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => TaskEditorScreen(
            task: task,
            courses: profile.courses,
            existingTasks: tasks,
          ),
        ),
      );

      if (saved == true) _message('Task saved successfully.');
    } catch (_) {
      _message('Unable to load profile. Please retry.');
    }
  }

  Future<void> _delete(StudyTask task, List<StudyTask> tasks) async {
    final dependents = tasks.where(
      (item) => item.prerequisites.contains(task.id),
    );

    if (dependents.isNotEmpty) {
      _message('Remove this task from other prerequisites before deleting.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('Permanently delete "${task.title}"?'),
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
      await _service.deleteTask(task.id);
      _message('Task deleted.');
    } catch (_) {
      _message('Unable to delete task.');
    }
  }

  Future<void> _toggle(StudyTask task, List<StudyTask> tasks) async {
    if (!task.completed) {
      final completedIds = tasks
          .where((item) => item.completed)
          .map((item) => item.id)
          .toSet();

      if (!task.prerequisites.every(completedIds.contains)) {
        _message('Complete the prerequisite tasks first.');
        return;
      }
    } else if (tasks.any(
      (item) => item.completed && item.prerequisites.contains(task.id),
    )) {
      _message('Reopen dependent tasks first.');
      return;
    }

    try {
      await _service.setCompleted(task.id, !task.completed);
    } catch (_) {
      _message('Unable to update task.');
    }
  }

  Widget _metric(String label, int count) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              Text('$count', style: Theme.of(context).textTheme.headlineMedium),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Study planner')),
      body: StreamBuilder<List<StudyTask>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Unable to load tasks. Check your connection '
                  'and Firestore permissions.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final tasks = snapshot.data!;
          final pending = tasks.where((task) => !task.completed).length;
          final completed = tasks.where((task) => task.completed).length;
          final overdue = tasks.where((task) => task.isOverdue).length;

          final visible = tasks.where((task) {
            if (_filter == 'Pending') return !task.completed;
            if (_filter == 'Completed') return task.completed;
            if (_filter == 'Overdue') return task.isOverdue;
            return true;
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Organize your study time',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              const Text('Manage deadlines, workload and task dependencies.'),
              const SizedBox(height: 12),
              Row(
                children: [
                  _metric('Pending', pending),
                  _metric('Completed', completed),
                  _metric('Overdue', overdue),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _openEditor(tasks),
                icon: const Icon(Icons.add),
                label: const Text('Add task'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StudySummaryScreen(),
                  ),
                ),
                icon: const Icon(Icons.analytics_outlined),
                label: const Text('Study summary'),
              ),

              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CommitmentsScreen(),
                  ),
                ),
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text('Fixed commitments'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ScheduleScreen(),
                  ),
                ),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Generate study plan'),
              ),

              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                children: ['All', 'Pending', 'Completed', 'Overdue']
                    .map(
                      (filter) => ChoiceChip(
                        label: Text(filter),
                        selected: _filter == filter,
                        onSelected: (_) {
                          setState(() => _filter = filter);
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: Text('No tasks to display.')),
                ),
              ...visible.map((task) {
                final date = MaterialLocalizations.of(context)
                    .formatMediumDate(task.deadline);

                final time = TimeOfDay.fromDateTime(task.deadline)
                    .format(context);

                return Card(
                  child: ListTile(
                    leading: Checkbox(
                      value: task.completed,
                      onChanged: (_) => _toggle(task, tasks),
                    ),
                    title: Text(
                      task.title,
                      style: TextStyle(
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    subtitle: Text(
                      '${task.course}\n'
                      '$date, $time\n'
                      '${task.durationMinutes} min • ${task.difficultyLabel}'
                      '${task.isOverdue ? ' • Overdue' : ''}'
                      '\n${task.prerequisites.length} prerequisites',
                    ),
                    isThreeLine: true,
                    onTap: () => _openEditor(tasks, task: task),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) {
                        if (action == 'edit') {
                          _openEditor(tasks, task: task);
                        } else if (action == 'delete') {
                          _delete(task, tasks);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
