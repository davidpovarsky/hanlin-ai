import ast, hashlib, json, pathlib, sys, types, unittest

ROOT = pathlib.Path(__file__).resolve().parent
RUNNER = ROOT / "controller/run_phase.py"
BASE = ROOT.parent / "runtime-packaging03-source-proposal/controller/run_phase.py"
EXPECTED = "535a22ccfd9b03c359e8186e070bbfd3f2238447a1fb5a963a5f78e1972e9f0c"
SOURCE = RUNNER.read_bytes()
assert hashlib.sha256(SOURCE).hexdigest() == EXPECTED
TREE = ast.parse(SOURCE)
BASE_TREE = ast.parse(BASE.read_bytes())
GIB = 1024 ** 3
CAP = 16 * 1024 ** 2
BASELINE = 963383296
FUNCTIONS = [n for n in TREE.body if isinstance(n, ast.FunctionDef) and n.name in {"remaining_phase_increment", "verify_metadata_growth"}]
assert len(FUNCTIONS) == 2

def actual_guard_nodes(tree, sample, new=True):
    op = "<" if sample == "fresh" else "<="
    test = ast.parse(sample + '["ownAllocatedBytes"]' + op + "own_cap", mode="eval").body
    matches = []
    for parent in ast.walk(tree):
        for field in ("body", "orelse", "finalbody"):
            body = getattr(parent, field, None)
            if not isinstance(body, list):
                continue
            for i, node in enumerate(body):
                if isinstance(node, ast.Assert) and ast.dump(node.test) == ast.dump(test):
                    count = (3 if sample == "fresh" else 4) if new else 2
                    matches.append(body[i:i+count])
    assert len(matches) == 1, (sample, len(matches))
    nodes = matches[0]
    if new:
        assert isinstance(nodes[1], ast.Expr) and isinstance(nodes[1].value, ast.Call)
        assert nodes[1].value.func.id == "verify_metadata_growth"
    return nodes

GUARDS = {key: actual_guard_nodes(TREE, key) for key in ("fresh", "measure", "post")}
OLD_BUILD_GUARDS = actual_guard_nodes(BASE_TREE, "fresh", new=False)

def context(generate=True, baseline=BASELINE):
    ns = {"project_generate": generate, "generation_baseline_bytes": baseline,
          "generation_increment_bytes": CAP, "own_cap": 2 * GIB, "margin": 4 * GIB,
          "args": types.SimpleNamespace(peer_reserve_bytes=3 * GIB)}
    exec(compile(ast.Module(body=FUNCTIONS, type_ignores=[]), str(RUNNER), "exec"), ns)
    return ns

def execute(nodes, ns):
    exec(compile(ast.Module(body=nodes, type_ignores=[]), str(RUNNER), "exec"), ns)

class GenerationBudgetTests(unittest.TestCase):
    def test_exact_cap_passes_admission_monitor_and_postflight(self):
        for sample in GUARDS:
            with self.subTest(sample=sample):
                ns = context()
                ns[sample] = {"ownAllocatedBytes": BASELINE + CAP, "freeBytes": 7 * GIB}
                self.assertEqual(ns["remaining_phase_increment"](ns[sample]), 0)
                execute(GUARDS[sample], ns)

    def test_one_byte_above_cap_rejected_at_each_actual_call_site(self):
        for sample in GUARDS:
            with self.subTest(sample=sample):
                ns = context()
                ns[sample] = {"ownAllocatedBytes": BASELINE + CAP + 1, "freeBytes": 20 * GIB}
                with self.assertRaisesRegex(AssertionError, "PROJECT_GENERATE_16_MIB_GROWTH_CAP"):
                    execute(GUARDS[sample], ns)

    def test_build_retains_original_full_remaining_envelope(self):
        allocated = BASELINE + 32 * 1024 ** 2
        required = 2 * GIB - allocated + 4 * GIB + 3 * GIB
        for free, should_pass in ((required - 1, False), (required, True)):
            for nodes in (OLD_BUILD_GUARDS, GUARDS["fresh"]):
                with self.subTest(free=free, original=nodes is OLD_BUILD_GUARDS):
                    ns = context(generate=False)
                    ns["fresh"] = {"ownAllocatedBytes": allocated, "freeBytes": free}
                    self.assertEqual(ns["remaining_phase_increment"](ns["fresh"]), 2 * GIB - allocated)
                    if should_pass:
                        execute(nodes, ns)
                    else:
                        with self.assertRaises(AssertionError):
                            execute(nodes, ns)

    def test_reclaimed_bytes_do_not_expand_phase_budget(self):
        ns = context()
        self.assertEqual(ns["remaining_phase_increment"]({"ownAllocatedBytes": BASELINE - CAP}), CAP)
        self.assertEqual(ns["remaining_phase_increment"]({"ownAllocatedBytes": BASELINE + 77824}), CAP - 77824)

    def test_absolute_cap_still_rejects_when_phase_growth_is_small(self):
        for sample in GUARDS:
            with self.subTest(sample=sample):
                ns = context(baseline=2 * GIB - 1024 ** 2)
                ns[sample] = {"ownAllocatedBytes": 2 * GIB + 1, "freeBytes": 20 * GIB}
                # The phase growth check alone accepts this; the original absolute guard must reject it.
                ns["verify_metadata_growth"](ns[sample])
                with self.assertRaises(AssertionError):
                    execute(GUARDS[sample], ns)

if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(GenerationBudgetTests))
    receipt = {"schema": 1, "scope": "GCP source-only execution of actual extracted guard AST; no probe/guardian/native loop",
               "runnerSHA256": hashlib.sha256(SOURCE).hexdigest(),
               "testSourceSHA256": hashlib.sha256(pathlib.Path(__file__).read_bytes()).hexdigest(),
               "baseRunnerSHA256": hashlib.sha256(BASE.read_bytes()).hexdigest(),
               "methods": result.testsRun, "failures": len(result.failures), "errors": len(result.errors),
               "skipped": len(result.skipped), "success": result.wasSuccessful(),
               "actualCallSites": ["second admission", "monitor", "postflight"],
               "nativeActions": 0, "runtimeCasesExecuted": 0}
    path = ROOT / "BUDGET-TEST-RESULT.json"
    assert not path.exists()
    path.write_text(json.dumps(receipt, indent=2) + "\n")
    sys.exit(0 if result.wasSuccessful() else 1)
