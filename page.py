import glob, hashlib, json, os, sys, time, urllib.error, urllib.request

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


def draft(): return [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"][0]["id"]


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




SIZES = {"ipad": "APP_IPAD_PRO_3GEN_129", "iphone": "APP_IPHONE_61"}


def sets():
    """The picture sets of the English page. The other languages show these too, as long as they have none of their own."""
    english = languages(f"/v1/appStoreVersions/{draft()}/appStoreVersionLocalizations")["en-US"]["id"]
    return english, {one["attributes"]["screenshotDisplayType"]: one["id"] for one in get(f"/v1/appStoreVersionLocalizations/{english}/appScreenshotSets?limit=50")["data"]}


def shown(group): return get(f"/v1/appScreenshotSets/{group}/appScreenshots?limit=20")["data"]


def upload(group, path):
    data = open(path, "rb").read()
    one = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                                                       "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": group}}}}})
    if not one: sys.exit("no place for " + path)
    for part in one["data"]["attributes"]["uploadOperations"]:
        request = urllib.request.Request(part["url"], method=part["method"], data=data[part["offset"]:part["offset"] + part["length"]],
                                         headers={h["name"]: h["value"] for h in part["requestHeaders"]})
        urllib.request.urlopen(request, timeout=60).read()
    done = call("PATCH", f'/v1/appScreenshots/{one["data"]["id"]}', {"data": {"type": "appScreenshots", "id": one["data"]["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    if not done: sys.exit("not finished " + path)
    return one["data"]["id"]


def settle(group):
    """Waits until Apple has looked at every picture of a set."""
    for _ in range(30):
        now = shown(group)
        states = [(p["attributes"].get("assetDeliveryState") or {}).get("state") for p in now]
        if all(s in ("COMPLETE", "FAILED") for s in states): break
        time.sleep(4)
    for p in now:
        state = p["attributes"].get("assetDeliveryState") or {}
        print("  ", p["attributes"]["fileName"], state.get("state"), [e.get("code", "") + " " + e.get("description", "") for e in state.get("errors") or []])
    return now


def pictures(folder, stay):
    """Puts the pictures of a folder on the page, in the order of their names. With stay off it only tries, and takes them away again."""
    english, there = sets()
    ours = set(json.load(open("uploaded.json")))
    for place, size in SIZES.items():
        files = sorted(glob.glob(f"{folder}/{place}/*.png"))
        if not files: continue
        sums = [hashlib.md5(open(f, "rb").read()).hexdigest() for f in files]
        group = there.get(size)
        if group:
            old = shown(group)
            if [p["attributes"].get("sourceFileChecksum") for p in old] == sums:
                print(place, "same")
                continue
            if any(p["attributes"].get("sourceFileChecksum") not in ours for p in old):
                print(place, "has pictures that somebody else put there, left alone")
                continue
            if old and not stay:
                print(place, "has pictures, nothing tried")
                continue
            for p in old: call("DELETE", f'/v1/appScreenshots/{p["id"]}')
        else:
            group = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": size},
                         "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": english}}}}})["data"]["id"]
        for f in files: upload(group, f)
        print(place, "uploaded", len(files))
        now = settle(group)
        print(place, "in order and whole:", [p["attributes"].get("sourceFileChecksum") for p in now] == sums)
        if not stay: print(place, "taken away again:", call("DELETE", f"/v1/appScreenshotSets/{group}") is not None)


def builds(number):
    """Lists the builds of this version. With a number it puts that one on the page."""
    want = next((v["attributes"]["versionString"] for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"), versions[0]["attributes"]["versionString"])
    answer = get(f'/v1/builds?filter[app]={app["id"]}&include=preReleaseVersion&sort=-uploadedDate&limit=12')
    trains = {t["id"]: t["attributes"]["version"] for t in answer.get("included", []) if t["type"] == "preReleaseVersions"}
    for b in answer["data"]:
        b["train"] = trains.get(related(b, "preReleaseVersion"))
        print("build", b["train"], b["attributes"]["version"], b["attributes"]["uploadedDate"], b["attributes"]["processingState"], "encryption question:", b["attributes"].get("usesNonExemptEncryption"))
    found = [b for b in answer["data"] if b["train"] == want]
    if not number: return
    one = [b for b in found if b["attributes"]["version"] == number and b["attributes"]["processingState"] == "VALID" and not b["attributes"].get("expired")]
    if len(one) != 1: sys.exit("that build isn't ready")
    call("PATCH", f"/v1/appStoreVersions/{draft()}/relationships/build", {"data": {"type": "builds", "id": one[0]["id"]}})


def testers(numbers):
    """Who can get these builds in TestFlight. Groups by number, never by name."""
    groups = get(f'/v1/apps/{app["id"]}/betaGroups?limit=50')["data"]
    order = {g["id"]: i for i, g in enumerate(sorted(groups, key=lambda g: g["id"]))}
    for g in groups:
        a = g["attributes"]
        print("group", order[g["id"]], "internal:", a.get("isInternalGroup"), "all builds by itself:", a.get("hasAccessToAllBuilds"), "testers:", len(get(f'/v1/betaGroups/{g["id"]}/betaTesters?limit=100&fields[betaTesters]=state')["data"]))
        print("   its builds:", [b["attributes"]["version"] for b in get(f'/v1/betaGroups/{g["id"]}/builds?limit=100&fields[builds]=version')["data"] if b["attributes"]["version"] in numbers])
    for b in get(f'/v1/builds?filter[app]={app["id"]}&sort=-uploadedDate&limit=8')["data"]:
        if b["attributes"]["version"] not in numbers: continue
        d = get(f'/v1/builds/{b["id"]}/buildBetaDetail')["data"]["attributes"]
        print("build", b["attributes"]["version"], b["attributes"]["processingState"], "expired:", b["attributes"].get("expired"), "audience:", b["attributes"].get("buildAudienceType"), d)


def public():
    """Whether the App Store itself already finds the app."""
    for land in ("il", "us", "ru", "ca", "de"):
        try:
            found = json.load(urllib.request.urlopen(f"https://itunes.apple.com/lookup?id={app['id']}&country={land}&t={int(time.time())}", timeout=20))["results"]
            print("in the store", land, [(f.get("trackName"), f.get("version"), f.get("trackViewUrl"), f.get("contentAdvisoryRating")) for f in found])
        except Exception as error: print("in the store", land, "no answer", error)


def whole():
    """What is on the page besides texts."""
    print("apple id of the app:", app["id"])
    public()
    for v in versions:
        build = (get(f'/v1/appStoreVersions/{v["id"]}/build') or {}).get("data")
        print("state:", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"), v["attributes"].get("appVersionState"), "build", build and build["attributes"]["version"])
    for r in (get(f'/v1/reviewSubmissions?filter[app]={app["id"]}&limit=5') or {"data": []})["data"]:
        print("submission:", r["attributes"].get("state"), r["attributes"].get("submittedDate"))
    for b in get(f'/v1/builds?filter[app]={app["id"]}&sort=-uploadedDate&limit=8&include=betaAppReviewSubmission,buildBetaDetail,preReleaseVersion')["data"]:
        outside = get(f'/v1/builds/{b["id"]}/buildBetaDetail')["data"]["attributes"].get("externalBuildState")
        if outside in ("READY_FOR_BETA_SUBMISSION", "PROCESSING"): continue
        beta = ((get(f'/v1/builds/{b["id"]}/betaAppReviewSubmission') or {}).get("data") or {}).get("attributes", {})
        print("testflight outside:", b["attributes"]["version"], outside, beta.get("betaReviewState"), beta.get("submittedDate"))
    if not any(v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION" for v in versions): return print("nothing here can be changed right now")
    build = (get(f"/v1/appStoreVersions/{draft()}/build") or {}).get("data")
    print("\nbuild on the page:", build and build["attributes"]["version"])
    for size, group in sets()[1].items():
        print("pictures", size, [(p["attributes"]["fileName"], (p["attributes"].get("assetDeliveryState") or {}).get("state")) for p in shown(group)])


if MODE == "fill": fill()
if MODE == "try": pictures("try", False)
if MODE == "pictures":
    pictures("pictures", True)
    builds("")
if MODE.split()[0] == "build": builds((MODE.split() + [""])[1])
def amend():
    """Adds the paragraph in more.txt to the notes for the reviewer. The rest, with the key, stays as it is and is never printed."""
    review = get(f"/v1/appStoreVersions/{draft()}/appStoreReviewDetail")["data"]
    now, more, mark = review["attributes"].get("notes") or "", open("more.txt").read().strip(), "People use their own API key"
    if more in now: return print("the paragraph is there already")
    if now.count(mark) != 1: sys.exit("the notes look different, nothing changed")
    new = now.replace(mark, more + "\n\n" + mark)
    if len(new.encode()) > 4000: sys.exit("too long, nothing changed")
    call("PATCH", f'/v1/appStoreReviewDetails/{review["id"]}', {"data": {"type": "appStoreReviewDetails", "id": review["id"], "attributes": {"notes": new}}})
    print("paragraph added, the rest unchanged:", get(f"/v1/appStoreVersions/{draft()}/appStoreReviewDetail")["data"]["attributes"].get("notes") == new)


def swap():
    """Changes single places in the notes for the reviewer (swap.json, pairs of old and new). The rest, with the key, stays as it is and is never printed."""
    pairs, review = json.load(open("swap.json")), get(f"/v1/appStoreVersions/{draft()}/appStoreReviewDetail")["data"]
    new = review["attributes"].get("notes") or ""
    for number, (was, now) in enumerate(pairs, 1):
        if now in new: print("place", number, "is changed already"); continue
        if "[LINK]" in now: sys.exit("a link is missing, nothing changed")
        if new.count(was) != 1: sys.exit(f"place {number} isn't there once, nothing changed")
        new = new.replace(was, now)
    if len(new.encode()) > 4000: sys.exit(f"too long by {len(new.encode()) - 4000}, nothing changed")
    call("PATCH", f'/v1/appStoreReviewDetails/{review["id"]}', {"data": {"type": "appStoreReviewDetails", "id": review["id"], "attributes": {"notes": new}}})
    now = get(f"/v1/appStoreVersions/{draft()}/appStoreReviewDetail")["data"]["attributes"].get("notes") or ""
    print("notes changed and read back the same:", now == new, "| a Claude key is there:", "sk-ant-" in now, "| bytes:", len(now.encode()))


def release(how):
    """MANUAL: an approved version waits until somebody releases it. AFTER_APPROVAL: it goes out by itself."""
    call("PATCH", f"/v1/appStoreVersions/{draft()}", {"data": {"type": "appStoreVersions", "id": draft(), "attributes": {"releaseType": how}}})
    print("release now:", get(f"/v1/appStoreVersions/{draft()}")["data"]["attributes"]["releaseType"])


def submit(number, build):
    """Sends this version with this build to Apple's review. Only with Sasha's yes for exactly this one. It looks at everything first and stops at the first thing that isn't as expected."""
    one = [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"]
    if len(one) != 1 or one[0]["attributes"]["versionString"] != number: sys.exit("this version isn't waiting to be sent")
    there = (get(f'/v1/appStoreVersions/{one[0]["id"]}/build') or {}).get("data")
    if not there or there["attributes"]["version"] != build: sys.exit("another build is on the page")
    print("sending", number, "build", build, "release:", get(f'/v1/appStoreVersions/{one[0]["id"]}')["data"]["attributes"]["releaseType"])
    open_ones = [r for r in get(f'/v1/reviewSubmissions?filter[app]={app["id"]}&filter[platform]=IOS&limit=20')["data"] if r["attributes"].get("state") not in ("COMPLETE", "CANCELING", "COMPLETING")]
    print("submissions that are open:", [r["attributes"].get("state") for r in open_ones])
    if any(r["attributes"].get("state") != "READY_FOR_REVIEW" for r in open_ones): sys.exit("another one is with Apple already")
    if open_ones: ours = open_ones[0]
    else:
        made = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})
        if not made: sys.exit("no submission made")
        ours = made["data"]
    inside = get(f'/v1/reviewSubmissions/{ours["id"]}/items?include=appStoreVersion&limit=20')["data"]
    if not inside:
        if not call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": ours["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": one[0]["id"]}}}}}): sys.exit("Apple doesn't take the version, nothing sent")
        inside = get(f'/v1/reviewSubmissions/{ours["id"]}/items?include=appStoreVersion&limit=20')["data"]
    if len(inside) != 1 or related(inside[0], "appStoreVersion") != one[0]["id"]: sys.exit("something else is in the submission, nothing sent")
    if not call("PATCH", f'/v1/reviewSubmissions/{ours["id"]}', {"data": {"type": "reviewSubmissions", "id": ours["id"], "attributes": {"submitted": True}}}): sys.exit("not sent")
    for _ in range(4):
        now = get(f'/v1/reviewSubmissions/{ours["id"]}')["data"]["attributes"]
        print("submission now:", now.get("state"), now.get("submittedDate"))
        if now.get("submittedDate"): break
        time.sleep(5)


def prepare(number):
    """Makes the page for the next version, as a draft, and says in every language what is new (whats-new.json). Nothing is submitted."""
    global versions, infos
    texts = json.load(open("whats-new.json"))
    if texts["version"] != number: sys.exit("whats-new.json is for another version")
    open_ones = [v for v in versions if v["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"]
    if open_ones and open_ones[0]["attributes"]["versionString"] != number: sys.exit("another version is being prepared")
    if not open_ones:
        made = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": number, "releaseType": "MANUAL"},
                    "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})
        if not made: sys.exit("no new version")
        print("made version", number)
        versions = get(f'/v1/apps/{app["id"]}/appStoreVersions?limit=5')["data"]
        infos = get(f'/v1/apps/{app["id"]}/appInfos?include=primaryCategory,secondaryCategory&limit=5')["data"]
    path = f"/v1/appStoreVersions/{draft()}/appStoreVersionLocalizations"
    there = languages(path)
    print("languages taken over:", len(there), sorted(there))
    for locale, text in texts["locales"].items():
        if locale not in there:
            print("no such language on the page:", locale)
            continue
        one = there[locale]
        if one["attributes"].get("whatsNew") == text: continue
        call("PATCH", f'/v1/appStoreVersionLocalizations/{one["id"]}', {"data": {"type": "appStoreVersionLocalizations", "id": one["id"], "attributes": {"whatsNew": text}}})
    now = languages(path)
    print("what is new, languages:", len(texts["locales"]), "differences:", sum((now.get(l) or {"attributes": {}})["attributes"].get("whatsNew") != t for l, t in texts["locales"].items()), "without a text:", sorted(set(now) - set(texts["locales"])))


if MODE.split()[0] == "prepare":
    prepare(MODE.split()[1])
    key()
if MODE.split()[0] == "release": release(MODE.split()[1])
if MODE.split()[0] == "submit":
    submit(MODE.split()[1], MODE.split()[2])
    versions = get(f'/v1/apps/{app["id"]}/appStoreVersions?limit=5')["data"]
if MODE.split()[0] == "testers": testers(MODE.split()[1:])
if MODE == "key": key()
if MODE == "swap": swap()
if MODE == "amend":
    live = [v for v in versions if v["attributes"].get("appStoreState") == "READY_FOR_SALE"]
    told = lambda v: get(f'/v1/appStoreVersions/{v}/appStoreReviewDetail')["data"]["attributes"].get("notes")
    # Only says yes or no: the notes hold a key.
    if live: print("the notes are those of the version in the store:", told(live[0]["id"]) == told(draft()))
    amend()
    key()
if MODE == "notes": notes()
page()
age()
whole()
if MODE == "read": countries()
