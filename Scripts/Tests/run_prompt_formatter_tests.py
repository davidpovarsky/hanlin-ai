#!/usr/bin/env python3
"""Execute the original APIManager formatter with synthetic, offline inputs.

The complete production formatter and prompt-section file are copied unchanged.
Only its surrounding model, attachment and retrieval dependencies are fixtures.
This is formatter evidence, not provider, SwiftData, app or device acceptance.
"""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--output", type=Path, required=True)
parser.add_argument("--source-sha", help="Exact Git revision of an exported source closure")
parser.add_argument("--case-prefix", default="", help="Run only cases with this name prefix")
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)
api_path = Path("AI_HLY/Services/ChatServices/APIManager.swift")
sections_path = Path("AI_HLY/Downstream/ChatCore/HanlinSystemPromptSections.swift")
fixture_path = Path("Scripts/Tests/Fixtures/PromptFormatter/FormatterTests.swift")
runner_path = Path("Scripts/Tests/run_prompt_formatter_tests.py")
source = (root / api_path).read_text()
start_marker = "    private func buildFormattedMessages("
end_marker = "\n    /// 搜索任务："
if source.count(start_marker) != 1:
    raise SystemExit("Cannot identify the original formatter uniquely")
start = source.index(start_marker)
end = source.index(end_marker, start)
formatter = source[start:end]
fixture = (root / fixture_path).read_text()
marker = "    // ORIGINAL_API_MANAGER_FORMATTER"
if fixture.count(marker) != 1:
    raise SystemExit("Cannot identify the formatter insertion point uniquely")
generated = fixture.replace(marker, formatter)
(output / "FormatterTests.swift").write_text(generated)
(output / "HanlinSystemPromptSections.swift").write_bytes((root / sections_path).read_bytes())
inputs = {
    str(path): hashlib.sha256((root / path).read_bytes()).hexdigest()
    for path in (api_path, sections_path, fixture_path, runner_path)
}
source_status = "exported source; verify input hashes against the declared revision"
if not args.source_sha:
    args.source_sha = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    source_status = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain"], text=True)
receipt = {
    "scope": "Complete original buildFormattedMessages; synthetic offline dependency fixtures",
    "notCovered": ["memory retrieval", "provider request", "SwiftData", "application build", "device UI"],
    "sourceSHA": args.source_sha,
    "sourceStatus": source_status,
    "inputs": inputs,
    "casePrefix": args.case_prefix,
    "formatterSHA256": hashlib.sha256(formatter.encode()).hexdigest(),
    "generatedHarnessSHA256": hashlib.sha256(generated.encode()).hexdigest(),
    "platform": platform.platform(),
    "toolchain": subprocess.check_output(["swiftc", "--version"], text=True).strip(),
    "compileCommand": ["swiftc", "-swift-version", "6", "-parse-as-library",
                       str(output / "HanlinSystemPromptSections.swift"),
                       str(output / "FormatterTests.swift"), "-o", str(output / "formatter-tests")],
}
compiled = subprocess.run(receipt["compileCommand"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
(output / "compile.log").write_text(compiled.stdout)
receipt["compileExitCode"] = compiled.returncode
receipt["testExitCode"] = None
if compiled.returncode == 0:
    tested = subprocess.run([str(output / "formatter-tests"), args.case_prefix], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (output / "tests.log").write_text(tested.stdout)
    receipt["testExitCode"] = tested.returncode
    for line in tested.stdout.splitlines():
        if line.startswith("RESULT_JSON:"):
            receipt["cases"] = json.loads(line.removeprefix("RESULT_JSON:"))
    if not receipt.get("cases"):
        receipt["resultError"] = "Test process did not produce structured case results"
    print(tested.stdout, end="")
else:
    print(compiled.stdout, end="")
receipt["passed"] = (
    receipt["compileExitCode"] == 0 and receipt["testExitCode"] == 0
    and bool(receipt.get("cases")) and all(c["status"] == "EXECUTED_PASS" for c in receipt["cases"])
)
(output / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
print(json.dumps({"passed": receipt["passed"], "sourceSHA": receipt["sourceSHA"],
                  "compileExitCode": receipt["compileExitCode"], "testExitCode": receipt["testExitCode"],
                  "caseCount": len(receipt.get("cases", [])), "receipt": str(output / "receipt.json")}))
raise SystemExit(0 if receipt["passed"] else 1)
