import 'package:flutter/material.dart';

import '../models/study_group.dart';
import '../models/study_group_meeting_schedule.dart';
import '../providers/study_group_provider.dart';

/// Shows the immutable group snapshot selected from the discovery results.
///
/// The provider is passed through for future detail actions. This screen does
/// not perform membership mutations; joining is explicitly marked as upcoming.
class StudyGroupDetailsScreen extends StatelessWidget {
  const StudyGroupDetailsScreen({
    super.key,
    required this.group,
    required this.provider,
  });

  final StudyGroup group;
  final StudyGroupProvider provider;

  static const _academicBlue = Color(0xFF1D4E78);
  static const _paleBlue = Color(0xFFEAF2F9);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final availableSeats = group.maxMembers - group.memberCount;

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
                color: _paleBlue,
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
                      group.subject,
                      style: const TextStyle(
                        color: _academicBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    group.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: const Color(0xFF18344C),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    group.description.isEmpty
                        ? 'No description has been provided.'
                        : group.description,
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
                _DetailRow(label: 'Created by', value: group.creatorId),
                _DetailRow(
                  label: 'Members',
                  value: '${group.memberCount} of ${group.maxMembers}',
                ),
                _DetailRow(
                  label: 'Available seats',
                  value: '$availableSeats',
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
                  value: group.meetingLocation?.label ?? 'Not provided',
                  key: const ValueKey('study-group-detail-location'),
                ),
                _ScheduleRow(schedule: group.meetingSchedule),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const ValueKey('study-group-join-coming-soon'),
              onPressed: null,
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Join group · Coming soon'),
            ),
            const SizedBox(height: 8),
            Text(
              'Membership changes are not available yet.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: const Color(0xFF626274)),
            ),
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
                Icon(icon, color: StudyGroupDetailsScreen._academicBlue),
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
      value: '$date · $startTime – $endTime',
      key: const ValueKey('study-group-detail-schedule'),
    );
  }
}
