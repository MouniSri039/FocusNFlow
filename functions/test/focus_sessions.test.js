const assert = require("node:assert/strict");
const test = require("node:test");
const { initializeApp, getApps } = require("firebase-admin/app");
const { Timestamp } = require("firebase-admin/firestore");

if (getApps().length === 0) initializeApp({ projectId: "focusnflow-functions-tests" });
const { createFocusSessionHandlers } = require("../focus_sessions");

const GROUP_ID = "groupabcdefghijklmno";
const SESSION_ID = "sessionabcdefghijklm";

function makeHarness({ maxMembers = 4, initialTime = Date.parse("2026-12-12T12:30:00.000Z") } = {}) {
  const db = new FakeFirestore();
  db.seed(`studyGroups/${GROUP_ID}`, {
    creatorId: "creator",
    maxMembers,
    memberCount: 3,
  });
  for (const uid of ["creator", "member-1", "member-2"]) {
    db.seed(`studyGroups/${GROUP_ID}/members/${uid}`, {
      userUid: uid,
      joinedAt: new Date("2026-12-12T12:00:00.000Z"),
    });
  }
  let nowMillis = initialTime;
  const handlers = createFocusSessionHandlers({
    db,
    serverTimestamp: () => Timestamp.fromMillis(initialTime),
    clock: () => Timestamp.fromMillis(nowMillis),
  });
  return { db, ...handlers, setNow: (millis) => { nowMillis = millis; } };
}

function createData(overrides = {}) {
  return {
    groupId: GROUP_ID,
    sessionId: SESSION_ID,
    name: "  Exam preparation  ",
    focusDurationMillis: 25 * 60 * 1000,
    breakDurationMillis: 5 * 60 * 1000,
    repeatCycles: true,
    ...overrides,
  };
}

function callable(uid, data) {
  return { auth: uid == null ? null : { uid }, data };
}

function codeIs(code) {
  return (error) => error && error.code === code;
}

test("create authenticates and adds creator as first participant", async () => {
  const { db, createFocusSession } = makeHarness();
  const result = await createFocusSession(callable("creator", createData()));

  assert.deepEqual(result, { groupId: GROUP_ID, sessionId: SESSION_ID });
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  const participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
  );
  assert.equal(session.creatorUid, "creator");
  assert.equal(session.name, "Exam preparation");
  assert.equal(session.status, "waiting");
  assert.equal(session.phase, "waiting");
  assert.equal(session.participantCount, 1);
  assert.equal(session.participantLimit, 4);
  assert.equal(participant.userUid, "creator");
  assert.equal(participant.leftAt, null);
  assert.equal(participant.presence, "online");
});

test("create is idempotent for the same creator and exact request", async () => {
  const { db, createFocusSession } = makeHarness();
  const request = callable("creator", createData());
  await createFocusSession(request);
  await createFocusSession(request);

  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    1,
  );
  assert.equal(
    db.read(
      `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
    ).userUid,
    "creator",
  );
});

test("create rejects authentication and caller-supplied privileged identity", async () => {
  const { createFocusSession } = makeHarness();
  await assert.rejects(
    createFocusSession(callable(null, createData())),
    codeIs("unauthenticated"),
  );
  await assert.rejects(
    createFocusSession(
      callable("member-1", createData({ creatorUid: "creator" })),
    ),
    codeIs("invalid-argument"),
  );
});

test("create validates identifiers, name, durations, and unexpected fields", async () => {
  const { createFocusSession } = makeHarness();
  for (const invalid of [
    createData({ groupId: "bad/path" }),
    createData({ sessionId: "short" }),
    createData({ name: "   " }),
    createData({ focusDurationMillis: 0 }),
    createData({ focusDurationMillis: 4 * 60 * 60 * 1000 + 1 }),
    createData({ breakDurationMillis: 0 }),
    createData({ breakDurationMillis: 60 * 60 * 1000 + 1 }),
    createData({ repeatCycles: 1 }),
    createData({ requesterUid: "creator" }),
  ]) {
    await assert.rejects(
      createFocusSession(callable("creator", invalid)),
      codeIs("invalid-argument"),
    );
  }
});

test("all operations require an existing group and active group membership", async () => {
  const { db, createFocusSession, joinFocusSession, leaveFocusSession } = makeHarness();
  await assert.rejects(
    createFocusSession(callable("outsider", createData())),
    codeIs("permission-denied"),
  );
  await assert.rejects(
    createFocusSession(
      callable("creator", createData({ groupId: "missing-group-00000" })),
    ),
    codeIs("not-found"),
  );
  await createFocusSession(callable("creator", createData()));
  await assert.rejects(
    joinFocusSession(callable("outsider", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("permission-denied"),
  );
  await assert.rejects(
    leaveFocusSession(callable("outsider", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("permission-denied"),
  );
  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    1,
  );
});

test("join is idempotent and uses the authenticated UID", async () => {
  const { db, createFocusSession, joinFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  const request = callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID });
  await Promise.all([joinFocusSession(request), joinFocusSession(request)]);

  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.participantCount, 2);
  assert.equal(
    db.read(
      `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/member-1`,
    ).userUid,
    "member-1",
  );
  await assert.rejects(
    joinFocusSession(
      callable("member-1", {
        groupId: GROUP_ID,
        sessionId: SESSION_ID,
        userUid: "creator",
      }),
    ),
    codeIs("invalid-argument"),
  );
});

test("concurrent joins cannot exceed the session participant limit", async () => {
  const { db, createFocusSession, joinFocusSession } = makeHarness({ maxMembers: 4 });
  await createFocusSession(callable("creator", createData()));
  db.updateDirect(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`, {
    participantLimit: 2,
  });

  const results = await Promise.allSettled([
    joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    joinFocusSession(callable("member-2", { groupId: GROUP_ID, sessionId: SESSION_ID })),
  ]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
  const rejected = results.find((result) => result.status === "rejected");
  assert.equal(rejected.reason.code, "resource-exhausted");
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.participantCount, 2);
  const participantCount = db.list(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants`,
  ).filter((participant) => participant.leftAt == null).length;
  assert.equal(participantCount, 2);
});

test("join rejects missing and terminal sessions", async () => {
  const { db, createFocusSession, joinFocusSession } = makeHarness();
  await assert.rejects(
    joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("not-found"),
  );
  await createFocusSession(callable("creator", createData()));
  db.updateDirect(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`, {
    status: "completed",
  });
  await assert.rejects(
    joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("failed-precondition"),
  );
});

test("leave marks historical participant offline and decrements count once", async () => {
  const { db, createFocusSession, joinFocusSession, leaveFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  await joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  const result = await leaveFocusSession(
    callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }),
  );
  const participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/member-1`,
  );
  assert.equal(result.participantCount, 1);
  assert.equal(participant.presence, "offline");
  assert.ok(participant.leftAt instanceof Timestamp);
  await assert.rejects(
    leaveFocusSession(
      callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }),
    ),
    codeIs("failed-precondition"),
  );
  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    1,
  );
});

test("a participant can rejoin after leaving without creating a duplicate", async () => {
  const { db, createFocusSession, joinFocusSession, leaveFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  await joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  await leaveFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  await joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));

  const participants = db.list(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants`,
  );
  assert.equal(participants.length, 2);
  assert.equal(participants.find((item) => item.userUid === "member-1").leftAt, null);
  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    2,
  );
});

test("leave rejects missing session membership and missing sessions", async () => {
  const { createFocusSession, leaveFocusSession } = makeHarness();
  await assert.rejects(
    leaveFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("not-found"),
  );
  await createFocusSession(callable("creator", createData()));
  await assert.rejects(
    leaveFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID })),
    codeIs("failed-precondition"),
  );
});

test("the last participant can leave and a current group member can take the seat", async () => {
  const { db, createFocusSession, leaveFocusSession, joinFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  await leaveFocusSession(
    callable("creator", { groupId: GROUP_ID, sessionId: SESSION_ID }),
  );
  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    0,
  );

  await joinFocusSession(
    callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }),
  );
  assert.equal(
    db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`).participantCount,
    1,
  );
});

test("creator controls start, pause, resume, and end with server timestamps", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, startFocusSession, pauseFocusSession,
    resumeFocusSession, endFocusSession } = makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData()));
  await startFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0,
  }));
  let session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.status, "running");
  assert.equal(session.phase, "focus");
  assert.equal(session.phaseStartedAt.toMillis(), initial);
  assert.equal(session.version, 1);

  setNow(initial + 10_000);
  await pauseFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 1,
  }));
  session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.status, "paused");
  assert.equal(session.pausedRemainingDurationMillis, 25 * 60 * 1000 - 10_000);
  assert.equal(session.version, 2);

  setNow(initial + 60_000);
  await resumeFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 2,
  }));
  session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.status, "running");
  assert.equal(session.phaseStartedAt.toMillis(), initial + 60_000);
  assert.equal(session.phaseDurationMillis, 25 * 60 * 1000 - 10_000);
  assert.equal(session.version, 3);

  await endFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 3,
  }));
  session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.status, "cancelled");
  assert.equal(session.phase, "cancelled");
  assert.equal(session.version, 4);
});

test("timer controls enforce authentication, creator authorization, and expected versions", async () => {
  const { createFocusSession, startFocusSession, pauseFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  const start = { groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0 };
  await assert.rejects(startFocusSession(callable(null, start)), codeIs("unauthenticated"));
  await assert.rejects(startFocusSession(callable("member-1", start)), codeIs("permission-denied"));
  await startFocusSession(callable("creator", start));
  await assert.rejects(
    pauseFocusSession(callable("creator", { ...start, expectedVersion: 0 })),
    (error) => error.code === "aborted" && error.details.actualVersion === 1,
  );
  await assert.rejects(
    pauseFocusSession(callable("creator", {
      groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 1, clientTime: 0,
    })),
    codeIs("invalid-argument"),
  );
});

test("synchronization catches up across repeated focus and break cycles without drift", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, startFocusSession, synchronizeFocusSession } =
    makeHarness({ initialTime: initial });
  const focus = 60_000;
  const pause = 60_000;
  await createFocusSession(callable("creator", createData({
    focusDurationMillis: focus, breakDurationMillis: pause, repeatCycles: true,
  })));
  await startFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0,
  }));
  setNow(initial + 5 * focus + 30_000);
  await synchronizeFocusSession(callable("member-1", {
    groupId: GROUP_ID, sessionId: SESSION_ID,
  }));
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.phase, "breakTime");
  assert.equal(session.cycleCount, 3);
  assert.equal(session.phaseStartedAt.toMillis(), initial + 5 * focus);
  assert.equal(session.version, 2);
});

test("exact phase boundaries transition and nonrepeating sessions complete after break", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, startFocusSession, synchronizeFocusSession } =
    makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData({
    focusDurationMillis: 60_000, breakDurationMillis: 60_000, repeatCycles: false,
  })));
  await startFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0,
  }));
  setNow(initial + 60_000);
  await synchronizeFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  let session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.phase, "breakTime");
  assert.equal(session.phaseStartedAt.toMillis(), initial + 60_000);
  setNow(initial + 120_000);
  await synchronizeFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.status, "completed");
  assert.equal(session.phase, "completed");
  assert.equal(session.version, 3);
});

test("a control that discovers a crossed phase persists synchronization and rejects stale control", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, startFocusSession, pauseFocusSession } =
    makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData({
    focusDurationMillis: 60_000,
  })));
  await startFocusSession(callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0,
  }));
  setNow(initial + 60_000);
  await assert.rejects(
    pauseFocusSession(callable("creator", {
      groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 1,
    })),
    (error) => error.code === "aborted" && error.details.actualVersion === 2,
  );
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.phase, "breakTime");
  assert.equal(session.version, 2);
});

test("concurrent controls using the same version apply at most one operation", async () => {
  const { db, createFocusSession, startFocusSession, pauseFocusSession } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  const start = callable("creator", {
    groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 0,
  });
  const results = await Promise.allSettled([startFocusSession(start), startFocusSession(start)]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
  const rejected = results.find((result) => result.status === "rejected");
  assert.equal(rejected.reason.code, "aborted");
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(session.version, 1);
  assert.equal(session.status, "running");
  await assert.rejects(
    pauseFocusSession(callable("member-1", {
      groupId: GROUP_ID, sessionId: SESSION_ID, expectedVersion: 1,
    })),
    codeIs("permission-denied"),
  );
});

test("heartbeat refreshes stale presence but throttles duplicates without changing timer state", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, heartbeatFocusSession } = makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData()));
  const request = callable("creator", { groupId: GROUP_ID, sessionId: SESSION_ID });
  const first = await heartbeatFocusSession(request);
  const duplicate = await heartbeatFocusSession(request);
  let session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  let participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
  );
  assert.equal(first.lastSeenAtMillis, initial);
  assert.equal(duplicate.lastSeenAtMillis, initial);
  assert.equal(session.version, 0);
  assert.equal(session.participantCount, 1);
  assert.equal(participant.presence, "online");

  setNow(initial + 30_000);
  await heartbeatFocusSession(request);
  session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
  );
  assert.equal(participant.lastSeenAt.toMillis(), initial + 30_000);
  assert.equal(session.version, 0);
  assert.equal(session.participantCount, 1);
});

test("heartbeat rejects missing, nonmember, and explicitly departed participants", async () => {
  const { db, createFocusSession, joinFocusSession, leaveFocusSession, heartbeatFocusSession } =
    makeHarness();
  const key = { groupId: GROUP_ID, sessionId: SESSION_ID };
  await createFocusSession(callable("creator", createData()));
  await assert.rejects(heartbeatFocusSession(callable("member-1", key)), codeIs("failed-precondition"));
  await assert.rejects(heartbeatFocusSession(callable("outsider", key)), codeIs("permission-denied"));
  await joinFocusSession(callable("member-1", key));
  await leaveFocusSession(callable("member-1", key));
  await assert.rejects(heartbeatFocusSession(callable("member-1", key)), codeIs("failed-precondition"));
});

test("presence updates mark offline without leaving, changing count, or timer version", async () => {
  const { db, createFocusSession, joinFocusSession, updateFocusSessionPresence } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  await joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  const sessionPath = `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`;
  const participantPath = `${sessionPath}/participants/member-1`;
  const before = db.read(sessionPath);

  const updated = await updateFocusSessionPresence(
    callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID, online: false }),
  );
  const participant = db.read(participantPath);
  const after = db.read(sessionPath);

  assert.equal(updated.presence, "offline");
  assert.equal(participant.presence, "offline");
  assert.equal(participant.leftAt, null);
  assert.equal(after.participantCount, before.participantCount);
  assert.equal(after.version, before.version);
  await assert.rejects(
    updateFocusSessionPresence(
      callable("outsider", { groupId: GROUP_ID, sessionId: SESSION_ID, online: false }),
    ),
    codeIs("permission-denied"),
  );
});

test("presence reconnect is idempotent and requires active participation", async () => {
  const { db, createFocusSession, joinFocusSession, leaveFocusSession, updateFocusSessionPresence } = makeHarness();
  await createFocusSession(callable("creator", createData()));
  await joinFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  const key = { groupId: GROUP_ID, sessionId: SESSION_ID, online: true };
  await updateFocusSessionPresence(callable("member-1", key));
  const sessionPath = `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`;
  const participantPath = `${sessionPath}/participants/member-1`;
  const version = db.read(sessionPath).version;
  const count = db.read(sessionPath).participantCount;
  await updateFocusSessionPresence(callable("member-1", key));
  assert.equal(db.read(sessionPath).version, version);
  assert.equal(db.read(sessionPath).participantCount, count);
  await leaveFocusSession(callable("member-1", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  await assert.rejects(
    updateFocusSessionPresence(callable("member-1", key)),
    codeIs("failed-precondition"),
  );
  assert.equal(db.read(participantPath).leftAt instanceof Timestamp, true);
});

test("expiry marks stale presence offline while retaining membership, count, and timer version", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, expireStaleFocusParticipants } =
    makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData()));
  setNow(initial + 89_999);
  assert.equal((await expireStaleFocusParticipants()).expiredCount, 0);
  setNow(initial + 90_000);
  assert.equal((await expireStaleFocusParticipants()).expiredCount, 1);
  assert.equal((await expireStaleFocusParticipants()).expiredCount, 0);
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  const participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
  );
  assert.equal(participant.presence, "offline");
  assert.equal(participant.leftAt, null);
  assert.equal(participant.lastSeenAt.toMillis(), initial);
  assert.equal(session.participantCount, 1);
  assert.equal(session.version, 0);
});

test("heartbeat reconnect restores expired presence without changing participant count", async () => {
  const initial = Date.parse("2026-12-12T12:30:00.000Z");
  const { db, setNow, createFocusSession, heartbeatFocusSession, expireStaleFocusParticipants } =
    makeHarness({ initialTime: initial });
  await createFocusSession(callable("creator", createData()));
  setNow(initial + 90_000);
  await expireStaleFocusParticipants();
  setNow(initial + 100_000);
  await heartbeatFocusSession(callable("creator", { groupId: GROUP_ID, sessionId: SESSION_ID }));
  const participant = db.read(
    `studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}/participants/creator`,
  );
  const session = db.read(`studyGroups/${GROUP_ID}/focusSessions/${SESSION_ID}`);
  assert.equal(participant.presence, "online");
  assert.equal(participant.lastSeenAt.toMillis(), initial + 100_000);
  assert.equal(participant.leftAt, null);
  assert.equal(session.participantCount, 1);
});

test("group departure prevents later presence heartbeats", async () => {
  const { db, createFocusSession, joinFocusSession, heartbeatFocusSession } = makeHarness();
  const key = { groupId: GROUP_ID, sessionId: SESSION_ID };
  await createFocusSession(callable("creator", createData()));
  await joinFocusSession(callable("member-1", key));
  db.documents.delete(`studyGroups/${GROUP_ID}/members/member-1`);
  await assert.rejects(heartbeatFocusSession(callable("member-1", key)), codeIs("permission-denied"));
});

class FakeFirestore {
  constructor() {
    this.documents = new Map();
    this.transactionTail = Promise.resolve();
  }

  collection(name) {
    return new FakeCollection(this, name);
  }

  collectionGroup(name) {
    return new FakeQuery(this, name);
  }

  seed(path, data) {
    this.documents.set(path, cloneData(data));
  }

  read(path) {
    const value = this.documents.get(path);
    return value == null ? null : cloneData(value);
  }

  list(collectionPath) {
    const prefix = `${collectionPath}/`;
    return [...this.documents.entries()]
      .filter(([path]) => path.startsWith(prefix) && !path.slice(prefix.length).includes("/"))
      .map(([, data]) => cloneData(data));
  }

  updateDirect(path, fields) {
    this.documents.set(path, { ...this.documents.get(path), ...fields });
  }

  runTransaction(callback) {
    const run = this.transactionTail.then(async () => {
      const writes = [];
      const transaction = {
        get: async (reference) => new FakeSnapshot(reference.path, this.documents.get(reference.path)),
        create: (reference, data) => writes.push({ type: "create", reference, data }),
        set: (reference, data) => writes.push({ type: "set", reference, data }),
        update: (reference, data) => writes.push({ type: "update", reference, data }),
      };
      const result = await callback(transaction);
      for (const write of writes) {
        const path = write.reference.path;
        if (write.type === "create" && this.documents.has(path)) {
          throw new Error(`Document already exists: ${path}`);
        }
        if (write.type === "update" && !this.documents.has(path)) {
          throw new Error(`Document does not exist: ${path}`);
        }
        if (write.type === "update") {
          this.documents.set(path, { ...this.documents.get(path), ...cloneData(write.data) });
        } else {
          this.documents.set(path, cloneData(write.data));
        }
      }
      return result;
    });
    this.transactionTail = run.catch(() => {});
    return run;
  }
}

class FakeCollection {
  constructor(db, path) {
    this.db = db;
    this.path = path;
  }

  doc(id) {
    return new FakeDocument(this.db, `${this.path}/${id}`);
  }
}

class FakeDocument extends FakeCollection {
  constructor(db, path) {
    super(db, path);
    this.path = path;
    this.id = path.split("/").at(-1);
  }

  collection(name) {
    return new FakeCollection(this.db, `${this.path}/${name}`);
  }
}

class FakeSnapshot {
  constructor(path, data) {
    this.ref = { path };
    this.exists = data != null;
    this.value = data == null ? null : cloneData(data);
  }

  data() {
    return this.value == null ? undefined : cloneData(this.value);
  }
}

class FakeQuery {
  constructor(db, collectionName, { filters = [], cursor = null, pageSize = Infinity } = {}) {
    this.db = db;
    this.collectionName = collectionName;
    this.filters = filters;
    this.cursor = cursor;
    this.pageSize = pageSize;
  }

  where(field, operator, value) {
    return new FakeQuery(this.db, this.collectionName, {
      filters: [...this.filters, { field, operator, value }],
      cursor: this.cursor,
      pageSize: this.pageSize,
    });
  }

  orderBy(field) {
    return new FakeQuery(this.db, this.collectionName, {
      filters: [...this.filters, { orderBy: field }],
      cursor: this.cursor,
      pageSize: this.pageSize,
    });
  }

  limit(pageSize) {
    return new FakeQuery(this.db, this.collectionName, {
      filters: this.filters,
      cursor: this.cursor,
      pageSize,
    });
  }

  startAfter(snapshot) {
    return new FakeQuery(this.db, this.collectionName, {
      filters: this.filters,
      cursor: snapshot.ref.path,
      pageSize: this.pageSize,
    });
  }

  async get() {
    const orderBy = this.filters.find((filter) => filter.orderBy)?.orderBy;
    let docs = [...this.db.documents.entries()]
      .filter(([path]) => {
        const segments = path.split("/");
        return segments.at(-2) === this.collectionName;
      })
      .map(([path, data]) => ({ path, data: cloneData(data) }))
      .filter(({ data }) => this.filters.every((filter) => {
        if (filter.orderBy != null) return true;
        const value = data[filter.field];
        if (filter.operator === "==") return value === filter.value;
        if (filter.operator === "<=") return value.toMillis() <= filter.value.toMillis();
        throw new Error(`Unsupported fake query operator: ${filter.operator}`);
      }));
    if (orderBy) docs.sort((a, b) => a.data[orderBy].toMillis() - b.data[orderBy].toMillis());
    if (this.cursor) {
      const cursorIndex = docs.findIndex((document) => document.path === this.cursor);
      docs = cursorIndex < 0 ? docs : docs.slice(cursorIndex + 1);
    }
    docs = docs.slice(0, this.pageSize);
    return {
      docs: docs.map(({ path, data }) => ({
        ref: new FakeDocument(this.db, path),
        exists: true,
        data: () => cloneData(data),
      })),
      empty: docs.length === 0,
      size: docs.length,
    };
  }
}

function cloneData(value) {
  if (value instanceof Timestamp) return Timestamp.fromMillis(value.toMillis());
  if (value instanceof Date) return new Date(value.getTime());
  if (Array.isArray(value)) return value.map(cloneData);
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([key, item]) => [key, cloneData(item)]));
  }
  return value;
}
