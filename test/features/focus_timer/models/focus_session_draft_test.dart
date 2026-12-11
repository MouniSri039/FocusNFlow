import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';

void main() {
  test('trims required values and accepts custom durations', () {
    final draft = FocusSessionDraft(
      groupId: ' group-a ',
      creatorUid: ' member-a ',
      name: ' Deep work ',
      focusDuration: const Duration(minutes: 37, seconds: 30),
      breakDuration: const Duration(minutes: 8),
      repeatCycles: true,
    );
    expect(draft.groupId, 'group-a');
    expect(draft.creatorUid, 'member-a');
    expect(draft.name, 'Deep work');
    expect(draft.focusDuration, const Duration(minutes: 37, seconds: 30));
  });

  test('accepts inclusive documented duration boundaries', () {
    expect(
      () => _draft(
        focus: FocusSessionDraft.minFocusDuration,
        breakTime: FocusSessionDraft.minBreakDuration,
      ),
      returnsNormally,
    );
    expect(
      () => _draft(
        focus: FocusSessionDraft.maxFocusDuration,
        breakTime: FocusSessionDraft.maxBreakDuration,
      ),
      returnsNormally,
    );
  });

  test('rejects values outside documented duration boundaries', () {
    expect(
      () => _draft(focus: const Duration(seconds: 59)),
      throwsArgumentError,
    );
    expect(
      () => _draft(focus: const Duration(hours: 4, seconds: 1)),
      throwsArgumentError,
    );
    expect(() => _draft(breakTime: Duration.zero), throwsArgumentError);
    expect(
      () => _draft(breakTime: const Duration(hours: 1, seconds: 1)),
      throwsArgumentError,
    );
  });

  test('requires group, creator, and session name', () {
    expect(() => _draft(group: ' '), throwsArgumentError);
    expect(() => _draft(creator: ''), throwsArgumentError);
    expect(() => _draft(name: ' \n'), throwsArgumentError);
  });
}

FocusSessionDraft _draft({
  String group = 'group-1',
  String creator = 'member-1',
  String name = 'Focus block',
  Duration focus = const Duration(minutes: 25),
  Duration breakTime = const Duration(minutes: 5),
}) => FocusSessionDraft(
  groupId: group,
  creatorUid: creator,
  name: name,
  focusDuration: focus,
  breakDuration: breakTime,
  repeatCycles: false,
);
