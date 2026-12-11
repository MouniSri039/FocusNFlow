import 'dart:math';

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
    this.highlightedAmenities = const {},
  });

  /// Number of facility chips shown before the rest collapse into "+N more".
  static const visibleAmenityCount = 4;

  final CampusRoom room;
  final RoomAvailabilityStatus? availability;
  final VoidCallback? onTap;

  /// Facilities the person asked for. They are listed first and emphasized so
  /// it is clear why a room matched.
  final Set<String> highlightedAmenities;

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
              const SizedBox(height: 8),
              _RoomTypeTag(type: room.roomType),
              const SizedBox(height: 12),
              _RoomFact(icon: Icons.location_on_outlined, text: room.building),
              const SizedBox(height: 7),
              Wrap(
                spacing: 18,
                runSpacing: 7,
                children: [
                  _RoomFact(
                    icon: Icons.layers_outlined,
                    text: room.floor == null
                        ? 'Floor not specified'
                        : 'Floor ${room.floor}',
                  ),
                  _RoomFact(
                    icon: Icons.people_outline_rounded,
                    text: 'Up to ${room.capacity} people',
                  ),
                ],
              ),
              ..._buildAmenities(context),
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

  List<Widget> _buildAmenities(BuildContext context) {
    if (room.amenities.isEmpty) return const [];

    final wanted = {
      for (final amenity in highlightedAmenities) amenity.trim().toLowerCase(),
    };
    bool isWanted(String amenity) =>
        wanted.contains(amenity.trim().toLowerCase());

    // Stable partition: requested facilities first, original order otherwise.
    final requested = room.amenities.where(isWanted).toList();
    final ordered = [
      ...requested,
      ...room.amenities.where((a) => !isWanted(a)),
    ];
    // Never hide a facility the person asked for.
    final visibleCount = min(
      ordered.length,
      max(visibleAmenityCount, requested.length),
    );
    final hiddenCount = ordered.length - visibleCount;

    return [
      const SizedBox(height: 14),
      Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (final amenity in ordered.take(visibleCount))
            _AmenityChip(
              key: ValueKey('amenity-${room.id}-$amenity'),
              label: amenity,
              highlighted: isWanted(amenity),
            ),
        ],
      ),
      if (hiddenCount > 0) ...[
        const SizedBox(height: 6),
        Text(
          '+$hiddenCount more',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Colors.black54),
        ),
      ],
    ];
  }
}

/// Icon used to represent a [CampusRoomType] in lists and details.
IconData roomTypeIcon(CampusRoomType type) => switch (type) {
  CampusRoomType.studyRoom => Icons.menu_book_outlined,
  CampusRoomType.computerLab => Icons.computer_outlined,
  CampusRoomType.meetingRoom => Icons.meeting_room_outlined,
  CampusRoomType.collaborationSpace => Icons.groups_outlined,
};

class _RoomTypeTag extends StatelessWidget {
  const _RoomTypeTag({required this.type});

  final CampusRoomType type;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(roomTypeIcon(type), size: 16, color: AppTheme.primary),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            type.label,
            style: const TextStyle(
              color: AppTheme.primary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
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
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppTheme.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text, style: const TextStyle(color: Color(0xFF57586A))),
        ),
      ],
    );
  }
}

class _AmenityChip extends StatelessWidget {
  const _AmenityChip({
    super.key,
    required this.label,
    required this.highlighted,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFFDCD8FF) : const Color(0xFFF2F1FF),
        borderRadius: BorderRadius.circular(14),
        border: highlighted ? Border.all(color: AppTheme.primary) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (highlighted) ...[
            const Icon(Icons.check_rounded, size: 14, color: AppTheme.primary),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.ink,
                fontWeight: highlighted ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
