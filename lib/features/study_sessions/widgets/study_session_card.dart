import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/study_session.dart';

/// Responsive, read-only summary of a single study session.
class StudySessionCard extends StatelessWidget {
  const StudySessionCard({
    super.key,
    required this.session,
    this.onTap,
    this.now,
  });

  final StudySession session;
  final VoidCallback? onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final localStart = session.schedule.startsAt.toLocal();
    final localEnd = session.schedule.endsAt.toLocal();
    final status = _status(session, now ?? DateTime.now());
    final statusColor = status == 'Cancelled'
        ? Theme.of(context).colorScheme.error
        : status == 'Past'
        ? const Color(0xFF687887)
        : const Color(0xFF1D4E78);

    return Card(
      key: ValueKey('study-session-card-${session.id}'),
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      session.title,
                      style: const TextStyle(
                        color: AppTheme.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(status: status, color: statusColor),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _SessionFact(
                    icon: Icons.calendar_month_outlined,
                    text: localizations.formatFullDate(localStart),
                  ),
                  _SessionFact(
                    icon: Icons.schedule_outlined,
                    text:
                        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localStart))} – ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localEnd))}',
                  ),
                  if (session.location != null)
                    _SessionFact(
                      icon: Icons.location_on_outlined,
                      text: session.location!.label,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _status(StudySession session, DateTime now) {
    if (session.isCancelled) return 'Cancelled';
    return session.schedule.startsAt.isBefore(now.toUtc())
        ? 'Past'
        : 'Upcoming';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.color});

  final String status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SessionFact extends StatelessWidget {
  const _SessionFact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: const Color(0xFF1D4E78)),
        const SizedBox(width: 7),
        Flexible(
          child: Text(text, style: const TextStyle(color: Color(0xFF4F6375))),
        ),
      ],
    );
  }
}
