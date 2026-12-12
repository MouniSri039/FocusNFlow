const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");

initializeApp();

const db = getFirestore();

Object.assign(exports, require("./study_groups"));
const focusSessionFunctions = require("./focus_sessions");
exports.createFocusSession = focusSessionFunctions.createFocusSession;
exports.joinFocusSession = focusSessionFunctions.joinFocusSession;
exports.leaveFocusSession = focusSessionFunctions.leaveFocusSession;
exports.startFocusSession = focusSessionFunctions.startFocusSession;
exports.pauseFocusSession = focusSessionFunctions.pauseFocusSession;
exports.resumeFocusSession = focusSessionFunctions.resumeFocusSession;
exports.endFocusSession = focusSessionFunctions.endFocusSession;
exports.synchronizeFocusSession = focusSessionFunctions.synchronizeFocusSession;
exports.heartbeatFocusSession = focusSessionFunctions.heartbeatFocusSession;
exports.updateFocusSessionPresence = focusSessionFunctions.updateFocusSessionPresence;
exports.expireStaleFocusParticipants = focusSessionFunctions.expireStaleFocusParticipants;

async function calculateSummary(uid, transaction = null) {
  const tasks = db.collection("users").doc(uid).collection("tasks");

  const snapshot = transaction
    ? await transaction.get(tasks)
    : await tasks.get();

  let pending = 0;
  let completed = 0;
  let remainingMinutes = 0;

  for (const document of snapshot.docs) {
    const task = document.data();

    if (task.completed === true) {
      completed++;
    } else {
      pending++;

      if (
        Number.isFinite(task.durationMinutes) &&
        task.durationMinutes > 0
      ) {
        remainingMinutes += task.durationMinutes;
      }
    }
  }

  return {
    total: snapshot.size,
    pending,
    completed,
    remainingMinutes
  };
}

// Trigger 1: authenticated callable function.
exports.getStudySummary = onCall(
  { region: "us-central1", maxInstances: 2 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before requesting your study summary."
      );
    }

    return calculateSummary(request.auth.uid);
  }
);

// Trigger 2: Firestore task creation, update or deletion.
exports.syncTaskSummary = onDocumentWritten(
  {
    document: "users/{uid}/tasks/{taskId}",
    region: "us-central1",
    maxInstances: 2
  },
  async (event) => {
    const uid = event.params.uid;

    const summaryRef = db
      .collection("users")
      .doc(uid)
      .collection("statistics")
      .doc("studySummary");

    await db.runTransaction(async (transaction) => {
      const summary = await calculateSummary(uid, transaction);

      transaction.set(summaryRef, summary);
    });
  }
);
