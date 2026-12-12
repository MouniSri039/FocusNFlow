const assert = require("node:assert/strict");
const test = require("node:test");
const {
  cleanupFocusSessionParticipations,
  MAX_ACTIVE_SESSIONS_PER_GROUP_LEAVE,
} = require("../focus_session_group_cleanup");

const GROUP_ID = "group-cleanup";
const USER_UID = "member-a";
const LEFT_AT = new Date("2026-12-12T15:00:00.000Z");

test("group leave records departure and decrements every active session", async () => {
  const fixture = makeCleanupFixture([
    activeParticipation("session-one", 2),
    activeParticipation("session-two", 1),
  ]);

  const count = await runCleanup(fixture);

  assert.equal(count, 2);
  for (const sessionId of ["session-one", "session-two"]) {
    const session = fixture.data.get(sessionPath(sessionId));
    const participant = fixture.data.get(participantPath(sessionId));
    assert.equal(session.participantCount, sessionId === "session-one" ? 1 : 0);
    assert.equal(participant.leftAt, LEFT_AT);
    assert.equal(participant.lastSeenAt, LEFT_AT);
    assert.equal(participant.presence, "offline");
    assert.equal(participant.userUid, USER_UID);
  }
});

test("repeated cleanup does not decrement counts twice", async () => {
  const fixture = makeCleanupFixture([activeParticipation("session-one", 2)]);
  await runCleanup(fixture);
  const writeCount = fixture.writes.length;

  const repeatedCount = await runCleanup(fixture);

  assert.equal(repeatedCount, 0);
  assert.equal(fixture.writes.length, writeCount);
  assert.equal(fixture.data.get(sessionPath("session-one")).participantCount, 1);
});

test("a group with no active session participation needs no cleanup writes", async () => {
  const fixture = makeCleanupFixture([
    activeParticipation("already-left", 1, { leftAt: LEFT_AT }),
  ]);

  assert.equal(await runCleanup(fixture), 0);
  assert.deepEqual(fixture.writes, []);
});

test("cleanup aborts atomically when Firestore write limit would be exceeded", async () => {
  const participations = Array.from(
    { length: MAX_ACTIVE_SESSIONS_PER_GROUP_LEAVE + 1 },
    (_, index) => activeParticipation(`session-${index}`, 1),
  );
  const fixture = makeCleanupFixture(participations);

  await assert.rejects(
    runCleanup(fixture),
    (error) => error.code === "resource-exhausted",
  );
  assert.deepEqual(fixture.writes, []);
  assert.equal(
    fixture.data.get(sessionPath("session-0")).participantCount,
    1,
  );
});

test("inconsistent active session data aborts without partial cleanup", async () => {
  const fixture = makeCleanupFixture([
    activeParticipation("valid-session", 2),
    activeParticipation("invalid-session", 0),
  ]);

  await assert.rejects(
    runCleanup(fixture),
    (error) => error.code === "failed-precondition",
  );
  assert.deepEqual(fixture.writes, []);
  assert.equal(fixture.data.get(sessionPath("valid-session")).participantCount, 2);
  assert.equal(
    fixture.data.get(participantPath("valid-session")).leftAt,
    null,
  );
});

async function runCleanup(fixture) {
  return cleanupFocusSessionParticipations({
    transaction: fixture.transaction,
    db: fixture.db,
    groupId: GROUP_ID,
    userUid: USER_UID,
    serverTimestamp: () => LEFT_AT,
  });
}

function makeCleanupFixture(participations) {
  const data = new Map();
  const writes = [];
  const docs = [];
  for (const participation of participations) {
    const { sessionId, participant, session } = participation;
    data.set(sessionPath(sessionId), session);
    data.set(participantPath(sessionId), participant);
    docs.push(new QueryDocument(participantPath(sessionId), participant));
  }

  const db = {
    collectionGroup: (name) => new FakeQuery(name),
  };
  const transaction = {
    get: async (target) => {
      if (target instanceof FakeQuery) {
        const filtered = docs.filter((document) => target.matches(document.data()));
        return { docs: filtered };
      }
      const document = data.get(target.path);
      return {
        exists: document != null,
        data: () => document == null ? undefined : { ...document },
      };
    },
    update: (reference, fields) => {
      writes.push({ path: reference.path, fields });
      data.set(reference.path, { ...data.get(reference.path), ...fields });
      const queryDocument = docs.find((document) => document.ref.path === reference.path);
      if (queryDocument) queryDocument.value = { ...queryDocument.value, ...fields };
    },
  };
  return { db, transaction, data, writes };
}

class FakeQuery {
  constructor(collectionGroup, filters = []) {
    this.collectionGroup = collectionGroup;
    this.filters = filters;
  }

  where(field, operator, value) {
    assert.equal(operator, "==");
    return new FakeQuery(this.collectionGroup, [...this.filters, [field, value]]);
  }

  matches(data) {
    return this.filters.every(([field, value]) => data[field] === value);
  }
}

class QueryDocument {
  constructor(path, data) {
    this.ref = makeParticipantRef(path);
    this.value = { ...data };
  }

  data() {
    return { ...this.value };
  }
}

function makeParticipantRef(path) {
  const parts = path.split("/");
  const sessionPathValue = parts.slice(0, 4).join("/");
  const sessionRef = {
    path: sessionPathValue,
    id: parts[3],
  };
  const participantCollection = { parent: sessionRef };
  return { path, parent: participantCollection };
}

function activeParticipation(sessionId, participantCount, { leftAt = null } = {}) {
  return {
    sessionId,
    participant: {
      groupId: GROUP_ID,
      userUid: USER_UID,
      joinedAt: new Date("2026-12-12T14:00:00.000Z"),
      leftAt,
      lastSeenAt: leftAt ?? new Date("2026-12-12T14:30:00.000Z"),
      presence: leftAt == null ? "online" : "offline",
    },
    session: {
      groupId: GROUP_ID,
      sessionId,
      participantCount,
    },
  };
}

const sessionPath = (sessionId) =>
  `studyGroups/${GROUP_ID}/focusSessions/${sessionId}`;
const participantPath = (sessionId) =>
  `${sessionPath(sessionId)}/participants/${USER_UID}`;
