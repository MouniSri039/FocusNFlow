const { HttpsError } = require("firebase-functions/v2/https");

// A group leave also writes the group and membership documents, so at most
// 249 session/participant pairs fit in one Firestore transaction (2 + 2N <=
// Firestore's 500-write transaction limit). Exceeding this limit aborts the
// entire group leave instead of deleting membership and silently skipping
// session cleanup.
const MAX_ACTIVE_SESSIONS_PER_GROUP_LEAVE = 249;

async function cleanupFocusSessionParticipations({
  transaction,
  db,
  groupId,
  userUid,
  serverTimestamp,
}) {
  const activeParticipationsQuery = db
    .collectionGroup("participants")
    .where("groupId", "==", groupId)
    .where("userUid", "==", userUid)
    .where("leftAt", "==", null);
  const participationSnapshot = await transaction.get(activeParticipationsQuery);
  const participations = participationSnapshot.docs.filter((document) => {
    const parts = document.ref.path.split("/");
    return (
      parts.length === 6 &&
      parts[0] === "studyGroups" &&
      parts[1] === groupId &&
      parts[2] === "focusSessions" &&
      parts[4] === "participants" &&
      parts[5] === userUid
    );
  });

  if (participations.length > MAX_ACTIVE_SESSIONS_PER_GROUP_LEAVE) {
    throw new HttpsError(
      "resource-exhausted",
      "Too many active focus sessions to leave this group atomically. Try again after leaving some sessions.",
      { reason: "focus-session-cleanup-transaction-limit" },
    );
  }

  const activeSessions = [];
  for (const participantDocument of participations) {
    const sessionRef = participantDocument.ref.parent.parent;
    if (!sessionRef) {
      throw new HttpsError("data-loss", "Focus participant path is invalid.");
    }
    const sessionSnapshot = await transaction.get(sessionRef);
    if (!sessionSnapshot.exists) {
      throw new HttpsError(
        "failed-precondition",
        "An active focus session record is missing; group leave was not applied.",
        { reason: "focus-session-cleanup-inconsistent" },
      );
    }
    const session = sessionSnapshot.data();
    if (
      session.groupId !== groupId ||
      session.sessionId !== sessionRef.id ||
      !Number.isSafeInteger(session.participantCount) ||
      session.participantCount < 1
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Focus session membership data is inconsistent; group leave was not applied.",
        { reason: "focus-session-cleanup-inconsistent" },
      );
    }
    activeSessions.push({
      participantRef: participantDocument.ref,
      sessionRef,
      session,
    });
  }

  const leftAt = serverTimestamp();
  for (const participation of activeSessions) {
    transaction.update(participation.participantRef, {
      leftAt,
      presence: "offline",
      lastSeenAt: leftAt,
    });
    transaction.update(participation.sessionRef, {
      participantCount: participation.session.participantCount - 1,
    });
  }

  return activeSessions.length;
}

module.exports = {
  cleanupFocusSessionParticipations,
  MAX_ACTIVE_SESSIONS_PER_GROUP_LEAVE,
};
