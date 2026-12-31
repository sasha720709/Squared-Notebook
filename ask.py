import json, os, sys, time, urllib.error, urllib.request

import jwt

token = jwt.encode({"iss": os.environ["ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                   os.environ["PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    request = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=method, data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        return json.loads(urllib.request.urlopen(request, timeout=60).read())
    except urllib.error.HTTPError as error:
        try:
            why = "; ".join(e.get("code", "") + ": " + e.get("detail", "") for e in json.loads(error.read())["errors"])
        except Exception:
            why = "no reason given"
        sys.exit(f"RESULT refused {method} {error.code} {why}")


BUNDLE = "com.sasha.squarednotebook"
apps = [a for a in call("GET", "/v1/apps?fields[apps]=bundleId&filter[bundleId]=" + BUNDLE)["data"] if a["attributes"]["bundleId"] == BUNDLE]
if len(apps) != 1: sys.exit("RESULT expected one app")
app = apps[0]["id"]


def running():
    return [r["attributes"] for r in call("GET", f"/v1/apps/{app}/analyticsReportRequests?filter[accessType]=ONGOING")["data"]]


before = running()
print("RESULT before", before)
if not any(not r.get("stoppedDueToInactivity") for r in before):
    call("POST", "/v1/analyticsReportRequests", {"data": {"type": "analyticsReportRequests", "attributes": {"accessType": "ONGOING"},
                                                         "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
    print("RESULT asked, after", running())
