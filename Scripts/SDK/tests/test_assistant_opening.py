"""Source constraints for work that value assertions alone cannot detect."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[3] / "AI_HLY"


def section(file, start, end):
    source = (ROOT / file).read_text()
    first = source.find(start)
    last = source.find(end, first)
    if first < 0 or last < 0:
        raise AssertionError(f"Missing {start} or {end} in {file}")
    return source[first:last]


class AssistantOpeningTests(unittest.TestCase):
    def test_trace_initialization_does_not_block_for_file_creation(self):
        source = section("NativeAgentExtensions/Diagnostics/NativeToolTraceLogger.swift",
                         "private init(", "func logError(")
        init, write = source.split("func log(", 1)
        self.assertNotIn("queue.sync", init)
        self.assertNotIn("prepareDirectoryAndFile()", init)
        self.assertLess(write.index("queue.async"), write.index("prepareDirectoryAndFile()"))

    def test_catalog_bootstrap_allocates_each_model_only_once(self):
        source = section("Services/DataServices/InfoServices.swift", "func getModelList()", "func getTestModel(")
        self.assertNotIn("AllModels(", source[source.index("rawModels.enumerated()"):])

    def test_warm_preparation_only_joins_the_existing_task(self):
        warm = section("Downstream/SDK/HanlinApplicationLifecycle.swift",
                       "if let task = applicationLifecycle.preparationTask {", "let task = Task {")
        self.assertEqual(warm.split("{", 1)[1].split(), ["await", "task.value", "return", "}"])

    def test_default_selection_does_not_sort_the_whole_catalog(self):
        source = section("Downstream/ChatCore/HanlinDefaultChatPolicy.swift",
                         "private static func defaultModelIndex", "/// Resolve only")
        self.assertNotIn(".sorted", source)
        self.assertNotIn("orderedModels(", source)

    def test_explicit_selection_does_not_scan_unrelated_model_folders(self):
        source = section("Downstream/ChatCore/HanlinDefaultChatPolicy.swift",
                         "@MainActor\n    static func creationModelIndex", "static let temperature")
        self.assertNotRegex(source, r"\bmodels\.compactMap")
        self.assertLess(source.index("selectedModelID.map"), source.index("getLocalModelPath"))
        directory = section("Services/ModelServices/ModelDown.swift",
                            "func getModelDirectory()", "func getLocalModelPath(")
        self.assertNotIn(".first!", directory)

    def test_bootstrap_does_not_log_error_payloads_or_read_just_deleted_rows(self):
        sources = ["Services/DataServices/PreLoad.swift",
                   "Services/ChatServices/AutomaticSearch/AutomaticSearchMigration.swift"]
        for file in sources:
            source = (ROOT / file).read_text()
            self.assertNotRegex(source, r"print\(.*\\\(error\b")
            self.assertNotRegex(source, r"context\.delete\((\w+)\)\s+print\(.*\\\(\1\.")
        lifecycle = (ROOT / "Downstream/SDK/HanlinApplicationLifecycle.swift").read_text()
        self.assertIn("HanlinCommittedScriptingServices(modelContext: modelContainer.mainContext)", lifecycle)
        publish = lifecycle.split("func publishCompactAgentConfig() throws {", 1)[1]
        self.assertNotRegex(publish, r"logger\.error\(.*\\\(")
        self.assertRegex(publish, r"catch\s*\{\s*(?://[^\n]*\s*)?throw PublicationError\.failed\s*\}")
        self.assertNotIn("await ", publish)
        self.assertIn('HanlinOpeningMetrics.begin("CompactPublication")', publish)

    def test_manual_search_key_is_not_probed_again_as_an_inactive_key(self):
        source = section("Services/ChatServices/AutomaticSearch/AutomaticSearchMigration.swift",
                         "let manualKeys =", "try context.save()")
        self.assertIn("context.delete(duplicate)", source)
        self.assertNotIn("allKeys.", source.split("context.delete(duplicate)", 1)[1])
        self.assertIn("!$0.isUsing && $0.preservesCredentialSelection", source)

    def test_search_signpost_covers_both_credential_checks_before_save(self):
        source = section("Services/ChatServices/AutomaticSearch/AutomaticSearchMigration.swift",
                         'HanlinOpeningMetrics.begin("SearchCredentialSelection")', "try context.save()")
        active = source.index("manualKeys.first { $0.isUsing && $0.preservesCredentialSelection")
        inactive = source.index("!$0.isUsing && $0.preservesCredentialSelection")
        self.assertLess(active, inactive)
        self.assertLess(inactive, source.index("interval.end()"))

    def test_only_handles_cross_the_keychain_worker_boundary(self):
        source = section("Services/DataServices/HanlinAppProviderCredentials.swift",
                         "struct HanlinCredentialProbe:", "enum HanlinModelVisibility")
        self.assertIn("HanlinKeychainCredentialStore.isReference(value)", source)
        self.assertIn("@concurrent\n    func resolve", source)
        self.assertNotRegex(source, r"\b(?:print|debugPrint|dump|log)\(")
        self.assertNotIn("[String: String", source)
        self.assertNotIn("APIKeys", source.split("@concurrent", 1)[1])

    def test_heavy_transforms_and_catalog_decoding_run_outside_main_actor(self):
        for file, function in [
            ("Services/DataServices/InfoServices.swift", "sortedIDs"),
            ("Services/APIServices/ModelRefreshService.swift", "decodeOpenRouterCatalog"),
        ]:
            self.assertRegex((ROOT / file).read_text(), rf"@concurrent\s+(?:static )?func {function}\(")

    def test_opening_instrumentation_uses_fixed_labels_and_no_payloads(self):
        source = section("Downstream/SDK/HanlinApplicationLifecycle.swift",
                         "enum HanlinOpeningMetrics", "final class HanlinApplicationLifecycleState")
        self.assertIn("name: StaticString", source)
        self.assertIn("beginInterval(name, id:", source)
        self.assertIn("endInterval(name, state)", source)
        self.assertNotIn("\\(", source)
        for file in ["Downstream/SDK/HanlinApplicationData.swift",
                     "Downstream/SDK/HanlinApplicationLifecycle.swift",
                     "Downstream/ChatCore/HanlinDefaultChatPolicy.swift",
                     "Services/DataServices/InfoServices.swift",
                     "Services/DataServices/HanlinAppProviderCredentials.swift"]:
            code = (ROOT / file).read_text()
            calls = re.findall(r'HanlinOpeningMetrics.begin\("[A-Za-z]+"\)', code)
            self.assertTrue(calls, file)
            self.assertEqual(len(calls), code.count("defer { interval.end() }"), file)

    def test_views_publish_only_committed_settings(self):
        platform = ROOT / "Downstream/ScriptingPlatform"
        for path in ROOT.rglob("*.swift"):
            if platform in path.parents or path.name == "HanlinApplicationLifecycle.swift":
                continue
            source = path.read_text(encoding="utf-8")
            self.assertNotIn("platform.configure(modelContext:", source, path)
            self.assertNotIn("HanlinScriptingPlatformAIIntegration(modelContext:", source, path)

    def test_model_search_starts_at_the_top(self):
        source = (ROOT.parent / "Packages/HanlinPresentationSDK/Sources/HanlinChatUI/Composer"
                  / "HanlinModelPickerContent.swift").read_text(encoding="utf-8")
        page = source[source.index("text: $searchText"):]
        self.assertLess(page.index("ScrollView("), page.index(".id(searchText)"))
        self.assertLess(page.index(".id(searchText)"), page.index("hanlin-model-picker-all-models-page"))


if __name__ == "__main__":
    unittest.main()
