const assert = require("node:assert/strict");
const test = require("node:test");
const { HttpsError } = require("firebase-functions/v2/https");
const { normalizeDraft, validRequestId } = require("../study_group_contract");

test("normalizes required text and optional meeting values", () => {
  const draft = normalizeDraft({
    name: "  Algorithms Circle  ",
    description: "  Weekly practice  ",
    subject: "  CS 301  ",
    maxMembers: 5,
    meetingLocation: { label: "  Library  ", campusRoomId: " room-4 " },
    meetingSchedule: { startsAtMillis: 1800000000000, endsAtMillis: 1800003600000 }
  });

  assert.deepEqual(draft, {
    name: "Algorithms Circle",
    description: "Weekly practice",
    subject: "CS 301",
    maxMembers: 5,
    meetingLocation: { label: "Library", campusRoomId: "room-4" },
    meetingSchedule: { startsAtMillis: 1800000000000, endsAtMillis: 1800003600000 }
  });
});

test("allows blank description and absent meeting information", () => {
  const draft = normalizeDraft({
    name: "Group",
    description: "  ",
    subject: "CS",
    maxMembers: 1
  });

  assert.equal(draft.description, "");
  assert.equal(draft.meetingLocation, null);
  assert.equal(draft.meetingSchedule, null);
});

test("rejects missing required text and invalid capacities", () => {
  for (const invalid of [
    { name: " ", subject: "CS", maxMembers: 1 },
    { name: "Group", subject: " ", maxMembers: 1 },
    { name: "Group", subject: "CS", maxMembers: 0 },
    { name: "Group", subject: "CS", maxMembers: 1.5 },
    { name: "Group", subject: "CS", description: 42, maxMembers: 1 }
  ]) {
    assert.throws(() => normalizeDraft(invalid), HttpsError);
  }
});

test("rejects partial, noninteger, and reversed meeting schedules", () => {
  const base = { name: "Group", subject: "CS", maxMembers: 2 };
  for (const meetingSchedule of [
    { startsAtMillis: 1800000000000 },
    { startsAtMillis: 1800000000000, endsAtMillis: 1800000000000 },
    { startsAtMillis: 1800003600000, endsAtMillis: 1800000000000 },
    { startsAtMillis: "1800000000000", endsAtMillis: 1800003600000 }
  ]) {
    assert.throws(
      () => normalizeDraft({ ...base, meetingSchedule }),
      HttpsError
    );
  }
});

test("accepts only random-looking Firestore document IDs as request IDs", () => {
  assert.equal(validRequestId("abcdefghijklmnopqrst"), true);
  assert.equal(validRequestId("short-id"), false);
  assert.equal(validRequestId("contains-hyphen-1234"), false);
});
