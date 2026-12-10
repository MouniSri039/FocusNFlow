import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/campus_room.dart';
import '../models/room_availability.dart';

/// Reusable summary card used in campus room search results.
class CampusRoomCard extends StatelessWidget {
  const CampusRoomCard({
    super.key,
    required this.room,
    required this.availability,
    this.onTap,
  });

  final CampusRoom room;
  final RoomAvailabilityStatus? availability;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('room-card-${room.id}'),
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFEAEAF2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                      room.name,
                      style: const TextStyle(
                        color: AppTheme.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  RoomAvailabilityBadge(status: availability),
                ],
              ),
              const SizedBox(height: 12),
              _RoomFact(icon: Icons.location_on_outlined, text: room.building),
              const SizedBox(height: 7),
              _RoomFact(
                icon: Icons.people_outline_rounded,
                text: 'Up to ${room.capacity} people',
              ),
              const SizedBox(height: 7),
              _RoomFact(
                icon: Icons.layers_outlined,
                text: room.floor == null
                    ? 'Floor not specified'
                    : 'Floor ${room.floor}',
              ),
              if (room.amenities.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: room.amenities
                      .take(4)
                      .map((amenity) => _AmenityChip(label: amenity))
                      .toList(),
                ),
                if (room.amenities.length > 4) ...[
                  const SizedBox(height: 6),
                  Text(
                    '+${room.amenities.length - 4} more',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Colors.black54),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'View details  →',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoomAvailabilityBadge extends StatelessWidget {
  const RoomAvailabilityBadge({super.key, required this.status});

  final RoomAvailabilityStatus? status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      RoomAvailabilityStatus.available => (
        'Available',
        const Color(0xFF176B45),
        const Color(0xFFE7F5ED),
      ),
      RoomAvailabilityStatus.occupied => (
        'Occupied',
        const Color(0xFF9B3D2E),
        const Color(0xFFFFEFEC),
      ),
      null => ('Unknown', const Color(0xFF5F6470), const Color(0xFFF0F1F5)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RoomFact extends StatelessWidget {
  const _RoomFact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: Color(0xFF57586A))),
        ),
      ],
    );
  }
}

class _AmenityChip extends StatelessWidget {
  const _AmenityChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F1FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppTheme.ink),
      ),
    );
  }
}
