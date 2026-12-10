import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/study_group.dart';

/// Reusable study group summary used in discovery results.
class StudyGroupCard extends StatelessWidget {
  const StudyGroupCard({super.key, required this.group, this.onTap});

  final StudyGroup group;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final availableSeats = group.maxMembers - group.memberCount;

    return Card(
      key: ValueKey('study-group-card-${group.id}'),
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFEAEAF2)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.name,
                style: const TextStyle(
                  color: AppTheme.ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F1FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  group.subject,
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                group.description,
                style: const TextStyle(color: Color(0xFF626274), height: 1.45),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _GroupFact(
                    icon: Icons.groups_outlined,
                    text: '${group.memberCount}/${group.maxMembers} members',
                  ),
                  _GroupFact(
                    icon: Icons.event_seat_outlined,
                    text:
                        '$availableSeats ${availableSeats == 1 ? 'seat' : 'seats'} available',
                  ),
                  if (group.meetingLocation != null)
                    _GroupFact(
                      icon: Icons.location_on_outlined,
                      text: group.meetingLocation!.label,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupFact extends StatelessWidget {
  const _GroupFact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppTheme.primary),
        const SizedBox(width: 7),
        Flexible(
          child: Text(text, style: const TextStyle(color: Color(0xFF57586A))),
        ),
      ],
    );
  }
}
