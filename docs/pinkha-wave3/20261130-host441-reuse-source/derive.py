import ast
import json
from pathlib import Path

B = Path(__file__).resolve().parent
splices = []


def change(name, text, before, after):
    assert text.count(before) == 1, (name, before[:200], text.count(before))
    at = text.index(before)
    splices.append({'file': name, 'byteOffset': len(text[:at].encode()), 'before': before, 'after': after})
    return text[:at] + after + text[at + len(before):]


c = (B / 'before/controller.py').read_text()
c = change('controller.py', c, 'FAILED_HOST_REFRESH_TREE = "61b2df3697b4445570d6b6a6b5222be0d71e257f"\n',
    'FAILED_HOST_REFRESH_TREE = "61b2df3697b4445570d6b6a6b5222be0d71e257f"\n'
    'COMPLETED_HOST_SOURCE = "441b0cb4ca01e4bbd4db477cb5ca9e68a514f868"\n'
    'COMPLETED_HOST_TREE = "07ef07fb106c7f17ecdccf4c70ba9c7dcc8c4c51"\n')
c = change('controller.py', c, 'PHASE_MAX_DIRECT_CALLS = {"restore": 60, "lifetime-reuse": 7, "paired": 5}',
    'PHASE_MAX_DIRECT_CALLS = {"restore": 61, "lifetime-reuse": 7, "paired": 5}')
c = change('controller.py', c, 'require(os.environ.get("HOST_PROOF_MODE") == "host191-composition-v1"',
    'require(os.environ.get("HOST_PROOF_MODE") == "host441-completed-reuse-v1"')
c = change('controller.py', c,
    '"Fresh original Host191 is required; only unchanged foreground/unmodified-five evidence may be reused"',
    '"Only exact completed441 Host199 and unchanged foreground/unmodified-five evidence may be reused"')
c = change('controller.py', c, '    refresh.host_refresh_policy(value)\n    return value',
    '    refresh.host_refresh_policy(value)\n    refresh.completed_host_policy(value)\n    return value')

start = c.index('def head_scope('); end = c.index('\n\ndef current_inputs(', start)
old = c[start:end]
tree = ast.parse(old)
call = next(n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute)
            and n.func.attr == 'run' and n.args and isinstance(n.args[0], ast.List))
args = ast.literal_eval(call.args[0]); assert len(args) == 38
newargs = args[:2] + ['HEAD', 'HEAD^{tree}'] + ['HEAD^1' + s[4:] for s in args[2:]]
lines = old.splitlines(keepends=True); node = call.args[0]
a = sum(map(len, lines[:node.lineno - 1])) + node.col_offset
b = sum(map(len, lines[:node.end_lineno - 1])) + node.end_col_offset
head = old[:a] + repr(newargs) + old[b:]
head = head.replace('require(len(identities) == 36, "The current Host child and all seventeen exact ancestor generations are required")',
    'require(len(identities) == 38, "The current completed-Host child and all eighteen exact ancestor generations are required")\n'
    '    reuse_head, identities = identities[:2], identities[2:]\n'
    '    require(reuse_head[0] == os.environ["GITHUB_SHA"]\n'
    '            and identities[:2] == [COMPLETED_HOST_SOURCE, COMPLETED_HOST_TREE],\n'
    '            "Current Host reuse must be the exact direct child of441")')
head = head.replace('refresh_head[0] == os.environ["GITHUB_SHA"]', 'refresh_head[0] == COMPLETED_HOST_SOURCE')
head = head.replace('identities[16], refresh_head[0]', 'identities[16], reuse_head[0]')
needle = '    require(not owner.run(["git", "status", "--porcelain", "--untracked-files=normal"],'
assert head.count(needle) == 1
head = head.replace(needle,
    '    reuse_child = owner.run(["git", "diff", "--no-renames", "--name-status",\n'
    '                             COMPLETED_HOST_SOURCE, reuse_head[0]],\n'
    '                            "composition-exact-completed-host-child", 30).read_text().splitlines()\n'
    '    require(len(reuse_child) == 4 and set(reuse_child) == {\n'
    '        "M\\t.github/workflows/validate-app-split.yml",\n'
    '        "M\\tScripts/ProductSplit/sdk_mini_composition.py",\n'
    '        "M\\tScripts/ProductSplit/sdk_mini_composition_inputs.json",\n'
    '        "M\\tScripts/Runtime/current_preparation_reuse.py"},\n'
    '        "Only the exact four control files may change in the direct441 Host reuse")\n' + needle)
head = head.replace('    return {**host_predecessor, "commit": refresh_head[0], "tree": refresh_head[1],\n'
                    '            "parent": shared_head[0], "hostRefreshPredecessor": host_predecessor}',
    '    completed_host = {**host_predecessor, "commit": refresh_head[0], "tree": refresh_head[1],\n'
    '                      "parent": shared_head[0], "hostRefreshPredecessor": host_predecessor}\n'
    '    return {**completed_host, "commit": reuse_head[0], "tree": reuse_head[1],\n'
    '            "parent": refresh_head[0], "completedHostPredecessor": completed_host}')
c = change('controller.py', c, old, head)
c = change('controller.py', c, 'def refresh_host_support(', (B / 'new/controller_functions.py').read_text() + 'def refresh_host_support(')
c = change('controller.py', c,
    '    """Generate only current SDK/Host support over nineteen exact native archives."""',
    '    """Adopt genuine completed441 Host bytes over nineteen exact original native archives."""')
c = change('controller.py', c,
    '    refresh = helper.host_refresh_policy(value)\n    selected = [row["target"]',
    '    refresh = helper.host_refresh_policy(value)\n'
    '    completed = helper.completed_host_policy(value)\n    selected = [row["target"]')
c = change('controller.py', c,
    '"The unchanged original ten signed roots are required within the existing60-call bound"',
    '"The unchanged original ten signed roots are required within the reviewed61-call allocation"')
start = c.index('    expected_monitor = value["fixedSources"][DESCENDANT_MONITOR]', c.index('def refresh_host_support('))
end = c.index('    host = ROOT / "build/runtime-host/RuntimeHostResources.zip"', start)
old = c[start:end]
new = '''    launcher_admission = retain_original_nativescript_wrapper(original, native, owner, evidence, donor, donor_assets)
    expected_monitor = value["fixedSources"][DESCENDANT_MONITOR]
    actual_monitor = original.record(ROOT / DESCENDANT_MONITOR)
    require({key: actual_monitor[key] for key in ("bytes", "sha256")} == expected_monitor
            and getattr(owner, "diagnostic_descendants", None) is None,
            "One unchanged ownership monitor must cover the complete transport command")
    monitor = original.module(ROOT / DESCENDANT_MONITOR, "completed_host441_transport_descendants")
    owner.diagnostic_descendants = monitor.DescendantMonitor(
        evidence / "composition-restore-completed-host441-original-custody.descendants.jsonl", live=owner.live)
    try:
        transport_log = owner.run(["python3", "-B", PREPARATION_REUSE_HELPER, "restore-host441"],
                                  "completed-host441-original-custody", 600)
    finally:
        owner.diagnostic_descendants = None
    require(owner.rows[-1]["closed"] is True and owner.rows[-1]["descendantClosure"]["closed"] is True
            and owner.rows[-1]["descendantClosure"]["failures"] == [],
            "Completed Host transport ownership did not close")
    transport = json.loads((helper.completed_host_root() / "transport.receipt.json").read_bytes())
    require(transport["status"] == "PASS_COMPLETE_ORIGINAL441_CUSTODY"
            and transport["origin"] == completed["origin"] and transport["apiGETs"] == 4
            and transport["childCommands"] == transport["testsExecuted"] == 0,
            "Actual four-request completed Host original custody is required")
    for leaf in ("RuntimeHostResources.zip", "host-metadata.json", "runtime-host.sha256"):
        original_name = "runtime-host/" + leaf
        source = helper.completed_host_original(original_name, completed)
        helper.checked(source, completed["originalMemberPins"][original_name])
        copy_original_file(original, owner, source, ROOT / "build/runtime-host" / leaf, 128 * 1024**2)
    metadata_path = ROOT / "build/runtime-host/host-metadata.json"
    executed_path = helper.completed_host_original("app-split-evidence/host-test-evidence.json", completed)
    host_log = helper.completed_host_original("app-split-evidence/composition-restore-current-original-host191.log", completed)
    metadata_value = json.loads(metadata_path.read_bytes())
    executed = json.loads(executed_path.read_bytes())
    require(metadata_value["hostTests"] == executed["status"] == "EXECUTED_PASS"
            and executed["executedCurrentHostTests"] is True
            and {key: executed["currentSourceBinding"][key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")} ==
                {key: completed["origin"][key] for key in ("sourceCommit", "sourceTree", "runID", "runAttempt")},
            "The original441 Host proof must retain its actual execution identity")
    copied_documents = []
    with zipfile.ZipFile(ROOT / "build/runtime-host/RuntimeHostResources.zip") as packed:
        require(len(packed.namelist()) == len(set(packed.namelist())) == 28821,
                "The exact completed Host packed member inventory differs")
        for name in GENERATED_DOCUMENTS:
            pin = completed["packedDocumentPins"][name]
            body = packed.read("MiniAppSDK/" + name)
            require(len(body) == pin["bytes"] and hashlib.sha256(body).hexdigest() == pin["sha256"],
                    "Original441 generated document differs from the packed archive")
            supplied = private / "completed-host441-documents" / name
            original.put(supplied, body)
            os.chmod(supplied, 0o755 if pin["mode"] == "100755" else 0o644)
            copied_documents.append(copy_original_file(original, owner, supplied, ROOT / name,
                8 * 1024**2, replacement=before_documents[name]))
    require(json.loads((ROOT / "docs/miniapp-sdk/source-inventory.json").read_bytes())["sourceCommit"] ==
            completed["origin"]["sourceCommit"], "Retained generated audit origin must remain441")
'''
c = change('controller.py', c, old, new)
c = change('controller.py', c,
    '"status": "ORIGINAL_HOST_EXECUTED_AND_ORIGINAL_CATALOG_PUBLISHED",',
    '"status": "ORIGINAL_HOST441_RESTORED_AND_ORIGINAL_CATALOG_PUBLISHED",\n'
    '        "hostExecutionOrigin": completed["origin"], "hostTestsExecutedHere": False,\n'
    '        "originalTransportCommand": original.record(transport_log),\n'
    '        "completedHostCustody": original.record(helper.completed_host_root() / "transport.receipt.json"),\n'
    '        "nativeLauncherAdmission": launcher_admission, "restoredPreparedDocuments": copied_documents,')
c = change('controller.py', c,
    '"metadataVerification": "ORIGINAL_PRODUCER_BIND_METADATA; FULL_ORIGINAL_ADMISSION_REQUIRED_BEFORE_CREDIT",',
    '"metadataVerification": "LITERAL_ORIGINAL441_BIND_METADATA; CURRENT151_404_RUNTIME_ADMISSION_REQUIRED_BEFORE_CREDIT",')
c = change('controller.py', c,
    '    """Retain native19, generate original current Host199, then admit unrelated closed evidence."""',
    '    """Install native19 and actual441 Host, then qualify exact completed acceptance without replay."""')
c = change('controller.py', c,
    '    # The original fresh Host producer below runs both exact tooling installs itself.',
    '    # Completed441 retains its actual npm/compiler dependencies inside the whole Host archive.\n'
    '    # No npm-ci replay may overwrite the freshly installed original NativeScript wrappers.')
c = change('controller.py', c,
    '    catalog, host_refresh = refresh_host_support(\n'
    '        original, native, value, owner, evidence, private, donor_catalog, assets, cache)\n'
    '    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(catalog_path),',
    '    catalog, host_refresh = refresh_host_support(\n'
    '        original, native, value, owner, evidence, private, donor_catalog, assets, cache)\n'
    '    tracked_expected_before, tracked_changed_before = dict(tracked.expected), list(tracked.changed)\n'
    '    current_tracked_binding = original.bind_regenerated_tracked_inputs(\n'
    '        tracked, catalog, private / "host-refreshed-native-assets", native)\n'
    '    require(tracked.expected == tracked_expected_before and tracked.changed == tracked_changed_before\n'
    '            and tracked.release_tag == catalog["releaseTag"],\n'
    '            "Only the genuine new catalog tag may change; all ten tracked native leaf identities remain exact")\n'
    '    owner.run(["python3", "Scripts/SDK/native_artifacts.py", "install", "--catalog", str(catalog_path),')
c = change('controller.py', c,
    '"trackedNativePreservation": tracked_proof, "generatedSupportPreservation": support_preservation,\n'
    '            "generatedSourceOutputs": generated_outputs, "widgetFixtureGeneration": fixture_proof,\n'
    '            "preparedDocumentationCopies": held_documents, "foreground": admission["foreground"],',
    '"trackedNativePreservation": tracked_proof, "generatedSupportPreservation": support_preservation,\n'
    '            "currentTrackedCatalogBinding": current_tracked_binding,\n'
    '            "generatedSourceOutputs": generated_outputs, "widgetFixtureGeneration": fixture_proof,\n'
    '            "preparedDocumentationCopies": held_documents, "foreground": admission["foreground"],')
c = change('controller.py', c,
    '    require(host_proof["status"] == "EXECUTED_PASS" and\n'
    '            host_proof["preparationOrigin"] == origin and\n'
    '            host_proof["currentSourceCommit"] == identity["commit"] and\n'
    '            host_proof["origin"]["runID"] == os.environ["GITHUB_RUN_ID"] and\n'
    '            host_proof["executedCurrentHostTests"] is True,\n'
    '            "Current admission did not qualify the genuine original fresh Host proof")',
    '    require(host_proof["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS" and\n'
    '            host_proof["preparationOrigin"] == origin and\n'
    '            host_proof["currentSourceCommit"] == identity["commit"] and\n'
    '            host_proof["origin"] == cfg["completedHostReuse"]["origin"] and\n'
    '            host_proof["executedCurrentHostTests"] is False,\n'
    '            "Current admission did not qualify the exact completed441 Host proof without replay")')
c = change('controller.py', c,
    'admission["status"] == "VERIFIED_CURRENT_HOST_REFRESH_AND_NATIVE_REUSE"',
    'admission["status"] == "VERIFIED_COMPLETED_HOST441_AND_NATIVE_REUSE"')
c = change('controller.py', c,
    '"hostTests": admission["host"], "hostTestsExecutedHere": True,',
    '"hostTests": admission["host"], "hostTestsExecutedHere": False,')
c = change('controller.py', c,
    '"unrelatedAcceptedSuitesReplayed": False, "currentSDKHostAcceptanceExecuted": True,',
    '"unrelatedAcceptedSuitesReplayed": False, "currentSDKHostAcceptanceExecuted": False,\n'
    '            "completedHostExecutionOrigin": cfg["completedHostReuse"]["origin"],')
c = change('controller.py', c,
    '            and producer["hostTests"]["status"] == "EXECUTED_PASS"\n'
    '            and producer["hostTests"]["executedCurrentHostTests"] is True\n'
    '            and producer["hostTests"]["origin"]["runID"] == os.environ["GITHUB_RUN_ID"]\n'
    '            and producer["hostTests"]["origin"]["sourceCommit"] == os.environ["GITHUB_SHA"]',
    '            and producer["hostTests"]["status"] == "REUSED_VERIFIED_COMPLETED_HOST441_PASS"\n'
    '            and producer["hostTests"]["executedCurrentHostTests"] is False\n'
    '            and producer["hostTests"]["origin"] == value["preparationEvidenceReuse"]["completedHostReuse"]["origin"]')
c = change('controller.py', c,
    '"Current input-qualified producer with explicit original Host execution identity is required"',
    '"Current input-qualified producer with explicit completed441 Host execution identity is required"')
c = change('controller.py', c,
    '            result["status"] = "PASS_CURRENT_HOST_REFRESH_AND_PREPARATION"',
    '            result["status"] = "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION"')
c = change('controller.py', c,
    'prior["status"] == "PASS_CURRENT_HOST_REFRESH_AND_PREPARATION"',
    'prior["status"] == "PASS_COMPLETED_HOST441_AND_CURRENT_PREPARATION"')
(B / 'after/controller.py').write_text(c)

h = (B / 'before/helper.py').read_text()
h = change('helper.py', h, '    if "hostRefreshPredecessor" in current:',
    '    if "completedHostPredecessor" in current:\n'
    '        join_completed_host_preparation_source(current, historical, value, head)\n'
    '        return\n    if "hostRefreshPredecessor" in current:')
h = change('helper.py', h, '    if "hostRefresh" in cfg:\n        host_refresh_policy(value)\n    return value, cfg',
    '    if "hostRefresh" in cfg:\n        host_refresh_policy(value)\n'
    '    if "completedHostReuse" in cfg:\n        completed_host_policy(value)\n    return value, cfg')
h = change('helper.py', h, 'def verify(*, write):',
    (B / 'new/helper_functions.py').read_text() + 'def verify(*, write):')
h = change('helper.py', h,
    '    host = (fresh_host_admission(value, cfg, context["source"], write=write) if refreshed\n'
    '            else host_admission(value, cfg, context["source"]))',
    '    completed = "completedHostReuse" in cfg\n'
    '    host = (completed_host_admission(value, cfg, context["source"], write=write) if completed else\n'
    '            fresh_host_admission(value, cfg, context["source"], write=write) if refreshed\n'
    '            else host_admission(value, cfg, context["source"]))')
h = change('helper.py', h,
    '("VERIFIED_CURRENT_HOST_REFRESH_AND_NATIVE_REUSE" if refreshed else STATUS)',
    '("VERIFIED_COMPLETED_HOST441_AND_NATIVE_REUSE" if completed else\n'
    '                       "VERIFIED_CURRENT_HOST_REFRESH_AND_NATIVE_REUSE" if refreshed else STATUS)')
h = change('helper.py', h,
    '"completedAcceptanceReplayed": refreshed, "currentAppOrDeviceAcceptance": "NOT_RUN"',
    '"completedAcceptanceReplayed": refreshed and not completed, "currentAppOrDeviceAcceptance": "NOT_RUN"')
h = change('helper.py', h,
    '    if refreshed:\n        proof["currentHostSDKInputsChanged"] = True',
    '    if completed:\n        proof["completedHostOrigin"] = cfg["completedHostReuse"]["origin"]\n'
    '        proof["currentHostSDKInputsChangedFrom441"] = False\n'
    '    if refreshed:\n        proof["currentHostSDKInputsChanged"] = True')
h = change('helper.py', h,
    'source["parent"] == (cfg["hostRefresh"]["source"]["commit"] if "hostRefresh" in cfg',
    'source["parent"] == (cfg["completedHostReuse"]["origin"]["sourceCommit"] if "completedHostReuse" in cfg else\n'
    '                                      cfg["hostRefresh"]["source"]["commit"] if "hostRefresh" in cfg')
h = change('helper.py', h,
    'parser.add_argument("action", choices=("observe-system-tool", "admit", "verify"))',
    'parser.add_argument("action", choices=("observe-system-tool", "restore-host441", "admit", "verify"))')
h = change('helper.py', h,
    '    if args.action == "observe-system-tool":',
    '    if args.action == "restore-host441":\n        restore_completed_host_originals()\n'
    '    elif args.action == "observe-system-tool":')
(B / 'after/helper.py').write_text(h)

w = (B / 'before/workflow.yml').read_text()
marker = '\n  sdk-mini-composition:\n'
prefix, selected = w.split(marker)
def workflow(before, after):
    global w, selected
    assert before in selected and selected.count(before) == 1
    w = change('workflow.yml', w, before, after)
    selected = w.split(marker)[1]
workflow('name: Fresh original Host SDK, qualified five and genuine companion export',
         'name: Completed original Host, qualified five and genuine companion export')
workflow('HOST_PROOF_MODE: host191-composition-v1', 'HOST_PROOF_MODE: host441-completed-reuse-v1')
workflow('fetch-depth: 17', 'fetch-depth: 18')
workflow('name: Retain native19, refresh original Host199 and publish its genuine catalog',
         'name: Install native19, adopt completed Host441 and publish its genuine catalog')
workflow("if os.environ.get('HOST_PROOF_MODE') == 'host191-composition-v1':",
         "if os.environ.get('HOST_PROOF_MODE') == 'host441-completed-reuse-v1':")
workflow("              assert host_tests['status'] == 'EXECUTED_PASS'\n"
         "              assert host_tests['executedCurrentHostTests'] is True\n"
         "              assert host_tests['origin']['runID'] == os.environ['GITHUB_RUN_ID']\n"
         "              assert host_tests['origin']['sourceCommit'] == os.environ['GITHUB_SHA']",
         "              assert host_tests['status'] == 'REUSED_VERIFIED_COMPLETED_HOST441_PASS'\n"
         "              assert host_tests['executedCurrentHostTests'] is False\n"
         "              assert host_tests['origin']['runID'] == '46464161362'\n"
         "              assert host_tests['origin']['runAttempt'] == '2'\n"
         "              assert host_tests['origin']['sourceCommit'] == '441b0cb4ca01e4bbd4db477cb5ca9e68a514f868'\n"
         "              assert host_tests['origin']['overall'] == 'FAIL'")
workflow("This continuation requires genuine original current Host199 and unchanged closed5fa evidence scopes",
         "This continuation requires exact completed441 Host199 and unchanged closed5fa evidence scopes")
workflow("Read composition-preparation-reuse-admission.json: original Host191/lifecycle7/CLI1 and packed Jitless execute for the actual changed404-input SDK. Historical2ae/5fa Host evidence remains literal. Only unchanged44-source foreground53 and accepted five use exact original source/runtime eligibility without replay.",
         "Read composition-preparation-reuse-admission.json: original441 Host191/lifecycle7/CLI1 and packed Jitless are reused only after complete151/404 source/runtime/whole archive admission. Literal441 exporter FAIL and older2ae/5fa evidence stay separate. Foreground53, original five and original199 are not replayed.")
workflow("'restorationMaximum': 60, 'lifetimeReuseMaximum': 7, 'pairedMaximum': 5, 'totalMaximum': 72",
         "'restorationMaximum': 61, 'lifetimeReuseMaximum': 7, 'pairedMaximum': 5, 'totalMaximum': 73")
workflow("Actual original stage-sdk and fresh Host199 regenerate the changed fingerprint and four generated documents. Original full catalog20 is exported/published with19 whole archives unchanged. All source/archive/signature guards, exact1024+1 SDK boundary, native16, original failures and fresh physical prerequisites remain explicit; no framework construction.",
         "Original441 genuinely staged the404-input SDK and passed Host199/packed Jitless. A fresh original19 install is followed by exact completed441 archive/proof/document restoration, whole wrapper/upstream admission and unchanged complete catalog export/publish/install. Four explicit API GETs plus at most one token-free storage redirect replace the old Host execution command; no behavioral replay or native framework construction.")
assert w.split(marker)[0] == prefix
(B / 'after/workflow.yml').write_text(w)
(B / 'source-splices.json').write_text(json.dumps(splices, ensure_ascii=False, indent=2) + '\n')
for name in ('controller.py', 'helper.py'):
    ast.parse((B / 'after' / name).read_bytes())
print(json.dumps({'splices': len(splices), 'sourceOnlyAST': 'PASS', 'runtime': 'NOT_RUN'}))
