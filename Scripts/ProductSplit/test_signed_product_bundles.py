"""Original IPA bundle topology and exact signing coverage regressions."""
import os
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

from prepare_signed_products import (
    exported_bundle_targets, main, selected_product_archives, selected_products_succeeded,
)
from audit_release_resources import product_roles


MAIN = "com.itorah.chavrusachat"
TRANSLATION = MAIN + ".translation-provider"
EXPECTED = {MAIN, MAIN + ".share", MAIN + ".widgets",
            MAIN + ".notification-service", TRANSLATION}


class ExportedBundleTargetsTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.app = Path(temporary.name) / "AI_Hanlin.app"
        self.bundle(self.app, MAIN)
        for name, suffix in (
            ("ChavrusaChatShare", "share"),
            ("HanlinScriptingWidgets", "widgets"),
            ("ChavrusaChatNotificationService", "notification-service"),
        ):
            self.bundle(self.app / "PlugIns" / (name + ".appex"), MAIN + "." + suffix)
        self.translation = self.app / "Extensions/ChavrusaChatTranslationProvider.appex"
        self.bundle(self.translation, TRANSLATION)

    def bundle(self, path, identity):
        path.mkdir(parents=True, exist_ok=True)
        (path / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": identity}))

    def test_original_ipa_includes_extensionkit_and_plugin_extensions(self):
        observed = exported_bundle_targets(self.app, EXPECTED)
        self.assertEqual(set(observed), EXPECTED)
        self.assertEqual(observed[MAIN], self.app)
        self.assertEqual(observed[TRANSLATION], self.translation)
        for identity in EXPECTED - {MAIN, TRANSLATION}:
            self.assertEqual(observed[identity].parent, self.app / "PlugIns")

    def test_missing_extensionkit_identity_is_rejected(self):
        (self.translation / "Info.plist").unlink()
        self.translation.rmdir()
        with self.assertRaisesRegex(RuntimeError, "missing=.*translation-provider"):
            exported_bundle_targets(self.app, EXPECTED)

    def test_unexpected_extension_is_rejected(self):
        self.bundle(self.app / "Extensions/Unexpected.appex", MAIN + ".unexpected")
        with self.assertRaisesRegex(RuntimeError, "unexpected=.*unexpected"):
            exported_bundle_targets(self.app, EXPECTED)

    def test_duplicate_identity_across_containers_is_rejected(self):
        self.bundle(self.app / "PlugIns/DuplicateTranslation.appex", TRANSLATION)
        with self.assertRaisesRegex(RuntimeError, "Duplicate signed bundle identity"):
            exported_bundle_targets(self.app, EXPECTED)

    def test_extension_cannot_duplicate_main_application_identity(self):
        self.bundle(self.app / "Extensions/DuplicateMain.appex", MAIN)
        with self.assertRaisesRegex(RuntimeError, "Duplicate signed bundle identity"):
            exported_bundle_targets(self.app, EXPECTED)

    def test_miniapps_app_only_cannot_satisfy_source_extension_coverage(self):
        app = self.app.parent / "HanlinMiniApps.app"
        identity = "com.itorah.hanlinminiapps"
        self.bundle(app, identity)
        required = {row[1] for row in product_roles("miniapps")}
        expected = {identity, identity + ".widgets", identity + ".share",
                    identity + ".translation-provider", identity + ".notification-service",
                    identity + ".keyboard", identity + ".notification-content", identity + ".camera-capture"}
        self.assertEqual(required, expected)
        with self.assertRaisesRegex(RuntimeError, "missing="):
            exported_bundle_targets(app, required)
        for name, suffix, container in (
            ("HanlinMiniAppsWidgets", "widgets", "PlugIns"),
            ("HanlinMiniAppsShare", "share", "PlugIns"),
            ("HanlinMiniAppsNotificationService", "notification-service", "PlugIns"),
            ("HanlinMiniAppsTranslationProvider", "translation-provider", "Extensions"),
            ("HanlinMiniAppsKeyboard", "keyboard", "PlugIns"),
            ("HanlinMiniAppsNotificationContent", "notification-content", "PlugIns"),
            ("HanlinMiniAppsCameraCapture", "camera-capture", "Extensions"),
        ):
            self.bundle(app / container / (name + ".appex"), identity + "." + suffix)
        self.assertEqual(set(exported_bundle_targets(app, required)), expected)

    def test_archive_selection_keeps_paired_default_and_exact_mini_coverage(self):
        self.assertEqual(selected_product_archives(), (
            ("miniapps", "HanlinMiniApps", "com.itorah.hanlinminiapps"),
            ("ai", "AI_HLY", MAIN),
        ))
        selected = selected_product_archives("miniapps")
        self.assertEqual(selected, (("miniapps", "HanlinMiniApps", "com.itorah.hanlinminiapps"),))
        required = {row[1] for role, _, _ in selected for row in product_roles(role)}
        self.assertEqual(len(required), 8)
        self.assertTrue(all(identity.startswith("com.itorah.hanlinminiapps") for identity in required))
        with self.assertRaisesRegex(RuntimeError, "missing="):
            exported_bundle_targets(self.app, required)

    def test_success_requires_exact_selected_product_coverage(self):
        mini = {"role": "miniapps", "entitlements": "EXECUTED_PASS"}
        ai = {"role": "ai", "entitlements": "EXECUTED_PASS"}
        self.assertTrue(selected_products_succeeded([mini, ai]))
        self.assertFalse(selected_products_succeeded([mini]))
        self.assertTrue(selected_products_succeeded([mini], "miniapps"))
        self.assertFalse(selected_products_succeeded([ai], "miniapps"))
        self.assertFalse(selected_products_succeeded([], "miniapps"))
        self.assertFalse(selected_products_succeeded([mini, mini]))
        self.assertFalse(selected_products_succeeded([mini, ai], "miniapps"))
        self.assertFalse(selected_products_succeeded(
            [{"role": "miniapps", "entitlements": "NOT_RUN"}], "miniapps"))

    def test_unknown_product_is_rejected_before_evidence_or_signing_setup(self):
        with patch.dict(os.environ, {}, clear=True):
            with self.assertRaisesRegex(ValueError, "Unknown archive/export product"):
                main("AI_HLY")

    def test_profile_selection_retains_both_disjoint_original_app_families(self):
        ai = {row[1] for row in product_roles("ai")}
        miniapps = {row[1] for row in product_roles("miniapps")}
        self.assertEqual(ai, EXPECTED)
        self.assertEqual(len(miniapps), 8)
        self.assertFalse(ai & miniapps)
        with self.assertRaisesRegex(ValueError, "Unknown"):
            product_roles("unregistered-product")


class InstalledSigningIdentityTests(unittest.TestCase):
    """Synthetic public certificates and command responses; no Apple/keychain calls."""

    @classmethod
    def setUpClass(cls):
        from cryptography.hazmat.primitives.asymmetric import rsa
        cls.key = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name).resolve()
        self.keychain = self.directory / "existing shared.keychain-db"
        self.keychain.write_bytes(b"existing shared keychain fixture")
        self.team = "UNITTEAM00"
        self.cert = self.public_certificate()

    def public_certificate(self, *, common_name="Apple Distribution: Unit Test", expired=False):
        from datetime import datetime, timedelta, timezone
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes
        from cryptography.x509.oid import NameOID
        now = datetime.now(timezone.utc)
        name = x509.Name([x509.NameAttribute(NameOID.ORGANIZATIONAL_UNIT_NAME, self.team),
                          x509.NameAttribute(NameOID.COMMON_NAME, common_name)])
        return (x509.CertificateBuilder().subject_name(name).issuer_name(name)
                .public_key(self.key.public_key()).serial_number(x509.random_serial_number())
                .not_valid_before(now - timedelta(days=2))
                .not_valid_after(now + timedelta(days=-1 if expired else 1))
                .sign(self.key, hashes.SHA256()))

    def reader(self, cert=None, *, listed=True, trusted=True, duplicate=False):
        from cryptography.hazmat.primitives import hashes, serialization
        import json
        cert = self.cert if cert is None else cert
        identity = cert.fingerprint(hashes.SHA1()).hex().upper()
        pem = cert.public_bytes(serialization.Encoding.PEM).decode()
        commands = []

        def read(argv):
            arguments = [str(value) for value in argv]
            commands.append(arguments)
            if arguments == ["security", "list-keychains", "-d", "user"]:
                return json.dumps(str(self.keychain)) if listed else ""
            if arguments == ["security", "find-identity", "-v", "-p", "codesigning", str(self.keychain)]:
                return '  1) ' + identity + ' "Apple Distribution: Unit Test"' if trusted else ""
            if arguments == ["security", "find-certificate", "-a", "-p", str(self.keychain)]:
                return pem + pem if duplicate else pem
            raise AssertionError("Unexpected native command: " + repr(arguments))
        return identity, read, commands

    def test_installed_selection_reads_only_the_explicit_public_identity(self):
        from audit_release_resources import installed_certificate
        from cryptography.hazmat.primitives import serialization
        import hashlib
        identity, read, commands = self.reader()
        before = self.keychain.read_bytes()
        with patch.dict(os.environ, {"APPLE_TEAM_ID": self.team}, clear=True):
            facts, digest = installed_certificate(str(self.keychain), identity, read)
        self.assertEqual(facts["status"], "READY_RESOURCE")
        self.assertEqual(digest, hashlib.sha256(self.cert.public_bytes(serialization.Encoding.DER)).hexdigest())
        self.assertEqual(facts["public_certificate_sha1"], identity)
        self.assertEqual(facts["keychain"], str(self.keychain))
        self.assertTrue(facts["checks"]["installed_codesigning_identity_valid"])
        self.assertNotIn("private_key_matches", facts["checks"])
        self.assertFalse(facts["private_key_exported"])
        self.assertEqual(commands, [
            ["security", "list-keychains", "-d", "user"],
            ["security", "find-identity", "-v", "-p", "codesigning", str(self.keychain)],
            ["security", "find-certificate", "-a", "-p", str(self.keychain)],
        ])
        self.assertEqual(self.keychain.read_bytes(), before)

    def test_installed_selection_rejects_untrusted_ambiguous_and_invalid_certificates(self):
        from audit_release_resources import installed_certificate
        for options in ({"listed": False}, {"trusted": False}, {"duplicate": True}):
            with self.subTest(options=options):
                identity, read, _ = self.reader(**options)
                with patch.dict(os.environ, {"APPLE_TEAM_ID": self.team}, clear=True):
                    facts, digest = installed_certificate(str(self.keychain), identity, read)
                self.assertEqual(facts["status"], "UNREADABLE")
                self.assertIsNone(digest)
        identity, read, _ = self.reader()
        _, other_read, _ = self.reader(self.public_certificate())

        def mismatched_certificate(argv):
            return other_read(argv) if argv[1] == "find-certificate" else read(argv)

        with patch.dict(os.environ, {"APPLE_TEAM_ID": self.team}, clear=True):
            facts, digest = installed_certificate(str(self.keychain), identity, mismatched_certificate)
        self.assertEqual(facts["status"], "UNREADABLE")
        self.assertIsNone(digest)
        for cert, team, failed_check in (
            (self.cert, "OTHERTEAM0", "team_matches"),
            (self.public_certificate(expired=True), self.team, "valid_dates"),
            (self.public_certificate(common_name="Apple Development: Unit Test"),
             self.team, "distribution_identity"),
        ):
            with self.subTest(failed_check=failed_check):
                identity, read, _ = self.reader(cert)
                with patch.dict(os.environ, {"APPLE_TEAM_ID": team}, clear=True):
                    facts, _ = installed_certificate(str(self.keychain), identity, read)
                self.assertEqual(facts["status"], "BLOCKED")
                self.assertFalse(facts["checks"][failed_check])

    def test_p12_default_retains_original_certificate_checks_and_receipt(self):
        from audit_release_resources import certificate
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.serialization.pkcs12 import serialize_key_and_certificates
        import base64
        import hashlib
        encoded = base64.b64encode(serialize_key_and_certificates(
            b"unit-test", self.key, self.cert, None, serialization.NoEncryption())).decode()
        with patch.dict(os.environ, {
            "APPLE_TEAM_ID": self.team, "APPLE_CERTIFICATE_P12_B64": encoded,
            "APPLE_CERTIFICATE_PASSWORD": "",
        }, clear=True):
            facts, digest = certificate()
        self.assertEqual(facts, {
            "status": "READY_RESOURCE",
            "checks": {"private_key_matches": True, "valid_dates": True,
                       "team_matches": True, "distribution_identity": True},
            "expiration": self.cert.not_valid_after_utc.isoformat(),
            "public_certificate_sha256": digest,
        })
        self.assertEqual(digest, hashlib.sha256(self.cert.public_bytes(serialization.Encoding.DER)).hexdigest())
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(certificate(), ({"status": "MISSING", "secret_name": "APPLE_CERTIFICATE_P12_B64"}, None))

    def test_missing_utc_certificate_apis_block_preparation_with_dependency_diagnostic(self):
        from contextlib import redirect_stdout
        from cryptography import x509
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.serialization.pkcs12 import (
            load_key_and_certificates, serialize_key_and_certificates,
        )
        from types import SimpleNamespace
        import base64
        import io
        import json

        legacy_date_reads = []

        class LegacyCertificate:
            def __init__(self, original):
                self.original = original

            def __getattr__(self, name):
                if name in {"not_valid_before_utc", "not_valid_after_utc"}:
                    raise AttributeError(name)
                if name in {"not_valid_before", "not_valid_after"}:
                    legacy_date_reads.append(name)
                    raise AssertionError("Naive certificate dates must not be used")
                return getattr(self.original, name)

        original_pem_loader = x509.load_pem_x509_certificates

        def legacy_pem(data):
            return [LegacyCertificate(cert) for cert in original_pem_loader(data)]

        def legacy_p12(data, password):
            key, cert, extras = load_key_and_certificates(data, password)
            return key, LegacyCertificate(cert), extras

        password = b"unit-password"
        encoded = base64.b64encode(serialize_key_and_certificates(
            b"unit-test", self.key, self.cert, None,
            serialization.BestAvailableEncryption(password))).decode()
        for mode in ("p12", "installed"):
            with self.subTest(mode=mode):
                identity, read, commands = self.reader()
                evidence = self.directory / ("missing-utc-" + mode)
                environment = {
                    "GITHUB_REPOSITORY": "davidpovarsky/hanlin-ai", "GITHUB_SHA": "0" * 40,
                    "GITHUB_RUN_ID": "", "SPLIT_EVIDENCE": str(evidence),
                    "RUNNER_TEMP": str(self.directory), "APPLE_TEAM_ID": self.team,
                    "APPLE_CERTIFICATE_P12_B64": encoded,
                    "APPLE_CERTIFICATE_PASSWORD": password.decode(),
                    "ASC_KEY_P8": "unit-key", "ASC_KEY_ID": "unit-id", "ASC_ISSUER_ID": "unit-issuer",
                }

                def native_response(argv, **kwargs):
                    return SimpleNamespace(returncode=0, stdout=read(argv).encode(), stderr=b"")

                options = ({"identity_mode": "installed", "installed_keychain": str(self.keychain),
                            "installed_identity": identity} if mode == "installed" else {})
                before = self.keychain.read_bytes()
                with patch.dict(os.environ, environment, clear=True), redirect_stdout(io.StringIO()), \
                        patch.object(x509, "load_pem_x509_certificates", side_effect=legacy_pem), \
                        patch("cryptography.hazmat.primitives.serialization.pkcs12.load_key_and_certificates",
                              side_effect=legacy_p12), \
                        patch("prepare_signed_products.subprocess.run", side_effect=native_response), \
                        patch("prepare_signed_products.resolve_original_profiles",
                              side_effect=AssertionError("Profiles must not be resolved")) as resolver:
                    code = main("miniapps", **options)
                receipt = json.loads((evidence / "signed-products/acceptance.json").read_text())
                facts = receipt["existing_distribution_identity"]
                self.assertEqual(code, 1)
                self.assertEqual(receipt["status"], "PREPARATION_FAILED")
                self.assertEqual(receipt["cleanup"], "PASS")
                self.assertEqual(facts["status"], "BLOCKED")
                self.assertEqual(facts["error_kind"], "DEPENDENCY_API_UNAVAILABLE")
                self.assertEqual(facts["dependency"], "cryptography")
                self.assertEqual(facts["api_minimum_version"], "42.0.0")
                self.assertEqual(facts["missing_certificate_apis"],
                                 ["not_valid_before_utc", "not_valid_after_utc"])
                self.assertNotIn("public_certificate_sha256", facts)
                resolver.assert_not_called()
                self.assertEqual([command[1] for command in commands],
                                 ["list-keychains", "find-identity", "find-certificate"]
                                 if mode == "installed" else [])
                self.assertEqual(self.keychain.read_bytes(), before)
        self.assertEqual(legacy_date_reads, [])

    def test_installed_mode_refuses_implicit_selection_without_replacing_run_context(self):
        identity, _, _ = self.reader()
        for context in ({}, {"GITHUB_RUN_ID": "123456"}):
            with self.subTest(context=context), patch.dict(os.environ, context, clear=True):
                with self.assertRaisesRegex(ValueError, "explicit empty GITHUB_RUN_ID"):
                    main("miniapps", identity_mode="installed",
                         installed_keychain=str(self.keychain), installed_identity=identity)
                self.assertEqual(dict(os.environ), context)
        with patch.dict(os.environ, {"GITHUB_RUN_ID": ""}, clear=True):
            for keychain, selected in ((None, identity), (str(self.keychain), None), ("relative", identity)):
                with self.subTest(keychain=keychain, selected=selected):
                    with self.assertRaisesRegex(ValueError, "explicit absolute keychain"):
                        main("miniapps", identity_mode="installed",
                             installed_keychain=keychain, installed_identity=selected)
            with self.assertRaisesRegex(ValueError, "require installed identity mode"):
                main("miniapps", installed_keychain=str(self.keychain), installed_identity=identity)
            self.assertEqual(os.environ["GITHUB_RUN_ID"], "")

    def test_installed_main_failure_never_cleans_or_mutates_the_shared_keychain(self):
        from contextlib import redirect_stdout
        from types import SimpleNamespace
        import io
        import json
        identity, read, commands = self.reader()
        environment = {
            "GITHUB_REPOSITORY": "davidpovarsky/hanlin-ai", "GITHUB_SHA": "0" * 40,
            "GITHUB_RUN_ID": "", "SPLIT_EVIDENCE": str(self.directory / "evidence"),
            "RUNNER_TEMP": str(self.directory), "APPLE_TEAM_ID": self.team,
            "ASC_KEY_P8": "unit-key", "ASC_KEY_ID": "unit-id", "ASC_ISSUER_ID": "unit-issuer",
        }

        def native_response(argv, **kwargs):
            return SimpleNamespace(returncode=0, stdout=read(argv).encode(), stderr=b"")

        before = self.keychain.read_bytes()
        with patch.dict(os.environ, environment, clear=True), redirect_stdout(io.StringIO()), \
                patch("prepare_signed_products.subprocess.run", side_effect=native_response), \
                patch("prepare_signed_products.resolve_original_profiles",
                      side_effect=RuntimeError("fixture stops before profile I/O")) as resolver:
            code = main("miniapps", identity_mode="installed",
                        installed_keychain=str(self.keychain), installed_identity=identity)
        facts = json.loads((self.directory / "evidence/signed-products/acceptance.json").read_text())
        self.assertEqual(code, 1)
        self.assertEqual(facts["existing_distribution_identity"]["status"], "READY_RESOURCE")
        self.assertEqual(facts["cleanup"], "PASS")
        self.assertEqual(facts["profile_policy"], "EXISTING_COMPATIBLE_PROFILES_ONLY")
        self.assertEqual(facts["run_id"], "")
        self.assertFalse(facts["github_run_claim"])
        resolver.assert_called_once()
        self.assertEqual(resolver.call_args.args[0], facts["existing_distribution_identity"]["public_certificate_sha256"])
        self.assertEqual([command[1] for command in commands],
                         ["list-keychains", "find-identity", "find-certificate"])
        self.assertEqual(commands[0], ["security", "list-keychains", "-d", "user"])
        self.assertEqual(self.keychain.read_bytes(), before)
        self.assertFalse(list(self.directory.glob("hanlin-authorized-signing-*")))

    def test_empty_manual_context_refuses_missing_profile_before_creation(self):
        from resolve_signing_profiles import resolve_profile
        from unittest.mock import Mock
        role, bundle, _, _ = product_roles("miniapps")[0]
        calls = []

        def get(path, parameters):
            calls.append(path)
            if path == "/v1/bundleIds":
                return {"data": [{"id": "unit-bundle", "attributes": {"identifier": bundle, "platform": "IOS"}}]}
            if path == "/v1/bundleIds/unit-bundle/profiles":
                return {"data": []}
            raise AssertionError("Unexpected external read")

        create = Mock(side_effect=AssertionError("Profile creation is forbidden"))
        with patch.dict(os.environ, {"GITHUB_RUN_ID": ""}, clear=True):
            with self.assertRaisesRegex(ValueError, "concrete original GitHub run"):
                resolve_profile(role, bundle, {}, "0" * 64, "unit-certificate", self.team,
                                self.directory, get=get, create=create)
            self.assertEqual(os.environ["GITHUB_RUN_ID"], "")
        create.assert_not_called()
        self.assertEqual(calls, ["/v1/bundleIds", "/v1/bundleIds/unit-bundle/profiles"])


if __name__ == "__main__":
    unittest.main()
