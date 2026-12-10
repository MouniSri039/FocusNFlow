import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/room_filter.dart';
import '../models/room_availability.dart';
import '../models/room_catalog.dart';
import '../providers/campus_room_provider.dart';
import '../providers/sample_campus_room_provider.dart';
import '../widgets/campus_room_card.dart';
import 'campus_room_details_screen.dart';

class CampusRoomDiscoveryScreen extends StatefulWidget {
  const CampusRoomDiscoveryScreen({
    super.key,
    this.provider = const SampleCampusRoomProvider(),
  });

  final CampusRoomProvider provider;

  @override
  State<CampusRoomDiscoveryScreen> createState() =>
      _CampusRoomDiscoveryScreenState();
}

class _CampusRoomDiscoveryScreenState extends State<CampusRoomDiscoveryScreen> {
  late Future<RoomCatalog> _catalogFuture;
  final _searchController = TextEditingController();

  String? _building;
  int? _minimumCapacity;
  RoomAvailabilityStatus? _availability;
  RoomCapacitySort? _capacitySort;

  @override
  void initState() {
    super.initState();
    _catalogFuture = Future.sync(widget.provider.loadCatalog);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _retry() {
    setState(() {
      _catalogFuture = Future.sync(widget.provider.loadCatalog);
    });
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _building = null;
      _minimumCapacity = null;
      _availability = null;
      _capacitySort = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Campus rooms',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: FutureBuilder<RoomCatalog>(
        future: _catalogFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _LoadingState();
          }
          if (snapshot.hasError) {
            return _ErrorState(onRetry: _retry);
          }
          final catalog = snapshot.data;
          if (catalog == null) {
            return _ErrorState(onRetry: _retry);
          }
          return _buildCatalogContent(context, catalog);
        },
      ),
    );
  }

  Widget _buildCatalogContent(BuildContext context, RoomCatalog catalog) {
    final filters = RoomFilters(
      building: _building,
      minimumCapacity: _minimumCapacity,
      availability: _availability,
      searchQuery: _searchController.text,
      capacitySort: _capacitySort,
    );
    final visibleRooms = filterRooms(
      catalog.rooms,
      filters: filters,
      availabilityByRoomId: catalog.availabilityByRoomId,
    );
    final buildings =
        catalog.rooms.map((room) => room.building).toSet().toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return LayoutBuilder(
      builder: (context, constraints) {
        final controlWidth = constraints.maxWidth > 680
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (catalog.isMockData) ...[
              const _MockDataNotice(),
              const SizedBox(height: 22),
            ],
            Text(
              'Find your study space',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: AppTheme.ink, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Explore rooms across campus and choose a space that fits your study session.',
              style: TextStyle(color: Color(0xFF626274), height: 1.45),
            ),
            const SizedBox(height: 20),
            Card(
              margin: EdgeInsets.zero,
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFEAEAF2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const ValueKey('room-search'),
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        labelText: 'Search rooms or buildings',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<String>(
                            key: const ValueKey('building-filter'),
                            label: 'Building',
                            value: _building ?? '',
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('All buildings'),
                              ),
                              ...buildings.map(
                                (building) => DropdownMenuItem(
                                  value: building,
                                  child: Text(
                                    building,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _building = value == null || value.isEmpty
                                  ? null
                                  : value,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<int>(
                            key: const ValueKey('capacity-filter'),
                            label: 'Minimum capacity',
                            value: _minimumCapacity ?? 0,
                            items: const [
                              DropdownMenuItem(
                                value: 0,
                                child: Text('Any size'),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text('2+ people'),
                              ),
                              DropdownMenuItem(
                                value: 4,
                                child: Text('4+ people'),
                              ),
                              DropdownMenuItem(
                                value: 8,
                                child: Text('8+ people'),
                              ),
                              DropdownMenuItem(
                                value: 12,
                                child: Text('12+ people'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () =>
                                  _minimumCapacity = value == 0 ? null : value,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<_AvailabilityOption>(
                            key: const ValueKey('availability-filter'),
                            label: 'Availability',
                            value: _availabilityOption(_availability),
                            items: const [
                              DropdownMenuItem(
                                value: _AvailabilityOption.any,
                                child: Text('Any availability'),
                              ),
                              DropdownMenuItem(
                                value: _AvailabilityOption.available,
                                child: Text('Available'),
                              ),
                              DropdownMenuItem(
                                value: _AvailabilityOption.occupied,
                                child: Text('Occupied'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _availability = switch (value) {
                                _AvailabilityOption.available =>
                                  RoomAvailabilityStatus.available,
                                _AvailabilityOption.occupied =>
                                  RoomAvailabilityStatus.occupied,
                                _ => null,
                              },
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<_CapacitySortOption>(
                            key: const ValueKey('capacity-sort'),
                            label: 'Sort by capacity',
                            value: _capacitySortOption(_capacitySort),
                            items: const [
                              DropdownMenuItem(
                                value: _CapacitySortOption.recommended,
                                child: Text('Recommended order'),
                              ),
                              DropdownMenuItem(
                                value: _CapacitySortOption.smallestFirst,
                                child: Text('Smallest first'),
                              ),
                              DropdownMenuItem(
                                value: _CapacitySortOption.largestFirst,
                                child: Text('Largest first'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _capacitySort = switch (value) {
                                _CapacitySortOption.smallestFirst =>
                                  RoomCapacitySort.ascending,
                                _CapacitySortOption.largestFirst =>
                                  RoomCapacitySort.descending,
                                _ => null,
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${visibleRooms.length} ${visibleRooms.length == 1 ? 'room' : 'rooms'}',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset filters'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (visibleRooms.isEmpty)
              _EmptyState(onReset: _clearFilters)
            else
              ...visibleRooms.map((room) {
                final status = catalog.availabilityByRoomId[room.id];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: CampusRoomCard(
                    room: room,
                    availability: status,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CampusRoomDetailsScreen(
                          room: room,
                          availability: status,
                          isMockData: catalog.isMockData,
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildDropdown<T>({
    required Key key,
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          key: key,
          value: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  _AvailabilityOption _availabilityOption(RoomAvailabilityStatus? status) {
    return switch (status) {
      RoomAvailabilityStatus.available => _AvailabilityOption.available,
      RoomAvailabilityStatus.occupied => _AvailabilityOption.occupied,
      null => _AvailabilityOption.any,
    };
  }

  _CapacitySortOption _capacitySortOption(RoomCapacitySort? sort) {
    return switch (sort) {
      RoomCapacitySort.ascending => _CapacitySortOption.smallestFirst,
      RoomCapacitySort.descending => _CapacitySortOption.largestFirst,
      null => _CapacitySortOption.recommended,
    };
  }
}

enum _AvailabilityOption { any, available, occupied }

enum _CapacitySortOption { recommended, smallestFirst, largestFirst }

class _MockDataNotice extends StatelessWidget {
  const _MockDataNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F1FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_outlined, color: AppTheme.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'SAMPLE DATA  ·  Demo availability only; no reservations are created.',
              style: TextStyle(color: AppTheme.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Loading campus rooms…'),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: AppTheme.primary,
            ),
            const SizedBox(height: 14),
            Text(
              'Rooms could not be loaded',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEAEAF2)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.search_off_rounded,
            size: 42,
            color: AppTheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'No rooms match your filters',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: AppTheme.ink),
          ),
          const SizedBox(height: 6),
          const Text(
            'Try a different search or clear the selected filters.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF626274)),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: onReset,
            child: const Text('Clear filters'),
          ),
        ],
      ),
    );
  }
}
