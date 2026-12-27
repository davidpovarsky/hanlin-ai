"""Two alerts on one flag show only one of them, whichever result it stands for."""
from collections import Counter
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[3] / "AI_HLY"
TYPE = re.compile(r"\n(?=(?:private |fileprivate |public )?struct )")
ALERT = re.compile(r"\.alert\([^\n]*?isPresented: (\$\w+)")


class AlertBindingTests(unittest.TestCase):
    def test_each_alert_in_a_view_has_its_own_flag(self):
        shared = []
        for file in sorted(ROOT.rglob("*.swift")):
            for part in TYPE.split(file.read_text(encoding="utf-8")):
                for flag, count in Counter(ALERT.findall(part)).items():
                    if count > 1:
                        shared.append(f"{file.relative_to(ROOT)}: {flag}")
        self.assertEqual(shared, [])


if __name__ == "__main__":
    unittest.main()
