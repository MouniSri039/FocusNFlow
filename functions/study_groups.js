const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");

const db = getFirestore();
const { normalizeDraft, validRequestId } = require("./study_group_contract");
const { cleanupFocusSessionParticipations } = require("./focus_session_group_cleanup");

function authenticatedUid(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in to manage study groups.");
  }
  return request.auth.uid;
}

function requiredGroupId(value) {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new HttpsError("invalid-argument", "groupId must be nonblank text.");
  }
  return value.trim();
}

function groupData(draft, creatorId) {
  return {
    ...draft,
    creatorId,
    memberCount: 1,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    meetingSchedule: draft.meetingSchedule == null
      ? null
      : {
        startsAt: Timestamp.fromMillis(draft.meetingSchedule.startsAtMillis),
        endsAt: Timestamp.fromMillis(draft.meetingSchedule.endsAtMillis)
      }
  };
}

exports.createStudyGroup = onCall(
  { region: "us-central1", maxInstances: 5 },
  async (request) => {
    const uid = authenticatedUid(request);
    const draft = normalizeDraft(request.data);
    const groupId = request.data.groupId;
    if (!validRequestId(groupId)) {
      throw new HttpsError("invalid-argument", "A valid request ID is required.");
    }

    const groupRef = db.collection("studyGroups").doc(groupId);
    const memberRef = groupRef.collection("members").doc(uid);
    return db.runTransaction(async (transaction) => {
      const existing = await transaction.get(groupRef);
      if (existing.exists) {
        if (existing.data().creatorId === uid) return { groupId };
        throw new HttpsError("already-exists", "This group ID is already in use.");
      }

      transaction.create(groupRef, groupData(draft, uid));
      transaction.create(memberRef, {
        userUid: uid,
        joinedAt: FieldValue.serverTimestamp()
      });
      return { groupId };
    });
  }
);

exports.joinStudyGroup = onCall(
  { region: "us-central1", maxInstances: 5 },
  async (request) => {
    const uid = authenticatedUid(request);
    const groupId = requiredGroupId(request.data?.groupId);
    const groupRef = db.collection("studyGroups").doc(groupId);
    const memberRef = groupRef.collection("members").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      if (!groupSnapshot.exists) {
        throw new HttpsError("not-found", "Study group not found.");
      }
      const memberSnapshot = await transaction.get(memberRef);
      const group = groupSnapshot.data();
      if (memberSnapshot.exists) return { groupId, memberCount: group.memberCount };
      if (group.memberCount >= group.maxMembers) {
        throw new HttpsError("resource-exhausted", "Study group is full.");
      }

      transaction.create(memberRef, {
        userUid: uid,
        joinedAt: FieldValue.serverTimestamp()
      });
      transaction.update(groupRef, {
        memberCount: group.memberCount + 1,
        updatedAt: FieldValue.serverTimestamp()
      });
      return { groupId, memberCount: group.memberCount + 1 };
    });
  }
);

exports.leaveStudyGroup = onCall(
  { region: "us-central1", maxInstances: 5 },
  async (request) => {
    const uid = authenticatedUid(request);
    const groupId = requiredGroupId(request.data?.groupId);
    const groupRef = db.collection("studyGroups").doc(groupId);
    const memberRef = groupRef.collection("members").doc(uid);

    return db.runTransaction(async (transaction) => {
      const groupSnapshot = await transaction.get(groupRef);
      if (!groupSnapshot.exists) {
        throw new HttpsError("not-found", "Study group not found.");
      }
      const memberSnapshot = await transaction.get(memberRef);
      const group = groupSnapshot.data();
      if (uid === group.creatorId) {
        throw new HttpsError(
          "failed-precondition",
          "The group creator cannot leave.",
          { reason: "creator-cannot-leave" }
        );
      }
      if (!memberSnapshot.exists) {
        throw new HttpsError(
          "failed-precondition",
          "You are not a member of this group.",
          { reason: "not-a-member" }
        );
      }

      await cleanupFocusSessionParticipations({
        transaction,
        db,
        groupId,
        userUid: uid,
        serverTimestamp: () => FieldValue.serverTimestamp(),
      });

      transaction.delete(memberRef);
      transaction.update(groupRef, {
        memberCount: group.memberCount - 1,
        updatedAt: FieldValue.serverTimestamp()
      });
      return { groupId, memberCount: group.memberCount - 1 };
    });
  }
);
