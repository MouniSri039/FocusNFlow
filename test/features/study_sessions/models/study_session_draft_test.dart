import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session_draft.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);

  test('trims required fields and keeps optional location', () {
    final draft = _draft(
      title: '  Exam review  ',
      description: '  Practice problems  ',
      location: '  Library  ',
    );
    expect(draft.title, 'Exam review');
    expect(draft.description, 'Practice problems');
    expect(draft.location, 'Library');
    expect(draft.startsAt.isUtc, isTrue);
  });

  test('allows absent and blank optional location', () {
    expect(_draft().location, isNull);
    expect(_draft(location: '  ').location, isNull);
  });

  test('normalizes local schedule times to UTC without changing instants', () {
    final localStart = DateTime(2026, 12, 10, 13, 15);
    final localEnd = DateTime(2026, 12, 10, 14, 45);
    final draft = _draft(startsAt: localStart, endsAt: localEnd);

    expect(draft.startsAt.isUtc, isTrue);
    expect(draft.endsAt.isUtc, isTrue);
    expect(draft.startsAt, localStart.toUtc());
    expect(draft.endsAt, localEnd.toUtc());
    expect(draft.startsAt.isAtSameMomentAs(localStart), isTrue);
    expect(draft.endsAt.isAtSameMomentAs(localEnd), isTrue);
  });

  test('rejects missing title or description', () {
    expect(() => _draft(title: ' '), throwsArgumentError);
    expect(() => _draft(description: ' '), throwsArgumentError);
  });

  test(
    'delegates equal and reversed interval validation to schedule model',
    () {
      expect(() => _draft(startsAt: now, endsAt: now), throwsArgumentError);
      expect(
        () => _draft(startsAt: now.add(const Duration(hours: 1)), endsAt: now),
        throwsArgumentError,
      );
    },
  );

  test('rejects an interval that crosses local midnight', () {
    final startsAt = DateTime(2026, 12, 10, 23);
    final endsAt = DateTime(2026, 12, 11, 1);
    expect(
      () => _draft(startsAt: startsAt, endsAt: endsAt),
      throwsArgumentError,
    );
  });

  test(
    'requires a future start when creating, including exact now boundary',
    () {
      expect(
        () => _draft(startsAt: now).validateForCreation(now: now),
        throwsArgumentError,
      );
      expect(
        () =>
            _draft(startsAt: now.subtract(const Duration(minutes: 1)))
                .validateForCreation(now: now),
        throwsArgumentError,
      );
      expect(
        () =>
            _draft(startsAt: now.add(const Duration(seconds: 1)))
                .validateForCreation(now: now),
        returnsNormally,
      );
    },
  );
}

StudySessionDraft _draft({
  String title = 'Review',
  String description = 'Prepare together',
  DateTime? startsAt,
  DateTime? endsAt,
  String? location,
}) {
  final start = startsAt ?? DateTime.utc(2026, 12, 10, 13);
  return StudySessionDraft(
    title: title,
    description: description,
    startsAt: start,
    endsAt: endsAt ?? start.add(const Duration(hours: 1)),
    location: location,
  );
}
