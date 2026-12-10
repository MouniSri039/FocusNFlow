class AvailabilityWindow {
  final DateTime start;
  final DateTime end;

  AvailabilityWindow(DateTime start, DateTime end)
    : start = start.toUtc(),
      end = end.toUtc() {
    if (!this.end.isAfter(this.start)) {
      throw ArgumentError('End must be after start.');
    }
  }

  int get minutes => end.difference(start).inMinutes;
}

class SharedAvailabilityResult {
  final String status;
  final List<AvailabilityWindow> windows;
  final List<String> missingMembers;

  const SharedAvailabilityResult({
    required this.status,
    required this.windows,
    this.missingMembers = const [],
  });

  bool get feasible => status == 'available';
}

class SharedAvailability {
  static SharedAvailabilityResult find({
    required Map<String, List<AvailabilityWindow>?> members,
    required int durationMinutes,
  }) {
    if (members.isEmpty || durationMinutes <= 0) {
      throw ArgumentError('Members and positive duration are required.');
    }

    final missing = members.entries
        .where((entry) => entry.value == null)
        .map((entry) => entry.key)
        .toList();

    if (missing.isNotEmpty) {
      return SharedAvailabilityResult(
        status: 'missing_availability',
        windows: const [],
        missingMembers: missing,
      );
    }

    var common = _merge(members.values.first!);

    for (final member in members.values.skip(1)) {
      final intersections = <AvailabilityWindow>[];

      for (final a in common) {
        for (final b in _merge(member!)) {
          final start = a.start.isAfter(b.start) ? a.start : b.start;
          final end = a.end.isBefore(b.end) ? a.end : b.end;

          if (end.isAfter(start)) {
            intersections.add(AvailabilityWindow(start, end));
          }
        }
      }

      common = _merge(intersections);
    }

    common = common
        .where((window) => window.minutes >= durationMinutes)
        .toList();

    return SharedAvailabilityResult(
      status: common.isEmpty ? 'no_shared_window' : 'available',
      windows: common,
    );
  }

  static List<AvailabilityWindow> _merge(List<AvailabilityWindow> windows) {
    final sorted = [...windows]..sort((a, b) => a.start.compareTo(b.start));

    final merged = <AvailabilityWindow>[];

    for (final window in sorted) {
      if (merged.isEmpty || window.start.isAfter(merged.last.end)) {
        merged.add(window);
      } else {
        final previous = merged.removeLast();
        merged.add(
          AvailabilityWindow(
            previous.start,
            previous.end.isAfter(window.end) ? previous.end : window.end,
          ),
        );
      }
    }

    return merged;
  }
}
