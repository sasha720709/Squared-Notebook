import hashlib, json, os, sys, time, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

import jwt

MODE = open("mode.txt").read().strip()
PLAN = json.load(open("products.json"))
token = jwt.encode({"iss": os.environ["ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                   os.environ["PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["KEY_ID"], "typ": "JWT"})
wrong = 0


def call(method, path, body=None, quiet=False):
    global wrong
    for turn in range(5):
        request = urllib.request.Request(path if path.startswith("https") else "https://api.appstoreconnect.apple.com" + path, method=method,
                                         data=json.dumps(body).encode() if body else None,
                                         headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            answer = urllib.request.urlopen(request, timeout=60).read()
            return json.loads(answer) if answer else {}
        except urllib.error.HTTPError as error:
            if error.code in (429, 500, 502, 503) and turn < 4 and (method != "POST" or error.code == 429):
                time.sleep(3 * (turn + 1))
                continue
            if quiet: return None
            try: why = "; ".join(e.get("code", "") + ": " + e.get("detail", "") for e in json.loads(error.read())["errors"])
            except Exception: why = "no reason given"
            print("REFUSED", method, path.split("?")[0].split("/")[2:3], error.code, why[:400])
            wrong += 1
            return None


def every(path):
    found, more = [], []
    while path:
        page = call("GET", path)
        if not page: break
        found += page["data"]
        path = page.get("links", {}).get("next")
    return found


def need(answer, what):
    if not answer: sys.exit("stopped at " + what)
    return answer["data"]


def link(kind, id): return {"data": {"type": kind, "id": id}}
def links(kind, ids): return {"data": [{"type": kind, "id": i} for i in ids]}
def post(kind, attributes, **relationships):
    return call("POST", "/v1/" + kind, {"data": {"type": kind, "attributes": attributes, "relationships": relationships}})
def where(one): return ((one["relationships"].get("territory") or {}).get("data") or {}).get("id")


apps = [a for a in every("/v1/apps?filter[bundleId]=com.sasha.squarednotebook&fields[apps]=bundleId&limit=20") if a["attributes"]["bundleId"] == "com.sasha.squarednotebook"]
if len(apps) != 1: sys.exit("expected one app")
app = apps[0]["id"]


def countries():
    place = need(call("GET", f"/v1/apps/{app}/appAvailabilityV2"), "countries")["id"]
    return sorted(where(t) for t in every(f"/v2/appAvailabilities/{place}/territoryAvailabilities?limit=200&include=territory") if t["attributes"].get("available"))


def words(path, kind, parent, parent_id, wanted):
    """Every language, only where something is missing. What is there already stays."""
    there = {one["attributes"]["locale"]: one["attributes"] for one in every(path + "?limit=50")}
    for locale, text in wanted.items():
        if locale in there:
            if any(there[locale].get(k) != v for k, v in text.items()): print("  DIFFERENT, left:", locale)
        else: post(kind, {"locale": locale, **text}, **{parent: link(parent + "s", parent_id)})


def make():
    groups = [g for g in every(f"/v1/apps/{app}/subscriptionGroups?limit=50") if g["attributes"]["referenceName"] == PLAN["group"]["reference"]]
    group = groups[0]["id"] if groups else need(post("subscriptionGroups", {"referenceName": PLAN["group"]["reference"]}, app=link("apps", app)), "group")["id"]
    words(f"/v1/subscriptionGroups/{group}/subscriptionGroupLocalizations", "subscriptionGroupLocalizations", "subscriptionGroup", group, PLAN["group"]["texts"])
    there, lands = {s["attributes"]["productId"]: s for s in every(f"/v1/subscriptionGroups/{group}/subscriptions?limit=50")}, countries()
    print("countries of the app", len(lands))
    for plan in PLAN["products"]:
        print("\nproduct", plan["id"])
        one = there.get(plan["id"]) or need(post("subscriptions", {"name": plan["reference"], "productId": plan["id"], "subscriptionPeriod": plan["period"], "familySharable": False, "groupLevel": 1, "reviewNote": PLAN["note"]}, group=link("subscriptionGroups", group)), "product")
        id = one["id"]
        words(f"/v1/subscriptions/{id}/subscriptionLocalizations", "subscriptionLocalizations", "subscription", id, plan["texts"])
        if not every(f"/v1/subscriptions/{id}/planAvailabilities"):
            post("subscriptionPlanAvailabilities", {"planType": "UPFRONT", "availableInNewTerritories": False}, subscription=link("subscriptions", id), availableTerritories=links("territories", lands))
        priced = {where(p) for p in every(f"/v1/subscriptions/{id}/prices?include=territory&limit=200")}
        base = [p for p in every(f"/v1/subscriptions/{id}/pricePoints?filter[territory]=USA&include=territory&limit=200") if float(p["attributes"]["customerPrice"]) == plan["usd"]]
        if len(base) != 1: sys.exit(f"{len(base)} prices fit")
        points = {"USA": base[0]["id"], **{where(p): p["id"] for p in every(f"/v1/subscriptionPricePoints/{base[0]['id']}/equalizations?include=territory&limit=200")}}
        todo = [t for t in ["USA"] + sorted(points) if t not in priced and t in points]
        todo = list(dict.fromkeys(todo))
        put = lambda t: post("subscriptionPrices", {"preserveCurrentPrice": False}, subscription=link("subscriptions", id), territory=link("territories", t), subscriptionPricePoint=link("subscriptionPricePoints", points[t]))
        # The first one alone: if Apple refuses it, the others aren't tried.
        if todo:
            if not put(todo[0]): sys.exit("no price")
            with ThreadPoolExecutor(4) as some: list(some.map(put, todo[1:]))
        if plan.get("free") and not every(f"/v1/subscriptions/{id}/introductoryOffers?limit=200"):
            offer = lambda t: post("subscriptionIntroductoryOffers", {"duration": plan["free"], "offerMode": "FREE_TRIAL", "numberOfPeriods": 1}, subscription=link("subscriptions", id), territory=link("territories", t))
            if offer(lands[0]):
                with ThreadPoolExecutor(4) as some: list(some.map(offer, lands[1:]))
    grace = (call("GET", f"/v1/apps/{app}/subscriptionGracePeriod") or {}).get("data")
    if grace: call("PATCH", f'/v1/subscriptionGracePeriods/{grace["id"]}', {"data": {"type": "subscriptionGracePeriods", "id": grace["id"], "attributes": {"optIn": True, "sandboxOptIn": True, "duration": "SIXTEEN_DAYS", "renewalType": "ALL_RENEWALS"}}})
    call("PATCH", f"/v1/apps/{app}", {"data": {"type": "apps", "id": app, "attributes": {"subscriptionStatusUrl": PLAN["notify"], "subscriptionStatusUrlVersion": "V2", "subscriptionStatusUrlForSandbox": PLAN["notify"], "subscriptionStatusUrlVersionForSandbox": "V2"}}})


def picture():
    """The picture of the page, for Apple's reviewer alone."""
    data = open("review.png", "rb").read()
    for s in ours():
        there = (call("GET", f'/v1/subscriptions/{s["id"]}/appStoreReviewScreenshot', quiet=True) or {}).get("data")
        if there:
            if there["attributes"].get("sourceFileChecksum") == hashlib.md5(data).hexdigest(): continue
            call("DELETE", f'/v1/subscriptionAppStoreReviewScreenshots/{there["id"]}')
        one = need(post("subscriptionAppStoreReviewScreenshots", {"fileName": "review.png", "fileSize": len(data)}, subscription=link("subscriptions", s["id"])), "picture")
        for part in one["attributes"]["uploadOperations"]:
            urllib.request.urlopen(urllib.request.Request(part["url"], method=part["method"], data=data[part["offset"]:part["offset"] + part["length"]], headers={h["name"]: h["value"] for h in part["requestHeaders"]}), timeout=60).read()
        call("PATCH", f'/v1/subscriptionAppStoreReviewScreenshots/{one["id"]}', {"data": {"type": "subscriptionAppStoreReviewScreenshots", "id": one["id"], "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    time.sleep(15)


def ours():
    return [s for g in every(f"/v1/apps/{app}/subscriptionGroups?limit=50") for s in every(f'/v1/subscriptionGroups/{g["id"]}/subscriptions?limit=50')]


def read():
    for g in every(f"/v1/apps/{app}/subscriptionGroups?limit=50"):
        print("\ngroup", g["attributes"], sorted(w["attributes"]["locale"] for w in every(f'/v1/subscriptionGroups/{g["id"]}/subscriptionGroupLocalizations?limit=50')))
        for s in every(f'/v1/subscriptionGroups/{g["id"]}/subscriptions?limit=50'):
            a, path = s["attributes"], f'/v1/subscriptions/{s["id"]}'
            print("\nproduct", {k: a.get(k) for k in ("productId", "state", "subscriptionPeriod", "familySharable", "groupLevel")})
            for w in every(path + "/subscriptionLocalizations?limit=50"): print("  ", w["attributes"]["locale"], "|", w["attributes"]["name"], "|", w["attributes"].get("description"))
            answer = call("GET", path + "/prices?include=territory,subscriptionPricePoint&limit=200") or {"data": []}
            money = {i["id"]: i["attributes"].get("customerPrice") for i in answer.get("included", []) if i["type"] == "subscriptionPricePoints"}
            prices = {where(p): money.get((p["relationships"]["subscriptionPricePoint"].get("data") or {}).get("id")) for p in answer["data"]}
            print("   prices", len(prices), {t: prices.get(t) for t in ("USA", "ISR", "CAN", "IND", "JPN", "RUS", "DEU")})
            for p in every(path + "/planAvailabilities"): print("   offered", p["attributes"], len(every(f'/v1/subscriptionPlanAvailabilities/{p["id"]}/availableTerritories?limit=200')), "countries")
            offers = every(path + "/introductoryOffers?limit=200")
            print("   free at first", len(offers), sorted({(o["attributes"]["offerMode"], o["attributes"]["duration"]) for o in offers}))
            seen = (call("GET", path + "/appStoreReviewScreenshot", quiet=True) or {}).get("data")
            print("   picture", seen and (seen["attributes"].get("assetDeliveryState") or {}).get("state"))
    print("\ngrace", ((call("GET", f"/v1/apps/{app}/subscriptionGracePeriod") or {}).get("data") or {}).get("attributes"))
    a = call("GET", f"/v1/apps/{app}")["data"]["attributes"]
    print("notifications", {k: v for k, v in a.items() if k.startswith("subscriptionStatus")})


if MODE == "make": make()
if MODE == "picture": picture()
read()
print("\nrefused", wrong)
