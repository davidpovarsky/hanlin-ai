import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location(
    "platform_generate_manifest", ROOT / "Scripts/SDK/generate_manifest.py"
)
generator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generator)


class PlatformDependencyTests(unittest.TestCase):
    def product_edge(self, platforms):
        return generator.dependency({
            "product": [
                "SwiftStreamingMarkdown", "hanlin-streaming-markdown", None,
                {"platformNames": platforms}
            ]
        }, {})

    def test_catalyst_markdown_product_retains_both_platforms(self):
        self.assertEqual(self.product_edge(["ios", "maccatalyst"]), [
            '.product(name: "SwiftStreamingMarkdown", package: "hanlin-streaming-markdown", '
            'condition: .when(platforms: [.iOS, .macCatalyst]))'
        ])

    def test_existing_ios_only_product_keeps_its_condition(self):
        self.assertEqual(self.product_edge(["ios"]), [
            '.product(name: "SwiftStreamingMarkdown", package: "hanlin-streaming-markdown", '
            'condition: .when(platforms: [.iOS]))'
        ])


if __name__ == "__main__":
    unittest.main()
