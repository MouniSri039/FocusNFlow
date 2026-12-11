import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/campus_room.dart';
import '../models/room_availability.dart';
import '../models/room_request.dart';
import '../providers/room_request_provider.dart';
import 'create_room_request_screen.dart';
import '../widgets/campus_room_card.dart';

class CampusRoomDetailsScreen extends StatelessWidget {
  const CampusRoomDetailsScreen({
    super.key,
    required this.room,
    required this.availability,
    required this.isMockData,
    required this.requestProvider,
  });

  final CampusRoom room;
  final RoomAvailabilityStatus? availability;
  final bool isMockData;
  final RoomRequestProvider requestProvider;

  Future<void> _requestRoom(BuildContext context) async {
    final request = await Navigator.of(context).push<RoomRequest>(
      MaterialPageRoute<RoomRequest>(
        builder: (_) => CreateRoomRequestScreen(
          room: room,
          requestProvider: requestProvider,
          isMockData: isMockData,
        ),
      ),
    );
    if (request == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Room request submitted successfully.')),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Room details')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (isMockData) ...[
                  const _SampleNotice(),
                  const SizedBox(height: 20),
                ],
                Text(
                  room.name,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoomAvailabilityBadge(status: availability),
                ),
                const SizedBox(height: 24),
                _DetailsSection(
                  title: 'Location',
                  child: _DetailLine(
                    icon: Icons.location_on_outlined,
                    text: room.building,
                  ),
                ),
                _DetailsSection(
                  title: 'Room information',
                  child: Column(
                    children: [
                      _DetailLine(
                        icon: roomTypeIcon(room.roomType),
                        text: room.roomType.label,
                      ),
                      const SizedBox(height: 12),
                      _DetailLine(
                        icon: Icons.people_outline_rounded,
                        text: 'Capacity for ${room.capacity}',
                      ),
                      const SizedBox(height: 12),
                      _DetailLine(
                        icon: Icons.layers_outlined,
                        text: room.floor == null
                            ? 'Floor not specified'
                            : 'Floor ${room.floor}',
                      ),
                    ],
                  ),
                ),
                if (room.description case final description?)
                  _DetailsSection(
                    title: 'About this room',
                    child: Text(
                      description,
                      style: const TextStyle(
                        height: 1.5,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                if (room.amenities.isNotEmpty)
                  _DetailsSection(
                    title: 'Amenities',
                    child: Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: room.amenities
                          .map((amenity) => Chip(label: Text(amenity)))
                          .toList(),
                    ),
                  ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  key: const ValueKey('request-this-room'),
                  onPressed: () => _requestRoom(context),
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('Request This Room'),
                ),
                const SizedBox(height: 16),
                const SizedBox(height: 8),
                const Text(
                  'No reservation has been created. A request does not reserve the room or change its availability.',
                  style: TextStyle(color: Colors.black54, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SampleNotice extends StatelessWidget {
  const _SampleNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F1FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, color: AppTheme.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sample room data · availability is a demo state and does not '
              'create a reservation.',
              style: TextStyle(color: AppTheme.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsSection extends StatelessWidget {
  const _DetailsSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
      ],
    );
  }
}
