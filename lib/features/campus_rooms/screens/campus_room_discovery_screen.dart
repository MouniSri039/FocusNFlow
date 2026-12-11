import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/room_filter.dart';
import '../logic/room_filter_selection.dart';
import '../models/campus_room.dart';
import '../models/room_catalog.dart';
import '../providers/campus_room_provider.dart';
import '../providers/room_request_provider.dart';
import '../widgets/campus_room_card.dart';
import '../widgets/room_filter_sheet.dart';
import 'campus_room_details_screen.dart';
import 'my_room_requests_screen.dart';

class CampusRoomDiscoveryScreen extends StatefulWidget {
  const CampusRoomDiscoveryScreen({
    super.key,
    required this.provider,
    required this.requestProvider,
    this.authenticatedUserIds,
  });

  final CampusRoomProvider provider;
  final RoomRequestProvider requestProvider;
  final Stream<String?>? authenticatedUserIds;

  @override
  State<CampusRoomDiscoveryScreen> createState() =>
      _CampusRoomDiscoveryScreenState();
}

class _CampusRoomDiscoveryScreenState extends State<CampusRoomDiscoveryScreen> {
  late Future<RoomCatalog> _catalogFuture;
  final _searchController = TextEditingController();
  StreamSubscription<String?>? _authSubscription;

  // Held in this State, which stays mounted beneath the details route, so
  // search and filters are still applied when the person navigates back.
  RoomFilterSelection _selection = RoomFilterSelection.none;

  @override
  void initState() {
    super.initState();
    _catalogFuture = Future.sync(widget.provider.loadCatalog);
    _listenForRequesterChanges();
  }

  @override
  void didUpdateWidget(covariant CampusRoomDiscoveryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.authenticatedUserIds != widget.authenticatedUserIds ||
        oldWidget.requestProvider != widget.requestProvider) {
      _listenForRequesterChanges();
    }
  }

  void _listenForRequesterChanges() {
    unawaited(_authSubscription?.cancel());
    _authSubscription = widget.authenticatedUserIds?.listen((userId) {
      if (!mounted || userId?.trim() == widget.requestProvider.requesterId) {
        return;
      }
      // Campus Rooms may be several routes deep. Clear that stack so no screen
      // can keep showing data scoped to the previous authenticated user.
      Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  void _retry() {
    setState(() {
      _catalogFuture = Future.sync(widget.provider.loadCatalog);
    });
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() => _selection = RoomFilterSelection.none);
  }

  List<CampusRoom> _visibleRooms(RoomCatalog catalog, RoomFilterSelection s) {
    return filterRooms(
      catalog.rooms,
      filters: s.toFilters(searchQuery: _searchController.text),
      availabilityByRoomId: catalog.availabilityByRoomId,
    );
  }

  Future<void> _openFilters(RoomCatalog catalog) async {
    final buildings =
        catalog.rooms.map((room) => room.building).toSet().toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final result = await showRoomFilterSheet(
      context,
      selection: _selection,
      buildings: buildings,
      facilities: collectRoomFacilities(catalog.rooms),
      countMatches: (draft) => _visibleRooms(catalog, draft).length,
    );
    if (result != null && mounted) setState(() => _selection = result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Campus rooms',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            key: const ValueKey('open-my-room-requests'),
            tooltip: 'My requests',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => MyRoomRequestsScreen(
                  roomProvider: widget.provider,
                  requestProvider: widget.requestProvider,
                ),
              ),
            ),
            icon: const Icon(Icons.event_note_outlined),
          ),
        ],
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
    final visibleRooms = _visibleRooms(catalog, _selection);
    final filterCount = _selection.activeFilterCount;
    final canReset = _selection.isCustomized || _searchController.text != '';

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
        Row(
          children: [
            Expanded(
              child: TextField(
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
            ),
            const SizedBox(width: 10),
            Badge(
              key: const ValueKey('filter-badge'),
              isLabelVisible: filterCount > 0,
              label: Text('$filterCount'),
              child: IconButton.filledTonal(
                key: const ValueKey('open-filters'),
                tooltip: filterCount > 0
                    ? 'Filters ($filterCount active)'
                    : 'Filters',
                style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                onPressed: () => _openFilters(catalog),
                icon: const Icon(Icons.tune_rounded),
              ),
            ),
          ],
        ),
        if (_selection.isCustomized) ...[
          const SizedBox(height: 12),
          _ActiveFilterChips(
            selection: _selection,
            onChanged: (next) => setState(() => _selection = next),
          ),
        ],
        const SizedBox(height: 18),
        // A full-width Wrap keeps the reset button at the right when there is
        // room and moves it below the count on narrow screens or large text.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${visibleRooms.length} ${visibleRooms.length == 1 ? 'room' : 'rooms'}',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (filterCount > 0)
                    Text(
                      '$filterCount ${filterCount == 1 ? 'filter' : 'filters'} active',
                      key: const ValueKey('active-filter-summary'),
                      style: const TextStyle(
                        color: Color(0xFF626274),
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
              TextButton.icon(
                key: const ValueKey('reset-filters'),
                onPressed: canReset ? _clearFilters : null,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Reset filters'),
              ),
            ],
          ),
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
                highlightedAmenities: _selection.requiredAmenities,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CampusRoomDetailsScreen(
                      room: room,
                      availability: status,
                      isMockData: catalog.isMockData,
                      requestProvider: widget.requestProvider,
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Horizontally scrolling summary of the filters in use. Each chip can be
/// dismissed on its own without opening the filter sheet.
class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({required this.selection, required this.onChanged});

  final RoomFilterSelection selection;
  final ValueChanged<RoomFilterSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      if (selection.roomType case final type?)
        _chip(
          const ValueKey('active-room-type'),
          type.label,
          () => onChanged(selection.copyWith(roomType: null)),
        ),
      if (selection.building case final building?)
        _chip(
          const ValueKey('active-building'),
          building,
          () => onChanged(selection.copyWith(building: null)),
        ),
      if (selection.minimumCapacity case final minimum?)
        _chip(
          const ValueKey('active-capacity'),
          roomCapacityLabel(minimum),
          () => onChanged(selection.copyWith(minimumCapacity: null)),
        ),
      if (selection.availability case final status?)
        _chip(
          const ValueKey('active-availability'),
          roomAvailabilityLabel(status),
          () => onChanged(selection.copyWith(availability: null)),
        ),
      for (final facility in selection.requiredAmenities)
        _chip(
          ValueKey('active-facility-$facility'),
          facility,
          () => onChanged(
            selection.copyWith(
              requiredAmenities: {...selection.requiredAmenities}
                ..remove(facility),
            ),
          ),
        ),
      if (selection.capacitySort case final sort?)
        _chip(
          const ValueKey('active-sort'),
          roomSortLabel(sort),
          () => onChanged(selection.copyWith(capacitySort: null)),
        ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in chips) ...[chip, const SizedBox(width: 8)],
        ],
      ),
    );
  }

  Widget _chip(Key key, String label, VoidCallback onRemove) {
    return InputChip(
      key: key,
      label: Text(label),
      onDeleted: onRemove,
      deleteButtonTooltipMessage: 'Remove $label',
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: const Color(0xFFF2F1FF),
      side: BorderSide.none,
    );
  }
}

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
