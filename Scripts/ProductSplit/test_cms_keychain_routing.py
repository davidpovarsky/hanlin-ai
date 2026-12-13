"""CMS keychain routing through the real original preparation functions.

Only Apple/native boundaries are fixtures. Genuine cryptography creates a
test-only certificate/P12, and the original certificate functions parse them.
A missing dependency fails import; there is no module substitute or skip.
No security, Xcode, compiler, network, or old test method is executed.
Synthetic CMS bytes are not native signature or keychain acceptance.
"""
from collections import Counter
from contextlib import ExitStack, redirect_stdout
from datetime import datetime, timedelta, timezone
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import plistlib
import pwd
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import patch
import urllib.request
import uuid
import zipfile

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.serialization.pkcs12 import serialize_key_and_certificates
from cryptography.x509.oid import NameOID

import audit_release_resources as audit
import prepare_signed_products as prepare
import resolve_signing_profiles as resolver
import signing_profile_preflight as preflight


class CMSKeychainRoutingTests(unittest.TestCase):
    def prepare_case(self, mode, fail_stage=None):
        with tempfile.TemporaryDirectory(prefix="cms-routing-fixture-") as directory:
            root = Path(directory)
            home, temporary = root / "home", root / "temporary"
            home.mkdir()
            temporary.mkdir()
            (root / "build").mkdir()
            selected_keychain = home / "selected signing keychain.keychain-db"
            selected_keychain.write_bytes(b"unchanged-existing-keychain-fixture")
            team = "TESTTEAM01"
            private_key = ec.generate_private_key(ec.SECP256R1())
            subject = x509.Name([
                x509.NameAttribute(NameOID.COMMON_NAME, "Apple Distribution: CMS routing fixture"),
                x509.NameAttribute(NameOID.ORGANIZATIONAL_UNIT_NAME, team),
            ])
            now = datetime.now(timezone.utc)
            certificate_object = (x509.CertificateBuilder().subject_name(subject)
                .issuer_name(subject).public_key(private_key.public_key())
                .serial_number(x509.random_serial_number())
                .not_valid_before(now - timedelta(days=1))
                .not_valid_after(now + timedelta(days=2))
                .sign(private_key, hashes.SHA256()))
            certificate = certificate_object.public_bytes(serialization.Encoding.DER)
            certificate_sha = hashlib.sha256(certificate).hexdigest()
            identity = certificate_object.fingerprint(hashes.SHA1()).hex().upper()
            p12 = serialize_key_and_certificates(
                b"cms-routing-fixture", private_key, certificate_object, None,
                serialization.BestAvailableEncryption(b"fixture-password"))
            rows = list(audit.ROLES)
            profiles, by_raw, by_id = {}, {}, {}
            for index, (role, bundle, _, source) in enumerate(rows):
                entitlements = root / source
                entitlements.parent.mkdir(parents=True, exist_ok=True)
                entitlements.write_bytes(plistlib.dumps({}))
                profile_id = "profile-" + str(index)
                raw = ("synthetic-cms:" + bundle).encode()
                payload = {
                    "UUID": str(uuid.UUID(int=index + 1)).upper(),
                    "TeamIdentifier": [team], "ApplicationIdentifierPrefix": [team],
                    "ExpirationDate": datetime(2099, 1, 1), "Platform": ["iOS"],
                    "DeveloperCertificates": [certificate],
                    "Entitlements": {"application-identifier": team + "." + bundle,
                                     "get-task-allow": False},
                }
                profiles[bundle] = {"uuid": payload["UUID"], "content": raw,
                                    "decoded": payload, "profile_id": profile_id}
                by_raw[raw] = payload
                by_id[profile_id] = bundle
            native_calls, cms_calls, decoder_keywords, api_calls = [], [], [], []
            unexpected, failed, product_archive = [], [], [False]

            def reject(message):
                unexpected.append(message)
                raise AssertionError(message)

            def api(path, params=None):
                api_calls.append((path, params))
                if path == "/v1/certificates":
                    return {"data": [{"id": "certificate-fixture", "attributes": {
                        "certificateType": "DISTRIBUTION",
                        "certificateContent": base64.b64encode(certificate).decode()}}]}
                if path == "/v1/bundleIds":
                    bundle = params["filter[identifier]"]
                    self.assertIn(bundle, profiles)
                    return {"data": [{"id": profiles[bundle]["profile_id"], "attributes": {
                        "identifier": bundle, "platform": "IOS"}}]}
                if path.startswith("/v1/bundleIds/") and path.endswith("/profiles"):
                    identifier = path.split("/")[3]
                    self.assertIn(identifier, by_id)
                    return {"data": [{"id": identifier, "attributes": {
                        "profileType": "IOS_APP_STORE", "profileState": "ACTIVE"}}]}
                if path.startswith("/v1/profiles/"):
                    item = profiles[by_id[path.rsplit("/", 1)[1]]]
                    return {"data": {"attributes": {
                        "profileType": "IOS_APP_STORE", "profileState": "ACTIVE",
                        "profileContent": base64.b64encode(item["content"]).decode()}}}
                return reject("Unexpected Apple boundary: " + path)

            original_resolve = resolver.resolve_profile

            def injected_api(*args, **kwargs):
                # Retain the original decode_content default on the None/P12 path.
                decoder_keywords.append(dict(kwargs))
                return original_resolve(*args, get=api,
                                        create=lambda *a: reject("Unexpected profile creation"),
                                        **kwargs)

            def native(argv, **kwargs):
                argv = [str(value) for value in argv]
                native_calls.append((argv, dict(kwargs)))
                if argv[:4] == ["security", "cms", "-D", "-i"]:
                    path = Path(argv[4])
                    if path.name == "input.mobileprovision":
                        stage, timeout, checked = "resolver", 20, False
                    elif "profile-discovery" in path.parts:
                        stage, timeout, checked = "discovery", None, True
                    elif home in path.parents:
                        stage = "readback-export" if product_archive[0] else "readback-initial"
                        timeout, checked = 15, False
                    else:
                        stage, timeout, checked = "export", 20, True
                    expected = ["security", "cms", "-D", "-i", str(path)]
                    if mode == "installed":
                        expected += ["-k", str(selected_keychain)]
                    if argv != expected:
                        return reject("Wrong CMS keychain route at " + stage)
                    if kwargs.get("capture_output") is not True or kwargs.get("check", False) != checked:
                        return reject("Changed original CMS subprocess options at " + stage)
                    observed_timeout = kwargs.get("timeout")
                    if (timeout is not None and observed_timeout != timeout
                            or timeout is None and not 0 < observed_timeout <= 15):
                        return reject("Changed original CMS deadline at " + stage)
                    cms_calls.append((stage, argv, dict(kwargs)))
                    if stage == fail_stage:
                        failed.append(stage)
                        if checked:
                            raise subprocess.CalledProcessError(23, argv, b"", b"fixture CMS failure")
                        return subprocess.CompletedProcess(argv, 23, b"", b"fixture CMS failure")
                    return subprocess.CompletedProcess(argv, 0, plistlib.dumps(by_raw[path.read_bytes()]), b"")
                if argv[:3] == ["/usr/bin/osascript", "-l", "JavaScript"]:
                    return subprocess.CompletedProcess(argv, 0, str(home) + "\n", "")
                if argv[:5] == ["codesign", "--display", "--entitlements", "-", "--xml"]:
                    payload = by_raw[(Path(argv[5]) / "embedded.mobileprovision").read_bytes()]
                    return subprocess.CompletedProcess(argv, 0, plistlib.dumps(payload["Entitlements"]), b"")
                if argv[:2] == ["codesign", "--display"] and argv[2].startswith("--extract-certificates="):
                    Path(argv[2].split("=", 1)[1] + "0").write_bytes(certificate)
                    return subprocess.CompletedProcess(argv, 0, b"", b"")
                if mode == "installed" and argv[:1] == ["security"]:
                    if argv == ["security", "list-keychains", "-d", "user"]:
                        output = ('"' + str(selected_keychain) + '"').encode()
                    elif argv == ["security", "find-identity", "-v", "-p", "codesigning",
                                  str(selected_keychain)]:
                        output = ('  1) ' + identity + ' "fixture"\n').encode()
                    elif argv == ["security", "find-certificate", "-a", "-p", str(selected_keychain)]:
                        output = certificate_object.public_bytes(serialization.Encoding.PEM)
                    else:
                        return reject("Unexpected installed identity boundary")
                    return subprocess.CompletedProcess(argv, 0, output, b"")
                if mode == "p12" and argv[:1] == ["security"]:
                    if argv[1:] == ["default-keychain", "-d", "user"]:
                        output = b'"/fixture/original.keychain-db"'
                    elif argv[1:] == ["list-keychains", "-d", "user"]:
                        output = b'"/fixture/original.keychain-db"'
                    elif argv[1:5] == ["find-identity", "-v", "-p", "codesigning"]:
                        output = ('  1) ' + identity + ' "fixture"\n').encode()
                    elif argv[1] in {"create-keychain", "set-keychain-settings", "unlock-keychain",
                                     "import", "set-key-partition-list", "list-keychains",
                                     "default-keychain", "delete-keychain"}:
                        output = b""
                    else:
                        return reject("Unexpected P12 native boundary")
                    return subprocess.CompletedProcess(argv, 0, output, b"")
                return reject("Unexpected native boundary: " + repr(argv))

            def run(argv, label, timeout=60, required=True):
                argv = [str(value) for value in argv]
                if argv[0] == "xcodebuild" and "-exportArchive" in argv:
                    exported = Path(argv[argv.index("-exportPath") + 1])
                    exported.mkdir(parents=True)
                    options = plistlib.loads(Path(argv[argv.index("-exportOptionsPlist") + 1]).read_bytes())
                    bundles = list(options["provisioningProfiles"])
                    if "com.itorah.hanlinminiapps" in bundles:
                        bundles.remove("com.itorah.hanlinminiapps")
                        bundles.insert(0, "com.itorah.hanlinminiapps")
                    with zipfile.ZipFile(exported / "fixture.ipa", "w") as package:
                        for index, bundle in enumerate(bundles):
                            base = "Payload/Fixture.app"
                            if index:
                                base += "/PlugIns/Fixture" + str(index) + ".appex"
                            package.writestr(base + "/Info.plist",
                                             plistlib.dumps({"CFBundleIdentifier": bundle}))
                            package.writestr(base + "/embedded.mobileprovision",
                                             profiles[bundle]["content"])
                elif argv[0] == "xcodebuild" and "archive" in argv:
                    archive = Path(argv[argv.index("-archivePath") + 1])
                    archive.mkdir(parents=True)
                    if argv[argv.index("-scheme") + 1] == "HanlinMiniApps":
                        product_archive[0] = True
                        (archive / "Info.plist").write_bytes(plistlib.dumps({
                            "ApplicationProperties": {"CFBundleIdentifier": "com.itorah.hanlinminiapps",
                                "CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "4"}}))
                elif (argv[:2] == ["codesign", "--verify"]
                      or argv[:1] == ["xcodebuild"]
                      or argv[:1] == ["xcrun"]
                      or argv[:2] == [sys.executable, "Scripts/CI/stage_a2ui_schemas.py"]):
                    pass
                else:
                    return reject("Unexpected owned-process boundary: " + repr(argv))
                return 0, "27.0\n" if argv[:4] == ["xcrun", "--sdk", "iphoneos", "--show-sdk-version"] else ""

            def owned(argv, cwd, stream, timeout):
                self.assertEqual(cwd, root)
                code, output = run(argv, "fixture", timeout)
                stream.write(output.encode())
                return code, 12345

            environment = {
                "RUNNER_TEMP": str(temporary), "SPLIT_EVIDENCE": str(root / "evidence"),
                "GITHUB_SHA": "0" * 40, "GITHUB_RUN_ID": "" if mode == "installed" else "1",
                "GITHUB_REPOSITORY": "davidpovarsky/hanlin-ai", "APPLE_TEAM_ID": team,
                "ASC_KEY_P8": "fixture-api-key-not-used", "ASC_KEY_ID": "fixture-key-id",
                "ASC_ISSUER_ID": "fixture-issuer", "APPLE_CERTIFICATE_PASSWORD": "fixture-password",
                "APPLE_CERTIFICATE_P12_B64": base64.b64encode(p12).decode(),
            }
            with ExitStack() as stack:
                stack.enter_context(patch.dict(os.environ, environment, clear=True))
                for module in (audit, prepare, resolver, preflight):
                    stack.enter_context(patch.object(module, "ROOT", root))
                stack.enter_context(patch.object(Path, "home", return_value=home))
                stack.enter_context(patch.object(pwd, "getpwuid",
                                                return_value=types.SimpleNamespace(pw_dir=str(home))))
                stack.enter_context(patch.object(subprocess, "run", side_effect=native))
                stack.enter_context(patch.object(subprocess, "Popen",
                                                side_effect=lambda *a, **k: reject("Unexpected real child")))
                stack.enter_context(patch.object(urllib.request, "urlopen",
                                                side_effect=lambda *a, **k: reject("Unexpected real network")))
                stack.enter_context(patch.object(resolver, "apple_get", side_effect=api))
                stack.enter_context(patch.object(resolver, "resolve_profile", side_effect=injected_api))
                stack.enter_context(patch.object(preflight, "profile_cms_diagnostics",
                    return_value={"status": "SYNTHETIC_NATIVE_SIGNATURE_BOUNDARY"}))
                stack.enter_context(patch.object(prepare, "run_owned_process", side_effect=owned))
                stack.enter_context(patch.object(prepare, "retain_distribution_logs", return_value=[]))
                resolve_spy = stack.enter_context(patch.object(
                    prepare, "resolve_original_profiles", wraps=resolver.resolve_original_profiles))
                receipt_spy = stack.enter_context(patch.object(
                    prepare, "installed_profile_receipt", wraps=preflight.installed_profile_receipt))
                discovery_spy = stack.enter_context(patch.object(
                    prepare, "run_profile_discovery_preflight", wraps=preflight.run_profile_discovery_preflight))
                with redirect_stdout(io.StringIO()):
                    result = (prepare.main("miniapps", identity_mode="installed",
                                          installed_keychain=str(selected_keychain), installed_identity=identity)
                              if mode == "installed" else prepare.main("miniapps"))
                state = json.loads((root / "evidence/signed-products/acceptance.json").read_text())
                helper_keywords = [call.kwargs for call in
                                   [*resolve_spy.call_args_list, *receipt_spy.call_args_list,
                                    *discovery_spy.call_args_list]]
            self.assertEqual(unexpected, [])
            self.assertEqual(state["cleanup"], "PASS")
            self.assertEqual(selected_keychain.read_bytes(), b"unchanged-existing-keychain-fixture")
            self.assertEqual(list(temporary.iterdir()), [])
            self.assertEqual(list(home.rglob("*.mobileprovision")), [])
            return {"result": result, "state": state, "cms": cms_calls, "native": native_calls,
                    "decoder_keywords": decoder_keywords, "helper_keywords": helper_keywords,
                    "failed": failed, "selected_keychain": str(selected_keychain), "api": api_calls}

    def assert_successful_routes(self, result, explicit):
        self.assertEqual(result["result"], 0)
        self.assertEqual(result["state"]["status"], "EXECUTED_PASS")
        self.assertEqual(len(result["state"]["products"][0]["profile_checks"]), 8)
        self.assertEqual(Counter(stage for stage, _, _ in result["cms"]), {
            "resolver": 13, "readback-initial": 26, "discovery": 13,
            "readback-export": 16, "export": 8})
        expected_keywords = {"cms_keychain": result["selected_keychain"]} if explicit else {}
        self.assertEqual(result["helper_keywords"], [expected_keywords] * 4)
        self.assertEqual(len(result["decoder_keywords"]), 13)
        self.assertTrue(all(("decode_content" in kwargs) == explicit
                            for kwargs in result["decoder_keywords"]))
        self.assertEqual(result["failed"], [])

    def test_installed_selection_reaches_all_four_native_cms_sites(self):
        result = self.prepare_case("installed")
        self.assert_successful_routes(result, True)
        self.assertTrue(all(argv[1] in {"cms", "list-keychains", "find-identity", "find-certificate"}
                            for argv, _ in result["native"] if argv[0] == "security"))

    def test_p12_retains_original_implicit_cms_and_decoder_defaults(self):
        result = self.prepare_case("p12")
        self.assert_successful_routes(result, False)
        self.assertTrue(all(len(argv) == 5 for _, argv, _ in result["cms"]))

    def test_native_cms_failure_stops_each_reachable_phase_without_fallback(self):
        phases = ["resolver", "readback-initial", "discovery", "readback-export", "export"]
        for phase in phases:
            with self.subTest(phase=phase):
                result = self.prepare_case("installed", fail_stage=phase)
                self.assertEqual(result["result"], 1)
                self.assertEqual(result["state"]["status"], "PREPARATION_FAILED")
                self.assertEqual(result["failed"], [phase])
                self.assertEqual(result["cms"][-1][0], phase)
                self.assertTrue(all(phases.index(stage) <= phases.index(phase)
                                    for stage, _, _ in result["cms"]))
                self.assertNotEqual(result["state"]["products"][0].get("entitlements")
                                    if result["state"]["products"] else None, "EXECUTED_PASS")
                self.assertTrue(all(argv[-2:] == ["-k", result["selected_keychain"]]
                                    for _, argv, _ in result["cms"]))


if __name__ == "__main__":
    unittest.main()
