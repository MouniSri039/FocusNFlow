import 'dart:math' as math;

import '../../profile/models/student_profile.dart';
import '../models/fixed_commitment.dart';
import '../models/schedule_result.dart';
import '../models/study_task.dart';

class _Window {
  final DateTime start;
  final DateTime end;

  const _Window(this.start, this.end);
}

class ScheduleOptimizer {
  static String dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  bool _overlaps(DateTime a, DateTime b, DateTime c, DateTime d) =>
      a.isBefore(d) && c.isBefore(b);

  ScheduleResult generate({
    required StudentProfile profile,
    required List<StudyTask> tasks,
    required List<FixedCommitment> commitments,
    required DateTime now,
    bool baseline = false,
    int horizonDays = 7,
    bool evaluateRecovery = true,
  }) {
    if (horizonDays < 1 || horizonDays > 30) {
      throw ArgumentError('Planning horizon must be 1–30 days.');
    }

    final watch = Stopwatch()..start();
    final blocks = <StudyBlock>[];
    final unscheduled = <String, String>{};
    final conflicts = <String>[];
    final alternatives = <String>[];
    final dailyMinutes = <String, int>{};
    final windows = <_Window>[];
    final completed = <String, DateTime>{
      for (final task in tasks.where((task) => task.completed)) task.id: now,
    };

    final pending = tasks.where((task) => !task.completed).toList();

    final validAvailability =
        profile.hasAvailability &&
        profile.startMinute >= 0 &&
        profile.endMinute <= 1440 &&
        profile.availableDays.every((day) => day >= 1 && day <= 7);

    if (!validAvailability) {
      conflicts.add('Missing or invalid weekly availability.');
    }

    final validCommitments = commitments.where((c) => c.isValid).toList();

    for (final commitment in commitments.where((c) => !c.isValid)) {
      conflicts.add('Invalid commitment: ${commitment.title}.');
    }

    for (var i = 0; i < validCommitments.length; i++) {
      for (var j = i + 1; j < validCommitments.length; j++) {
        final a = validCommitments[i];
        final b = validCommitments[j];

        if (_overlaps(a.start, a.end, b.start, b.end)) {
          conflicts.add(
            'Fixed commitments overlap: ${a.title} and ${b.title}.',
          );
        }
      }
    }

    if (validAvailability) {
      for (var offset = 0; offset < horizonDays; offset++) {
        final day = DateTime(now.year, now.month, now.day + offset);

        if (!profile.availableDays.contains(day.weekday)) continue;

        var start = day.add(Duration(minutes: profile.startMinute));
        final end = day.add(Duration(minutes: profile.endMinute));

        if (start.isBefore(now)) start = now;
        if (!end.isAfter(start)) continue;

        dailyMinutes[dayKey(day)] = 0;
        windows.add(_Window(start, end));
      }
    }

    final allIds = tasks.map((task) => task.id).toSet();

    pending.removeWhere((task) {
      String? reason;

      if (task.durationMinutes <= 0) {
        reason = 'Missing or invalid duration estimate.';
      } else if (!task.deadline.isAfter(now)) {
        reason = 'Deadline has already passed.';
      } else if (!task.prerequisites.every(allIds.contains)) {
        reason = 'A prerequisite task is missing.';
      } else if (!validAvailability) {
        reason = 'No valid availability was provided.';
      }

      if (reason == null) return false;

      unscheduled[task.id] = reason;
      return true;
    });

    final recovery = baseline ? 0 : profile.breakMinutes.clamp(0, 30).toInt();

    while (pending.isNotEmpty) {
      final ready = pending
          .where((task) => task.prerequisites.every(completed.containsKey))
          .toList();

      if (ready.isEmpty) {
        for (final task in pending) {
          unscheduled[task.id] =
              'Prerequisite could not be scheduled or dependency cycle exists.';
        }
        break;
      }

      ready.sort((a, b) {
        final deadlineOrder = a.deadline.compareTo(b.deadline);
        if (deadlineOrder != 0) return deadlineOrder;
        if (!baseline && a.difficulty != b.difficulty) {
          return b.difficulty.compareTo(a.difficulty);
        }
        return a.id.compareTo(b.id);
      });

      final task = ready.first;
      pending.remove(task);

      var earliest = now;

      for (final id in task.prerequisites) {
        final end = completed[id]!;
        if (end.isAfter(earliest)) earliest = end;
      }

      var remaining = task.durationMinutes;
      final tentative = <StudyBlock>[];
      final localLoads = Map<String, int>.from(dailyMinutes);

      final preferred = baseline
          ? 120
          : profile.studyMinutes.clamp(25, 120).toInt();

      final blockLimit = !baseline && task.difficulty == 3
          ? math.min(preferred, 45)
          : preferred;

      while (remaining > 0) {
        final minutes = math.min(remaining, blockLimit);
        final candidates = <StudyBlock>[];

        for (final window in windows) {
          var cursor = window.start.isBefore(earliest)
              ? earliest
              : window.start;

          while (cursor.isBefore(window.end)) {
            final end = cursor.add(Duration(minutes: minutes));

            if (end.isAfter(window.end) || end.isAfter(task.deadline)) {
              break;
            }

            DateTime? blockedUntil;

            for (final commitment in validCommitments) {
              if (_overlaps(cursor, end, commitment.start, commitment.end)) {
                if (blockedUntil == null ||
                    commitment.end.isAfter(blockedUntil)) {
                  blockedUntil = commitment.end;
                }
              }
            }

            for (final block in [...blocks, ...tentative]) {
              final before = block.start.subtract(Duration(minutes: recovery));

              final after = block.end.add(Duration(minutes: recovery));

              if (_overlaps(cursor, end, before, after)) {
                if (blockedUntil == null || after.isAfter(blockedUntil)) {
                  blockedUntil = after;
                }
              }
            }

            if (blockedUntil != null) {
              cursor = blockedUntil;
              continue;
            }

            candidates.add(
              StudyBlock(
                taskId: task.id,
                title: task.title,
                start: cursor,
                end: end,
                difficulty: task.difficulty,
              ),
            );

            break;
          }
        }

        if (candidates.isEmpty) break;

        candidates.sort((a, b) {
          if (!baseline) {
            final aLoad = localLoads[dayKey(a.start)] ?? 0;
            final bLoad = localLoads[dayKey(b.start)] ?? 0;

            final aRisk = a.end.difference(now).inMinutes ~/ 1440;
            final bRisk = b.end.difference(now).inMinutes ~/ 1440;

            final score = (aLoad + aRisk * 15).compareTo(bLoad + bRisk * 15);

            if (score != 0) return score;
          }

          return a.start.compareTo(b.start);
        });

        final selected = candidates.first;
        tentative.add(selected);

        final key = dayKey(selected.start);
        localLoads[key] = (localLoads[key] ?? 0) + minutes;
        remaining -= minutes;
      }

      if (remaining > 0) {
        unscheduled[task.id] =
            'No complete placement found before the deadline '
            'within the $horizonDays-day planning horizon.';
        continue;
      }

      blocks.addAll(tentative);
      dailyMinutes.addAll(localLoads);

      completed[task.id] = tentative
          .map((block) => block.end)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    blocks.sort((a, b) => a.start.compareTo(b.start));

    if (!validAvailability) {
      alternatives.add('Provide explicit weekly availability.');
    }

    if (conflicts.any((reason) => reason.contains('overlap'))) {
      alternatives.add(
        'Resolve overlapping commitments with their organizers.',
      );
    }

    if (unscheduled.isNotEmpty) {
      alternatives.addAll([
        'Review missing durations and prerequisite dependencies.',
        'Consider adding explicitly approved study availability.',
        'Review workload estimates and split large tasks into smaller tasks.',
        'Request a deadline extension if permitted; never change it automatically.',
      ]);
    }

    if (evaluateRecovery &&
        !baseline &&
        unscheduled.isNotEmpty &&
        validAvailability &&
        conflicts.isEmpty) {
      final candidates = <MapEntry<int, ScheduleResult>>[];
      final currentBreak = profile.breakMinutes.clamp(0, 30).toInt();

      final options = <int>{
        math.max(0, currentBreak - 5),
        math.max(0, currentBreak - 10),
        0,
      };

      for (final proposedBreak in options) {
        if (proposedBreak >= currentBreak) continue;

        final previewProfile = StudentProfile(
          name: profile.name,
          program: profile.program,
          contact: profile.contact,
          courses: profile.courses,
          availableDays: profile.availableDays,
          startMinute: profile.startMinute,
          endMinute: profile.endMinute,
          studyMinutes: profile.studyMinutes,
          breakMinutes: proposedBreak,
        );

        final preview = generate(
          profile: previewProfile,
          tasks: tasks,
          commitments: commitments,
          now: now,
          horizonDays: horizonDays,
          evaluateRecovery: false,
        );

        if (preview.conflicts.isEmpty &&
            preview.unscheduled.length < unscheduled.length) {
          candidates.add(MapEntry(proposedBreak, preview));
        }
      }

      candidates.sort((a, b) {
        final byUnscheduled = a.value.unscheduled.length.compareTo(
          b.value.unscheduled.length,
        );
        if (byUnscheduled != 0) return byUnscheduled;

        final byRecovery = b.key.compareTo(a.key);
        if (byRecovery != 0) return byRecovery;

        return a.value.workloadImbalance.compareTo(b.value.workloadImbalance);
      });

      final ranked = <String>[];

      for (var i = 0; i < candidates.length; i++) {
        final candidate = candidates[i];
        final recovered =
            unscheduled.length - candidate.value.unscheduled.length;

        ranked.add(
          'Rank ${i + 1}: Optional recovery preview — '
          'change breaks from $currentBreak to ${candidate.key} minutes. '
          '$recovered additional task(s) can be scheduled. '
          '${candidate.value.unscheduled.length} task(s) remain unscheduled. '
          'Requires your approval; original preferences are unchanged.',
        );
      }

      if (ranked.isEmpty) {
        ranked.add(
          'No tested recovery-break adjustment improves this schedule. '
          'Review workload, availability or request an approved extension.',
        );
      }

      alternatives.insertAll(0, ranked);
    }

    watch.stop();

    return ScheduleResult(
      blocks: blocks,
      unscheduled: unscheduled,
      conflicts: conflicts,
      alternatives: alternatives,
      dailyMinutes: dailyMinutes,
      runtimeMicroseconds: watch.elapsedMicroseconds,
      algorithm: baseline
          ? 'Deadline-first baseline'
          : 'Personalized constraint-aware heuristic',
    );
  }
}
