import json
import uuid
import base64
import os
import time
from concurrent.futures import ThreadPoolExecutor
import urllib.request
import urllib.error

PROJECT = os.environ.get("FIREBASE_TEST_PROJECT", "focusnflow-gsu-as-ms-2026")
AUTH = os.environ.get("FIREBASE_AUTH_EMULATOR", "http://127.0.0.1:9099")
FIRESTORE = os.environ.get("FIREBASE_FIRESTORE_EMULATOR", "http://127.0.0.1:8080")
DB = (
    f"{FIRESTORE}/v1/projects/{PROJECT}"
    "/databases/(default)/documents"
)
FUNCTIONS = os.environ.get(
    "FIREBASE_FUNCTIONS_EMULATOR", f"http://127.0.0.1:5001/{PROJECT}/us-central1"
)
PUBSUB = os.environ.get("FIREBASE_PUBSUB_EMULATOR", "http://127.0.0.1:8085")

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
        with urllib.request.urlopen(req, timeout=15) as res:
            return res.status, json.loads(res.read() or b"{}")
    except urllib.error.HTTPError as error:
        return error.code, {}

def create_user():
    status, result = request(
        AUTH + "/identitytoolkit.googleapis.com/v1/accounts:signUp?key=local-test",
        "POST",
        {
            "email": f"security-{uuid.uuid4().hex}@example.com",
            "password": "LocalSecurityTest123!",
            "returnSecureToken": True,
        },
    )
    assert status == 200, f"Auth setup failed: {status}"
    return result["localId"], result["idToken"]

def call_function(name, data, token=None):
    return request(
        f"{FUNCTIONS}/{name}",
        "POST",
        {"data": data},
        token,
    )

def publish_scheduled_function(name):
    topic = f"{PUBSUB}/v1/projects/{PROJECT}/topics/firebase-schedule-{name}"
    try:
        status, _ = request(topic, "PUT", {})
    except urllib.error.URLError:
        return None
    if status not in (200, 409):
        return status
    payload = base64.b64encode(b"{}").decode()
    try:
        status, _ = request(
            topic + ":publish",
            "POST",
            {"messages": [{"data": payload}]},
        )
    except urllib.error.URLError:
        return None
    return status

uid_a, token_a = create_user()
uid_b, token_b = create_user()
uid_c, token_c = create_user()

profile = f"{DB}/users/{uid_a}"
task = f"{profile}/tasks/security-test"
stats = f"{profile}/statistics/studySummary"

data = {"fields": {"name": {"stringValue": "Security Test"}}}
task_data = {"fields": {
    "title": {"stringValue": "Security Test Task"},
    "durationMinutes": {"integerValue": "30"},
    "completed": {"booleanValue": False}
}}

tests = [
    ("Owner creates profile", profile, "PATCH", data, token_a, 200),
    ("Owner reads profile", profile, "GET", None, token_a, 200),
    ("Other user cannot read profile", profile, "GET", None, token_b, 403),
    ("Other user cannot modify profile", profile, "PATCH", data, token_b, 403),
    ("Unauthenticated profile access denied", profile, "GET", None, None, 403),
    ("Owner creates task", task, "PATCH", task_data, token_a, 200),
    ("Owner reads task", task, "GET", None, token_a, 200),
    ("Other user cannot read task", task, "GET", None, token_b, 403),
    ("Other user cannot modify task", task, "PATCH", task_data, token_b, 403),
    ("Other user cannot delete task", task, "DELETE", None, token_b, 403),
    ("Client cannot modify server statistics", stats, "PATCH", data, token_a, 403),
    ("Owner deletes task", task, "DELETE", None, token_a, 200),
    ("Owner deletes profile", profile, "DELETE", None, token_a, 200),
]

passed = 0
additional_checks = 0
skipped = 0
print("FocusNFlow - Firestore Security Tests")
print("Environment: Local Firebase Emulator Suite\n")

for name, url, method, body, token, expected in tests:
    actual, _ = request(url, method, body, token)
    success = actual == expected
    passed += int(success)
    print(f"{'PASS' if success else 'FAIL'}: {name} "
          f"(expected {expected}, received {actual})")

group_id = uuid.uuid4().hex[:20]
draft = {
    "groupId": group_id,
    "name": "Security Test Group",
    "description": "Private membership contract test",
    "subject": "Computer Science",
    "maxMembers": 2,
    "meetingLocation": None,
    "meetingSchedule": None,
}
group = f"{DB}/studyGroups/{group_id}"
member_a = f"{group}/members/{uid_a}"
member_b = f"{group}/members/{uid_b}"
private_session = f"{group}/focusSessions/security-session"
private_participant = f"{private_session}/participants/{uid_a}"
focus_session_id = uuid.uuid4().hex[:20]
focus_session = f"{group}/focusSessions/{focus_session_id}"
focus_creator_participant = f"{focus_session}/participants/{uid_a}"

def check(name, actual, expected):
    global passed, additional_checks
    additional_checks += 1
    success = (
        actual == expected
        if isinstance(actual, tuple)
        else actual in expected if isinstance(expected, (tuple, set)) else actual == expected
    )
    passed += int(success)
    print(f"{'PASS' if success else 'FAIL'}: {name} "
          f"(expected {expected}, received {actual})")

def skip(name, reason):
    global skipped
    skipped += 1
    print(f"SKIP: {name} ({reason})")

status, _ = call_function("createStudyGroup", draft)
check("Unauthenticated user cannot create a group", status, (400, 401, 403))

status, _ = call_function("createStudyGroup", draft, token_a)
check("Creator creates group and membership atomically", status, 200)

status, root = request(group, token=token_b)
check("Authenticated nonmember can discover public group metadata", status, 200)
check("Public group document omits member UID roster", "memberIds" not in root.get("fields", {}), True)
check("Public group document omits profile information", "email" not in root.get("fields", {}), True)
private_session_body = {"fields": {"title": {"stringValue": "Private timer"}}}
status, _ = request(private_session, "PATCH", private_session_body, token="owner")
check("Security fixture is seeded using emulator admin access", status, 200)
participant_body = {"fields": {
    "userUid": {"stringValue": uid_a},
    "joinedAt": {"timestampValue": "2026-12-11T20:00:00Z"},
    "leftAt": {"nullValue": None},
    "presence": {"stringValue": "online"},
    "lastSeenAt": {"timestampValue": "2026-12-11T20:00:00Z"}
}}
status, _ = request(private_participant, "PATCH", participant_body, token="owner")
check("Participant fixture is seeded using emulator admin access", status, 200)
focus_session_draft = {
    "groupId": group_id,
    "sessionId": focus_session_id,
    "name": "  Emulator focus test  ",
    "focusDurationMillis": 25 * 60 * 1000,
    "breakDurationMillis": 5 * 60 * 1000,
    "repeatCycles": True,
}
status, _ = call_function("createFocusSession", focus_session_draft)
check("Unauthenticated user cannot create a focus session", status, (400, 401, 403))
status, _ = call_function("createFocusSession", focus_session_draft, token_b)
check("Nonmember cannot create a focus session", status, 403)
status, _ = call_function(
    "joinFocusSession",
    {"groupId": group_id, "sessionId": focus_session_id},
    token_b,
)
check("Nonmember cannot join a focus session", status, 403)
status, _ = call_function("createFocusSession", focus_session_draft, token_a)
check("Group member creates focus session through callable", status, 200)
status, focus_document = request(focus_session, token=token_a)
check("Creator can read newly created focus session", status, 200)
status, creator_participant = request(focus_creator_participant, token=token_a)
check("Creator is added as first focus session participant", status, 200)
timer_key = {"groupId": group_id, "sessionId": focus_session_id}
status, _ = call_function("startFocusSession", {**timer_key, "expectedVersion": 0})
check("Unauthenticated user cannot start a focus timer", status, (400, 401, 403))
status, _ = call_function(
    "startFocusSession", {**timer_key, "expectedVersion": 0}, token_a
)
check("Creator starts the focus timer through the callable", status, 200)
status, started_timer = request(focus_session, token=token_a)
started_fields = started_timer.get("fields", {})
check(
    "Timer start stores running focus state and increments version",
    (
        started_fields.get("status", {}).get("stringValue"),
        started_fields.get("phase", {}).get("stringValue"),
        int(started_fields.get("version", {}).get("integerValue", 0)),
        "timestampValue" in started_fields.get("phaseStartedAt", {}),
    ),
    ("running", "focus", 1, True),
)
status, _ = call_function(
    "pauseFocusSession", {**timer_key, "expectedVersion": 0}, token_a
)
check("Stale timer version is rejected", status, (400, 409))
status, _ = request(focus_session, token=token_b)
check("Nonmember cannot read focus session", status, 403)
status, _ = request(focus_creator_participant, token=token_b)
check("Nonmember cannot read focus session participant", status, 403)
status, _ = request(
    focus_session,
    "PATCH",
    {"fields": {"status": {"stringValue": "completed"}}},
    token=token_a,
)
check("Client cannot directly modify focus session state", status, 403)
status, _ = request(
    focus_creator_participant,
    "PATCH",
    participant_body,
    token=token_a,
)
check("Client cannot directly modify focus session participants", status, 403)
status, _ = request(private_session, token=token_b)
check("Nonmembers cannot read group-scoped feature data", status, 403)
status, _ = request(private_participant, token=token_b)
check("Nonmembers cannot read session participant data", status, 403)

status, _ = request(group, token=None)
check("Unauthenticated user cannot discover groups", status, 403)
status, own_membership = request(member_a, token=token_a)
check("Creator can read their own membership", status, 200)
status, _ = request(member_a, token=token_b)
check("Other users cannot read a member document", status, 403)
status, _ = request(
    f"{DB}/studyGroups/direct-create-{uuid.uuid4().hex[:12]}",
    "PATCH",
    {"fields": {"creatorId": {"stringValue": uid_b}}},
    token_b,
)
check("Client cannot create a group document directly", status, 403)
status, _ = request(f"{group}/members", token=token_a)
check("Members cannot enumerate the group roster", status, 403)
own_memberships_query = {
    "structuredQuery": {
        "from": [{"collectionId": "members", "allDescendants": True}],
        "where": {"fieldFilter": {
            "field": {"fieldPath": "userUid"},
            "op": "EQUAL",
            "value": {"stringValue": uid_a}
        }}
    }
}
status, _ = request(f"{DB}:runQuery", "POST", own_memberships_query, token_a)
check("Authenticated membership lookup can query only the caller's records", status, 200)

membership_body = {"fields": {
    "userUid": {"stringValue": uid_b},
    "joinedAt": {"timestampValue": "2026-12-11T20:00:00Z"}
}}
status, _ = request(member_b, "PATCH", membership_body, token_b)
check("User cannot self-create a membership document", status, 403)
status, _ = request(member_a, "PATCH", membership_body, token_a)
check("User cannot update their membership fields directly", status, 403)
status, _ = request(member_a, "DELETE", token=token_a)
check("User cannot delete membership documents directly", status, 403)

group_body = {"fields": {
    "creatorId": {"stringValue": uid_b},
    "memberCount": {"integerValue": "99"}
}}
status, _ = request(
    group + "?updateMask.fieldPaths=creatorId&updateMask.fieldPaths=memberCount",
    "PATCH",
    group_body,
    token_b,
)
check("Nonmember cannot change creator or privileged aggregate fields", status, 403)
status, _ = request(group, "DELETE", token=token_b)
check("Client cannot delete group documents", status, 403)

status, _ = call_function("joinStudyGroup", {"groupId": group_id})
check("Unauthenticated user cannot join a group", status, (400, 401, 403))
status, _ = call_function("joinStudyGroup", {"groupId": group_id}, token_b)
check("Member joins through the authenticated callable", status, 200)
status, membership_b = request(member_b, token=token_b)
check("Joined user can read their own membership", status, 200)
presence_session_id = uuid.uuid4().hex[:20]
presence_session = f"{group}/focusSessions/{presence_session_id}"
presence_participant_b = f"{presence_session}/participants/{uid_b}"
status, _ = call_function(
    "createFocusSession",
    {**focus_session_draft, "sessionId": presence_session_id},
    token_a,
)
check("Presence test session is created", status, 200)
presence_key = {"groupId": group_id, "sessionId": presence_session_id}
status, _ = call_function("joinFocusSession", presence_key, token_b)
check("Presence test member joins the session", status, 200)
status, _ = call_function("heartbeatFocusSession", presence_key)
check("Unauthenticated presence heartbeat is rejected", status, (400, 401, 403))
status, _ = call_function("heartbeatFocusSession", presence_key, token_b)
check("Active member heartbeat succeeds", status, 200)
status, heartbeat_snapshot = request(presence_session, token=token_a)
heartbeat_fields = heartbeat_snapshot.get("fields", {})
check(
    "Heartbeat does not change timer version or participant count",
    (
        int(heartbeat_fields.get("version", {}).get("integerValue", 0)),
        int(heartbeat_fields.get("participantCount", {}).get("integerValue", 0)),
    ),
    (0, 2),
)
status, _ = call_function("leaveFocusSession", presence_key, token_b)
check("Explicit leave succeeds for an active participant", status, 200)
status, explicitly_left = request(presence_participant_b, token=token_a)
left_fields = explicitly_left.get("fields", {})
check(
    "Explicit leave preserves history and marks the participant offline",
    (status, "timestampValue" in left_fields.get("leftAt", {}), left_fields.get("presence", {}).get("stringValue")),
    (200, True, "offline"),
)
status, presence_after_leave = request(presence_session, token=token_a)
check(
    "Explicit leave decrements the participant count once",
    int(presence_after_leave.get("fields", {}).get("participantCount", {}).get("integerValue", 0)),
    1,
)
status, _ = call_function("heartbeatFocusSession", presence_key, token_b)
check("Explicitly departed participant cannot heartbeat", status, 400)
old_presence = {
    "fields": {"lastSeenAt": {"timestampValue": "2025-01-01T00:00:00Z"}}
}
status, _ = request(
    f"{presence_session}/participants/{uid_a}?updateMask.fieldPaths=lastSeenAt",
    "PATCH",
    old_presence,
    token="owner",
)
check("Admin seeds an expired presence timestamp", status, 200)
status = publish_scheduled_function("expireStaleFocusParticipants")
if status is None:
    skip("Scheduled presence expiry", "Pub/Sub emulator is not running")
else:
    check("Pub/Sub emulator accepts the scheduled expiry event", status, 200)
    expired_presence_status = 0
    expired_presence = {}
    for _ in range(20):
        expired_presence_status, expired_presence = request(
            f"{presence_session}/participants/{uid_a}", token=token_a
        )
        if expired_presence.get("fields", {}).get("presence", {}).get("stringValue") == "offline":
            break
        time.sleep(0.5)
    expired_fields = expired_presence.get("fields", {})
    check(
        "Scheduled expiry marks stale participant offline without leaving",
        (
            expired_presence_status,
            expired_fields.get("presence", {}).get("stringValue"),
            "nullValue" in expired_fields.get("leftAt", {}),
        ),
        (200, "offline", True),
    )
offline_seed = {
    "fields": {
        "presence": {"stringValue": "offline"},
        "lastSeenAt": {"timestampValue": "2025-01-01T00:00:00Z"},
    }
}
status, _ = request(
    f"{presence_session}/participants/{uid_a}?updateMask.fieldPaths=presence&updateMask.fieldPaths=lastSeenAt",
    "PATCH",
    offline_seed,
    token="owner",
)
check("Admin prepares offline participant for reconnect test", status, 200)
status, _ = call_function("heartbeatFocusSession", presence_key, token_a)
check("Active member reconnect heartbeat succeeds after temporary offline", status, 200)
status, reconnected_presence = request(
    f"{presence_session}/participants/{uid_a}", token=token_a
)
status, reconnected_session = request(presence_session, token=token_a)
check(
    "Reconnect restores online presence without changing timer version or count",
    (
        reconnected_presence.get("fields", {}).get("presence", {}).get("stringValue"),
        "nullValue" in reconnected_presence.get("fields", {}).get("leftAt", {}),
        int(reconnected_session.get("fields", {}).get("version", {}).get("integerValue", 0)),
        int(reconnected_session.get("fields", {}).get("participantCount", {}).get("integerValue", 0)),
    ),
    ("online", True, 0, 1),
)
status, _ = call_function(
    "pauseFocusSession", {**timer_key, "expectedVersion": 1}, token_b
)
check("Noncreator group member cannot control the timer", status, 403)
with ThreadPoolExecutor(max_workers=2) as executor:
    pause_results = list(executor.map(
        lambda _: call_function(
            "pauseFocusSession", {**timer_key, "expectedVersion": 1}, token_a
        )[0],
        range(2),
    ))
check(
    "Concurrent same-version pause controls apply exactly once",
    (pause_results.count(200), len([code for code in pause_results if code in (400, 409)])),
    (1, 1),
)
status, paused_timer = request(focus_session, token=token_a)
paused_fields = paused_timer.get("fields", {})
check(
    "Paused state retains bounded remaining time and increments version once",
    (
        paused_fields.get("status", {}).get("stringValue"),
        int(paused_fields.get("version", {}).get("integerValue", 0)),
        int(paused_fields.get("pausedRemainingDurationMillis", {}).get("integerValue", 0)) > 0,
    ),
    ("paused", 2, True),
)
status, _ = call_function(
    "resumeFocusSession", {**timer_key, "expectedVersion": 2}, token_a
)
check("Creator resumes the focus timer", status, 200)
status, resumed_timer = request(focus_session, token=token_a)
resumed_fields = resumed_timer.get("fields", {})
check(
    "Resume restores running state using a new server timestamp anchor",
    (
        resumed_fields.get("status", {}).get("stringValue"),
        int(resumed_fields.get("version", {}).get("integerValue", 0)),
        "timestampValue" in resumed_fields.get("phaseStartedAt", {}),
    ),
    ("running", 3, True),
)
with ThreadPoolExecutor(max_workers=2) as executor:
    focus_joins = list(executor.map(
        lambda _: call_function(
            "joinFocusSession",
            {"groupId": group_id, "sessionId": focus_session_id},
            token_b,
        )[0],
        range(2),
    ))
check("Group member joins focus session through callable", focus_joins, [200, 200])
status, focus_joined = request(focus_session, token=token_b)
participant_count = int(
    focus_joined.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
)
check("Session participant count updates after join", participant_count, 2)
status, _ = call_function(
    "joinFocusSession",
    {"groupId": group_id, "sessionId": focus_session_id},
    token_b,
)
check("Repeated focus session join is idempotent", status, 200)
status, focus_joined = request(focus_session, token=token_b)
participant_count = int(
    focus_joined.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
)
check("Repeated join does not double-count participant", participant_count, 2)
focus_session_two_id = uuid.uuid4().hex[:20]
focus_session_two = f"{group}/focusSessions/{focus_session_two_id}"
status, _ = call_function(
    "createFocusSession",
    {**focus_session_draft, "sessionId": focus_session_two_id},
    token_a,
)
check("Second focus session is created", status, 200)
status, _ = call_function(
    "joinFocusSession",
    {"groupId": group_id, "sessionId": focus_session_two_id},
    token_b,
)
check("Member participates in a second focus session", status, 200)
status, _ = request(private_session, token=token_b)
check("Current group members can read group-scoped feature data", status, 200)
status, _ = request(private_participant, token=token_b)
check("Current group members can read session participant data", status, 200)
status, _ = call_function("joinStudyGroup", {"groupId": group_id}, token_b)
check("Repeated join is idempotent", status, 200)
status, refreshed_root = request(group, token=token_a)
count = int(refreshed_root.get("fields", {}).get("memberCount", {}).get("integerValue", 0))
check("Concurrent-safe membership count remains within capacity", count, 2)

status, _ = call_function("leaveStudyGroup", {"groupId": group_id}, token_a)
check("Creator cannot leave without ownership transfer", status, 400)
status, _ = call_function("leaveStudyGroup", {"groupId": group_id}, token_b)
check("Member leaves through the authenticated callable", status, 200)
for session_path, session_id in (
    (focus_session, focus_session_id),
    (focus_session_two, focus_session_two_id),
):
    status, departed_participant = request(
        f"{session_path}/participants/{uid_b}",
        token="owner",
    )
    check("Admin can inspect retained focus participant history", status, 200)
    departed_fields = departed_participant.get("fields", {})
    check("Group departure preserves focus participant history", "leftAt" in departed_fields, True)
    check(
        "Group departure marks focus participant offline",
        departed_fields.get("presence", {}).get("stringValue"),
        "offline",
    )
    status, session_document = request(session_path, token=token_a)
    session_count = int(
        session_document.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
    )
    check("Group departure decrements each focus session count", session_count, 1)
status, _ = request(member_b, token=token_b)
check("Membership removal revokes the former member's document access", status, (403, 404))
status, _ = request(private_session, token=token_b)
check("Membership removal revokes future group-data access", status, 403)
status, _ = request(private_participant, token=token_b)
check("Membership removal revokes participant data access", status, 403)
status, _ = call_function("joinFocusSession", {"groupId": group_id, "sessionId": focus_session_id}, token_b)
check("Former group member cannot rejoin a focus session", status, 403)
status, _ = call_function("heartbeatFocusSession", timer_key, token_b)
check("Former group member cannot heartbeat an active focus participation", status, 403)
status, _ = call_function("joinStudyGroup", {"groupId": group_id}, token_c)
check("Another user takes the vacated group seat", status, 200)
status, _ = call_function("joinFocusSession", {"groupId": group_id, "sessionId": focus_session_id}, token_c)
check("Current group member takes the vacated focus session seat", status, 200)
status, _ = call_function("leaveStudyGroup", {"groupId": group_id}, token_b)
check("Repeated group leave is rejected", status, 400)
for session_path, expected_count in ((focus_session, 2), (focus_session_two, 1)):
    status, session_document = request(session_path, token=token_a)
    session_count = int(
        session_document.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
    )
    check(
        "Repeated group leave does not decrement session count twice",
        session_count,
        expected_count,
    )
concurrent_group_id = uuid.uuid4().hex[:20]
concurrent_draft = {
    **draft,
    "groupId": concurrent_group_id,
    "name": "Capacity Transaction Test",
    "maxMembers": 2,
}
status, _ = call_function("createStudyGroup", concurrent_draft, token_a)
check("Capacity test group is created", status, 200)
with ThreadPoolExecutor(max_workers=2) as executor:
    joins = list(executor.map(
        lambda token: call_function(
            "joinStudyGroup", {"groupId": concurrent_group_id}, token
        )[0],
        [token_b, token_c],
    ))
check("Concurrent joins allow exactly one final seat", sorted(joins), [200, 429])
status, concurrent_root = request(
    f"{DB}/studyGroups/{concurrent_group_id}", token=token_a
)
concurrent_count = int(
    concurrent_root.get("fields", {}).get("memberCount", {}).get("integerValue", 0)
)
check("Concurrent join transaction preserves the capacity boundary", concurrent_count, 2)

focus_capacity_group_id = uuid.uuid4().hex[:20]
focus_capacity_draft = {
    **draft,
    "groupId": focus_capacity_group_id,
    "name": "Focus Session Capacity Test",
    "maxMembers": 3,
}
focus_capacity_group = f"{DB}/studyGroups/{focus_capacity_group_id}"
status, _ = call_function("createStudyGroup", focus_capacity_draft, token_a)
check("Focus capacity test group is created", status, 200)
for token in (token_b, token_c):
    status, _ = call_function(
        "joinStudyGroup",
        {"groupId": focus_capacity_group_id},
        token,
    )
    check("Focus capacity test member joins group", status, 200)

focus_capacity_session_id = uuid.uuid4().hex[:20]
focus_capacity_session = (
    f"{focus_capacity_group}/focusSessions/{focus_capacity_session_id}"
)
status, _ = call_function(
    "createFocusSession",
    {
        **focus_session_draft,
        "groupId": focus_capacity_group_id,
        "sessionId": focus_capacity_session_id,
    },
    token_a,
)
check("Focus capacity test session is created", status, 200)
status, _ = request(
    focus_capacity_session + "?updateMask.fieldPaths=participantLimit",
    "PATCH",
    {"fields": {"participantLimit": {"integerValue": "2"}}},
    token="owner",
)
check("Admin prepares focus session final-seat race", status, 200)
with ThreadPoolExecutor(max_workers=2) as executor:
    focus_capacity_joins = list(executor.map(
        lambda token: call_function(
            "joinFocusSession",
            {
                "groupId": focus_capacity_group_id,
                "sessionId": focus_capacity_session_id,
            },
            token,
        )[0],
        (token_b, token_c),
    ))
check(
    "Concurrent focus session joins allow one final seat",
    sorted(focus_capacity_joins),
    [200, 429],
)
status, focus_capacity_result = request(focus_capacity_session, token=token_a)
focus_count = int(
    focus_capacity_result.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
)
check("Concurrent focus joins preserve participant capacity", focus_count, 2)

empty_session_group_id = uuid.uuid4().hex[:20]
empty_session_group_draft = {
    **draft,
    "groupId": empty_session_group_id,
    "name": "Leave Without Focus Sessions",
    "maxMembers": 2,
}
status, _ = call_function("createStudyGroup", empty_session_group_draft, token_a)
check("No-session leave test group is created", status, 200)
status, _ = call_function(
    "joinStudyGroup", {"groupId": empty_session_group_id}, token_b
)
check("No-session leave test member joins", status, 200)
status, _ = call_function(
    "leaveStudyGroup", {"groupId": empty_session_group_id}, token_b
)
check("Group leave succeeds without active focus sessions", status, 200)

leave_race_group_id = uuid.uuid4().hex[:20]
leave_race_group_draft = {
    **draft,
    "groupId": leave_race_group_id,
    "name": "Concurrent Group Leave and Focus Join",
    "maxMembers": 3,
}
leave_race_group = f"{DB}/studyGroups/{leave_race_group_id}"
status, _ = call_function("createStudyGroup", leave_race_group_draft, token_a)
check("Concurrent leave race group is created", status, 200)
for token in (token_b, token_c):
    status, _ = call_function(
        "joinStudyGroup", {"groupId": leave_race_group_id}, token
    )
    check("Concurrent leave race member joins group", status, 200)
leave_race_session_id = uuid.uuid4().hex[:20]
leave_race_session = (
    f"{leave_race_group}/focusSessions/{leave_race_session_id}"
)
status, _ = call_function(
    "createFocusSession",
    {
        **focus_session_draft,
        "groupId": leave_race_group_id,
        "sessionId": leave_race_session_id,
    },
    token_a,
)
check("Concurrent leave race focus session is created", status, 200)
with ThreadPoolExecutor(max_workers=2) as executor:
    leave_race_results = list(executor.map(
        lambda operation: operation(),
        (
            lambda: call_function(
                "leaveStudyGroup",
                {"groupId": leave_race_group_id},
                token_b,
            )[0],
            lambda: call_function(
                "joinFocusSession",
                {
                    "groupId": leave_race_group_id,
                    "sessionId": leave_race_session_id,
                },
                token_b,
            )[0],
        ),
    ))
check("Concurrent group leave succeeds", leave_race_results[0], 200)
check("Racing session join is denied or cleaned", leave_race_results[1], (200, 403))
status, _ = request(
    f"{leave_race_group}/members/{uid_b}",
    token=token_b,
)
check("Concurrent group leave removes membership", status, (403, 404))
status, race_session_doc = request(leave_race_session, token=token_a)
race_count = int(
    race_session_doc.get("fields", {}).get("participantCount", {}).get("integerValue", 0)
)
status, race_participant_doc = request(
    f"{leave_race_session}/participants/{uid_b}",
    token=token_a,
)
race_participant_fields = race_participant_doc.get("fields", {})
race_participant_active = (
    status == 200 and "nullValue" in race_participant_fields.get("leftAt", {})
)
check("No former member remains active after join/leave race", race_participant_active, False)
check("Racing group leave restores the session seat", race_count, 1)

total = len(tests) + additional_checks + skipped
failed = total - passed - skipped
print(f"\nResult: {passed} passed, {failed} failed, {skipped} skipped ({total} total)")
raise SystemExit(0 if failed == 0 else 1)
