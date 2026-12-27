"""Embedded Node aborts the whole app when it cannot reserve its address space."""
from pathlib import Path
import re
import resource
import shutil
import subprocess
import sys
import tempfile
import unittest

RUNNER = (Path(__file__).resolve().parents[3]
          / "AI_HLY/Downstream/RuntimeCore/Node/Native/NodeRunner.mm")
PROBE = re.compile(r"static bool canReserveEngineAddressSpace\(\) \{\n.*?\n\}\n", re.S)


class NodeAddressSpaceTests(unittest.TestCase):
    def setUp(self):
        self.source = RUNNER.read_text(encoding="utf-8")

    def test_the_space_is_checked_before_the_engine_thread_starts(self):
        start = self.source.index("int HanlinNodeStart(")
        check = self.source.find("if (!canReserveEngineAddressSpace())", start)
        self.assertGreater(check, start)
        self.assertLess(check, self.source.index("[thread start]", start))

    @unittest.skipUnless(shutil.which("c++"), "needs a C++ compiler")
    def test_the_check_reports_a_process_without_room(self):
        probe = PROBE.search(self.source)
        self.assertIsNotNone(probe)
        with tempfile.TemporaryDirectory() as folder:
            program = Path(folder) / "probe"
            subprocess.run(["c++", "-x", "c++", "-", "-o", str(program)], check=True, text=True,
                           input="#include <cstddef>\n#include <sys/mman.h>\n" + probe.group()
                           + "int main() { return canReserveEngineAddressSpace() ? 0 : 2; }\n")
            self.assertEqual(subprocess.run([program]).returncode, 0)
            if not sys.platform.startswith("linux"):
                self.skipTest("only Linux enforces the limit this test sets")
            limited = subprocess.run([program], preexec_fn=lambda: resource.setrlimit(
                resource.RLIMIT_AS, (6 << 30, 6 << 30)))
            self.assertEqual(limited.returncode, 2)


if __name__ == "__main__":
    unittest.main()
