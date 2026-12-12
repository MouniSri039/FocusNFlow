"""Focused emulator test for the scheduled Focus Session presence expiry."""

import base64
import json
import os
import time
import urllib.error
import urllib.request
import uuid


PROJECT = os.environ.get("FIREBASE_TEST_PROJECT", "focusnflow-gsu-as-ms-2026")
AUTH = os.environ.get("FIREBASE_AUTH_EMULATOR", "http://127.0.0.1:9099")
FIRESTORE = os.environ.get("FIREBASE_FIRESTORE_EMULATOR", "http://127.0.0.1:8080")
FUNCTIONS = os.environ.get(
    "FIREBASE_FUNCTIONS_EMULATOR",
    f"http://127.0.0.1:5001/{PROJECT}/us-central1",
)
PUBSUB = os.environ.get("FIREBASE_PUBSUB_EMULATOR", "http://127.0.0.1:8085")
DOCUMENTS = f"{FIRESTORE}/v1/projects/{PROJECT}/databases/(default)/documents"


def request(url, method="GET", data=None, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        url,
        data=json.dumps(data).encode() if data is not None else None,
        headers=headers,
        method=method,
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as response:
            body = response.read()
            return response.status, json.loads(body or b"{}")
    except urllib.error.HTTPError as error:
        return error.code, {}


def require(name, status, expected):
    if status != expected:
        raise SystemExit(f"FAIL: {name} (expected {expected}, received {status})")
    print(f"PASS: {name} (HTTP {status})")


def run():
    user_status, user = request(
        f"{AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=local-test",
        "POST",
        {
            "email": f"expiry-{uuid.uuid4().hex}@example.com",
            "password": "LocalExpiryTest123!",
            "returnSecureToken": True,
        },
    )
    require("Create authenticated test user", user_status, 200)
    uid = user["localId"]
    token = user["idToken"]
    group_id = uuid.uuid4().hex[:20]
    session_id = uuid.uuid4().hex[:20]

    status, _ = request(
        f"{FUNCTIONS}/createStudyGroup",
        "POST",
        {
            "data": {
                "groupId": group_id,
                "name": "Scheduled expiry test",
                "description": "Temporary emulator fixture",
                "subject": "Computer Science",
                "maxMembers": 4,
                "meetingLocation": None,
                "meetingSchedule": None,
            }
        },
        token,
    )
    require("Create test Study Group", status, 200)

    status, _ = request(
        f"{FUNCTIONS}/createFocusSession",
        "POST",
        {
            "data": {
                "groupId": group_id,
                "sessionId": session_id,
                "name": "Expiry integration test",
                "focusDurationMillis": 25 * 60 * 1000,
                "breakDurationMillis": 5 * 60 * 1000,
                "repeatCycles": True,
            }
        },
        token,
    )
    require("Create test focus session", status, 200)

    session_path = f"{DOCUMENTS}/studyGroups/{group_id}/focusSessions/{session_id}"
    participant_path = f"{session_path}/participants/{uid}"
    status, before = request(session_path, token=token)
    require("Read test session before expiry", status, 200)
    before_fields = before["fields"]

    status, _ = request(
        f"{participant_path}?updateMask.fieldPaths=lastSeenAt",
        "PATCH",
        {"fields": {"lastSeenAt": {"timestampValue": "2020-01-01T00:00:00Z"}}},
        "owner",
    )
    require("Seed stale participant heartbeat using emulator admin", status, 200)

    topic = f"{PUBSUB}/v1/projects/{PROJECT}/topics/firebase-schedule-expireStaleFocusParticipants"
    topic_status, _ = request(topic, "PUT", {})
    if topic_status not in (200, 409):
        raise SystemExit(f"FAIL: Ensure scheduled topic exists (HTTP {topic_status})")
    publish_status, _ = request(
        f"{topic}:publish",
        "POST",
        {"messages": [{"data": base64.b64encode(b"{}").decode()}]},
    )
    require("Publish scheduled expiry event to Pub/Sub emulator", publish_status, 200)

    status = 0
    participant = {}
    for _ in range(60):
        status, participant = request(participant_path, token=token)
        if (
            status == 200
            and participant.get("fields", {}).get("presence", {}).get("stringValue")
            == "offline"
        ):
            break
        time.sleep(0.5)

    fields = participant.get("fields", {})
    presence = fields.get("presence", {}).get("stringValue")
    left_at = fields.get("leftAt", {})
    status_after, after = request(session_path, token=token)
    after_fields = after.get("fields", {})
    outcome = (
        status,
        presence,
        "nullValue" in left_at,
        status_after,
        after_fields.get("participantCount", {}).get("integerValue"),
        after_fields.get("version", {}).get("integerValue"),
    )
    expected = (
        200,
        "offline",
        True,
        200,
        before_fields.get("participantCount", {}).get("integerValue"),
        before_fields.get("version", {}).get("integerValue"),
    )
    if outcome != expected:
        raise SystemExit(
            "FAIL: Scheduled expiry marks the stale participant offline and "
            f"preserves participation count/version (expected {expected}, received {outcome})"
        )
    print(
        "PASS: Scheduled expiry ran through Pub/Sub and marked presence offline "
        "without leaving or changing the session count/version"
    )


if __name__ == "__main__":
    run()
