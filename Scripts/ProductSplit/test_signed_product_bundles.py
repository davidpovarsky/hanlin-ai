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


class ReleaseAuthenticationInputTests(unittest.TestCase):
    """Inert inputs at real auth/admission seams; no signing or external operations."""

    class SigningBoundary(RuntimeError):
        pass

    def setUp(self):
        from types import ModuleType
        from unittest.mock import Mock
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name).resolve()
        self.key_path = self.directory / "inert-auth-input.bin"
        self.key_bytes = b"inert fixture bytes, not a signing key\n"
        self.key_path.write_bytes(self.key_bytes)
        self.environment = {
            "ASC_KEY_PATH": str(self.key_path),
            "ASC_KEY_ID": "unit-key-id",
            "ASC_ISSUER_ID": "unit-issuer-id",
        }
        self.signer = Mock(side_effect=self.SigningBoundary("stopped before signing"))
        jwt = ModuleType("jwt")
        jwt.encode = self.signer
        self.start_patch(patch.dict("sys.modules", {"jwt": jwt}))
        self.forbidden = {}
        for target in (
            "audit_release_resources.urllib.request.build_opener",
            "prepare_signed_products.subprocess.run",
            "prepare_signed_products.run_owned_process",
            "prepare_signed_products.resolve_original_profiles",
            "prepare_signed_products.install_profile",
        ):
            self.forbidden[target] = self.start_patch(patch(
                target, side_effect=AssertionError("Forbidden operation: " + target)))

    def start_patch(self, patcher):
        value = patcher.start()
        self.addCleanup(patcher.stop)
        return value

    def tearDown(self):
        for operation in self.forbidden.values():
            operation.assert_not_called()

    def test_file_auth_selects_owned_bytes_before_signing(self):
        from audit_release_resources import apple_get
        for encoded in (None, ""):
            environment = dict(self.environment)
            if encoded is not None:
                environment["ASC_KEY_P8"] = encoded
            self.signer.reset_mock()
            with self.subTest(encoded=encoded), patch.dict(os.environ, environment, clear=True):
                with self.assertRaises(self.SigningBoundary):
                    apple_get("/v1/apps", {})
                self.assertEqual(dict(os.environ), environment)
            self.signer.assert_called_once()
            self.assertEqual(self.signer.call_args.args[1], self.key_bytes)
            self.assertEqual(self.signer.call_args.kwargs["algorithm"], "ES256")
            self.assertEqual(self.key_path.read_bytes(), self.key_bytes)

    def test_nonempty_p8_takes_precedence_over_file(self):
        import base64
        from audit_release_resources import apple_get
        encoded = base64.b64encode(b"inert encoded input").decode()
        for supplied, expected in ((encoded, b"inert encoded input"),
                                   (" \n" + encoded + "\t", b"inert encoded input"),
                                   (" \t\n", b"")):
            environment = dict(self.environment, ASC_KEY_P8=supplied,
                               ASC_KEY_PATH="relative-unused-input")
            self.signer.reset_mock()
            with self.subTest(supplied=supplied), patch.dict(os.environ, environment, clear=True), \
                    patch.object(Path, "read_bytes",
                                 side_effect=AssertionError("File fallback is forbidden")) as read:
                with self.assertRaises(self.SigningBoundary):
                    apple_get("/v1/apps", {})
                read.assert_not_called()
            self.signer.assert_called_once()
            self.assertEqual(self.signer.call_args.args[1], expected)

    def test_malformed_p8_never_reads_file_or_signs(self):
        import binascii
        from audit_release_resources import apple_get
        environment = dict(self.environment, ASC_KEY_P8="not-base64!%")
        with patch.dict(os.environ, environment, clear=True), \
                patch.object(Path, "read_bytes",
                             side_effect=AssertionError("File fallback is forbidden")) as read:
            with self.assertRaises(binascii.Error):
                apple_get("/v1/apps", {})
            read.assert_not_called()
        self.signer.assert_not_called()

    def test_file_path_failures_have_fixed_safe_diagnostics(self):
        from audit_release_resources import AppleReadFailure, apple_get
        for path in ("relative-auth-input", str(self.directory / "missing"), str(self.directory)):
            environment = dict(self.environment, ASC_KEY_PATH=path)
            with self.subTest(path=path), patch.dict(os.environ, environment, clear=True):
                with self.assertRaises(AppleReadFailure) as raised:
                    apple_get("/v1/apps", {})
                self.assertEqual(str(raised.exception), "ASC_KEY_FILE_UNAVAILABLE")
                self.assertNotIn(path, str(raised.exception))
        with patch.dict(os.environ, self.environment, clear=True), \
                patch.object(Path, "read_bytes",
                             side_effect=PermissionError("private path " + str(self.key_path))) as read:
            with self.assertRaises(AppleReadFailure) as raised:
                apple_get("/v1/apps", {})
            read.assert_called_once_with()
            self.assertEqual(str(raised.exception), "ASC_KEY_FILE_UNREADABLE")
            self.assertTrue(raised.exception.__suppress_context__)
            self.assertNotIn(str(self.key_path), str(raised.exception))
        self.signer.assert_not_called()

    def test_audit_file_gate_keeps_other_required_names(self):
        from audit_release_resources import ROLES, apple_resources
        with patch.dict(os.environ, self.environment, clear=True), \
                patch("audit_release_resources.apple_get", return_value={"data": []}) as read:
            facts = apple_resources()
        self.assertEqual(facts["status"], "READ_ONLY_AUDIT_COMPLETE")
        self.assertEqual([row["bundle_id"] for row in facts["products"]],
                         [row[1] for row in ROLES[:2]])
        self.assertEqual([call.args[0] for call in read.call_args_list],
                         ["/v1/apps", "/v1/bundleIds", "/v1/apps", "/v1/bundleIds"])
        for absent, expected in (
            (("ASC_KEY_ID",), ["ASC_KEY_ID"]),
            (("ASC_ISSUER_ID",), ["ASC_ISSUER_ID"]),
            (("ASC_KEY_PATH",), ["ASC_KEY_P8"]),
        ):
            environment = {key: value for key, value in self.environment.items() if key not in absent}
            with self.subTest(absent=absent), patch.dict(os.environ, environment, clear=True), \
                    patch("audit_release_resources.apple_get",
                          side_effect=AssertionError("Missing-input gate must stop reads")) as read:
                self.assertEqual(apple_resources(), {"status": "MISSING", "secret_names": expected})
                read.assert_not_called()
        self.signer.assert_not_called()

    def preparation_environment(self, label):
        return {
            **self.environment,
            "GITHUB_REPOSITORY": "davidpovarsky/hanlin-ai",
            "GITHUB_SHA": "0" * 40,
            "GITHUB_RUN_ID": "",
            "SPLIT_EVIDENCE": str(self.directory / label),
            "RUNNER_TEMP": str(self.directory),
            "APPLE_TEAM_ID": "UNITTEAM00",
        }

    def stopped_preparation(self, environment, *, identity_mode):
        from contextlib import redirect_stdout
        import io
        import json
        output = io.StringIO()
        arguments = {}
        if identity_mode == "installed":
            arguments = {"installed_keychain": str(self.directory / "never-opened.keychain-db"),
                         "installed_identity": "A" * 40}
        with patch.dict(os.environ, environment, clear=True), redirect_stdout(output), \
                patch("prepare_signed_products.installed_certificate",
                      side_effect=RuntimeError("identity boundary " + str(self.key_path))) as installed, \
                patch("prepare_signed_products.certificate",
                      side_effect=AssertionError("P12 identity must not be entered")) as p12, \
                patch("prepare_signed_products.remove_installed_profiles") as cleanup:
            code = main("miniapps", identity_mode=identity_mode, **arguments)
            self.assertEqual(dict(os.environ), environment)
        cleanup.assert_called_once_with([])
        p12.assert_not_called()
        self.assertEqual(code, 1)
        directory = Path(environment["SPLIT_EVIDENCE"])
        facts = json.loads((directory / "signed-products/acceptance.json").read_text())
        self.assertEqual(facts["status"], "PREPARATION_FAILED")
        self.assertEqual(facts["cleanup"], "PASS")
        self.assertEqual(facts["products"], [])
        self.assertEqual(facts["release_decision"], "NO_GO")
        self.assertEqual(json.loads((directory / "signed-products/commands.json").read_text()), [])
        self.assertEqual(json.loads((directory / "acceptance.json").read_text()), facts)
        self.assertEqual(json.loads(output.getvalue()), facts)
        self.assertFalse(list(self.directory.glob("hanlin-authorized-signing-*")))
        self.assertEqual(self.key_path.read_bytes(), self.key_bytes)
        return facts, installed

    def test_installed_file_admission_redacts_path_before_identity_work(self):
        for index, encoded in enumerate((None, "")):
            environment = self.preparation_environment("installed-" + str(index))
            if encoded is not None:
                environment["ASC_KEY_P8"] = encoded
            with self.subTest(encoded=encoded):
                facts, installed = self.stopped_preparation(environment, identity_mode="installed")
                installed.assert_called_once()
                self.assertEqual(installed.call_args.args[:2],
                                 (str(self.directory / "never-opened.keychain-db"), "A" * 40))
                self.assertEqual(facts["error"], "identity boundary [REDACTED]")
                self.assertNotIn(str(self.key_path), str(facts))
                self.assertEqual(facts["profile_policy"], "EXISTING_COMPATIBLE_PROFILES_ONLY")
                self.assertEqual(facts["run_id"], "")
                self.assertFalse(facts["github_run_claim"])
        self.signer.assert_not_called()

    def test_file_input_does_not_satisfy_p12_required_gate(self):
        for index, run_id in enumerate(("", "123456")):
            environment = self.preparation_environment("p12-" + str(index))
            environment.update(GITHUB_RUN_ID=run_id,
                               APPLE_CERTIFICATE_P12_B64="inert-not-a-p12",
                               APPLE_CERTIFICATE_PASSWORD="inert-password")
            with self.subTest(run_id=run_id):
                facts, installed = self.stopped_preparation(environment, identity_mode="p12")
                installed.assert_not_called()
                self.assertEqual(facts["error"], "Missing secret names: ASC_KEY_P8")
                self.assertEqual(facts["run_id"], run_id)
        self.signer.assert_not_called()

    def test_file_input_does_not_waive_installed_run_context(self):
        for index, run_id in enumerate((None, "123456")):
            environment = self.preparation_environment("run-context-" + str(index))
            if run_id is None:
                del environment["GITHUB_RUN_ID"]
            else:
                environment["GITHUB_RUN_ID"] = run_id
            with self.subTest(run_id=run_id), patch.dict(os.environ, environment, clear=True), \
                    patch("prepare_signed_products.installed_certificate") as installed, \
                    patch("prepare_signed_products.certificate") as p12, \
                    patch("prepare_signed_products.remove_installed_profiles") as cleanup:
                with self.assertRaisesRegex(ValueError, "explicit empty GITHUB_RUN_ID"):
                    main("miniapps", identity_mode="installed",
                         installed_keychain=str(self.directory / "never-opened.keychain-db"),
                         installed_identity="A" * 40)
                self.assertEqual(dict(os.environ), environment)
                installed.assert_not_called()
                p12.assert_not_called()
                cleanup.assert_not_called()
                self.assertFalse(Path(environment["SPLIT_EVIDENCE"]).exists())
        self.signer.assert_not_called()


if __name__ == "__main__":
    unittest.main()
