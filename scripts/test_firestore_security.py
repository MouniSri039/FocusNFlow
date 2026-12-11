import json
import uuid
import urllib.request
import urllib.error

PROJECT = "focusnflow-gsu-as-ms-2026"
AUTH = "http://127.0.0.1:9099"
DB = (
    f"http://127.0.0.1:8080/v1/projects/{PROJECT}"
    "/databases/(default)/documents"
)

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

uid_a, token_a = create_user()
uid_b, token_b = create_user()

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
print("FocusNFlow - Firestore Security Tests")
print("Environment: Local Firebase Emulator Suite\n")

for name, url, method, body, token, expected in tests:
    actual, _ = request(url, method, body, token)
    success = actual == expected
    passed += int(success)
    print(f"{'PASS' if success else 'FAIL'}: {name} "
          f"(expected {expected}, received {actual})")

print(f"\nResult: {passed}/{len(tests)} tests passed")
raise SystemExit(0 if passed == len(tests) else 1)
