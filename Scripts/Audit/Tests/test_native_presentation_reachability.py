import hashlib
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from Scripts.Audit import audit_miniapp_reachability as audit


class NativePresentationReachabilityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Read the actual source closure and its original SDK authority.
        # This is a source audit; it never loads execution/pass receipts.
        cls.value = audit.build()
        cls.native = cls.value["originalLibrarySurfaces"]["nativePresentations"]

    def test_result_routes_use_actual_intents_and_one_original_result_conversion(self):
        routes = self.native["resultRoutes"]
        self.assertEqual(set(routes), {
            "legacyShow", "confirmedSnippet", "interactiveShare", "exactResultLookup"})
        sources = audit.TrackedSources(ROOT)
        for name, route in routes.items():
            with self.subTest(route=name):
                ref = self.value["sourceRefs"][route["intentRef"]]
                source = sources.read_text(ref["file"])
                self.assertEqual(hashlib.sha256(source.encode()).hexdigest(), ref["sha256"])
                begin = source.index(ref["anchor"])
                end = source.find("\npublic struct ", begin + len(ref["anchor"]))
                declaration = source[begin:] if end < 0 else source[begin:end]
                self.assertIn('"' + route["action"] + '"', declaration)
                if name == "legacyShow":
                    self.assertIn("public static let openAppWhenRun = false", declaration)
                else:
                    self.assertRegex(declaration,
                        r"public static let supportedModes: IntentModes = (?:\[)?\.background(?:\])?\s*\n")
        for name in ["confirmedSnippet", "interactiveShare", "exactResultLookup"]:
            self.assertIn("nativeResultFile", routes[name]["refs"])
        self.assertIn("nativeResultConfirm", routes["confirmedSnippet"]["refs"])
        self.assertIn("nativeResultCancel", routes["confirmedSnippet"]["refs"])
        self.assertIn("nativeShareIdentity", routes["interactiveShare"]["refs"])
        self.assertIn("nativeShareACK", routes["interactiveShare"]["refs"])
        self.assertIn("nativeExactReceipt", routes["exactResultLookup"]["refs"])
        self.assertEqual(routes["legacyShow"]["refs"], ["nativeSnippet"])

    def test_local_results_do_not_inflate_canonical_runtime_or_os_acceptance(self):
        rows = self.value["matrix"]
        self.assertEqual(len(rows), 100)
        self.assertEqual(len({(row["surface"], row["engine"], row["runtime"]) for row in rows}), 100)
        self.assertNotIn("snippet", {row["surface"] for row in rows})
        self.assertNotIn("interactiveShare", {row["surface"] for row in rows})
        self.assertEqual(self.native["engines"], ["expo-widgets", "scriptwidget"])
        for route in [self.native, *self.native["resultRoutes"].values()]:
            self.assertEqual(route["status"], "source-wired")
            self.assertFalse(route["canonicalHostRuntimePassthroughEstablished"])
            self.assertFalse(route["realSurfaceE2E"])
            self.assertIsNone(route["onDeviceProof"])
        self.assertTrue(all(row["realSurfaceE2E"] is False for row in rows))
        self.assertEqual(self.value["acceptance"]["executedSurfaceE2EPasses"], 0)
        self.assertEqual(self.value["acceptance"]["signedPhysicalAcceptance"], "NOT_RUN")
        rendered = audit.markdown(self.value)
        for route in self.native["resultRoutes"].values():
            self.assertIn("| " + route["action"] + " |", rendered)
        self.assertIn("actual system Snippet confirmation, Share return propagation", rendered)

    def test_later_studio_notification_ownership_split_is_retained(self):
        refs = self.value["sourceRefs"]
        self.assertEqual(refs["notificationHostDelegate"]["anchor"],
            "public class HanlinScriptingNotificationApplicationDelegate")
        self.assertEqual(refs["notificationAIHostDelegate"]["anchor"],
            "public final class HanlinNotificationApplicationDelegate: HanlinScriptingNotificationApplicationDelegate")
        self.assertIn("notificationHostDelegate", self.value["paths"]["notification"]["refs"])
        self.assertIn("notificationAIHostDelegate", self.value["paths"]["notification"]["refs"])

    def test_removed_native_intent_or_share_adapter_fails_source_admission(self):
        original = audit.TrackedSources.read_bytes
        for key in ["nativeSharePrepare", "nativeGetResult", "miniAppsSharePrincipal"]:
            ref = self.value["sourceRefs"][key]
            expected = ref["anchor"].encode()

            def changed(reader, file):
                data = original(reader, file)
                if file == ref["file"]:
                    self.assertIn(expected, data)
                    return data.replace(expected, b"REMOVED_NATIVE_SOURCE_ANCHOR", 1)
                return data

            with self.subTest(source=key):
                with patch.object(audit.TrackedSources, "read_bytes", new=changed):
                    with self.assertRaisesRegex(ValueError, "SDK authority is stale|Audit anchor changed"):
                        audit.build()


if __name__ == "__main__":
    unittest.main()
