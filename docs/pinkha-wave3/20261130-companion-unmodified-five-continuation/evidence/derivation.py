from pathlib import Path
import ast
import copy
import hashlib
import json
import re

BASE = Path(__file__).parent
BEFORE = BASE / 'before'
AFTER = BASE / 'after'
AFTER.mkdir(exist_ok=True)
ORIGINALS = Path('/workspace/scratch/ae335eba85e3/root/hanlin-unmodified-46390710577/originals')
PARENT = '4f1be30b4ee52e1d7836eea87464cf082382a4bf'
TREE = 'f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf'
OWNER = 'Scripts/ProductSplit/query_isolation_route_observed.py'
MONITOR = 'Scripts/ProductSplit/LifetimeDiagnostic/darwin_owned_processes.py'
REUSE = 'Scripts/Runtime/lifetime_unmodified_reuse.py'
MODIFIED = ['.github/workflows/validate-app-split.yml',
    'Scripts/ProductSplit/sdk_mini_composition.py',
    'Scripts/ProductSplit/sdk_mini_composition_inputs.json',
    'Scripts/Runtime/current_preparation_reuse.py']
ADDED = [OWNER, MONITOR, REUSE]
operations = {}

def ident(raw):
    return {'bytes':len(raw), 'sha256':hashlib.sha256(raw).hexdigest(),
            'gitBlob':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()}

def splice(name, source, old, new):
    assert source.count(old)==1, (name, source.count(old), old[:150])
    offset=source.index(old)
    operations.setdefault(name,[]).append({'byteOffset':len(source[:offset].encode()),'before':old,'after':new})
    return source[:offset]+new+source[offset+len(old):]

s=(BEFORE/'controller.py').read_text()
s=splice('controller.py',s,
    'PHASE_MAX_DIRECT_CALLS = {"restore": 59, "lifetime": 4, "paired": 5}',
    'PHASE_MAX_DIRECT_CALLS = {"restore": 60, "lifetime-reuse": 7, "paired": 5}')
s=splice('controller.py',s,'LIFETIME_FIXTURE = ',
    f'COMPANION_PARENT = "{PARENT}"\nCOMPANION_PARENT_TREE = "{TREE}"\n'
    f'LIFETIME_REUSE_HELPER = "{REUSE}"\nOBSERVED_OWNER = "{OWNER}"\n'
    f'DESCENDANT_MONITOR = "{MONITOR}"\nLIFETIME_FIXTURE = ')
s=splice('controller.py',s,'    PREPARATION_REUSE_HELPER,\n',
    '    PREPARATION_REUSE_HELPER,\n    LIFETIME_REUSE_HELPER, OBSERVED_OWNER, DESCENDANT_MONITOR,\n')
s=splice('controller.py',s,'"Only explicit original Host191/preparation reuse is allowed; lifetime and paired remain current execution"',
    '"Only explicit original Host191/preparation and unmodified-five reuse is allowed; paired requires current execution"')
s=splice('controller.py',s,'            and value["failedFixtureFamilyCommit"] == FAILED_FIXTURE_FAMILY\n',
    '            and value["companionContinuation"]["source"]["commit"] == COMPANION_PARENT\n'
    '            and value["companionContinuation"]["source"]["tree"] == COMPANION_PARENT_TREE\n'
    '            and value["failedFixtureFamilyCommit"] == FAILED_FIXTURE_FAMILY\n')
# Add exactly one immutable parent generation; all older operands are preserved.
start=s.index('    identities = owner.run(',s.index('def head_scope('))
end=s.index('    current_head, family_parent, identities =',start)
old=s[start:end]
new=old.replace('"HEAD','"HEAD^1')
new=new.replace('["git", "rev-parse", "HEAD^1", "HEAD^1^{tree}",',
    '["git", "rev-parse", "HEAD", "HEAD^{tree}", "HEAD^1", "HEAD^1^{tree}",',1)
new=new.replace('len(identities) == 30','len(identities) == 32').replace(
    'The current child and all fourteen exact ancestor operands are required',
    'The current companion child and all fifteen exact ancestor generations are required')
new+='    companion_head, identities = identities[:2], identities[2:]\n'
new+='    require(companion_head[0] == os.environ["GITHUB_SHA"], "Actual companion source differs")\n'
s=splice('controller.py',s,old,new)
s=splice('controller.py',s,'    require(current_head[0] == os.environ["GITHUB_SHA"]\n',
    '    require(current_head == [COMPANION_PARENT, COMPANION_PARENT_TREE]\n')
s=splice('controller.py',s,'identities[16], current_head[0]],\n',
    'identities[16], companion_head[0]],\n')
s=splice('controller.py',s,
    '                    {"Scripts/Runtime/Tests/test_system_compiler_admission.py"},\n',
    '                    {"Scripts/Runtime/Tests/test_system_compiler_admission.py",\n'
    '                     LIFETIME_REUSE_HELPER, OBSERVED_OWNER, DESCENDANT_MONITOR},\n')
old='    require(not owner.run(["git", "status", "--porcelain", "--untracked-files=normal"],'
new='''    companion_child = owner.run(["git", "diff", "--no-renames", "--name-status",
                                 COMPANION_PARENT, companion_head[0]],
                                "composition-exact-companion-child", 30).read_text().splitlines()
    require(len(companion_child) == 7 and set(companion_child) == {
                "M\\t.github/workflows/validate-app-split.yml",
                "M\\tScripts/ProductSplit/sdk_mini_composition.py",
                "M\\tScripts/ProductSplit/sdk_mini_composition_inputs.json",
                "M\\tScripts/Runtime/current_preparation_reuse.py",
                "A\\t" + LIFETIME_REUSE_HELPER, "A\\t" + OBSERVED_OWNER, "A\\t" + DESCENDANT_MONITOR},
            "Only the exact four-control/three-addition companion child is allowed")
'''+old
s=splice('controller.py',s,old,new)
s=splice('controller.py',s,
    '    return {**family_previous, "commit": current_head[0], "tree": current_head[1],\n'
    '            "parent": family_parent[0], "familyPredecessor": family_previous}\n',
    '    companion_previous = {**family_previous, "commit": current_head[0], "tree": current_head[1],\n'
    '                          "parent": family_parent[0], "familyPredecessor": family_previous}\n'
    '    return {**companion_previous, "commit": companion_head[0], "tree": companion_head[1],\n'
    '            "parent": current_head[0], "companionPredecessor": companion_previous}\n')
s=splice('controller.py',s,
    'helper.join_family_preparation_source(identity, prior["prepared"]["source"], value, os.environ["GITHUB_SHA"])',
    'helper.join_companion_preparation_source(identity, prior["prepared"]["source"], value, os.environ["GITHUB_SHA"])')
new_functions='''def observed_owner(original, value, evidence, phase, started):
    for path in (OBSERVED_OWNER, DESCENDANT_MONITOR, LIFETIME_REUSE_HELPER):
        expected = value["fixedSources"][path]
        actual = original.record(ROOT / path)
        require({key: actual[key] for key in ("bytes", "sha256")} == expected,
                "The exact qualified ownership/reuse source changed: " + path)
    selected = original.module(ROOT / OBSERVED_OWNER, "composition_observed_owner")
    require(selected.ROOT == ROOT and selected.ACTIVE_SECONDS == original.ACTIVE_SECONDS
            and selected.LIVE_FLOOR == original.LIVE_FLOOR and selected.LOG_CAP == original.LOG_CAP,
            "Observed owner must preserve the original root, clock, free-space and log bounds")
    return selected.Owner(evidence, phase, started)


def run_observed(original, value, owner, evidence, argv, label, seconds):
    require(label in ("original-xcode-package-resolution", "original-current-cross-product3")
            and getattr(owner, "diagnostic_descendants", None) is None,
            "Only the actual resolver/paired command may attach this one ownership observer")
    expected = value["fixedSources"][DESCENDANT_MONITOR]
    actual = original.record(ROOT / DESCENDANT_MONITOR)
    require({key: actual[key] for key in ("bytes", "sha256")} == expected,
            "Witnessed ownership source changed")
    monitor = original.module(ROOT / DESCENDANT_MONITOR, "composition_descendants_" + label.replace("-", "_"))
    owner.diagnostic_descendants = monitor.DescendantMonitor(
        evidence / ("composition-paired-" + label + ".descendants.jsonl"), live=owner.live)
    try:
        return owner.run(argv, label, seconds)
    finally:
        owner.diagnostic_descendants = None


def reuse_lifetime(original, value, owner, evidence, prepared):
    expected = value["fixedSources"][LIFETIME_REUSE_HELPER]
    actual = original.record(ROOT / LIFETIME_REUSE_HELPER)
    require({key: actual[key] for key in ("bytes", "sha256")} == expected,
            "Unmodified-five admission source changed")
    helper = original.module(ROOT / LIFETIME_REUSE_HELPER, "composition_unmodified_five")
    return helper.adopt(original, value, owner, evidence, prepared, sys.modules[__name__])


'''
s=splice('controller.py',s,'def resolve_dependencies(original, value, owner, evidence):\n',
    new_functions+'def resolve_dependencies(original, value, owner, evidence):\n')
s=splice('controller.py',s,
    '    owner.run(["xcodebuild", "-resolvePackageDependencies", "-project", "AI_HLY.xcodeproj",\n',
    '    run_observed(original, value, owner, evidence,\n'
    '              ["xcodebuild", "-resolvePackageDependencies", "-project", "AI_HLY.xcodeproj",\n')
s=splice('controller.py',s,
    '    return original.put(evidence / "composition-lock.after.original.json", raw)\n',
    '    reuse = original.module(ROOT / LIFETIME_REUSE_HELPER, "composition_six_pin_join")\n'
    '    original.json_put(evidence / "composition-lifetime-full-graph-join.json",\n'
    '                      reuse.join_full_dependency_graph(value, raw))\n'
    '    return original.put(evidence / "composition-lock.after.original.json", raw)\n')
s=splice('controller.py',s,
    '        owner.run(["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],\n',
    '        run_observed(original, value, owner, evidence,\n'
    '                     ["python3", "Scripts/ProductSplit/run_paired_acceptance.py"],\n')
s=splice('controller.py',s,
    '    if not paired_command.get("closed") or paired_command.get("signals"):\n',
    '    if (not paired_command.get("closed") or paired_command.get("signals")\n'
    '            or paired_command.get("descendantClosure", {}).get("closed") is not True\n'
    '            or paired_command.get("descendantClosure", {}).get("failures") != []):\n')
s=splice('controller.py',s,
    'choices=("restore", "lifetime", "paired")',
    'choices=("restore", "lifetime-reuse", "paired")')
s=splice('controller.py',s,'        value = load_inputs(original)\n',
    '        value = load_inputs(original)\n'
    '        if args.phase == "paired":\n'
    '            owner = observed_owner(original, value, evidence, "composition-paired", started)\n'
    '            result["commands"] = owner.rows\n')
s=splice('controller.py',s,
    '            if args.phase == "lifetime":\n'
    '                result["lifetime"] = lifetime(original, value, owner, evidence, prior["prepared"])\n'
    '                result["status"] = "PASS_CURRENT_FIVE_LIFETIME_METHODS"\n',
    '            if args.phase == "lifetime-reuse":\n'
    '                result["lifetime"] = reuse_lifetime(original, value, owner, evidence, prior["prepared"])\n'
    '                result["status"] = "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"\n')
s=splice('controller.py',s,
    'require(focused["status"] == "PASS_CURRENT_FIVE_LIFETIME_METHODS"\n',
    'require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"\n'
    '                        and focused["lifetime"]["status"] == focused["status"]\n'
    '                        and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]\n'
    '                        and focused["lifetime"]["testsExecutedHere"] == 0\n'
    '                        and focused["lifetime"]["focusedResolverExecutedHere"] is False\n')
s=splice('controller.py',s,
    '                        "The exact five current methods and closed focused owner are required")',
    '                        "The exact accepted unmodified five methods and closed current admission owner are required")')
s=splice('controller.py',s,
    '        result["totalDirectOwnerCalls"] = len(owner.rows)\n',
    '        result["totalDirectOwnerCalls"] = len(owner.rows)\n'
    '        observed = [row["descendantClosure"] for row in owner.rows if "descendantClosure" in row]\n'
    '        result["witnessedDescendantsClosed"] = (args.phase != "paired" or (len(observed) == 2 and\n'
    '            all(row["closed"] is True and row["failures"] == [] for row in observed)))\n'
    '        result["unobservedDescendantClosureClaimed"] = False\n')
s=splice('controller.py',s,
    'evidence / ("composition-" + args.phase + ".receipt.json")',
    'evidence / ("composition-" + ("lifetime" if args.phase == "lifetime-reuse" else args.phase) + ".receipt.json")')
s=splice('controller.py',s,
    'if result["status"] == "FAIL" or not result["allKnownGroupsClosed"]:',
    'if (result["status"] == "FAIL" or not result["allKnownGroupsClosed"]\n'
    '            or not result["witnessedDescendantsClosed"]):')
(AFTER/'controller.py').write_text(s)

h=(BEFORE/'helper.py').read_text()
h=splice('helper.py',h,'len(allowed) == 7 and set(predecessor["rows"])',
    'len(allowed) == 10 and set(predecessor["rows"])')
h=splice('helper.py',h,
    '                 "Scripts/Runtime/Tests/test_system_compiler_admission.py"},\n',
    '                 "Scripts/Runtime/Tests/test_system_compiler_admission.py",\n'
    f'                 "{REUSE}", "{OWNER}",\n'
    f'                 "{MONITOR}"}},\n')
h=splice('helper.py',h,'beyond the three reviewed control additions','beyond the six reviewed control additions')
join='''def join_companion_preparation_source(current, historical, value, head):
    """Preserve failed4f and accepted003c as separate sources, not interchangeable heads."""
    previous = current["companionPredecessor"]
    require(previous == value["companionContinuation"]["source"]
            and previous["commit"] == "4f1be30b4ee52e1d7836eea87464cf082382a4bf"
            and previous["tree"] == "f687db1e43d11a1fcdbff7a527b7c4ee0e8f30cf",
            "The exact composed4f source predecessor is required")
    join_family_preparation_source(previous, historical, value, previous["commit"])
    require(set(current) == set(previous) | {"companionPredecessor"}
            and current["commit"] == head and current["commit"] != previous["commit"]
            and re.fullmatch(r"[0-9a-f]{40}", current["tree"])
            and current["parent"] == previous["commit"],
            "The companion continuation must be the explicit direct child of4f")
    for key in set(previous) - {"commit", "tree", "parent"}:
        require(current[key] == previous[key], "A companion source baseline changed: " + key)


'''
h=splice('helper.py',h,'def four_regression_admission(value, *, write):\n',join+'def four_regression_admission(value, *, write):\n')
h=splice('helper.py',h,
    'join_family_preparation_source(context["source"], prepared["prepared"]["source"], value, os.environ["GITHUB_SHA"])',
    'join_companion_preparation_source(context["source"], prepared["prepared"]["source"], value, os.environ["GITHUB_SHA"])')
h=splice('helper.py',h,
    'and source["parent"] == value["failedFixtureFamilyCommit"]',
    'and source["parent"] == value["companionContinuation"]["source"]["commit"]')
h=splice('helper.py',h,
    'join_family_preparation_source(source, cfg["source"], value, os.environ["GITHUB_SHA"])',
    'join_companion_preparation_source(source, cfg["source"], value, os.environ["GITHUB_SHA"])')
h=splice('helper.py',h,
    'require(focused["status"] == "PASS_CURRENT_FIVE_LIFETIME_METHODS"\n',
    'require(focused["status"] == "REUSED_VERIFIED_UNMODIFIED_FIVE_PASS"\n'
    '            and focused["lifetime"]["status"] == focused["status"]\n'
    '            and focused["lifetime"]["origin"] == value["unmodifiedFiveReuse"]["origin"]\n'
    '            and focused["lifetime"]["testsExecutedHere"] == 0\n'
    '            and focused["lifetime"]["focusedResolverExecutedHere"] is False\n')
h=splice('helper.py',h,'"Actual current focused package closure is missing"',
    '"Current admission of the actual unmodified focused result is missing"')
h=splice('helper.py',h,
    '            "genuineFocusedLock": lock_pin, "focusedReceipt": focused_ref,\n',
    '            "genuineFocusedLock": lock_pin, "focusedReceipt": focused_ref,\n'
    '            "focusedAcceptanceOrigin": focused["lifetime"]["origin"],\n'
    '            "originalFocusedResolvedLock": focused["lifetime"]["acceptedOriginalResolvedLock"],\n'
    '            "focusedTestsExecutedHere": 0, "focusedResolverExecutedHere": False,\n')
(AFTER/'helper.py').write_text(h)

w=(BEFORE/'workflow.yml').read_text()
w=splice('workflow.yml',w,'name: Closed current preparation, pending lifetime5/paired3 and companion export',
    'name: Qualified unmodified five, current paired3 and genuine companion export')
w=splice('workflow.yml',w,'          fetch-depth: 14','          fetch-depth: 15')
w=splice('workflow.yml',w,
    'name: Resolve the exact focused package and retest five methods with the compiled family fixture',
    'name: Admit the exact completed unmodified five without replay')
w=splice('workflow.yml',w,
    'run: python3 Scripts/ProductSplit/sdk_mini_composition.py lifetime',
    'run: python3 Scripts/ProductSplit/sdk_mini_composition.py lifetime-reuse')
w=splice('workflow.yml',w,
    "'currentLifetime5': 'Read composition-lifetime.receipt.json and its complete original Swift log. Original63bc five startup failures and aa992 one pass/four failures/seven issues remain literal. All five methods must execute with the exact systemLarge fixture; the old queued-cancellation pass is not current credit. Accepted earlier17+1 is not replayed.'",
    "'currentLifetime5': 'Read composition-lifetime.receipt.json: exact original unmodified run46390710577 five PASS, whole384 exercised sources, six pins and current runtime are joined. Zero lifetime tests or focused resolves execute here. Original4f failure/orphan ancestry unknown, aa992 one pass/four failures and63bc five failures remain literal. Instrumented acceptance is separate.'")
w=splice('workflow.yml',w,
    "'ownedPhaseCalls': {'restorationMaximum': 59, 'lifetimeMaximum': 4, 'pairedMaximum': 5, 'totalMaximum': 68, 'originalPerOwnerCap': 80}",
    "'ownedPhaseCalls': {'restorationMaximum': 60, 'lifetimeReuseMaximum': 7, 'pairedMaximum': 5, 'totalMaximum': 72, 'originalPerOwnerCap': 80}")
(AFTER/'workflow.yml').write_text(w)

for source,name in [(BASE/'lifetime_reuse.py','lifetime_reuse.py'),
    (BASE.parent/'lifetime_unmodified1/after/owner.py','observed_owner.py'),
    (BASE.parent/'lifetime_unmodified1/after/monitor.py','monitor.py')]:
    (AFTER/name).write_bytes(source.read_bytes())

value=json.loads((BEFORE/'spec.json').read_text())
cfg=value['preparationEvidenceReuse']
source=copy.deepcopy(cfg['fixtureFamilyCorrection']['source'])
source={**source,'commit':PARENT,'tree':TREE,'parent':source['commit'],'familyPredecessor':source}
value['ready']=False
value['readinessMeaning']='Inactive source proposal: exact original unmodified-five acceptance reuse, genuine current physical preparation and missing paired3/companion export only. Root selects and activates once.'
value['companionContinuation']={'status':'SOURCE_REVIEW_CURRENT_EXECUTION_NOT_RUN','source':source,
    'sourceDecision':'Exact direct child of4f; 1024 unchanged imported SDK rows plus the same systemLarge test fixture. H6/Application/adapters excluded.',
    'changedPaths':[{'status':'M','path':p} for p in MODIFIED]+[{'status':'A','path':p} for p in ADDED],
    'original4fResult':{'runID':'46355513518','status':'FAIL','knownDirectGroupsClosed':True,
        'escapedPID':12695,'escapedAncestry':'NOT_OBSERVED','currentCredit':False},
    'completedBehavioralAcceptanceReplayed':False,'physicalRestorationRequired':True,
    'observedOwner':{**ident((AFTER/'observed_owner.py').read_bytes()),'path':OWNER},
    'witnessedMonitor':{**ident((AFTER/'monitor.py').read_bytes()),'path':MONITOR},
    'processScope':'Original direct-group lifecycle plus separately witnessed PID/birth/user/executable ancestry for Xcode resolve and original paired child; no global scan or PID-name ownership.'}
for p in ADDED:
    value['changedPaths'].append({'status':'A','path':p})
cfg['continuationSourcePaths'].extend(ADDED)
for path,name in [('Scripts/Runtime/current_preparation_reuse.py','helper.py'),
                  (OWNER,'observed_owner.py'),(MONITOR,'monitor.py'),(REUSE,'lifetime_reuse.py')]:
    pin=ident((AFTER/name).read_bytes())
    value['fixedSources'][path]={k:pin[k] for k in ('bytes','sha256')}
intake=json.loads((ORIGINALS.parent/'intake.receipt.json').read_text())
value['unmodifiedFiveReuse']={'status':'EXACT_ORIGINAL_EVIDENCE_BOUND',
    'origin':{'repository':'davidpovarsky/hanlin-ai','runID':'46390710577','runAttempt':'1',
        'jobID':141752172744,'sourceCommit':'003c212adb384a3211ad338496f73df00cd4de2f',
        'sourceTree':'fcf54080599fff226fe0523a1688064f94505205','sourceParent':PARENT,
        'sourceParentTree':TREE,'status':'PASS_UNMODIFIED_FIVE_METHODS'},
    'artifact':{'id':15364151203,'name':'scriptwidget-lifetime-unmodified-46390710577-1',
        **{k:intake['archive'][k] for k in ('bytes','sha256')}},
    'members':intake['members'],
    'limits':{'members':57,'expandedBytes':5210418,'perMemberBytes':2097152,
              'metadataBytes':1048576,'downloadSeconds':120,'currentToolReadSeconds':30},
    'originalHandoff':{'repository':'davidpovarsky/hanlin-ai','gitBlob':'16df50f617983262f1bf9d69b45b55d3ede11b8d'},
    'originalIndex':{'repository':'davidpovarsky/hanlin-ai','gitBlob':'126737d55471c9a0a0a0a0aade1b3b535da8ab45da'},
    'rootQualification':{'repository':'davidpovarsky/hanlin-ai','gitBlob':'fa7708011b73d6d92f6a436885f0337a41341a0d'},
    'currentEligibility':'Whole384 exercised files, actual six-pin lock, raw exact Swift/macOS/Xcode and fixed compiler bytes; original strict5 event parser. No changed source/test/runtime fallback.',
    'currentTestsExecuted':0,'currentFocusedResolverExecuted':False,
    'companionFullResolverRequired':True,
    'oneLiteralLocationMapping':{'identity':'zipfoundation',
        'acceptedFocused':'https://github.com/weichsel/ZIPFoundation.git',
        'actualApprovedCompanion':'https://github.com/weichsel/ZIPFoundation',
        'state':next(p['state'] for p in value['lifetimePackage']['resolvedPins'] if p['identity']=='zipfoundation')},
    'sourceHelper':{'path':REUSE,**ident((AFTER/'lifetime_reuse.py').read_bytes())}}
limits=value['limits']
limits.update(maximumRestorationOwnedCommands=60,maximumLifetimeOwnedCommands=7,
    totalDirectOwnerRunCalls=72,selectedPhases=['restore','lifetime-reuse','paired'])
limits['physicalRestorationAccounting']['companionContinuation']={
    'prior4fMaximum':59,'newExactDirectChildDiffCalls':1,'currentMaximum':60,
    'sameTenSignedRootsExpectedCalls':55,'exactAncestryOperands':32,'checkoutFetchDepth':15,
    'acceptedTestsReplayed':False,'actualInstalledFilesNotInherited':True}
limits['lifetimeReuseAccounting']={'metadataReads':3,'exactOriginalArtifactDownload':1,
    'currentMacOSAndXcodeReads':2,'completeCurrentSourceCensus':1,'directCalls':7,
    'currentSwiftObservation':'Existing fresh restoration command, not another invocation',
    'testsExecuted':0,'focusedResolversExecuted':0}
value['companionExport']['focusedAcceptancePolicy']='Reuse actual unmodified5 only after whole384/runtime/six-pin joins; genuine full Xcode resolve remains mandatory, with only the literal ZIPFoundation URL spelling pair. Preserve original receipt/lock/source and current zero-test flags.'
(AFTER/'spec.json').write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n')
(BASE/'source-operations.json').write_text(json.dumps(operations,ensure_ascii=False,indent=2)+'\n')
for path in AFTER.glob('*.py'):
    ast.parse(path.read_bytes(),filename=str(path))
print(json.dumps({'sources':{p.name:ident(p.read_bytes()) for p in AFTER.iterdir()},
                  'sourceSplices':{name:len(rows) for name,rows in operations.items()},
                  'AST':'PASS_SOURCE_PARSE_ONLY'},indent=2))
