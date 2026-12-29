"""Looks at who can test the app. Reads only, and prints no names or addresses: this log is public."""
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
def get(path, **query):
    url = "https://api.appstoreconnect.apple.com/v1/" + path + ("?" + urllib.parse.urlencode(query) if query else "")
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Authorization": "Bearer " + T})) as r: return r.status, json.load(r)
    except urllib.error.HTTPError as e:
        return e.code, {"data": [], "codes": [x.get("code") for x in json.loads(e.read() or b"{}").get("errors", [])]}

s, apps = get("apps", **{"filter[bundleId]": "com.sasha.squarednotebook"})
print("SEEN app", s, [(a["id"], a["attributes"]["name"]) for a in apps["data"]])
app = apps["data"][0]["id"]
s, groups = get("betaGroups", **{"filter[app]": app})
print("SEEN groups", s, apps.get("codes"))
for g in groups["data"]:
    a = g["attributes"]
    n, t = get(f"betaGroups/{g['id']}/betaTesters", limit=200)
    print("SEEN group", g["id"], repr(a["name"]), "internal", a.get("isInternalGroup"), "all builds", a.get("hasAccessToAllBuilds"), "testers", n, len(t["data"]))
s, users = get("users", limit=200)
print("SEEN users", s, users.get("codes"), len(users["data"]), dict(collections.Counter(r for u in users["data"] for r in u["attributes"]["roles"])))
s, inv = get("userInvitations", limit=200)
print("SEEN invitations", s, inv.get("codes"), len(inv["data"]))
