const { HttpsError } = require("firebase-functions/v2/https");

function requiredText(value, field) {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new HttpsError("invalid-argument", `${field} must be nonblank text.`);
  }
  return value.trim();
}

function normalizeDraft(data) {
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    throw new HttpsError("invalid-argument", "A group draft is required.");
  }

  const name = requiredText(data.name, "name");
  const subject = requiredText(data.subject, "subject");
  if (typeof data.description !== "string") {
    throw new HttpsError("invalid-argument", "description must be text.");
  }
  const description = data.description.trim();
  const maxMembers = data.maxMembers;
  if (!Number.isSafeInteger(maxMembers) || maxMembers < 1) {
    throw new HttpsError("invalid-argument", "maxMembers must be a positive integer.");
  }

  let meetingLocation = null;
  if (data.meetingLocation != null) {
    const label = requiredText(data.meetingLocation.label, "meetingLocation.label");
    let campusRoomId = data.meetingLocation.campusRoomId;
    if (campusRoomId != null) {
      campusRoomId = requiredText(campusRoomId, "meetingLocation.campusRoomId");
    }
    meetingLocation = { label, campusRoomId: campusRoomId ?? null };
  }

  let meetingSchedule = null;
  if (data.meetingSchedule != null) {
    const startsAtMillis = data.meetingSchedule.startsAtMillis;
    const endsAtMillis = data.meetingSchedule.endsAtMillis;
    if (
      !Number.isSafeInteger(startsAtMillis) ||
      !Number.isSafeInteger(endsAtMillis) ||
      endsAtMillis <= startsAtMillis
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Meeting schedule must have a valid end after its start."
      );
    }
    meetingSchedule = { startsAtMillis, endsAtMillis };
  }

  return { name, description, subject, maxMembers, meetingLocation, meetingSchedule };
}

function validRequestId(value) {
  return typeof value === "string" && /^[A-Za-z0-9]{20}$/.test(value);
}

module.exports = { normalizeDraft, validRequestId };
