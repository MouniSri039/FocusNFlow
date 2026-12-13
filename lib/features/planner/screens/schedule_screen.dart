import 'dart:async';

import '../../../core/services/analytics_service.dart';
import '../logic/deadline_risk.dart';

import 'package:flutter/material.dart';

import '../../calendar_export/logic/study_plan_calendar_events.dart';
import '../../calendar_export/widgets/calendar_export_card.dart';
import '../../profile/services/profile_service.dart';
import '../logic/schedule_optimizer.dart';
import '../models/schedule_result.dart';
import '../models/study_task.dart';
import '../services/commitment_service.dart';
import '../services/planner_service.dart';
import '../services/schedule_service.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  int _personalizedRisk = 0;
  int _baselineRisk = 0;

  ScheduleResult? _personalized;
  ScheduleResult? _baseline;
  DateTime? _generatedAt;

  Map<String, String> _titles = {};
  Map<String, StudyTask> _tasksById = {};

  bool _loading = false;
  bool _saving = false;
  String? _error;

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
      _personalized = null;
      _baseline = null;
      _generatedAt = null;
    });

    try {
      final profile = await ProfileService().load();
      final tasks = await PlannerService().loadTasks();
      final commitments = await CommitmentService().load();

      final now = DateTime.now();
      final optimizer = ScheduleOptimizer();

      final personalized = optimizer.generate(
        profile: profile,
        tasks: tasks,
        commitments: commitments,
        now: now,
      );

      final baseline = optimizer.generate(
        profile: profile,
        tasks: tasks,
        commitments: commitments,
        now: now,
        baseline: true,
      );

      if (!mounted) return;

      setState(() {
        unawaited(
          AnalyticsService.logPlanGenerated(
            feasible: personalized.feasible,
            taskCount: tasks.length,
            unscheduledCount: personalized.unscheduled.length,
          ),
        );
        _personalized = personalized;
        _personalizedRisk = DeadlineRisk.count(personalized, tasks, now);
        _baselineRisk = DeadlineRisk.count(baseline, tasks, now);

        _baseline = baseline;
        _generatedAt = now;
        _titles = {for (final task in tasks) task.id: task.title};
        _tasksById = {for (final task in tasks) task.id: task};
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to generate a plan. Check your profile, '
            'connection and Firestore permissions.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final result = _personalized;
    final generatedAt = _generatedAt;

    if (result == null || generatedAt == null) return;

    setState(() => _saving = true);

    try {
      await ScheduleService().save(result, generatedAt);
      _message('Latest study plan saved.');
    } catch (_) {
      _message('Unable to save study plan.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _loadSaved() async {
    setState(() => _loading = true);

    try {
      final data = await ScheduleService().loadLatest();

      if (!mounted) return;

      if (data == null) {
        _message('No saved study plan found.');
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Last saved study plan'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'This is a historical snapshot. Regenerate after '
                    'changing tasks or availability.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    data['feasible'] == true
                        ? 'Status: Complete placement found'
                        : 'Status: Unresolved constraints',
                  ),
                  const SizedBox(height: 12),
                  ...((data['blocks'] as List?) ?? []).map((raw) {
                    final block = Map<String, dynamic>.from(raw as Map);

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${block['title']}'),
                      subtitle: Text('${block['start']}\n${block['end']}'),
                    );
                  }),
                  const SizedBox(height: 12),
                  Text('Unscheduled: ${data['unscheduled']}'),
                  Text('Conflicts: ${data['conflicts']}'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      _message('Unable to retrieve saved plan.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _time(DateTime date) => TimeOfDay.fromDateTime(date).format(context);

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget _comparison(ScheduleResult personalized, ScheduleResult baseline) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Table(
          columnWidths: const {
            0: FlexColumnWidth(1.6),
            1: FlexColumnWidth(),
            2: FlexColumnWidth(),
          },
          children: [
            _tableRow('Metric', 'Personalized', 'Baseline', bold: true),
            _tableRow('Deadline risk', '$_personalizedRisk', '$_baselineRisk'),

            _tableRow(
              'Unscheduled',
              '${personalized.unscheduled.length}',
              '${baseline.unscheduled.length}',
            ),
            _tableRow(
              'Study minutes',
              '${personalized.totalMinutes}',
              '${baseline.totalMinutes}',
            ),
            _tableRow(
              'Workload gap',
              '${personalized.workloadImbalance} min',
              '${baseline.workloadImbalance} min',
            ),
            _tableRow(
              'Runtime',
              '${personalized.runtimeMicroseconds} µs',
              '${baseline.runtimeMicroseconds} µs',
            ),
          ],
        ),
      ),
    );
  }

  TableRow _tableRow(
    String label,
    String first,
    String second, {
    bool bold = false,
  }) {
    return TableRow(
      children: [label, first, second].map((value) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
          child: Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              fontSize: 12,
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _personalized;
    final baseline = _baseline;

    return Scaffold(
      appBar: AppBar(title: const Text('Smart study schedule')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Your personalized study plan',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Generate a seven-day schedule using your tasks, deadlines, '
            'availability, prerequisites and recovery preferences.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading || _saving ? null : _generate,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              _loading ? 'Please wait...' : 'Generate personalized plan',
            ),
          ),
          OutlinedButton.icon(
            onPressed: _loading || _saving ? null : _loadSaved,
            icon: const Icon(Icons.history),
            label: const Text('View last saved plan'),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          if (result != null && baseline != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: Icon(
                  result.feasible
                      ? Icons.check_circle_outline
                      : Icons.warning_amber_rounded,
                  color: result.feasible ? Colors.green : Colors.orange,
                ),
                title: Text(
                  result.feasible
                      ? 'Complete placement found'
                      : 'Some constraints remain unresolved',
                ),
                subtitle: Text(
                  '${result.totalMinutes} study minutes • '
                  '${result.blocks.length} study blocks',
                ),
              ),
            ),
            const SizedBox(height: 8),
            CalendarExportCard(
              events: studyBlocksToCalendarEvents(
                result.blocks,
                tasksById: _tasksById,
              ),
            ),
            _heading('Daily workload'),
            ...result.dailyMinutes.entries.map(
              (entry) => Card(
                child: ListTile(
                  title: Text(entry.key),
                  subtitle: LinearProgressIndicator(
                    value: (entry.value / 480).clamp(0.0, 1.0).toDouble(),
                  ),
                  trailing: Text('${entry.value} min'),
                ),
              ),
            ),
            _heading('Scheduled study blocks'),
            if (result.blocks.isEmpty) const Text('No study blocks generated.'),
            ...result.blocks.map(
              (block) => Card(
                child: ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(block.title),
                  subtitle: Text(
                    '${ScheduleOptimizer.dayKey(block.start)}\n'
                    '${_time(block.start)} – ${_time(block.end)}',
                  ),
                  isThreeLine: true,
                  trailing: Text('${block.minutes} min'),
                ),
              ),
            ),
            if (result.unscheduled.isNotEmpty) ...[
              _heading('Unscheduled tasks'),
              ...result.unscheduled.entries.map(
                (entry) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(_titles[entry.key] ?? entry.key),
                    subtitle: Text(entry.value),
                  ),
                ),
              ),
            ],
            if (result.conflicts.isNotEmpty) ...[
              _heading('Constraint conflicts'),
              ...result.conflicts.map(
                (conflict) => ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(conflict),
                ),
              ),
            ],
            if (result.alternatives.isNotEmpty) ...[
              _heading('Conflict-aware recovery alternatives'),
              ...result.alternatives.map(
                (alternative) => ListTile(
                  leading: const Icon(Icons.lightbulb_outline),
                  title: Text(alternative),
                ),
              ),
              const Text(
                'Suggestions require your approval. Fixed deadlines '
                'and commitments are never changed automatically.',
              ),
            ],
            _heading('Algorithm comparison'),
            _comparison(result, baseline),
            const Text(
              'Deadline risk counts unscheduled tasks due within the planning '
              'horizon and scheduled tasks with less than 60 minutes of '
              'deadline slack. This is a heuristic indicator, not a prediction.',
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'The baseline prioritizes deadlines and earliest slots. '
                'The personalized heuristic additionally considers '
                'workload, difficulty and recovery preferences. '
                'Neither algorithm guarantees global optimality.',
              ),
            ),
            FilledButton.icon(
              onPressed: _saving || _loading ? null : _save,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(_saving ? 'Saving...' : 'Save study plan'),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}
