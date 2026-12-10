import '../models/study_group.dart';

/// Criteria for searching and filtering study groups.
///
/// Blank search text is treated as no search. A blank subject or user ID is
/// invalid when provided. [minimumAvailableSeats] may be zero but not negative.
class StudyGroupFilters {
  StudyGroupFilters({
    String? searchQuery,
    String? subject,
    int? minimumAvailableSeats,
    String? joinedByUserId,
    this.onlyWithAvailableCapacity = false,
  }) : searchQuery = _normalizeSearchQuery(searchQuery),
       subject = _normalizeOptionalText(subject, 'subject'),
       minimumAvailableSeats = _validateMinimumAvailableSeats(
         minimumAvailableSeats,
       ),
       joinedByUserId = _normalizeOptionalText(
         joinedByUserId,
         'joinedByUserId',
       );

  final String? searchQuery;
  final String? subject;
  final int? minimumAvailableSeats;
  final String? joinedByUserId;
  final bool onlyWithAvailableCapacity;

  static String? _normalizeSearchQuery(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed.toLowerCase();
  }

  static String? _normalizeOptionalText(String? value, String name) {
    if (value == null) return null;
    if (value.trim().isEmpty) {
      throw ArgumentError.value(
        value,
        name,
        'Must not be empty when provided.',
      );
    }
    return value.trim();
  }

  static int? _validateMinimumAvailableSeats(int? value) {
    if (value != null && value < 0) {
      throw ArgumentError.value(
        value,
        'minimumAvailableSeats',
        'Must not be negative.',
      );
    }
    return value;
  }
}

/// Filters [groups] without changing the input iterable or its order.
///
/// Search matches a case-insensitive substring in the group name, subject, or
/// description. Subject filtering matches the complete subject, ignoring case.
/// Available seats are calculated from [StudyGroup.maxMembers] minus
/// [StudyGroup.memberCount].
List<StudyGroup> filterStudyGroups(
  Iterable<StudyGroup> groups, {
  required StudyGroupFilters filters,
}) {
  final query = filters.searchQuery;
  final subject = filters.subject?.toLowerCase();
  final minimumAvailableSeats = filters.minimumAvailableSeats;
  final joinedByUserId = filters.joinedByUserId;

  return groups.where((group) {
    if (query != null &&
        !group.name.toLowerCase().contains(query) &&
        !group.subject.toLowerCase().contains(query) &&
        !group.description.toLowerCase().contains(query)) {
      return false;
    }
    if (subject != null && group.subject.toLowerCase() != subject) {
      return false;
    }
    if (minimumAvailableSeats != null &&
        group.maxMembers - group.memberCount < minimumAvailableSeats) {
      return false;
    }
    if (joinedByUserId != null && !group.memberIds.contains(joinedByUserId)) {
      return false;
    }
    if (filters.onlyWithAvailableCapacity &&
        group.memberCount >= group.maxMembers) {
      return false;
    }
    return true;
  }).toList();
}
