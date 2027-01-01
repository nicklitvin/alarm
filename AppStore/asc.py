#!/usr/bin/env python3
"""Gets Skip Alarm's App Store listing ready and (with --submit) sends it to App Review.

Uses the App Store Connect API with the key in ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_PATH. It:
  - creates (or reuses) the App Store version for the version in project.yml, released right after
    approval;
  - fills in the listing in every language that has a folder in AppStore (name, subtitle, description,
    keywords, promotional text, support and privacy policy links; what a folder lacks comes from
    en-US), the category, the age rating (4+: no objectionable content), and Free in every country;
  - attaches the newest processed build of that version;
  - uploads the screenshots in AppStore/screenshots (iphone/, iphone-medium/, ipad/), replacing old ones,
    and each language's own (<language>/iphone, <language>/ipad); a language without any shows the
    English ones;
  - fills in App Review contact details that are still empty (REVIEW_* environment variables);
  - with --withdraw, first takes an older version that's still waiting for review out of the queue;
  - with --submit, submits the version for review.

What the API can't do is listed at the end (e.g. App Privacy, which is set on the website).
Needs: pip install pyjwt cryptography requests
"""
import hashlib
import json
import os
import re
import sys
import time
from pathlib import Path

import jwt
import requests

ROOT = Path(__file__).resolve().parent.parent
BUNDLE_ID = "com.nicklitvin.alarm"
API = "https://api.appstoreconnect.apple.com"
# The website (web/). AdMob looks for app-ads.txt on the marketing URL's domain.
SITE = "https://alarm-five-theta.vercel.app"
SUPPORT_URL = f"{SITE}/support.html"
PRIVACY_URL = f"{SITE}/privacy.html"
LOCALE = "en-US"
LOCALES = [LOCALE] + sorted(p.parent.name for p in (ROOT / "AppStore").glob("*/name.txt") if p.parent.name != LOCALE)
SCREENSHOT_TYPES = {"iphone": "APP_IPHONE_67", "iphone-medium": "APP_IPHONE_61", "ipad": "APP_IPAD_PRO_3GEN_129"}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}

OLD_NOTES = ("No account or sign-in. Alarms use AlarmKit: allow alarms when asked, then add one on "
             "the Alarms tab. The To-Do, Notes and Calculator tabs work without any permissions.")
NOTES = ("No account or sign-in. Alarms use AlarmKit: allow alarms when asked, then add one. Skip shows on the next "
         "alarm from 12 hours before it rings. Two one-time purchases, both also in Settings (the gear) > Purchases: "
         "Extra Tabs (the line under New Alarm; adds Timers, To-Do, Notes and Calculator) and Remove Ads.")

todo = []  # things left for the person to do on the website


def log(msg):
    print(msg, flush=True)


class ASC:
    def __init__(self):
        key = Path(os.environ["ASC_KEY_PATH"]).read_text()
        self.key, self.kid, self.iss = key, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"]
        self.token_at = 0
        self.session = requests.Session()

    def headers(self):
        if time.time() - self.token_at > 600:
            now = int(time.time())
            self.token = jwt.encode({"iss": self.iss, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                                    self.key, algorithm="ES256", headers={"kid": self.kid, "typ": "JWT"})
            self.token_at = now
        return {"Authorization": f"Bearer {self.token}", "Content-Type": "application/json"}

    def call(self, method, path, body=None, ok=(200, 201, 204), params=None):
        url = path if path.startswith("http") else API + path
        r = self.session.request(method, url, headers=self.headers(), json=body, params=params, timeout=60)
        if r.status_code not in ok:
            raise APIError(method, path, r)
        return r.json() if r.content else {}

    def get(self, path, **params):
        return self.call("GET", path, params=params or None)

    def all(self, path, **params):
        params.setdefault("limit", 200)
        out, data = [], self.get(path, **params)
        while True:
            out += data.get("data", [])
            nxt = data.get("links", {}).get("next")
            if not nxt:
                return out
            data = self.call("GET", nxt)

    def patch(self, type_, id_, attributes=None, relationships=None):
        data = {"type": type_, "id": id_}
        if attributes:
            data["attributes"] = attributes
        if relationships:
            data["relationships"] = relationships
        return self.call("PATCH", f"/v1/{type_}/{id_}", {"data": data})

    def create(self, type_, attributes=None, relationships=None, included=None, version="v1"):
        data = {"type": type_}
        if attributes:
            data["attributes"] = attributes
        if relationships:
            data["relationships"] = relationships
        body = {"data": data}
        if included:
            body["included"] = included
        return self.call("POST", f"/{version}/{type_}", body)["data"]


class APIError(Exception):
    def __init__(self, method, path, response):
        self.status = response.status_code
        try:
            self.errors = response.json().get("errors", [])
        except ValueError:
            self.errors = [{"detail": response.text[:500]}]
        details = "; ".join(f"{e.get('title', '')}: {e.get('detail', '')}" for e in self.errors)
        super().__init__(f"{method} {path} -> {self.status}: {details}")


def rel(type_, id_):
    return {"data": {"type": type_, "id": id_}}


def text(name, locale=LOCALE):
    path = ROOT / "AppStore" / locale / f"{name}.txt"
    if not path.exists():
        path = ROOT / "AppStore" / LOCALE / f"{name}.txt"
    return path.read_text(encoding="utf-8").strip() if path.exists() else None


def within_bytes(keywords, limit=100):
    """The first keywords that fit in `limit` bytes."""
    kept = []
    for word in keywords.split(","):
        if len(",".join(kept + [word]).encode()) > limit:
            break
        kept.append(word)
    return ",".join(kept)


def project_version():
    yml = (ROOT / "project.yml").read_text()
    return re.search(r'MARKETING_VERSION:\s*"([^"]+)"', yml).group(1)


# MARK: Steps

def find_app(api):
    apps = api.get("/v1/apps", **{"filter[bundleId]": BUNDLE_ID})["data"]
    if not apps:
        sys.exit(f"No app with bundle ID {BUNDLE_ID} in App Store Connect.")
    app = apps[0]
    log(f"App: {app['attributes']['name']} ({app['id']})")
    return app


def state(v):
    return v["attributes"].get("appVersionState") or v["attributes"].get("appStoreState")


def withdraw(api, app, version):
    """Takes an older version that's still waiting out of review, so this one can take its place."""
    versions = api.all(f"/v1/apps/{app['id']}/appStoreVersions", **{"filter[platform]": "IOS"})
    waiting = next((v for v in versions if state(v) == "WAITING_FOR_REVIEW" and v["attributes"]["versionString"] != version), None)
    if not waiting:
        log("No older version is waiting for review: nothing to withdraw.")
        return
    for s in api.all("/v1/reviewSubmissions", **{"filter[app]": app["id"], "filter[platform]": "IOS",
                                                 "filter[state]": "WAITING_FOR_REVIEW"}):
        api.patch("reviewSubmissions", s["id"], {"canceled": True})
    for _ in range(40):
        now = state(api.get(f"/v1/appStoreVersions/{waiting['id']}")["data"])
        if now in EDITABLE:
            log(f"Version {waiting['attributes']['versionString']} is out of review ({now}).")
            return
        time.sleep(15)
    sys.exit(f"Version {waiting['attributes']['versionString']} is still {now}: run again in a few minutes.")


def app_store_version(api, app, version):
    versions = api.all(f"/v1/apps/{app['id']}/appStoreVersions", **{"filter[platform]": "IOS"})
    for v in versions:
        if v["attributes"]["versionString"] == version and state(v) not in EDITABLE:
            log(f"Version {version} is already {state(v)}: nothing to change.")
            return v, False
    editable = next((v for v in versions if state(v) in EDITABLE), None)
    attributes = {"releaseType": "AFTER_APPROVAL", "copyright": f"{time.gmtime().tm_year} Nickolay Litvinov"}
    if editable:
        if editable["attributes"]["versionString"] != version:
            attributes["versionString"] = version
        api.patch("appStoreVersions", editable["id"], attributes)
        log(f"Using App Store version {version} ({editable['id']}).")
        return editable, True
    # Apple keeps one version in progress at a time.
    busy = next((v for v in versions if state(v) not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE",
                                                         "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE")), None)
    if busy:
        sys.exit(f"Version {busy['attributes']['versionString']} is {state(busy)}: {version} can only be made once it's out or withdrawn.")
    v = api.create("appStoreVersions", {"platform": "IOS", "versionString": version, **attributes},
                   {"app": rel("apps", app["id"])})
    log(f"Created App Store version {version}.")
    return v, True


def listing(api, version):
    """The text of every language. Returns each language's localization, English first."""
    existing = {l["attributes"]["locale"]: l
                for l in api.all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")}
    locs = {}
    for locale in LOCALES:
        attributes = {"description": text("description", locale), "keywords": text("keywords", locale),
                      "promotionalText": text("promotional_text", locale), "supportUrl": SUPPORT_URL, "marketingUrl": SITE}
        attributes = {k: v for k, v in attributes.items() if v}

        def save():
            if locale in existing:
                api.patch("appStoreVersionLocalizations", existing[locale]["id"], attributes)
                return existing[locale]
            return api.create("appStoreVersionLocalizations", {"locale": locale, **attributes},
                              {"appStoreVersion": rel("appStoreVersions", version["id"])})
        try:
            locs[locale] = save()
        except APIError as e:
            # Apple's help says both "100 characters" and "100 bytes"; it matters outside the Latin alphabet.
            shorter = within_bytes(attributes["keywords"])
            if "keywords" not in str(e.errors).lower() or shorter == attributes["keywords"]:
                raise
            attributes["keywords"] = shorter
            locs[locale] = save()
            log(f"  ({locale}: keywords cut to 100 bytes)")
    log(f"Listing text set in {len(locs)} languages: {', '.join(locs)}.")
    return locs


def app_info(api, app):
    infos = api.all(f"/v1/apps/{app['id']}/appInfos")
    info = next((i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState"))
                 not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO")), infos[0])
    api.patch("appInfos", info["id"], relationships={
        "primaryCategory": rel("appCategories", "PRODUCTIVITY"),
        "secondaryCategory": rel("appCategories", "UTILITIES"),
    })
    locs = {l["attributes"]["locale"]: l for l in api.all(f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
    for locale in LOCALES:
        # At most 30 characters, and no other app may already use it.
        name = text("name", locale)
        attributes = {"subtitle": text("subtitle", locale), "privacyPolicyUrl": PRIVACY_URL}
        loc = locs.get(locale)
        try:
            if not loc:
                api.create("appInfoLocalizations", {"locale": locale, "name": name, **attributes},
                           {"appInfo": rel("appInfos", info["id"])})
                continue
            api.patch("appInfoLocalizations", loc["id"], attributes)
            if loc["attributes"].get("name") != name:
                api.patch("appInfoLocalizations", loc["id"], {"name": name})
        except APIError as e:
            # Most likely another app has the name: say so and carry on with the rest.
            todo.append(f"App Store name or subtitle in {locale}: Apple didn't accept \"{name}\" ({e}). It may be taken; "
                        f"pick another in AppStore/{locale}/name.txt.")
    log("Category (Productivity, Utilities), names, subtitles and privacy policy link set.")
    try:
        api.patch("apps", app["id"], {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})
    except APIError as e:
        log(f"  (content rights not set: {e})")
    return info


def age_rating(api, info):
    decl = api.get(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
    none = "NONE"
    attributes = {
        "alcoholTobaccoOrDrugUseOrReferences": none, "contests": none, "gamblingSimulated": none,
        "gunsOrOtherWeapons": none, "horrorOrFearThemes": none, "matureOrSuggestiveThemes": none,
        "medicalOrTreatmentInformation": none, "profanityOrCrudeHumor": none,
        "sexualContentGraphicAndNudity": none, "sexualContentOrNudity": none,
        "violenceCartoonOrFantasy": none, "violenceRealistic": none,
        "violenceRealisticProlongedGraphicOrSadistic": none,
        "gambling": False, "lootBox": False, "unrestrictedWebAccess": False,
        "advertising": True, "ageAssurance": False, "healthOrWellnessTopics": False,
        "messagingAndChat": False, "parentalControls": False, "userGeneratedContent": False,
    }
    # Questions differ between API versions: drop any this one doesn't know and try again.
    for _ in range(len(attributes)):
        try:
            api.patch("ageRatingDeclarations", decl["id"], attributes)
            log("Age rating set: no objectionable content (4+).")
            return
        except APIError as e:
            unknown = [k for k in attributes for err in e.errors
                       if k in (err.get("detail", "") + json.dumps(err.get("source", {})))]
            if not unknown:
                raise
            for k in unknown:
                attributes.pop(k, None)
    todo.append("Age rating: answer the questions under App Information > Age Rating.")


def free_everywhere(api, app):
    try:
        has_price = bool(api.get(f"/v1/apps/{app['id']}/appPriceSchedule", include="manualPrices").get("included"))
    except APIError:
        has_price = False
    if has_price:
        log("Price already set.")
    else:
        points = api.all(f"/v1/apps/{app['id']}/appPricePoints", **{"filter[territory]": "USA"})
        free = next(p for p in points if float(p["attributes"]["customerPrice"]) == 0)
        api.create("appPriceSchedules", relationships={
            "app": rel("apps", app["id"]),
            "baseTerritory": rel("territories", "USA"),
            "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]},
        }, included=[{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": rel("appPricePoints", free["id"])}}])
        log("Price set: Free.")
    try:
        api.get(f"/v1/apps/{app['id']}/appAvailabilityV2")
        log("Availability already set.")
    except APIError:
        territories = api.all("/v1/territories")
        api.create("appAvailabilities", {"availableInNewTerritories": True}, {
            "app": rel("apps", app["id"]),
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t['id']}}}"} for t in territories]},
        }, included=[{"type": "territoryAvailabilities", "id": f"${{{t['id']}}}", "attributes": {"available": True},
                      "relationships": {"territory": rel("territories", t["id"])}} for t in territories], version="v2")
        log(f"Available in all {len(territories)} countries and regions.")


def attach_build(api, app, version, version_string, wait_minutes=0):
    deadline = time.time() + wait_minutes * 60
    while True:
        builds = api.get("/v1/builds", **{
            "filter[app]": app["id"], "filter[preReleaseVersion.version]": version_string,
            "filter[preReleaseVersion.platform]": "IOS", "filter[processingState]": "VALID",
            "sort": "-uploadedDate", "limit": 1,
        })["data"]
        if builds or time.time() > deadline:
            break
        log(f"Waiting for a processed build of {version_string}...")
        time.sleep(60)
    if not builds:
        todo.append(f"No processed build of {version_string} yet: wait for the TestFlight upload to finish processing, then run again.")
        return None
    build = builds[0]
    api.call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": build["id"]}})
    log(f"Build {build['attributes']['version']} attached.")
    return build


def screenshots(api, locs):
    folder = ROOT / "AppStore" / "screenshots"
    if not folder.exists():
        log("No screenshots folder: screenshots left as they are.")
        return
    for locale, loc in locs.items():
        own = folder if locale == LOCALE else folder / locale
        if own.exists():
            upload_screenshots(api, locale, loc, own)


def upload_screenshots(api, locale, loc, folder):
    sets = {s["attributes"]["screenshotDisplayType"]: s
            for s in api.all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")}
    for device, display in SCREENSHOT_TYPES.items():
        files = sorted(f for f in (folder / device).glob("*") if f.suffix in (".png", ".jpg"))[:10]
        if not files:
            continue
        shot_set = sets.get(display) or api.create("appScreenshotSets", {"screenshotDisplayType": display},
                                                   {"appStoreVersionLocalization": rel("appStoreVersionLocalizations", loc["id"])})
        for old in api.all(f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots"):
            api.call("DELETE", f"/v1/appScreenshots/{old['id']}")
        for path in files:
            data = path.read_bytes()
            shot = api.create("appScreenshots", {"fileName": path.name, "fileSize": len(data)},
                              {"appScreenshotSet": rel("appScreenshotSets", shot_set["id"])})
            for op in shot["attributes"]["uploadOperations"]:
                chunk = data[op["offset"]:op["offset"] + op["length"]]
                headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
                r = requests.request(op["method"], op["url"], data=chunk, headers=headers, timeout=120)
                r.raise_for_status()
            api.patch("appScreenshots", shot["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()})
        log(f"{locale}: {len(files)} {device} screenshots uploaded.")


def review_details(api, version):
    try:
        detail = api.get(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")["data"]
    except APIError:
        detail = None
    current = (detail or {}).get("attributes", {}) or {}
    wanted = {
        "contactFirstName": os.environ.get("REVIEW_FIRST_NAME", ""),
        "contactLastName": os.environ.get("REVIEW_LAST_NAME", ""),
        "contactEmail": os.environ.get("REVIEW_EMAIL", ""),
        "contactPhone": os.environ.get("REVIEW_PHONE", ""),
    }
    # Only fill what's empty: anything typed on the website wins.
    attributes = {k: v for k, v in wanted.items() if v and not current.get(k)}
    attributes["demoAccountRequired"] = False
    if not current.get("notes") or current["notes"] == OLD_NOTES:
        attributes["notes"] = NOTES
    merged = {**current, **attributes}
    missing = [label for key, label in [("contactFirstName", "first name"), ("contactLastName", "last name"),
                                        ("contactEmail", "email"), ("contactPhone", "phone number")] if not merged.get(key)]
    if missing:
        # Apple refuses any change here until the email and phone number are both given.
        todo.append("App Review contact: add your " + ", ".join(missing) + " (version page > App Review Information), "
                    "or run the App Store workflow with them filled in.")
        return
    if detail:
        api.patch("appStoreReviewDetails", detail["id"], attributes)
    else:
        api.create("appStoreReviewDetails", attributes, {"appStoreVersion": rel("appStoreVersions", version["id"])})
    log("App Review contact details set.")


def purchases_to_review(api, app):
    """The newest version of each in-app purchase Apple hasn't approved yet."""
    found = []
    for p in api.all(f"/v1/apps/{app['id']}/inAppPurchasesV2"):
        versions = api.all(f"/v2/inAppPurchases/{p['id']}/versions")
        newest = max(versions, key=lambda v: v["attributes"].get("version") or 0, default=None)
        now = newest["attributes"]["state"] if newest else "no version"
        log(f"Purchase {p['attributes']['name']}: {now}.")
        if newest and now in ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED", "DEVELOPER_REJECTED"):
            found.append(newest["id"])
    return found


def submit(api, app, version):
    existing = api.all("/v1/reviewSubmissions", **{"filter[app]": app["id"], "filter[platform]": "IOS",
                                                   "filter[state]": "READY_FOR_REVIEW"})
    submission = existing[0] if existing else api.create("reviewSubmissions", {"platform": "IOS"}, {"app": rel("apps", app["id"])})
    # The purchases go along: Apple tries them in the app, and a first one is only reviewed with a version.
    items = [("appStoreVersion", "appStoreVersions", version["id"])]
    items += [("inAppPurchaseVersion", "inAppPurchaseVersions", i) for i in purchases_to_review(api, app)]
    for name, type_, id_ in items:
        try:
            api.create("reviewSubmissionItems", relationships={
                "reviewSubmission": rel("reviewSubmissions", submission["id"]), name: rel(type_, id_)})
            log(f"Added to the submission: {name}.")
        except APIError as e:
            if "already" not in str(e).lower():
                raise
            log(f"Already in the submission: {name}.")
    api.patch("reviewSubmissions", submission["id"], {"submitted": True})
    log("Submitted for App Review. It goes live automatically once approved.")


def main():
    want_submit = "--submit" in sys.argv
    api = ASC()
    version_string = project_version()
    app = find_app(api)
    if "--withdraw" in sys.argv:
        withdraw(api, app, version_string)
    version, editable = app_store_version(api, app, version_string)
    if editable:
        locs = listing(api, version)
        info = app_info(api, app)
        age_rating(api, info)
        free_everywhere(api, app)
        build = attach_build(api, app, version, version_string,
                             wait_minutes=int(os.environ.get("WAIT_FOR_BUILD_MINUTES", "0")) if want_submit else 0)
        screenshots(api, locs)
        review_details(api, version)
        privacy = "App Privacy (only on the website): declare the button counts and Google ads as described in README.md > Publish."
        if not (want_submit and build):
            todo.append(privacy)
            if not want_submit:
                todo.append("Then run the App Store workflow with \"submit\" checked.")
        else:
            try:
                submit(api, app, version)
            except APIError as e:
                todo.append(privacy)
                log(f"\nApple didn't accept the submission yet: {e}")
                for err in e.errors:
                    for item in (err.get("meta", {}) or {}).get("associatedErrors", {}).values():
                        for sub in item:
                            log(f"  - {sub.get('detail') or sub.get('title')}")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    lines = ["### Left to do in App Store Connect"] + [f"- {t}" for t in todo] if todo else ["### Nothing left to do"]
    log("\n" + "\n".join(lines))
    if summary:
        with open(summary, "a") as f:
            f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
