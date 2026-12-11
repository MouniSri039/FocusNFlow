import json
import uuid
import urllib.request
import urllib.error
import urllib.parse

AUTH = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=local-test"
BASE = "http://127.0.0.1:9199/v0/b/focusnflow-gsu-as-ms-2026.firebasestorage.app/o"

def request(url, method="GET", data=None, token=None, content_type="application/json"):
    headers = {"Content-Type": content_type}
    if token:
        headers["Authorization"] = f"Firebase {token}"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()

def create_user():
    data = json.dumps({
        "email": f"storage-{uuid.uuid4().hex}@example.com",
        "password": "LocalTest123!",
        "returnSecureToken": True
    }).encode()
    status, body = request(AUTH, "POST", data)
    assert status == 200, f"Auth setup failed: {status}"
    result = json.loads(body)
    return result["localId"], result["idToken"]

uid_a, token_a = create_user()
uid_b, token_b = create_user()

def upload(name, token, data=b"FocusNFlow study notes", mime="text/plain"):
    path = urllib.parse.quote(f"users/{uid_a}/materials/{name}", safe="")
    return request(f"{BASE}?name={path}", "POST", data, token, mime)[0]

def object_request(name, method, token):
    path = urllib.parse.quote(f"users/{uid_a}/materials/{name}", safe="")
    suffix = "?alt=media" if method == "GET" else ""
    return request(f"{BASE}/{path}{suffix}", method, token=token)[0]

tests = [
    ("Owner uploads valid material", lambda: upload("notes.txt", token_a), 200),
    ("Owner retrieves material", lambda: object_request("notes.txt", "GET", token_a), 200),
    ("Other user cannot retrieve material", lambda: object_request("notes.txt", "GET", token_b), 403),
    ("Unauthenticated retrieval denied", lambda: object_request("notes.txt", "GET", None), 403),
    ("Other user cannot upload", lambda: upload("foreign.txt", token_b), 403),
    ("Unauthenticated upload denied", lambda: upload("anonymous.txt", None), 403),
    ("Invalid MIME type denied", lambda: upload("invalid.exe", token_a, b"test", "application/octet-stream"), 403),
    ("Oversized file denied", lambda: upload("large.txt", token_a, b"x" * (5 * 1024 * 1024 + 1)), 403),
    ("Empty file denied", lambda: upload("empty.txt", token_a, b""), 403),
    ("Other user cannot delete material", lambda: object_request("notes.txt", "DELETE", token_b), 403),
    ("Owner deletes material", lambda: object_request("notes.txt", "DELETE", token_a), 204),
]

print("FocusNFlow - Storage Security Tests")
print("Environment: Local Firebase Emulator Suite\n")

passed = 0
for name, action, expected in tests:
    actual = action()
    success = actual == expected
    passed += int(success)
    print(f"{'PASS' if success else 'FAIL'}: {name} (expected {expected}, received {actual})")

print(f"\nResult: {passed}/{len(tests)} tests passed")
raise SystemExit(0 if passed == len(tests) else 1)
