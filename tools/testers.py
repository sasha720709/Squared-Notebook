"""Invites one person to test the app. The person comes with the run, and is never printed: this log is public."""
import base64, collections, json, os, subprocess, tempfile, time, urllib.error, urllib.parse, urllib.request

def b64(data): return base64.urlsafe_b64encode(data).rstrip(b"=").decode()

def token():
    head = b64(json.dumps({"alg": "ES256", "kid": os.environ["KEY_ID"], "typ": "JWT"}).encode())
    now = int(time.time())
    body = b64(json.dumps({"iss": os.environ["ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "k")
        with open(os.open(path, os.O_WRONLY | os.O_CREAT, 0o600), "w") as f: f.write(os.environ["PRIVATE_KEY"] + "\n")
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", path], input=f"{head}.{body}".encode(), capture_output=True, check=True).stdout
    i, parts = 2, []
    for _ in range(2):
        n = der[i + 1]; parts.append(der[i + 2:i + 2 + n].lstrip(b"\0").rjust(32, b"\0")); i += 2 + n
    return f"{head}.{body}.{b64(b''.join(parts))}"

T = token()
def get(path, body=None, **query):
    url = "https://api.appstoreconnect.apple.com/v1/" + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = json.dumps(body).encode() if body else None
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data=data, headers={"Authorization": "Bearer " + T, "Content-Type": "application/json"})) as r: return r.status, json.load(r)
    except urllib.error.HTTPError as e:
        return e.code, {"data": [], "codes": [x.get("code") for x in json.loads(e.read() or b"{}").get("errors", [])]}

who = json.load(open(os.environ["GITHUB_EVENT_PATH"]))["inputs"]
app = get("apps", **{"filter[bundleId]": "com.sasha.squarednotebook"})[1]["data"][0]["id"]
if get("userInvitations", **{"filter[email]": who["email"]})[1]["data"]:
    print("SEEN already invited")
else:
    s, made = get("userInvitations", body={"data": {"type": "userInvitations",
        "attributes": {"email": who["email"], "firstName": who["first"], "lastName": who["last"],
                       "roles": ["MARKETING"], "allAppsVisible": False, "provisioningAllowed": False},
        "relationships": {"visibleApps": {"data": [{"type": "apps", "id": app}]}}}})
    print("SEEN invited", s, made.get("codes"))
s, found = get("userInvitations", **{"filter[email]": who["email"], "include": "visibleApps"})
for x in found["data"]:
    a = x["attributes"]
    print("SEEN waiting", a["roles"], "all apps", a["allAppsVisible"], "certificates", a["provisioningAllowed"], "until", a["expirationDate"],
          "right address", a["email"].lower() == who["email"].lower(), "apps", [y["attributes"]["name"] for y in found.get("included", [])])
