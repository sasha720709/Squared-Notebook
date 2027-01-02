import json, os, re, time, urllib.error, urllib.request

import jwt

NAME = "SquaredNotebook"
OURS = "squarednotebook"
token = jwt.encode({"iss": os.environ["ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                   os.environ["PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"], "typ": "JWT"})


def get(path):
    request = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": "Bearer " + token, "Accept": "application/vnd.apple.diagnostic-logs+json, application/json"} if path.endswith("limit=2") else {"Authorization": "Bearer " + token})
    try:
        return json.load(urllib.request.urlopen(request, timeout=30))
    except urllib.error.HTTPError as error:
        body = error.read().decode("utf-8", "replace")
        try:
            body = "; ".join(e.get("code", "") + ": " + e.get("detail", "") for e in json.loads(body)["errors"])
        except Exception:
            body = "no reason given"
        # Nothing was written down for it.
        if error.code == 404: return {}
        print("REFUSED", error.code, body)
        return None


def frame(one, images):
    index = one.get("imageIndex", -1)
    image = images[index].get("name", "?") if 0 <= index < len(images) else "?"
    text = f'{image}  {one.get("symbol", "")}'
    if "symbolLocation" in one: text += f' +{one["symbolLocation"]}'
    if one.get("sourceFile"): text += f'  {one["sourceFile"]}:{one.get("sourceLine")}'
    if image == NAME or not one.get("symbol"): text += f'  [offset {one.get("imageOffset")}]'
    return text


apps = get("/v1/apps?fields[apps]=bundleId&limit=20") or {"data": []}
for app in apps["data"]:
    found = get(f'/v1/apps/{app["id"]}/betaFeedbackCrashSubmissions?sort=-createdDate&limit=8&include=build&fields[betaFeedbackCrashSubmissions]=createdDate,osVersion,build&fields[builds]=version')
    if not found: continue
    builds = {one["id"]: one["attributes"].get("version") for one in found.get("included", []) if one["type"] == "builds"}
    print("REPORTS", len(found["data"]))
    for one in found["data"]:
        build = (one.get("relationships", {}).get("build", {}).get("data") or {}).get("id")
        print("\n=== ", one["attributes"].get("createdDate"), "build", builds.get(build), "system", one["attributes"].get("osVersion"))
        log = get(f'/v1/betaFeedbackCrashSubmissions/{one["id"]}/crashLog')
        text = ((log or {}).get("data") or {}).get("attributes", {}).get("logText")
        if not text:
            print("no log")
            continue
        body = None
        for part in (text.split("\n", 1)[-1], text):
            try:
                body = json.loads(part)
                break
            except Exception:
                pass
        if isinstance(body, dict) and "threads" in body:
            images = body.get("usedImages", [])
            print("exception", {k: v for k, v in body.get("exception", {}).items() if k in ("type", "signal", "codes", "subtype", "message")})
            print("termination", {k: v for k, v in body.get("termination", {}).items() if k in ("namespace", "indicator", "code", "reasons", "details")})
            print("said", json.dumps(body.get("asi", {}))[:900], json.dumps(body.get("exceptionReason", {}))[:900])
            print("base", [i.get("uuid") for i in images if i.get("name") == NAME])
            for f in (body.get("lastExceptionBacktrace") or [])[:50]: print("  E ", frame(f, images))
            at, threads = body.get("faultingThread", 0), body["threads"]
            if at < len(threads):
                print("thread", at, threads[at].get("queue"))
                for f in threads[at].get("frames", [])[:50]: print("  T ", frame(f, images))
            continue
        keep, shown = False, 0
        for line in text.splitlines():
            if re.match(r"(Exception|Termination|Triggered by|Application Specific|Last Exception|Version)", line):
                print(line[:300])
                keep, shown = line.startswith(("Last Exception", "Application Specific")), 0
            elif re.match(r"Thread \d+.*Crashed", line):
                print(line[:200])
                keep, shown = True, 0
            elif not line.strip():
                keep = keep and shown == 0
            elif keep and shown < 50:
                print("  ", line[:260])
                shown += 1


def deepest(frames, depth=0):
    """Where most of a tree of calls ends: one line for each call."""
    while frames and depth < 60:
        one = max(frames, key=lambda f: f.get("sampleCount") or 0)
        image, name = one.get("binaryName", "?"), one.get("symbolName") or ""
        place = f'  {one["fileName"]}:{one.get("lineNumber")}' if one.get("fileName") else ""
        yield f'{image}  {name}{place}' + ("" if name else f'  [offset {one.get("offsetIntoBinaryTextSegment")}]')
        frames, depth = one.get("subFrames") or [], depth + 1


# What the system itself writes down on devices that share it with developers: where the app stood still.
for app in apps["data"]:
    if not app["attributes"].get("bundleId", "").lower().endswith(OURS): continue
    builds = get(f'/v1/builds?filter[app]={app["id"]}&sort=-uploadedDate&limit=40&fields[builds]=version,uploadedDate') or {"data": []}
    print("\nBUILDS", len(builds["data"]))
    refused = 0
    for build in builds["data"]:
        number = build["attributes"].get("version")
        found = get(f'/v1/builds/{build["id"]}/diagnosticSignatures?limit=10&fields[diagnosticSignatures]=diagnosticType,signature,weight')
        if found is None:
            refused += 1
            if refused > 2: break
            continue
        for one in found.get("data", []):
            about = one["attributes"]
            print("\n=== ", about.get("diagnosticType"), "build", number, "weight", about.get("weight"), (about.get("signature") or "")[:200])
            logs = get(f'/v1/diagnosticSignatures/{one["id"]}/logs?limit=2')
            for product in (logs or {}).get("productData", [])[:1]:
                for log in product.get("diagnosticLogs", [])[:2]:
                    meta = log.get("diagnosticMetaData", {})
                    print("  ", meta.get("event"), meta.get("eventDetail"), meta.get("osVersion"), "build", meta.get("buildVersion"))
                    for tree in log.get("callStackTree", [])[:1]:
                        for stack in tree.get("callStacks", [])[:1]:
                            for line in deepest(stack.get("callStackRootFrames") or []): print("    ", line[:220])
    print("LOOKED", len(builds["data"]), "from build", *[one["attributes"].get("version") for one in builds["data"][-1:]], "to", *[one["attributes"].get("version") for one in builds["data"][:1]], "refused", refused)
