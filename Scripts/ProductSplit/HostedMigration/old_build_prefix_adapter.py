"""Execute the genuine old MiniApps build prefix and retain its original products."""
import hashlib
import json
import os
from pathlib import Path
import sys

from product_checkpoint import capture as capture_products, digest, inventory
from old_intent_metadata import capture as capture_old_metadata

SCOPE = "old_five_parameter_build_prefix"
ORIGINAL_RUNNER_SHA256 = "ad292cae96fe84b8c7672c21b83d790b97b12d3f73ec344466993e595db8f7b3"
SOURCE = "f45d6edcf20ab18f31fb7b25e33358754e3602d0"
PRODUCT_CODE_BASELINE = "445e2cb514012110cd865bdd33a3dbb8e6b8143d"


class BuildPrefixComplete(BaseException):
    """A control-flow boundary after all original build/product checks."""


def render(original, binding):
    assert hashlib.sha256(original.encode()).hexdigest() == ORIGINAL_RUNNER_SHA256
    assert binding["source"] == SOURCE
    assert binding["productCodeBaseline"] == PRODUCT_CODE_BASELINE
    family_before = "family = 'iPad' if TEST_SCOPE in {'production_runtimes', 'cross_app', 'notification_os', 'production_runtimes_with_origin'} else 'iPhone'"
    family_after = "family = 'iPad' if TEST_SCOPE in {'production_runtimes', 'cross_app', 'notification_os', 'production_runtimes_with_origin', 'old_five_parameter_build_prefix'} else 'iPhone'"
    assert original.count(family_before) == 1
    adapted = original.replace(family_before, family_after)
    name_before = "'HanlinSplit-'+os.environ.get('GITHUB_RUN_ID','local')"
    assert adapted.count(name_before) == 1
    adapted = adapted.replace(name_before, repr(binding["ownedSimulatorName"]))
    marker = "        if TEST_SCOPE in {'cross_app', 'production_runtimes', 'production_runtimes_with_origin'}:\n            # Publish only the already verified original build, never a native UI\n"
    insertion = """        original_prefix_product_checkpoint(derived, EVIDENCE, sdk, architecture, platform_path, state)
        state.update(status='BUILD_PREFIX_EXECUTED_PASS', ui='NOT_RUN', storage_boundary='NOT_RUN')
        state['scope'] = 'Genuine historical MiniApps build prefix only; no install, XCTest or saved-Shortcut acceptance'
        state['product_code_baseline'] = '445e2cb514012110cd865bdd33a3dbb8e6b8143d'
        raise original_prefix_complete()
"""
    assert adapted.count(marker) == 1
    adapted = adapted.replace(marker, insertion + marker)
    # Invert all and only the adapter's three named binding/control-flow changes.
    recovered = adapted.replace(insertion + marker, marker, 1)
    recovered = recovered.replace(repr(binding["ownedSimulatorName"]), name_before, 1)
    recovered = recovered.replace(family_after, family_before, 1)
    assert recovered == original
    return adapted


def verify_products(evidence):
    path = evidence / "original-three-bundle-products.json"
    before = json.loads(path.read_bytes())
    assert digest(Path(before["descriptor"])) == before["descriptorSHA256"]
    for row in before["roots"].values():
        assert inventory(Path(row["path"])) == row["entries"], "Built product changed during prefix metadata admission"
    return {"status": "UNCHANGED_AFTER_BUILD_PREFIX_NO_XCTEST",
            "productManifestSHA256": digest(path),
            "descriptorSHA256": before["descriptorSHA256"]}


def main():
    root = Path(os.environ["HANLIN_DIAGNOSTIC_ROOT"])
    binding = json.loads(Path(os.environ["HANLIN_DIAGNOSTIC_BINDING"]).read_bytes())
    assert binding["source"] == SOURCE and binding["productCodeBaseline"] == PRODUCT_CODE_BASELINE
    assert binding["originalRunnerSHA256"] == ORIGINAL_RUNNER_SHA256
    assert os.environ["SPLIT_NATIVE_TEST_SCOPE"] == SCOPE
    source_path = root / "Scripts/ProductSplit/run_native_acceptance.py"
    original = source_path.read_text()
    adapted = render(original, binding)
    namespace = {"__file__": str(source_path), "__name__": "hanlin_original_old_build_prefix",
                 "original_prefix_product_checkpoint": capture_products,
                 "original_prefix_complete": BuildPrefixComplete}
    sys.path.insert(0, str(source_path.parent))
    exec(compile(adapted, str(source_path), "exec"), namespace)
    namespace["UI_PLANS"][SCOPE] = ([], 0)
    evidence = Path(os.environ["SPLIT_EVIDENCE"])
    evidence.mkdir(parents=True, exist_ok=False)
    (evidence / "original-runner.py").write_text(original)
    (evidence / "executed-original-runner.py").write_text(adapted)
    attribution = {"source": SOURCE, "productCodeBaseline": PRODUCT_CODE_BASELINE,
                   "originalRunnerSHA256": ORIGINAL_RUNNER_SHA256,
                   "executedRunnerSHA256": hashlib.sha256(adapted.encode()).hexdigest(),
                   "testSelectors": [], "testInvocations": 0, "appInstalls": 0,
                   "originalStandaloneCeilingSeconds": 5400,
                   "boundsSeconds": {"uiSourceTypecheck": 120, "bootStatus": 300, "build": 2400},
                   "scope": "Original build-for-testing and original product checks only; no old or current OS acceptance"}
    (evidence / "prefix-attribution.json").write_text(json.dumps(attribution, indent=2) + "\n")
    reached = False
    try:
        result = namespace["main"]()
    except BuildPrefixComplete:
        reached, result = True, 0
    after = {"status": "NOT_CREATED_BUILD_OR_PACKAGING_FAILED"}
    metadata = {"status": "NOT_RUN"}
    if reached:
        try:
            acceptance = json.loads((evidence / "acceptance.json").read_bytes())
            assert acceptance["status"] == "BUILD_PREFIX_EXECUTED_PASS"
            assert acceptance["build"] == "EXECUTED_PASS" and acceptance["ui"] == "NOT_RUN"
            assert acceptance["selectors"] == [] and acceptance["sha"] == SOURCE
            snapshot = json.loads((evidence / "original-three-bundle-products.json").read_bytes())
            metadata = capture_old_metadata(Path(snapshot["roots"]["app"]["path"]), evidence, binding)
            after = verify_products(evidence)
        except Exception as error:
            after = {"status": "PRODUCT_OR_METADATA_ADMISSION_FAILED", "error": repr(error)}
            result = 1
    (evidence / "original-products-after.json").write_text(json.dumps(after, indent=2) + "\n")
    (evidence / "old-five-metadata-admission.json").write_text(json.dumps(metadata, indent=2) + "\n")
    assert digest(source_path) == ORIGINAL_RUNNER_SHA256
    return result if result else (0 if reached and after["status"] == "UNCHANGED_AFTER_BUILD_PREFIX_NO_XCTEST" else 1)


if __name__ == "__main__":
    raise SystemExit(main())
