"""Source contract of the composers. It reads the checkout and needs no Apple build."""
from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[3]
VIEWS = ROOT / "AI_HLY/Views/Components"
CAPSULE_BUILDER = "private func composerModelCapsuleLabel("


def read(path):
    return path.read_text(encoding="utf-8")


class ComposerSourceContractTests(unittest.TestCase):
    def test_send_is_never_a_triangle(self):
        # Voice input keeps its outlined triangle: there it stops a recording.
        # InfoServices is the list of symbols a user can pick for a chat.
        allowed = {"VoiceInputView.swift", "InfoServices.swift"}
        sources = list((ROOT / "AI_HLY").rglob("*.swift")) + list((ROOT / "Packages").glob("*/Sources/**/*.swift"))
        self.assertTrue(sources)
        found = [str(path.relative_to(ROOT)) for path in sources
                 if path.name not in allowed and "arrowtriangle.up" in read(path)]
        self.assertEqual(found, [])

    def test_module_files_stay_out_of_the_app_target(self):
        # The Hanlin app compiles its whole folder except this list. A module file left
        # off it is compiled in the app too, where the module's own types do not exist.
        manifest = next(line for line in read(ROOT / "Package.swift").splitlines()
                        if '"Downstream/ChatInput/HanlinQuotation.swift"' in line)
        project = read(ROOT / "AI_HLY.xcodeproj/project.pbxproj")
        excluded = set(re.findall(r'^\t{4}"?([^"\n]+?\.swift)"? ?,', project, re.M))
        self.assertEqual(sorted(set(re.findall(r'"([^"]+\.swift)"', manifest)) - excluded), [])

    def test_send_controls_use_the_arrow(self):
        for path, count in [(ROOT / "AI_HLY/VisionView.swift", 2),
                            (VIEWS / "KnowledgeWritingView.swift", 1),
                            (VIEWS / "ChatViewComponents.swift", 2)]:
            self.assertEqual(read(path).count('"arrow.up.circle.fill"'), count, path.name)

    def test_capsule_draws_the_models_own_icon_and_name(self):
        source = read(VIEWS / "ChatViewBottom.swift")
        self.assertIn("composerModelCapsuleLabel(isOpen: isModelOpen", source)
        body = source.split(CAPSULE_BUILDER, 1)[1].split("\n    }\n", 1)[0]
        self.assertIn("HanlinComposerModelCapsule.icon(for: model)", body)
        self.assertIn("Text(model.presentationName)", body)
        self.assertIn("HanlinComposerModelCapsule.placeholder(", body)
        self.assertNotIn("HanlinHostNames", body)
        self.assertIsNone(re.search(r'Text\("|נבון|Navon', body))
        # A fixed frame on both kinds of icon, so a narrow row shortens only the name.
        self.assertEqual(body.count(".frame(width: 16, height: 16)"), 2)

    def test_capsule_placeholders_have_hebrew_and_english(self):
        catalog = json.loads(read(ROOT / "Packages/HanlinPresentationSDK/Sources/HanlinLocalization"
                                         "/Resources/Localizable.xcstrings"))["strings"]
        for key in ["选择模型", "加载模型..."]:
            values = catalog[key]["localizations"]
            self.assertRegex(values["he"]["stringUnit"]["value"], "[א-ת]")
            self.assertRegex(values["en"]["stringUnit"]["value"], "[A-Za-z]")

    def test_hosted_chat_hebrew_and_format_arguments(self):
        resources = ROOT / "Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources"
        samples = {
            "Localizable": ["调整采样温度", "退出编辑模式", "确认清空聊天记录", "API Key", "供应商名称",
                            "模型能力自动探测", "Close action center", "Model", "Turn off %@",
                            "Sources: %lld", "Thought for %d hr %d min %.1f sec",
                            "The saved key could not be verified. Reopen these settings before trying again."],
            "ComposerNativeTools": ["This capability changed. Select it again.",
                                    "Choose a valid map location and a positive radius."],
        }
        for table, keys in samples.items():
            entries = json.loads(read(resources / (table + ".xcstrings")))["strings"]
            for key in keys:
                with self.subTest(table=table, key=key):
                    value = entries[key]["localizations"]["he"]["stringUnit"]["value"]
                    self.assertRegex(value, "[א-ת]")
                    self.assertEqual(re.findall(r"%(?:@|lld|d|\.1f)", key),
                                     re.findall(r"%(?:@|lld|d|\.1f)", value))

    def test_a_language_model_is_never_a_device_model_in_hebrew(self):
        # "דגם" is a product's model; an AI model is "מודל".
        catalog = json.loads(read(ROOT / "Packages/HanlinPresentationSDK/Sources/HanlinLocalization"
                                         "/Resources/Localizable.xcstrings"))["strings"]
        found = [key for key, entry in catalog.items()
                 if re.search("דגם|דגמי", entry.get("localizations", {}).get("he", {}).get("stringUnit", {}).get("value", ""))]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
