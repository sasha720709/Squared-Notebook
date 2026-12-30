import json, os, sys, time, urllib.error, urllib.request

import jwt

MODE = sys.argv[1].strip()
token = jwt.encode({"iss": os.environ["ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                   os.environ["PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    request = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=method,
                                     data=json.dumps(body).encode() if body else None,
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        answer = urllib.request.urlopen(request, timeout=60).read()
        return json.loads(answer) if answer else {}
    except urllib.error.HTTPError as error:
        try:
            why = "; ".join(e.get("code", "") + ": " + e.get("detail", "") for e in json.loads(error.read())["errors"])
        except Exception:
            why = "no reason given"
        print("REFUSED", method, path.split("?")[0].rsplit("/", 1)[-1], error.code, why)
        return None


def get(path): return call("GET", path)


def related(one, name):
    return ((one.get("relationships", {}).get(name) or {}).get("data") or {}).get("id")


apps = (get("/v1/apps?filter[bundleId]=com.sasha.squarednotebook&fields[apps]=name,bundleId,primaryLocale,contentRightsDeclaration&limit=20") or {"data": []})["data"]
apps = [a for a in apps if a["attributes"]["bundleId"] == "com.sasha.squarednotebook"]
print("apps", len(apps))
if len(apps) != 1: sys.exit("expected one app")
app = apps[0]
print("app", app["attributes"])

infos = get(f'/v1/apps/{app["id"]}/appInfos?include=primaryCategory,secondaryCategory&limit=5')["data"]
versions = get(f'/v1/apps/{app["id"]}/appStoreVersions?limit=5')["data"]


def page():
    for info in infos:
        print("\ninfo", info["attributes"].get("state"), info["attributes"].get("appStoreAgeRating"), related(info, "primaryCategory"), related(info, "secondaryCategory"))
        for one in get(f'/v1/appInfos/{info["id"]}/appInfoLocalizations?limit=50')["data"]:
            a = one["attributes"]
            print("  ", a["locale"], "|", a.get("name"), "|", a.get("subtitle"), "|", a.get("privacyPolicyUrl"))
    for version in versions:
        a = version["attributes"]
        print("\nversion", a.get("platform"), a.get("versionString"), a.get("appStoreState"), a.get("releaseType"), "copyright", bool(a.get("copyright")))
        for one in get(f'/v1/appStoreVersions/{version["id"]}/appStoreVersionLocalizations?limit=50')["data"]:
            a = one["attributes"]
            print("  ", a["locale"], "description", len(a.get("description") or ""), "promo", len(a.get("promotionalText") or ""), "|", a.get("keywords"), "|", a.get("supportUrl"))
        review = get(f'/v1/appStoreVersions/{version["id"]}/appStoreReviewDetail')
        if review and review.get("data"):
            a = review["data"]["attributes"]
            print("   review contact filled in:", {k: bool(a.get(k)) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail", "notes")}, "sign-in required:", a.get("demoAccountRequired"))


def countries():
    where = get(f'/v1/apps/{app["id"]}/appAvailabilityV2')
    if not where: return
    print("\nnew countries by themselves:", where["data"]["attributes"].get("availableInNewTerritories"))
    found = get(f'/v2/appAvailabilities/{where["data"]["id"]}/territoryAvailabilities?limit=200&include=territory')
    if not found: return
    on = sorted(related(t, "territory") for t in found["data"] if t["attributes"].get("available"))
    off = sorted(related(t, "territory") for t in found["data"] if not t["attributes"].get("available"))
    print("countries on", len(on), "off", len(off), off)


def save(kind, parent, parent_id, there, locale, wanted, before):
    """Adds or changes one language, only where something differs. What somebody changed by hand since the last time stays."""
    if locale in there:
        one = there[locale]
        change = {k: v for k, v in wanted.items() if one["attributes"].get(k) != v}
        for k in [k for k in change if one["attributes"].get(k) and one["attributes"][k] != before.get(k)]:
            print("CHANGED BY HAND, left:", locale, k)
            del change[k]
        if not change: return "same"
        done = call("PATCH", f'/v1/{kind}/{one["id"]}', {"data": {"type": kind, "id": one["id"], "attributes": change}})
        return "changed " + ", ".join(change) if done else "FAILED"
    done = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **wanted},
                                                "relationships": {parent: {"data": {"type": parent + "s", "id": parent_id}}}}})
    return "added" if done else "FAILED"


def languages(path): return {one["attributes"]["locale"]: one for one in get(path + "?limit=50")["data"]}


def fill():
    texts, before = json.load(open("texts.json")), json.load(open("before.json"))
    drafts = [i for i in infos if i["attributes"].get("state") == "PREPARE_FOR_SUBMISSION"]
    open_versions = [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"]
    if len(drafts) != 1 or len(open_versions) != 1: sys.exit("expected one draft")
    info, version = drafts[0]["id"], open_versions[0]["id"]
    in_info, in_version = f"/v1/appInfos/{info}/appInfoLocalizations", f"/v1/appStoreVersions/{version}/appStoreVersionLocalizations"
    of_info = lambda t: {"name": "Open Write", "subtitle": t["subtitle"], "privacyPolicyUrl": "https://sasha720709.github.io/open-write/privacy/"}
    of_version = lambda t: {**{k: t[k] for k in ("description", "keywords", "promotionalText")}, "supportUrl": "https://sasha720709.github.io/open-write/"}
    there = languages(in_info)
    for locale, text in texts.items(): print("info   ", locale, save("appInfoLocalizations", "appInfo", info, there, locale, of_info(text), before.get(locale, {})))
    there = languages(in_version)
    for locale, text in texts.items(): print("version", locale, save("appStoreVersionLocalizations", "appStoreVersion", version, there, locale, of_version(text), before.get(locale, {})))
    print("\nREAD BACK")
    infos_now, versions_now, wrong = languages(in_info), languages(in_version), 0
    for locale, text in texts.items():
        for now, wanted in ((infos_now, of_info(text)), (versions_now, of_version(text))):
            for key, value in wanted.items():
                if (now.get(locale) or {"attributes": {}})["attributes"].get(key) != value:
                    wrong += 1
                    print("DIFFERENT", locale, key)
    print("languages", len(texts), "differences", wrong)


def age():
    for info in infos:
        a = (get(f'/v1/appInfos/{info["id"]}/ageRatingDeclaration') or {}).get("data", {}).get("attributes", {})
        print("\nage answers other than no or none:", {k: v for k, v in a.items() if v not in (None, False, "NONE")})


def notes():
    """Puts in the notes for the reviewer, only where there are none. Notes that are there hold a key: they are never printed or replaced."""
    version = [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"][0]["id"]
    review = get(f"/v1/appStoreVersions/{version}/appStoreReviewDetail")["data"]
    if review["attributes"].get("notes"): return print("notes are there already, left as they are")
    text = open("notes.txt").read().strip()
    call("PATCH", f'/v1/appStoreReviewDetails/{review["id"]}', {"data": {"type": "appStoreReviewDetails", "id": review["id"], "attributes": {"notes": text}}})
    now = get(f"/v1/appStoreVersions/{version}/appStoreReviewDetail")["data"]["attributes"].get("notes")
    print("notes put in, read back the same:", now == text)


def key():
    """Says whether the test key took its place, and nothing about the key."""
    version = [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"][0]["id"]
    now = get(f"/v1/appStoreVersions/{version}/appStoreReviewDetail")["data"]["attributes"].get("notes") or ""
    before, after = open("notes.txt").read().strip().split("[KEY]")
    flat = lambda t: " ".join(t.split())
    print("placeholder left:", "[KEY]" in now, "| a Claude key is there:", "sk-ant-" in now, "| rest unchanged:", flat(now).startswith(flat(before)) and flat(now).endswith(flat(after)))


if MODE == "fill": fill()
if MODE == "key": key()
if MODE == "notes": notes()
page()
age()
if MODE == "read": countries()
