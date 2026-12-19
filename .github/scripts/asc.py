#!/usr/bin/env python3
"""App Store Connect automation for Lisan (run by .github/workflows/ios.yml).

  asc.py prepare             register the bundle IDs if needed and check that the app record exists
  asc.py status              list the builds on App Store Connect
  asc.py distribute BUILD    wait for BUILD to finish processing, then publish it on TestFlight: an internal
                             "My Devices" group with the whole team (no review), and, when a review contact
                             is set, a "Testers" group with a public link plus Beta App Review.

Credentials come from GitHub Actions secrets:
  ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8      App Store Connect API key (Admin role)
  REVIEW_FIRST_NAME, REVIEW_LAST_NAME, REVIEW_PHONE, REVIEW_EMAIL   contact Apple's beta reviewers can reach
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = "site.mamar.lisan"
KEYBOARD_ID = "site.mamar.lisan.keyboard"
APP_NAME = "Lisan – Translate Keyboard"
SKU = "lisan-keyboard"
GROUP_NAME = "Testers"
DESC_EN = ("Lisan is a keyboard that translates while you type. Pick the language you type in and the language "
           "they read, choose a tone, and type normally in any app: the translation goes straight into your message.")
REVIEW_NOTES = (
    "Lisan is a custom keyboard (keyboard extension) that translates what the user types.\n"
    "HOW TO TEST: open Lisan, follow the setup (Settings > Lisan > Keyboards > turn on Lisan and Allow Full Access). "
    "Then in Messages or Notes hold the globe key, pick Lisan, and type in English: the Arabic translation appears in the bar "
    "above the keys and in the text field. The app's Try it screen shows the same translation without switching keyboards.\n"
    "FULL ACCESS is used only to reach our translation server over the network (plus copy/paste and haptics). The keyboard works "
    "without Full Access as a normal keyboard, and can use Apple's on-device translation. Only text typed with translation on is "
    "sent, it is not stored, and no account is needed."
)


def log(*a):
    print(*a, flush=True)


def fail(msg):
    print(f"::error::{msg}", flush=True)
    sys.exit(1)


def token():
    key = os.environ.get("ASC_KEY_P8", "").strip()
    if "BEGIN PRIVATE KEY" not in key:
        fail("ASC_KEY_P8 must be the full contents of the AuthKey_XXXX.p8 file (including the BEGIN/END lines).")
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip(), "typ": "JWT"},
    )


def raw(method, path, body=None):
    """One App Store Connect request with retries; returns the response (never fails on HTTP status)."""
    url = path if path.startswith("http") else API + path
    r = None
    for attempt in range(6):  # network blips (DNS, resets) and Apple 429/5xx are retried with backoff
        try:
            r = requests.request(method, url, headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"},
                                 data=json.dumps(body) if body is not None else None, timeout=60)
            if r.status_code not in (429, 500, 502, 503, 504):
                break
            log(f"  Apple answered {r.status_code}, retrying…")
        except requests.RequestException as e:
            log(f"  network error ({type(e).__name__}), retrying…")
        time.sleep(min(60, 5 * 2 ** attempt))
    if r is None:
        fail(f"{method} {path}: no answer from App Store Connect after several tries")
    return r


def call(method, path, body=None, ok=(200, 201, 204), quiet_codes=()):
    r = raw(method, path, body)
    if r.status_code in quiet_codes:
        return None
    if r.status_code not in ok:
        fail(f"{method} {path} → {r.status_code}: {r.text[:600]}")
    return r.json() if r.text else {}




def contact():
    c = {
        "contactFirstName": os.environ.get("REVIEW_FIRST_NAME", "").strip(),
        "contactLastName": os.environ.get("REVIEW_LAST_NAME", "").strip(),
        "contactPhone": os.environ.get("REVIEW_PHONE", "").strip(),
        "contactEmail": os.environ.get("REVIEW_EMAIL", "").strip(),
    }
    return c if all(c.values()) else None


def find_app():
    d = call("GET", f"/apps?filter[bundleId]={BUNDLE_ID}&limit=5")
    apps = [a for a in d.get("data", []) if a["attributes"].get("bundleId") == BUNDLE_ID]
    return apps[0]["id"] if apps else None


def ensure_bundle(identifier, name):
    d = call("GET", f"/bundleIds?filter[identifier]={identifier}&limit=20")
    if any(b["attributes"]["identifier"] == identifier for b in d.get("data", [])):
        log(f"Bundle ID {identifier} already registered")
        return
    call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})
    log(f"Registered bundle ID {identifier}")


def prepare():
    ensure_bundle(BUNDLE_ID, "Lisan")
    ensure_bundle(KEYBOARD_ID, "Lisan Keyboard")
    if not find_app():
        fail("The app record does not exist yet (Apple does not allow creating it by API). In App Store Connect: Apps → + → "
             f"New App · Platform iOS · Name «{APP_NAME}» (any free name works) · Primary language English (U.S.) · "
             f"Bundle ID {BUNDLE_ID} · SKU {SKU} · Full access. Then run this workflow again.")
    log("App record found")


def list_builds(app_id, limit=10):
    d = call("GET", f"/builds?filter[app]={app_id}&sort=-uploadedDate&limit={limit}&fields[builds]=version,processingState,uploadedDate,expired")
    return [b["attributes"] | {"id": b["id"]} for b in d.get("data", [])]


def status():
    app_id = find_app() or fail("App record not found.")
    builds = list_builds(app_id, 20)
    log(f"App {app_id}: {len(builds)} build(s) on App Store Connect")
    for b in builds:
        log(f"  build {b['version']}: {b['processingState']}  uploaded {b.get('uploadedDate')}  expired={b.get('expired')}")


def wait_for_build(app_id, version):
    log(f"Waiting for build {version} to finish processing…")
    deadline = time.time() + 60 * 60
    while time.time() < deadline:
        d = call("GET", f"/builds?filter[app]={app_id}&filter[version]={version}&limit=1")
        if d.get("data"):
            b = d["data"][0]
            state = b["attributes"].get("processingState")
            log(f"  build {version}: {state}")
            if state == "VALID":
                return b["id"]
            if state in ("FAILED", "INVALID"):
                fail(f"Build {version} processing {state}. Apple emails the account holder the reason.")
        time.sleep(30)
    fail(f"Build {version} was not processed within 60 min. Run the workflow with mode=distribute and build={version} to retry.")


def ensure_beta_info(app_id):
    d = call("GET", f"/apps/{app_id}/betaAppLocalizations?limit=50")
    have = {x["attributes"]["locale"]: x["id"] for x in d.get("data", [])}
    c = contact()
    attrs = {"description": DESC_EN}
    if os.environ.get("PRIVACY_URL", "").strip():
        attrs["privacyPolicyUrl"] = os.environ["PRIVACY_URL"].strip()
    if c:
        attrs["feedbackEmail"] = c["contactEmail"]
    if "en-US" in have:
        call("PATCH", f"/betaAppLocalizations/{have['en-US']}",
             {"data": {"type": "betaAppLocalizations", "id": have["en-US"], "attributes": attrs}})
    else:
        call("POST", "/betaAppLocalizations", {"data": {"type": "betaAppLocalizations",
             "attributes": {"locale": "en-US", **attrs},
             "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}, ok=(201,), quiet_codes=(409,))
    d = call("GET", f"/apps/{app_id}/betaAppReviewDetail")
    rid = d["data"]["id"]
    review = {"notes": REVIEW_NOTES, "demoAccountRequired": False}
    if c:
        review.update(c)
    call("PATCH", f"/betaAppReviewDetails/{rid}", {"data": {"type": "betaAppReviewDetails", "id": rid, "attributes": review}})


def ensure_group(app_id):
    d = call("GET", f"/apps/{app_id}/betaGroups?limit=50")
    for g in d.get("data", []):
        a = g["attributes"]
        if a.get("name") == GROUP_NAME and not a.get("isInternalGroup"):
            if not a.get("publicLinkEnabled"):
                call("PATCH", f"/betaGroups/{g['id']}", {"data": {"type": "betaGroups", "id": g["id"],
                     "attributes": {"publicLinkEnabled": True, "publicLinkLimitEnabled": False}}})
            return g["id"]
    g = call("POST", "/betaGroups", {"data": {"type": "betaGroups",
             "attributes": {"name": GROUP_NAME, "publicLinkEnabled": True, "publicLinkLimitEnabled": False, "feedbackEnabled": True},
             "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}, ok=(201,))
    return g["data"]["id"]


def ensure_internal_group(app_id):
    """An internal TestFlight group: no Apple review, every team member gets each build as soon as it's processed."""
    d = call("GET", f"/apps/{app_id}/betaGroups?limit=50")
    for g in d.get("data", []):
        if g["attributes"].get("isInternalGroup"):
            return g["id"]
    g = call("POST", "/betaGroups", {"data": {"type": "betaGroups",
             "attributes": {"name": "My Devices", "isInternalGroup": True, "hasAccessToAllBuilds": True},
             "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}, ok=(201,), quiet_codes=(409, 422))
    if not g:
        log("::warning::Could not create the internal TestFlight group by API; create one called My Devices in App Store Connect → TestFlight.")
        return None
    log("Created internal TestFlight group My Devices")
    return g["data"]["id"]


def add_team_to_group(group_id):
    """Adds every App Store Connect user of the team (the account owner included) as an internal tester."""
    d = call("GET", "/users?limit=200", quiet_codes=(403,))
    if not d:
        log("::warning::The API key can't list team users (it needs the Admin role); add yourself to the internal group in App Store Connect.")
        return []
    added = []
    for u in d.get("data", []):
        a = u["attributes"]
        email = a.get("username") or ""
        if "@" not in email:
            continue
        call("POST", "/betaTesters", {"data": {"type": "betaTesters",
             "attributes": {"email": email, "firstName": a.get("firstName") or "", "lastName": a.get("lastName") or ""},
             "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group_id}]}}}},
             ok=(201,), quiet_codes=(409, 422))
        added.append(email)
    log(f"Internal testers: {len(added)} team member(s)")
    return added


def distribute(version):
    app_id = find_app() or fail("App record not found — run `prepare` first.")
    build_id = wait_for_build(app_id, version)
    ensure_beta_info(app_id)
    call("POST", "/betaBuildLocalizations", {"data": {"type": "betaBuildLocalizations",
         "attributes": {"locale": "en-US", "whatsNew": "Turn on the Lisan keyboard, then type in English and send in Arabic. Try the tones."},
         "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}}, ok=(201,), quiet_codes=(409,))

    lines = [f"## Lisan — build {version}", ""]
    internal = ensure_internal_group(app_id)
    if internal:
        call("POST", f"/betaGroups/{internal}/relationships/builds",
             {"data": [{"type": "builds", "id": build_id}]}, ok=(204,), quiet_codes=(409, 422))
        testers = add_team_to_group(internal)
        lines += ["**Internal testing (no Apple review):** open the TestFlight app on the iPhone signed in with your "
                  "App Store Connect Apple ID; Lisan shows up there within a few minutes.",
                  f"Team members added: {len(testers)}", ""]

    if contact():
        group_id = ensure_group(app_id)
        call("POST", f"/betaGroups/{group_id}/relationships/builds",
             {"data": [{"type": "builds", "id": build_id}]}, ok=(204,), quiet_codes=(409,))
        r = call("POST", "/betaAppReviewSubmissions", {"data": {"type": "betaAppReviewSubmissions",
                 "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}}, ok=(201,), quiet_codes=(409, 422))
        log("Submitted for Beta App Review" if r else "Build already submitted / approved for beta testing")
        link = call("GET", f"/betaGroups/{group_id}")["data"]["attributes"].get("publicLink")
        log(f"PUBLIC TESTFLIGHT LINK: {link}")
        lines += [f"**Public link (works once Apple approves the beta review):** {link}", ""]
    else:
        log("No beta review contact set, so no public link this time (internal testing only).")

    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as f:
            f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "prepare":
        prepare()
    elif cmd == "status":
        status()
    elif cmd == "distribute" and len(sys.argv) > 2:
        distribute(sys.argv[2])
    else:
        fail(__doc__)
