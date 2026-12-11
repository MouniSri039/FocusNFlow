import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/room_filter.dart';
import '../logic/room_filter_selection.dart';
import '../models/campus_room.dart';
import '../models/room_availability.dart';

/// Human-readable label for a minimum-capacity choice.
String roomCapacityLabel(int minimum) => '$minimum+ people';

/// Human-readable label for a capacity sort choice.
String roomSortLabel(RoomCapacitySort? sort) => switch (sort) {
  RoomCapacitySort.ascending => 'Smallest first',
  RoomCapacitySort.descending => 'Largest first',
  null => 'Recommended order',
};

/// Human-readable label for an availability filter choice.
String roomAvailabilityLabel(RoomAvailabilityStatus status) => switch (status) {
  RoomAvailabilityStatus.available => 'Available',
  RoomAvailabilityStatus.occupied => 'Occupied',
};

/// Shows the room filter bottom sheet and returns the applied selection.
///
/// Returns `null` when the sheet is dismissed without applying, so the caller
/// keeps its current filters. [countMatches] reports how many rooms a draft
/// selection would show, which labels the apply button.
Future<RoomFilterSelection?> showRoomFilterSheet(
  BuildContext context, {
  required RoomFilterSelection selection,
  required List<String> buildings,
  required List<String> facilities,
  required int Function(RoomFilterSelection draft) countMatches,
}) {
  return showModalBottomSheet<RoomFilterSelection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    constraints: BoxConstraints(
      maxWidth: 640,
      maxHeight: MediaQuery.sizeOf(context).height * 0.9,
    ),
    builder: (_) => RoomFilterSheet(
      initial: selection,
      buildings: buildings,
      facilities: facilities,
      countMatches: countMatches,
    ),
  );
}

/// Compact, scrollable filter form for campus room discovery.
///
/// Edits are made to a draft and only returned when the person applies them.
class RoomFilterSheet extends StatefulWidget {
  const RoomFilterSheet({
    super.key,
    required this.initial,
    required this.buildings,
    required this.facilities,
    required this.countMatches,
  });

  final RoomFilterSelection initial;
  final List<String> buildings;
  final List<String> facilities;
  final int Function(RoomFilterSelection draft) countMatches;

  @override
  State<RoomFilterSheet> createState() => _RoomFilterSheetState();
}

class _RoomFilterSheetState extends State<RoomFilterSheet> {
  late RoomFilterSelection _draft = widget.initial;

  void _update(RoomFilterSelection next) => setState(() => _draft = next);

  void _toggleFacility(String facility, bool selected) {
    final next = {..._draft.requiredAmenities};
    selected ? next.add(facility) : next.remove(facility);
    _update(_draft.copyWith(requiredAmenities: next));
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.countMatches(_draft);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Filters',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton(
                key: const ValueKey('filter-sheet-reset'),
                onPressed: _draft.isCustomized
                    ? () => _update(RoomFilterSelection.none)
                    : null,
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Section(
                  title: 'Room type',
                  child: _chips([
                    _choice(
                      key: const ValueKey('room-type-any'),
                      label: 'Any type',
                      selected: _draft.roomType == null,
                      onSelected: () =>
                          _update(_draft.copyWith(roomType: null)),
                    ),
                    for (final type in CampusRoomType.values)
                      _choice(
                        key: ValueKey('room-type-${type.name}'),
                        label: type.label,
                        selected: _draft.roomType == type,
                        onSelected: () =>
                            _update(_draft.copyWith(roomType: type)),
                      ),
                  ]),
                ),
                _Section(title: 'Building', child: _buildingDropdown()),
                _Section(
                  title: 'Minimum capacity',
                  child: _chips([
                    _choice(
                      key: const ValueKey('capacity-any'),
                      label: 'Any size',
                      selected: _draft.minimumCapacity == null,
                      onSelected: () =>
                          _update(_draft.copyWith(minimumCapacity: null)),
                    ),
                    for (final minimum in roomCapacityOptions)
                      _choice(
                        key: ValueKey('capacity-$minimum'),
                        label: roomCapacityLabel(minimum),
                        selected: _draft.minimumCapacity == minimum,
                        onSelected: () =>
                            _update(_draft.copyWith(minimumCapacity: minimum)),
                      ),
                  ]),
                ),
                _Section(
                  title: 'Availability',
                  child: _chips([
                    _choice(
                      key: const ValueKey('availability-any'),
                      label: 'Any availability',
                      selected: _draft.availability == null,
                      onSelected: () =>
                          _update(_draft.copyWith(availability: null)),
                    ),
                    for (final status in RoomAvailabilityStatus.values)
                      _choice(
                        key: ValueKey('availability-${status.name}'),
                        label: roomAvailabilityLabel(status),
                        selected: _draft.availability == status,
                        onSelected: () =>
                            _update(_draft.copyWith(availability: status)),
                      ),
                  ]),
                ),
                if (widget.facilities.isNotEmpty)
                  _Section(
                    title: 'Required facilities',
                    subtitle: 'Rooms must have every facility you select.',
                    child: _chips([
                      for (final facility in widget.facilities)
                        FilterChip(
                          key: ValueKey('facility-$facility'),
                          label: Text(facility),
                          selected: _draft.requiredAmenities.contains(facility),
                          onSelected: (selected) =>
                              _toggleFacility(facility, selected),
                        ),
                    ]),
                  ),
                _Section(
                  title: 'Sort by capacity',
                  child: _chips([
                    for (final sort in const [
                      null,
                      RoomCapacitySort.ascending,
                      RoomCapacitySort.descending,
                    ])
                      _choice(
                        key: ValueKey('sort-${sort?.name ?? 'recommended'}'),
                        label: roomSortLabel(sort),
                        selected: _draft.capacitySort == sort,
                        onSelected: () =>
                            _update(_draft.copyWith(capacitySort: sort)),
                      ),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: FilledButton(
            key: const ValueKey('filter-sheet-apply'),
            onPressed: () => Navigator.of(context).pop(_draft),
            child: Text(
              matches == 0
                  ? 'No matching rooms'
                  : 'Show $matches ${matches == 1 ? 'room' : 'rooms'}',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildingDropdown() {
    final selected = widget.buildings.contains(_draft.building)
        ? _draft.building!
        : '';
    return InputDecorator(
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.fromLTRB(14, 4, 10, 4),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const ValueKey('building-filter'),
          value: selected,
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('All buildings')),
            for (final building in widget.buildings)
              DropdownMenuItem(
                value: building,
                child: Text(building, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => _update(
            _draft.copyWith(
              building: value == null || value.isEmpty ? null : value,
            ),
          ),
        ),
      ),
    );
  }

  Widget _choice({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }

  Widget _chips(List<Widget> chips) {
    // Chips already reserve a 48dp tap target, so rows need no extra spacing.
    return Wrap(spacing: 8, children: chips);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: const TextStyle(color: Color(0xFF626274), fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
