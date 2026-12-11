import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/campus_room.dart';
import '../models/room_catalog.dart';
import '../models/room_request.dart';
import '../providers/campus_room_provider.dart';
import '../providers/room_request_provider.dart';

/// Shows requests for the requester identity already bound to the provider.
class MyRoomRequestsScreen extends StatefulWidget {
  const MyRoomRequestsScreen({
    super.key,
    required this.roomProvider,
    required this.requestProvider,
  });

  final CampusRoomProvider roomProvider;
  final RoomRequestProvider requestProvider;

  @override
  State<MyRoomRequestsScreen> createState() => _MyRoomRequestsScreenState();
}

class _MyRoomRequestsScreenState extends State<MyRoomRequestsScreen> {
  late Future<RoomCatalog> _catalogFuture;
  late Stream<List<RoomRequest>> _requestsStream;
  final Set<String> _cancellingIds = {};

  @override
  void initState() {
    super.initState();
    _catalogFuture = Future.sync(widget.roomProvider.loadCatalog);
    _requestsStream = widget.requestProvider.watchRequests();
  }

  @override
  void didUpdateWidget(covariant MyRoomRequestsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomProvider != widget.roomProvider) {
      _catalogFuture = Future.sync(widget.roomProvider.loadCatalog);
    }
    if (oldWidget.requestProvider != widget.requestProvider) {
      _requestsStream = widget.requestProvider.watchRequests();
    }
  }

  void _retry() {
    setState(() {
      _catalogFuture = Future.sync(widget.roomProvider.loadCatalog);
      _requestsStream = widget.requestProvider.watchRequests();
    });
  }

  Future<void> _confirmCancellation(RoomRequest request) async {
    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text(
          'The room request will be marked as cancelled. No room availability changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            key: const ValueKey('confirm-cancel-request'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (shouldCancel == true && mounted) await _cancel(request);
  }

  Future<void> _cancel(RoomRequest request) async {
    if (request.isCancelled || !_cancellingIds.add(request.id)) return;
    setState(() {});
    try {
      await widget.requestProvider.cancelRequest(request.id);
      if (mounted) {
        _showMessage('Room request cancelled.');
      }
    } catch (error) {
      if (mounted) _showMessage('Could not cancel the request: $error');
    } finally {
      if (mounted) setState(() => _cancellingIds.remove(request.id));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My room requests')),
      body: FutureBuilder<RoomCatalog>(
        future: _catalogFuture,
        builder: (context, catalogSnapshot) {
          if (catalogSnapshot.connectionState == ConnectionState.waiting) {
            return const _RequestsLoadingState();
          }
          if (catalogSnapshot.hasError || catalogSnapshot.data == null) {
            return _RequestsErrorState(onRetry: _retry);
          }
          return _buildRequestStream(catalogSnapshot.data!);
        },
      ),
    );
  }

  Widget _buildRequestStream(RoomCatalog catalog) {
    return StreamBuilder<List<RoomRequest>>(
      stream: _requestsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _RequestsLoadingState();
        }
        if (snapshot.hasError) return _RequestsErrorState(onRetry: _retry);

        final requests = List<RoomRequest>.of(snapshot.data ?? const [])
          ..sort(_compareRequests);
        if (requests.isEmpty) return const _RequestsEmptyState();

        final roomsById = {for (final room in catalog.rooms) room.id: room};
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const _NonbindingNotice(),
            const SizedBox(height: 16),
            for (final request in requests)
              _RequestCard(
                request: request,
                room: roomsById[request.roomId],
                isCancelling: _cancellingIds.contains(request.id),
                onCancel: () => _confirmCancellation(request),
              ),
          ],
        );
      },
    );
  }

  static int _compareRequests(RoomRequest first, RoomRequest second) {
    final byStart = first.startsAt.compareTo(second.startsAt);
    return byStart != 0 ? byStart : first.id.compareTo(second.id);
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.room,
    required this.isCancelling,
    required this.onCancel,
  });

  final RoomRequest request;
  final CampusRoom? room;
  final bool isCancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final localStart = request.startsAt.toLocal();
    final localEnd = request.endsAt.toLocal();
    final created = request.createdAt.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatMediumDate(localStart);
    final timeRange =
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localStart))} – '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localEnd))}';

    return Card(
      key: ValueKey('room-request-${request.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    room?.name ?? 'Room unavailable',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _StatusChip(request: request),
              ],
            ),
            if (room != null) ...[
              const SizedBox(height: 4),
              Text(
                '${room!.building}${room!.floor == null ? '' : ' · Floor ${room!.floor}'}',
                style: const TextStyle(color: Color(0xFF626274)),
              ),
            ],
            const SizedBox(height: 12),
            _RequestDetailLine(icon: Icons.calendar_month_outlined, text: date),
            const SizedBox(height: 6),
            _RequestDetailLine(icon: Icons.schedule_rounded, text: timeRange),
            const SizedBox(height: 6),
            _RequestDetailLine(
              icon: Icons.add_circle_outline_rounded,
              text:
                  'Requested ${localizations.formatMediumDate(created)} at '
                  '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(created))}',
            ),
            const SizedBox(height: 12),
            Text(request.purpose),
            if (request.isPending) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  key: ValueKey('cancel-request-${request.id}'),
                  onPressed: isCancelling ? null : onCancel,
                  icon: isCancelling
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cancel_outlined),
                  label: Text(isCancelling ? 'Cancelling…' : 'Cancel request'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.request});

  final RoomRequest request;

  @override
  Widget build(BuildContext context) {
    final label = request.isPending ? 'Pending' : 'Cancelled';
    final color = request.isPending ? AppTheme.primary : Colors.grey.shade700;
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
      side: BorderSide.none,
      backgroundColor: request.isPending
          ? const Color(0xFFF2F1FF)
          : const Color(0xFFF0F0F0),
    );
  }
}

class _RequestDetailLine extends StatelessWidget {
  const _RequestDetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: AppTheme.primary),
      const SizedBox(width: 8),
      Expanded(child: Text(text)),
    ],
  );
}

class _NonbindingNotice extends StatelessWidget {
  const _NonbindingNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF2F1FF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text(
      'SAMPLE REQUESTS · Stored in memory only. Pending requests do not reserve rooms or change availability.',
      style: TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}

class _RequestsLoadingState extends StatelessWidget {
  const _RequestsLoadingState();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 12),
        Text('Loading room requests…'),
      ],
    ),
  );
}

class _RequestsEmptyState extends StatelessWidget {
  const _RequestsEmptyState();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_note_outlined, size: 44, color: AppTheme.primary),
          SizedBox(height: 12),
          Text('No room requests yet', style: TextStyle(fontSize: 18)),
          SizedBox(height: 6),
          Text(
            'This demo stores requests in memory only. They are not persistent and do not reserve rooms.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _RequestsErrorState extends StatelessWidget {
  const _RequestsErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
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
          const SizedBox(height: 12),
          const Text('Room requests could not be loaded'),
          const SizedBox(height: 12),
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
