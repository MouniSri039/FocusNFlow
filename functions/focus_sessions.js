const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { validRequestId } = require("./study_group_contract");

const GROUPS = "studyGroups";
const SESSION_ID_PATTERN = /^[A-Za-z0-9]{20}$/;
const MIN_FOCUS_MILLIS = 60_000;
const MAX_FOCUS_MILLIS = 4 * 60 * 60 * 1000;
const MIN_BREAK_MILLIS = 60_000;
const MAX_BREAK_MILLIS = 60 * 60 * 1000;
const PRESENCE_HEARTBEAT_MILLIS = 30_000;
const PRESENCE_EXPIRY_MILLIS = 90_000;
const PRESENCE_EXPIRY_PAGE_SIZE = 200;

function authenticatedUid(request) {
  const uid = request?.auth?.uid;
  if (typeof uid !== "string" || uid.trim().length === 0) {
    throw new HttpsError("unauthenticated", "Sign in to manage focus sessions.");
  }
  return uid;
}

function requiredId(value, field) {
  if (
    typeof value !== "string" ||
    value.trim().length === 0 ||
    value.trim().includes("/")
  ) {
    throw new HttpsError("invalid-argument", `${field} must be a valid ID.`);
  }
  return value.trim();
}

function requiredRequestId(value, field) {
  if (!validRequestId(value)) {
    throw new HttpsError(
      "invalid-argument",
      `${field} must be a 20-character alphanumeric ID.`,
    );
  }
  return value;
}

function exactObject(data, fields, label) {
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    throw new HttpsError("invalid-argument", `${label} data is required.`);
  }
  const unknown = Object.keys(data).filter((key) => !fields.includes(key));
  if (unknown.length > 0) {
    throw new HttpsError(
      "invalid-argument",
      `${label} contains unsupported fields: ${unknown.join(", ")}.`,
    );
  }
}

function requiredDuration(value, field, minimum, maximum) {
  if (!Number.isSafeInteger(value) || value < minimum || value > maximum) {
    throw new HttpsError(
      "invalid-argument",
      `${field} must be an integer from ${minimum} to ${maximum} milliseconds.`,
    );
  }
  return value;
}

function normalizeCreateData(data) {
  exactObject(
    data,
    [
      "groupId",
      "sessionId",
      "name",
      "focusDurationMillis",
      "breakDurationMillis",
      "repeatCycles",
    ],
    "Focus session",
  );
  const groupId = requiredId(data.groupId, "groupId");
  const sessionId = requiredRequestId(data.sessionId, "sessionId");
  if (typeof data.name !== "string" || data.name.trim().length === 0) {
    throw new HttpsError("invalid-argument", "name must be nonblank text.");
  }
  const name = data.name.trim();
  if (name.length > 100) {
    throw new HttpsError("invalid-argument", "name cannot exceed 100 characters.");
  }
  if (typeof data.repeatCycles !== "boolean") {
    throw new HttpsError("invalid-argument", "repeatCycles must be a boolean.");
  }
  return {
    groupId,
    sessionId,
    name,
    focusDurationMillis: requiredDuration(
      data.focusDurationMillis,
      "focusDurationMillis",
      MIN_FOCUS_MILLIS,
      MAX_FOCUS_MILLIS,
    ),
    breakDurationMillis: requiredDuration(
      data.breakDurationMillis,
      "breakDurationMillis",
      MIN_BREAK_MILLIS,
      MAX_BREAK_MILLIS,
    ),
    repeatCycles: data.repeatCycles,
  };
}

function normalizeSessionKeyData(data, operation) {
  exactObject(data, ["groupId", "sessionId"], `Focus session ${operation}`);
  return {
    groupId: requiredId(data.groupId, "groupId"),
    sessionId: requiredRequestId(data.sessionId, "sessionId"),
  };
}

function groupReferences(db, groupId, uid) {
  const groupRef = db.collection(GROUPS).doc(groupId);
  return {
    groupRef,
    groupMemberRef: groupRef.collection("members").doc(uid),
  };
}

function requireGroupAndMember(groupSnapshot, memberSnapshot, groupId) {
  if (!groupSnapshot.exists) {
    throw new HttpsError("not-found", "Study group not found.");
  }
  if (!memberSnapshot.exists) {
    throw new HttpsError(
      "permission-denied",
      "An active Study Group membership is required.",
    );
  }
  const group = groupSnapshot.data();
  if (
    !Number.isSafeInteger(group.maxMembers) ||
    group.maxMembers < 1
  ) {
    throw new HttpsError("failed-precondition", "Study Group capacity is invalid.");
  }
  return group;
}

function bumpGroupMembershipRevision(transaction, memberRef, memberSnapshot) {
  const member = memberSnapshot.data();
  const revision = member.focusSessionRevision ?? 0;
  if (!Number.isSafeInteger(revision) || revision < 0) {
    throw new HttpsError(
      "failed-precondition",
      "Study Group membership data is inconsistent.",
    );
  }
  transaction.update(memberRef, { focusSessionRevision: revision + 1 });
}

function sameCreateRequest(existing, draft, uid) {
  return existing.creatorUid === uid &&
    existing.groupId === draft.groupId &&
    existing.sessionId === draft.sessionId &&
    existing.name === draft.name &&
    existing.focusDurationMillis === draft.focusDurationMillis &&
    existing.breakDurationMillis === draft.breakDurationMillis &&
    existing.repeatCycles === draft.repeatCycles;
}

function createFocusSessionHandlers({
  db,
  serverTimestamp = () => FieldValue.serverTimestamp(),
  clock = () => Timestamp.now(),
}) {
  async function createFocusSession(request) {
    const uid = authenticatedUid(request);
    const draft = normalizeCreateData(request.data);
    const { groupRef, groupMemberRef } = groupReferences(db, draft.groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(draft.sessionId);
    const participantRef = sessionRef.collection("participants").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      const participantSnapshot = await transaction.get(participantRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, draft.groupId);

      if (sessionSnapshot.exists) {
        const existing = sessionSnapshot.data();
        if (
          sameCreateRequest(existing, draft, uid) &&
          participantSnapshot.exists &&
          participantSnapshot.data().leftAt == null
        ) {
          return { groupId: draft.groupId, sessionId: draft.sessionId };
        }
        throw new HttpsError(
          "already-exists",
          "That focus session ID is already in use.",
        );
      }
      if (participantSnapshot.exists) {
        throw new HttpsError(
          "already-exists",
          "A participant record already exists for this session ID.",
        );
      }

      const now = serverTimestamp();
      bumpGroupMembershipRevision(transaction, groupMemberRef, memberSnapshot);
      transaction.create(sessionRef, {
        groupId: draft.groupId,
        sessionId: draft.sessionId,
        creatorUid: uid,
        name: draft.name,
        status: "waiting",
        phase: "waiting",
        focusDurationMillis: draft.focusDurationMillis,
        breakDurationMillis: draft.breakDurationMillis,
        repeatCycles: draft.repeatCycles,
        phaseStartedAt: null,
        phaseDurationMillis: null,
        pausedRemainingDurationMillis: null,
        cycleCount: 0,
        version: 0,
        participantCount: 1,
        participantLimit: groupSnapshot.data().maxMembers,
        createdAt: now,
        updatedAt: now,
      });
      transaction.create(participantRef, {
        userUid: uid,
        groupId: draft.groupId,
        joinedAt: now,
        leftAt: null,
        presence: "online",
        lastSeenAt: now,
      });
      return { groupId: draft.groupId, sessionId: draft.sessionId };
    });
  }

  async function joinFocusSession(request) {
    const uid = authenticatedUid(request);
    const { groupId, sessionId } = normalizeSessionKeyData(request.data, "join");
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    const participantRef = sessionRef.collection("participants").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      const participantSnapshot = await transaction.get(participantRef);
      const group = requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      const session = sessionSnapshot.data();
      if (session.groupId !== groupId || session.sessionId !== sessionId) {
        throw new HttpsError("data-loss", "Focus session path is inconsistent.");
      }
      if (!["waiting", "running", "paused"].includes(session.status)) {
        throw new HttpsError(
          "failed-precondition",
          "This focus session is no longer joinable.",
          { reason: "session-not-joinable" },
        );
      }
      if (
        !Number.isSafeInteger(session.participantCount) ||
        session.participantCount < 0 ||
        !Number.isSafeInteger(session.participantLimit) ||
        session.participantLimit < 1 ||
        session.participantCount > session.participantLimit
      ) {
        throw new HttpsError("failed-precondition", "Focus session membership count is invalid.");
      }

      if (participantSnapshot.exists && participantSnapshot.data().leftAt == null) {
        return { groupId, sessionId, participantCount: session.participantCount };
      }
      const limit = Math.min(
        group.maxMembers,
        session.participantLimit,
      );
      if (session.participantCount >= limit) {
        throw new HttpsError(
          "resource-exhausted",
          "This focus session has reached its participant limit.",
          { reason: "session-full" },
        );
      }

      const now = serverTimestamp();
      const participantData = {
        userUid: uid,
        groupId,
        joinedAt: now,
        leftAt: null,
        presence: "online",
        lastSeenAt: now,
      };
      if (participantSnapshot.exists) {
        transaction.set(participantRef, participantData);
      } else {
        transaction.create(participantRef, participantData);
      }
      bumpGroupMembershipRevision(transaction, groupMemberRef, memberSnapshot);
      transaction.update(sessionRef, {
        participantCount: session.participantCount + 1,
      });
      return { groupId, sessionId, participantCount: session.participantCount + 1 };
    });
  }

  async function leaveFocusSession(request) {
    const uid = authenticatedUid(request);
    const { groupId, sessionId } = normalizeSessionKeyData(request.data, "leave");
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    const participantRef = sessionRef.collection("participants").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      const participantSnapshot = await transaction.get(participantRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      if (!participantSnapshot.exists || participantSnapshot.data().leftAt != null) {
        throw new HttpsError(
          "failed-precondition",
          "You are not an active participant in this focus session.",
          { reason: "not-a-session-participant" },
        );
      }
      const session = sessionSnapshot.data();
      if (
        session.groupId !== groupId ||
        session.sessionId !== sessionId ||
        !Number.isSafeInteger(session.participantCount) ||
        session.participantCount < 1
      ) {
        throw new HttpsError("failed-precondition", "Focus session membership count is invalid.");
      }

      const now = serverTimestamp();
      bumpGroupMembershipRevision(transaction, groupMemberRef, memberSnapshot);
      transaction.update(participantRef, {
        leftAt: now,
        presence: "offline",
        lastSeenAt: now,
      });
      transaction.update(sessionRef, {
        participantCount: session.participantCount - 1,
      });
      return { groupId, sessionId, participantCount: session.participantCount - 1 };
    });
  }

  async function heartbeatFocusSession(request) {
    const uid = authenticatedUid(request);
    const { groupId, sessionId } = normalizeSessionKeyData(request.data, "heartbeat");
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    const participantRef = sessionRef.collection("participants").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      const participantSnapshot = await transaction.get(participantRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      const session = sessionSnapshot.data();
      if (session.groupId !== groupId || session.sessionId !== sessionId) {
        throw new HttpsError("data-loss", "Focus session path is inconsistent.");
      }
      if (!participantSnapshot.exists || participantSnapshot.data().leftAt != null) {
        throw new HttpsError(
          "failed-precondition",
          "An active session participation is required to send a heartbeat.",
          { reason: "not-a-session-participant" },
        );
      }
      const participant = participantSnapshot.data();
      if (!(participant.lastSeenAt instanceof Timestamp)) {
        throw new HttpsError("failed-precondition", "Participant presence data is invalid.");
      }
      const now = clock();
      const shouldWrite = participant.presence !== "online" ||
        now.toMillis() - participant.lastSeenAt.toMillis() >= PRESENCE_HEARTBEAT_MILLIS;
      if (shouldWrite) {
        transaction.update(participantRef, { presence: "online", lastSeenAt: now });
      }
      return {
        groupId,
        sessionId,
        presence: "online",
        lastSeenAtMillis: shouldWrite
          ? now.toMillis()
          : participant.lastSeenAt.toMillis(),
      };
    });
  }

  async function updateFocusSessionPresence(request) {
    const uid = authenticatedUid(request);
    exactObject(request.data, ["groupId", "sessionId", "online"], "Focus session presence");
    if (typeof request.data.online !== "boolean") {
      throw new HttpsError("invalid-argument", "online must be a boolean.");
    }
    const { groupId, sessionId } = normalizeSessionKeyData(
      { groupId: request.data.groupId, sessionId: request.data.sessionId },
      "presence update",
    );
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    const participantRef = sessionRef.collection("participants").doc(uid);
    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      const participantSnapshot = await transaction.get(participantRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      const session = sessionSnapshot.data();
      if (session.groupId !== groupId || session.sessionId !== sessionId) {
        throw new HttpsError("data-loss", "Focus session path is inconsistent.");
      }
      if (!participantSnapshot.exists || participantSnapshot.data().leftAt != null) {
        throw new HttpsError(
          "failed-precondition",
          "An active session participation is required to update presence.",
          { reason: "not-a-session-participant" },
        );
      }
      const participant = participantSnapshot.data();
      const now = clock();
      const presence = request.data.online ? "online" : "offline";
      const shouldWrite = participant.presence !== presence ||
        (request.data.online && participant.lastSeenAt instanceof Timestamp &&
          now.toMillis() - participant.lastSeenAt.toMillis() >= PRESENCE_HEARTBEAT_MILLIS);
      if (shouldWrite) {
        const update = { presence };
        if (request.data.online) update.lastSeenAt = now;
        transaction.update(participantRef, update);
      }
      return { groupId, sessionId, presence, changed: shouldWrite };
    });
  }

  async function expireStaleFocusParticipants() {
    const cutoff = Timestamp.fromMillis(clock().toMillis() - PRESENCE_EXPIRY_MILLIS);
    let query = db.collectionGroup("participants")
      .where("leftAt", "==", null)
      .where("presence", "==", "online")
      .where("lastSeenAt", "<=", cutoff)
      .orderBy("lastSeenAt")
      .limit(PRESENCE_EXPIRY_PAGE_SIZE);
    let expiredCount = 0;

    while (true) {
      const page = await query.get();
      if (page.empty) break;
      for (const participantDocument of page.docs) {
        const didExpire = await db.runTransaction(async (transaction) => {
          const currentSnapshot = await transaction.get(participantDocument.ref);
          if (!currentSnapshot.exists) return false;
          const current = currentSnapshot.data();
          if (
            current.leftAt != null ||
            current.presence !== "online" ||
            !(current.lastSeenAt instanceof Timestamp) ||
            current.lastSeenAt.toMillis() > cutoff.toMillis()
          ) {
            return false;
          }
          transaction.update(participantDocument.ref, { presence: "offline" });
          return true;
        });
        if (didExpire) expiredCount++;
      }
      if (page.size < PRESENCE_EXPIRY_PAGE_SIZE) break;
      query = query.startAfter(page.docs[page.docs.length - 1]);
    }
    return { expiredCount, cutoff };
  }

  async function controlFocusSession(request, action) {
    const uid = authenticatedUid(request);
    exactObject(
      request.data,
      ["groupId", "sessionId", "expectedVersion"],
      `Focus session ${action}`,
    );
    const { groupId, sessionId } = normalizeSessionKeyData(
      { groupId: request.data.groupId, sessionId: request.data.sessionId },
      action,
    );
    const expectedVersion = request.data.expectedVersion;
    if (!Number.isSafeInteger(expectedVersion) || expectedVersion < 0) {
      throw new HttpsError("invalid-argument", "expectedVersion must be a nonnegative integer.");
    }
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    const outcome = await db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      const session = sessionSnapshot.data();
      if (session.groupId !== groupId || session.sessionId !== sessionId) {
        throw new HttpsError("data-loss", "Focus session path is inconsistent.");
      }
      if (session.creatorUid !== uid) {
        throw new HttpsError(
          "permission-denied",
          "Only the focus session creator may control its timer.",
          { reason: "creator-only" },
        );
      }
      if (!Number.isSafeInteger(session.version) || session.version < 0) {
        throw new HttpsError("failed-precondition", "Focus session version is invalid.");
      }
      validateTimerDocument(session);

      const now = clock();
      const nowMillis = now.toMillis();
      const synchronized = advanceSession(session, now, nowMillis);
      if (synchronized != null) {
        transaction.update(sessionRef, synchronized);
        return { stale: true, actualVersion: synchronized.version };
      }
      if (session.version !== expectedVersion) {
        return { stale: true, actualVersion: session.version };
      }

      const update = controlFields(session, action, now, nowMillis);
      transaction.update(sessionRef, update);
      return { stale: false, result: { groupId, sessionId, version: update.version } };
    });
    if (outcome.stale) {
      throw new HttpsError(
        "aborted",
        "Focus session changed. Refresh its current state before retrying.",
        { reason: "stale-version", expectedVersion, actualVersion: outcome.actualVersion },
      );
    }
    return outcome.result;
  }

  async function startFocusSession(request) {
    return controlFocusSession(request, "start");
  }

  async function pauseFocusSession(request) {
    return controlFocusSession(request, "pause");
  }

  async function resumeFocusSession(request) {
    return controlFocusSession(request, "resume");
  }

  async function endFocusSession(request) {
    return controlFocusSession(request, "end");
  }

  async function synchronizeFocusSession(request) {
    const uid = authenticatedUid(request);
    const { groupId, sessionId } = normalizeSessionKeyData(request.data, "synchronize");
    const { groupRef, groupMemberRef } = groupReferences(db, groupId, uid);
    const sessionRef = groupRef.collection("focusSessions").doc(sessionId);
    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      const memberSnapshot = await transaction.get(groupMemberRef);
      const sessionSnapshot = await transaction.get(sessionRef);
      requireGroupAndMember(groupSnapshot, memberSnapshot, groupId);
      if (!sessionSnapshot.exists) {
        throw new HttpsError("not-found", "Focus session not found.");
      }
      const session = sessionSnapshot.data();
      if (session.groupId !== groupId || session.sessionId !== sessionId) {
        throw new HttpsError("data-loss", "Focus session path is inconsistent.");
      }
      validateTimerDocument(session);
      const now = clock();
      const update = advanceSession(session, now, now.toMillis());
      if (update != null) transaction.update(sessionRef, update);
      return { groupId, sessionId, version: update?.version ?? session.version };
    });
  }

  return {
    createFocusSession,
    joinFocusSession,
    leaveFocusSession,
    heartbeatFocusSession,
    updateFocusSessionPresence,
    expireStaleFocusParticipants,
    startFocusSession,
    pauseFocusSession,
    resumeFocusSession,
    endFocusSession,
    synchronizeFocusSession,
  };
}

function advanceSession(session, now, nowMillis) {
  if (session.status !== "running") return null;
  if (
    !Number.isSafeInteger(session.phaseDurationMillis) ||
    session.phaseDurationMillis <= 0 ||
    !(session.phaseStartedAt instanceof Timestamp)
  ) {
    throw new HttpsError("failed-precondition", "Focus timer anchors are invalid.");
  }
  let phase = session.phase;
  let phaseStartedAtMillis = session.phaseStartedAt.toMillis();
  let phaseDurationMillis = session.phaseDurationMillis;
  let cycleCount = session.cycleCount;
  let elapsed = Math.max(0, nowMillis - phaseStartedAtMillis);

  while (elapsed >= phaseDurationMillis) {
    elapsed -= phaseDurationMillis;
    phaseStartedAtMillis += phaseDurationMillis;
    if (phase === "focus") {
      phase = "breakTime";
      phaseDurationMillis = session.breakDurationMillis;
      continue;
    }
    if (phase === "breakTime") {
      if (!session.repeatCycles) {
        return {
          status: "completed",
          phase: "completed",
          phaseStartedAt: null,
          phaseDurationMillis: null,
          pausedRemainingDurationMillis: null,
          cycleCount,
          updatedAt: now,
          version: session.version + 1,
        };
      }
      phase = "focus";
      phaseDurationMillis = session.focusDurationMillis;
      cycleCount++;
      const cycleDurationMillis =
        session.focusDurationMillis + session.breakDurationMillis;
      if (elapsed >= cycleDurationMillis) {
        const skippedCycles = Math.floor(elapsed / cycleDurationMillis);
        const skippedDurationMillis = skippedCycles * cycleDurationMillis;
        elapsed -= skippedDurationMillis;
        phaseStartedAtMillis += skippedDurationMillis;
        cycleCount += skippedCycles;
      }
      continue;
    }
    throw new HttpsError("failed-precondition", "Focus timer phase is invalid.");
  }

  const unchanged =
    phase === session.phase &&
    phaseStartedAtMillis === session.phaseStartedAt.toMillis() &&
    cycleCount === session.cycleCount;
  if (unchanged) return null;
  return {
    phase,
    phaseStartedAt: Timestamp.fromMillis(phaseStartedAtMillis),
    phaseDurationMillis,
    pausedRemainingDurationMillis: null,
    cycleCount,
    updatedAt: now,
    version: session.version + 1,
  };
}

function validateTimerDocument(session) {
  if (
    !Number.isSafeInteger(session.focusDurationMillis) ||
    session.focusDurationMillis < MIN_FOCUS_MILLIS ||
    session.focusDurationMillis > MAX_FOCUS_MILLIS ||
    !Number.isSafeInteger(session.breakDurationMillis) ||
    session.breakDurationMillis < MIN_BREAK_MILLIS ||
    session.breakDurationMillis > MAX_BREAK_MILLIS ||
    typeof session.repeatCycles !== "boolean" ||
    !Number.isSafeInteger(session.cycleCount) ||
    session.cycleCount < 0 ||
    !["waiting", "running", "paused", "completed", "cancelled"].includes(session.status) ||
    !["waiting", "focus", "breakTime", "completed", "cancelled"].includes(session.phase)
  ) {
    throw new HttpsError("failed-precondition", "Focus timer state is invalid.");
  }
  if (session.status === "running" &&
      (!(session.phaseStartedAt instanceof Timestamp) ||
       !Number.isSafeInteger(session.phaseDurationMillis) ||
       session.phaseDurationMillis <= 0 ||
       !["focus", "breakTime"].includes(session.phase))) {
    throw new HttpsError("failed-precondition", "Focus timer anchors are invalid.");
  }
  if (session.status === "paused" &&
      (!Number.isSafeInteger(session.pausedRemainingDurationMillis) ||
       session.pausedRemainingDurationMillis <= 0 ||
       !["focus", "breakTime"].includes(session.phase))) {
    throw new HttpsError("failed-precondition", "Paused timer state is invalid.");
  }
}

function controlFields(session, action, now, nowMillis) {
  const base = { updatedAt: now, version: session.version + 1 };
  switch (action) {
    case "start":
      if (session.status !== "waiting" || session.phase !== "waiting") break;
      return {
        ...base,
        status: "running",
        phase: "focus",
        phaseStartedAt: now,
        phaseDurationMillis: session.focusDurationMillis,
        pausedRemainingDurationMillis: null,
        cycleCount: 1,
      };
    case "pause":
      if (session.status !== "running" || !["focus", "breakTime"].includes(session.phase)) break;
      if (
        !(session.phaseStartedAt instanceof Timestamp) ||
        !Number.isSafeInteger(session.phaseDurationMillis)
      ) {
        throw new HttpsError("failed-precondition", "Focus timer anchors are invalid.");
      }
      return {
        ...base,
        status: "paused",
        pausedRemainingDurationMillis: Math.max(
          0,
          session.phaseStartedAt.toMillis() + session.phaseDurationMillis - nowMillis,
        ),
      };
    case "resume":
      if (session.status !== "paused" || !["focus", "breakTime"].includes(session.phase)) break;
      if (
        !Number.isSafeInteger(session.pausedRemainingDurationMillis) ||
        session.pausedRemainingDurationMillis <= 0
      ) {
        throw new HttpsError("failed-precondition", "Paused timer duration is invalid.");
      }
      return {
        ...base,
        status: "running",
        phaseStartedAt: now,
        phaseDurationMillis: session.pausedRemainingDurationMillis,
        pausedRemainingDurationMillis: null,
      };
    case "end":
      if (!["waiting", "running", "paused"].includes(session.status)) break;
      return {
        ...base,
        status: "cancelled",
        phase: "cancelled",
        phaseStartedAt: null,
        phaseDurationMillis: null,
        pausedRemainingDurationMillis: null,
      };
    default:
      throw new HttpsError("invalid-argument", "Unsupported timer operation.");
  }
  throw new HttpsError(
    "failed-precondition",
    `Cannot ${action} a focus session in its current state.`,
    { reason: "invalid-transition" },
  );
}

const handlers = createFocusSessionHandlers({ db: getFirestore() });
exports.createFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.createFocusSession,
);
exports.joinFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.joinFocusSession,
);
exports.leaveFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.leaveFocusSession,
);
exports.heartbeatFocusSession = onCall(
  { region: "us-central1", maxInstances: 10 },
  handlers.heartbeatFocusSession,
);
exports.updateFocusSessionPresence = onCall(
  { region: "us-central1", maxInstances: 10 },
  handlers.updateFocusSessionPresence,
);
exports.expireStaleFocusParticipants = onSchedule(
  {
    schedule: "every 1 minutes",
    region: "us-central1",
    maxInstances: 1,
    timeoutSeconds: 540,
  },
  handlers.expireStaleFocusParticipants,
);
exports.startFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.startFocusSession,
);
exports.pauseFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.pauseFocusSession,
);
exports.resumeFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.resumeFocusSession,
);
exports.endFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.endFocusSession,
);
exports.synchronizeFocusSession = onCall(
  { region: "us-central1", maxInstances: 5 },
  handlers.synchronizeFocusSession,
);
exports.createFocusSessionHandlers = createFocusSessionHandlers;
