#!/usr/bin/env python3
"""Verify uploaded TestFlight availability without changing its tester audience."""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path



BUNDLE_ID = "com.itorah.chavrusachat"
def validated_source_sha(repo: Path, explicit: str | None = None, environ=None) -> str:
    """Bind real checkout identity; local callers never pretend to be Actions."""
    environment = os.environ if environ is None else environ
    expected = explicit
    if expected is None:
        if environment.get("GITHUB_ACTIONS") != "true":
            raise ValueError("Local ASC verification requires explicit --source-sha")
        expected = environment.get("GITHUB_SHA")
    if not isinstance(expected, str) or not re.fullmatch(r"[0-9a-f]{40}", expected):
        raise ValueError("An exact source commit SHA is required")
    actual = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).strip()
    if expected != actual:
        raise ValueError("Release source SHA differs from the actual checkout")
    if environment.get("GITHUB_ACTIONS") == "true" and environment.get("GITHUB_SHA") != actual:
        raise ValueError("Actual Actions source differs from the release checkout")
    return actual


def get(path: str) -> dict:
    import jwt
    # Processing may outlive one JWT. Mint a short-lived token per request.
    now = int(time.time())
    token = jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now,
         "exp": now + 600, "aud": "appstoreconnect-v1"},
        Path(os.environ["ASC_KEY_PATH"]).read_bytes(),
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )
    request = urllib.request.Request(
        f"https://api.appstoreconnect.apple.com{path}",
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
        method="GET",
    )
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            body = response.read()
            return json.loads(body) if body else {}
    except urllib.error.HTTPError as error:
        try:
            errors = json.loads(error.read()).get("errors", [])
            details = "; ".join(f"{item.get('code')}: {item.get('detail', item.get('title', ''))}" for item in errors)
        except (ValueError, TypeError):
            details = "No JSON error details"
        raise SystemExit(f"App Store Connect GET {path.split('?')[0]}: HTTP {error.code}; {details}") from None


def groups_for_build(build_id: str) -> list[dict]:
    # Read the documented build include; there is no GET /builds/{id}/betaGroups route.
    parameters = urllib.parse.urlencode({"include": "betaGroups", "fields[betaGroups]": "name,isInternalGroup,hasAccessToAllBuilds"})
    response = get(f"/v1/builds/{build_id}?{parameters}")
    return [resource for resource in response.get("included", []) if resource["type"] == "betaGroups"]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build_number")
    parser.add_argument("--reuse-internal-audience-from", dest="audience_source")
    parser.add_argument("--source-sha", help="Actual committed source; required outside genuine GitHub Actions")
    parser.add_argument("--product", choices=("main", "miniapps"), default="main")
    parser.add_argument("--marketing-version", help="Exact MiniApps marketing version")
    parser.add_argument("--pre-release-version-id", help="Exact MiniApps App Store Connect version train")
    args = parser.parse_args(argv)
    if not args.build_number.isdigit() or (args.audience_source is not None and not args.audience_source.isdigit()):
        parser.error("Exact numeric build numbers are required")
    if args.product == "miniapps":
        if not re.fullmatch(r"[0-9]{1,20}", os.environ.get("HANLIN_EXPECTED_ASC_APP_ID", "")):
            parser.error("MiniApps verification requires an exact HANLIN_EXPECTED_ASC_APP_ID")
        if not args.marketing_version or not re.fullmatch(r"[0-9]{1,9}(?:\.[0-9]{1,9}){0,2}", args.marketing_version):
            parser.error("MiniApps verification requires a bounded numeric --marketing-version")
        if not args.pre_release_version_id or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]{0,127}", args.pre_release_version_id):
            parser.error("MiniApps verification requires an exact --pre-release-version-id")
    elif args.marketing_version is not None or args.pre_release_version_id is not None:
        parser.error("Version-train options require --product miniapps")
    try:
        source_sha = validated_source_sha(Path.cwd(), args.source_sha)
    except (ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
    build_number = args.build_number
    audience_source = args.audience_source
    expected_build_id = os.environ.get("HANLIN_EXPECTED_ASC_BUILD_ID")
    expected_app_id = os.environ.get("HANLIN_EXPECTED_ASC_APP_ID")
    bundle_id = "com.itorah.hanlinminiapps" if args.product == "miniapps" else BUNDLE_ID
    app_query = urllib.parse.urlencode({"filter[bundleId]": bundle_id, "limit": 1})
    apps = get(f"/v1/apps?{app_query}").get("data", [])
    if len(apps) != 1:
        raise SystemExit(f"Expected one App Store Connect app for {bundle_id}")
    if expected_app_id and apps[0]["id"] != expected_app_id:
        raise SystemExit("App Store Connect app ID differs from authenticated UI release proof")
    if args.product == "miniapps":
        if apps[0].get("attributes", {}).get("bundleId") != bundle_id:
            raise SystemExit("App Store Connect bundle ID differs from the selected MiniApps product")
        train_query = urllib.parse.urlencode({"fields[preReleaseVersions]": "version,platform,app", "include": "app"})
        train = get(f"/v1/preReleaseVersions/{args.pre_release_version_id}?{train_query}").get("data") or {}
        train_attributes = train.get("attributes") or {}
        train_app = ((train.get("relationships") or {}).get("app") or {}).get("data") or {}
        if (train.get("id") != args.pre_release_version_id
                or train_attributes.get("version") != args.marketing_version
                or train_attributes.get("platform") != "IOS"
                or train_app.get("id") != apps[0]["id"]):
            raise SystemExit("App Store Connect version train differs from the selected MiniApps release")

    query = urllib.parse.urlencode(
        {
            "filter[app]": apps[0]["id"],
            "filter[version]": build_number,
            "fields[builds]": "version,processingState,uploadedDate,expired" + (",preReleaseVersion" if args.product == "miniapps" else ""),
            "limit": 5,
        }
    )
    if args.product == "miniapps":
        query += "&" + urllib.parse.urlencode({"filter[preReleaseVersion]": args.pre_release_version_id,
                                           "include": "preReleaseVersion"})
    audience_groups = None
    for _ in range(40):
        builds = get(f"/v1/builds?{query}").get("data", [])
        if builds:
            if len(builds) != 1:
                raise SystemExit("Ambiguous App Store Connect build number; refusing distribution")
            if args.product == "miniapps":
                build_train = ((builds[0].get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}
                if (builds[0].get("attributes", {}).get("version") != build_number
                        or build_train.get("id") != args.pre_release_version_id):
                    raise SystemExit("App Store Connect build differs from the selected MiniApps version train")
            if expected_build_id and builds[0]["id"] != expected_build_id:
                raise SystemExit("App Store Connect build ID differs from authenticated UI release proof")
            state = builds[0]["attributes"]["processingState"]
            print(f"TestFlight build {build_number} processing state: {state}")
            if state in {"FAILED", "INVALID"} or builds[0]["attributes"].get("expired"):
                raise SystemExit("Apple rejected or expired the uploaded build")
            if state == "VALID":
                if audience_source and audience_groups is None:
                    source_query = urllib.parse.urlencode({"filter[app]": apps[0]["id"],
                                                          "filter[version]": audience_source, "limit": 5})
                    sources = get(f"/v1/builds?{source_query}").get("data", [])
                    if len(sources) != 1:
                        raise SystemExit("Expected one previous audience build for this app")
                    previous_groups = groups_for_build(sources[0]["id"])
                    audience_groups = sorted(group["id"] for group in previous_groups
                                             if group["attributes"].get("isInternalGroup") is True)
                    if not audience_groups:
                        raise SystemExit("Previous build has no assigned internal group; no audience changed")
                audience_ready = True
                if audience_source:
                    # Automatic internal distribution may become visible after VALID.
                    # Never POST an internal group: confirm its actual relationship on
                    # every iteration, even after a previous iteration saw it. The
                    # hasAccessToAllBuilds flag alone is not delivery evidence.
                    current_groups = groups_for_build(builds[0]["id"])
                    missing = sorted(set(audience_groups) - {group["id"] for group in current_groups})
                    audience_ready = not missing
                    if missing:
                        print("Waiting for existing internal audience on the processed build")
                detail = get(f"/v1/builds/{builds[0]['id']}/buildBetaDetail")["data"]["attributes"]
                internal = detail["internalBuildState"]
                print(f"TestFlight build {build_number} internal testing state: {internal}")
                if internal in {"PROCESSING_EXCEPTION", "EXPIRED", "MISSING_EXPORT_COMPLIANCE"}:
                    raise SystemExit(f"TestFlight testing unavailable: {internal}")
                ready = {"IN_BETA_TESTING"} if audience_source else {"READY_FOR_BETA_TESTING", "IN_BETA_TESTING"}
                if internal in ready and audience_ready:
                    evidence = {"appID": apps[0]["id"], "buildID": builds[0]["id"],
                                "buildNumber": build_number, "processingState": state,
                                "internalBuildState": internal,
                                "externalBuildState": detail.get("externalBuildState"),
                                "sourceSHA": source_sha}
                    if args.product == "miniapps":
                        evidence.update({"bundleID": bundle_id,
                                         "marketingVersion": train_attributes["version"],
                                         "platform": train_attributes["platform"],
                                         "preReleaseVersionID": train["id"]})
                    if audience_source:
                        print(f"Confirmed {len(audience_groups)} existing internal groups from build {audience_source}")
                        evidence["verificationSHA"] = evidence.pop("sourceSHA")
                        evidence["audienceSourceBuild"] = audience_source
                        evidence["internalBetaGroupIDs"] = audience_groups
                    if os.environ.get("BUILD_DIR"):
                        output = Path(os.environ["BUILD_DIR"]) / "logs" / "testflight-readiness.json"
                        output.parent.mkdir(parents=True, exist_ok=True)
                        output.write_text(json.dumps(evidence, indent=2) + "\n", encoding="utf-8")
                    print(json.dumps(evidence))
                    raise SystemExit(0)
        time.sleep(30)
    raise SystemExit(
        f"Build {build_number} was not ready for internal TestFlight testing within 20 minutes"
    )


if __name__ == "__main__":
    main()
