#!/usr/bin/env python3
"""Shows the in-app purchases, versions and submissions in App Store Connect and, with --create, adds Extra Tabs if it isn't there yet
(name, US price that the other countries follow, every country). Submits nothing for review.
With --picture FILE, also uploads the picture App Review wants for Extra Tabs. Same environment as asc.py."""
import hashlib
import sys
from pathlib import Path

import requests

from asc import ASC, find_app, log, rel, state

TABS = "com.nicklitvin.alarm.extratabs"
PRICE = "1.99"


def main():
    api = ASC()
    app = find_app(api)
    path = f"/v1/apps/{app['id']}/inAppPurchasesV2"
    owned = {p["attributes"]["productId"]: p for p in api.all(path)}
    if TABS not in owned and "--create" in sys.argv:
        owned[TABS] = api.create("inAppPurchases", {
            "name": "Extra Tabs", "productId": TABS, "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": False,
            "reviewNote": "Opens from \"Extra Tabs\" under New Alarm. Adds the Timers, To-Do, Notes and Calculator tabs.",
        }, {"app": rel("apps", app["id"])}, version="v2")
        log("Created Extra Tabs.")
    tabs = owned.get(TABS)
    if tabs and "--create" in sys.argv:
        fill_in(api, tabs["id"])
    for product, p in {q["attributes"]["productId"]: q for q in api.all(path)}.items():
        log(f"{product}: {p['attributes']['name']}, {p['attributes']['state']}, ${price(api, p['id'])}")
    for v in api.all(f"/v1/apps/{app['id']}/appStoreVersions"):
        log(f"{v['attributes']['platform']} {v['attributes']['versionString']}: {state(v)}")
    for r in api.all("/v1/reviewSubmissions", **{"filter[app]": app["id"]}):
        if r["attributes"]["state"] != "COMPLETE":
            kinds = [k for i in api.all(f"/v1/reviewSubmissions/{r['id']}/items") for k, x in i.get("relationships", {}).items() if x.get("data")]
            log(f"Submission for {r['attributes'].get('platform')}: {r['attributes']['state']}, {', '.join(kinds) or 'no items shown'}")


def price(api, id_):
    try:
        r = api.get(f"/v1/inAppPurchasePriceSchedules/{id_}/manualPrices", **{"include": "inAppPurchasePricePoint", "filter[territory]": "USA"})
        return next((i["attributes"]["customerPrice"] for i in r.get("included", []) if i["type"] == "inAppPurchasePricePoints"), "?")
    except Exception:
        return "not set"


def fill_in(api, id_):
    if not api.get(f"/v2/inAppPurchases/{id_}/inAppPurchaseLocalizations")["data"]:
        api.create("inAppPurchaseLocalizations", {"locale": "en-US", "name": "Extra Tabs",
                                                  "description": "Adds timers, to-dos, notes and a calculator"},  # 55 characters at most
                   {"inAppPurchaseV2": rel("inAppPurchases", id_)})
        log("Added its name.")
    if price(api, id_) == "not set":
        points = api.all(f"/v2/inAppPurchases/{id_}/pricePoints", **{"filter[territory]": "USA"})
        point = next(p for p in points if p["attributes"]["customerPrice"] == PRICE)
        api.create("inAppPurchasePriceSchedules", None, {
            "inAppPurchase": rel("inAppPurchases", id_), "baseTerritory": rel("territories", "USA"),
            "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${price}"}]},
        }, included=[{"type": "inAppPurchasePrices", "id": "${price}", "attributes": {"startDate": None},
                      "relationships": {"inAppPurchaseV2": rel("inAppPurchases", id_),
                                        "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point["id"])}}])
        log(f"Set its price to ${PRICE}.")
    try:
        api.get(f"/v2/inAppPurchases/{id_}/inAppPurchaseAvailability")
    except Exception:
        lands = [{"type": "territories", "id": t["id"]} for t in api.all("/v1/territories")]
        api.create("inAppPurchaseAvailabilities", {"availableInNewTerritories": True},
                   {"inAppPurchase": rel("inAppPurchases", id_), "availableTerritories": {"data": lands}})
        log(f"Available in {len(lands)} countries.")
    if "--picture" in sys.argv:
        upload(api, id_, Path(sys.argv[sys.argv.index("--picture") + 1]))


def upload(api, id_, file):
    data = file.read_bytes()
    shot = api.create("inAppPurchaseAppStoreReviewScreenshots", {"fileName": file.name, "fileSize": len(data)},
                      {"inAppPurchaseV2": rel("inAppPurchases", id_)})
    for op in shot["attributes"]["uploadOperations"]:
        requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]},
                         data=data[op["offset"]:op["offset"] + op["length"]], timeout=120).raise_for_status()
    api.patch("inAppPurchaseAppStoreReviewScreenshots", shot["id"],
              {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()})
    log("Uploaded its review picture.")


if __name__ == "__main__":
    main()
