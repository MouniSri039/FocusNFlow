const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { validRequestId } = require("./study_group_contract");

const GROUPS = "studyGroups";
const SESSION_ID_PATTERN = /^[A-Za-z0-9]{20}$/;
const MIN_FOCUS_MILLIS = 60_000;
const MAX_FOCUS_MILLIS = 4 * 60 * 60 * 1000;
const MIN_BREAK_MILLIS = 60_000;
const MAX_BREAK_MILLIS = 60 * 60 * 1000;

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

function createFocusSessionHandlers({ db, serverTimestamp = () => FieldValue.serverTimestamp() }) {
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

  return { createFocusSession, joinFocusSession, leaveFocusSession };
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
exports.createFocusSessionHandlers = createFocusSessionHandlers;
