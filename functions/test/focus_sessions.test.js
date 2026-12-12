const assert = require("node:assert/strict");
const test = require("node:test");
const { initializeApp, getApps } = require("firebase-admin/app");

if (getApps().length === 0) initializeApp({ projectId: "focusnflow-functions-tests" });
const { createFocusSessionHandlers } = require("../focus_sessions");

const GROUP_ID = "groupabcdefghijklmno";
const SESSION_ID = "sessionabcdefghijklm";

function makeHarness({ maxMembers = 4 } = {}) {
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
  const handlers = createFocusSessionHandlers({
    db,
    serverTimestamp: () => new Date("2026-12-12T12:30:00.000Z"),
  });
  return { db, ...handlers };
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
  assert.ok(participant.leftAt instanceof Date);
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

class FakeFirestore {
  constructor() {
    this.documents = new Map();
    this.transactionTail = Promise.resolve();
  }

  collection(name) {
    return new FakeCollection(this, name);
  }

  seed(path, data) {
    this.documents.set(path, structuredClone(data));
  }

  read(path) {
    const value = this.documents.get(path);
    return value == null ? null : structuredClone(value);
  }

  list(collectionPath) {
    const prefix = `${collectionPath}/`;
    return [...this.documents.entries()]
      .filter(([path]) => path.startsWith(prefix) && !path.slice(prefix.length).includes("/"))
      .map(([, data]) => structuredClone(data));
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
          this.documents.set(path, { ...this.documents.get(path), ...structuredClone(write.data) });
        } else {
          this.documents.set(path, structuredClone(write.data));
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
    this.value = data == null ? null : structuredClone(data);
  }

  data() {
    return this.value == null ? undefined : structuredClone(this.value);
  }
}
