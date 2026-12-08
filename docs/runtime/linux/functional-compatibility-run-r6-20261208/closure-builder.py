"""Close the completed R6 evidence; no compiler, guest, package or network call."""
import datetime
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import zipfile

S = pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
W = pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r6')
D = pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-dispatch-ff770f81-r6')
C = pathlib.Path('/Users/m1/builds/hanlin-linux-compatibility-closure-ff770f81-r6')
P = S/'docs/runtime/linux/functional-compatibility-run-r6-20261208'
CODE = 'a57e71263429906c7dd95b1124313a82b0833cab'
DOCS = '6bc5618a2d97490d2f78b2fb8620fb5bf03eb772'
SPEC_PATH = 'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/compatibility-spec-r6.json'
SPEC_SHA = 'f194fbaaae10d8f428f4acc560001544b8a844a903729afdd8e11630b556efbc'
REVIEW_SHA = '5978165544573ada2246b6f22975bc1debd30ba6d2bdb30e58e48f159eab7346'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def encoded(value):
    return (json.dumps(value,indent=2,sort_keys=True,allow_nan=False)+'\n').encode()


def read(path):
    return json.loads(path.read_bytes())


def git(*args):
    return subprocess.check_output(['git',*args],cwd=S,timeout=15)


def write(path,data):
    assert not path.exists()
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(data)


assert len(REVIEW_SHA) == 64
assert git('rev-parse','HEAD').decode().strip() == DOCS
assert not C.exists() and not P.exists()
terminal = read(D/'terminal.json')
assert terminal['returncode'] == 0 and terminal['supervisorTimeout'] is False and terminal['automaticRetries'] == 0
runtime_summary = read(W/'receipts/compatibility-summary.json')
assert runtime_summary['status'] == 'ORDINARY_APK_AND_SEVEN_TOOL_FIXTURES_PASSED'
assert runtime_summary['source_revision'] == '3e36254af48c34214e739f5b5a0c09ae220a49ca'
assert runtime_summary['specification_sha256'] == SPEC_SHA
assert all(runtime_summary[k] is False for k in ('product_acceptance','physical_device_acceptance','distribution_allowed'))
cleanup = read(D/'process-absence.json')
assert cleanup['allObservedOwnedPIDsAbsent'] and cleanup['distinctObservedPIDs'] == 14 and cleanup['observedIdentityRecords'] == 141
assert all(v['reason'] is None and v['thread_closed'] for v in cleanup['resourceMetrics'].values())
assert (W/'receipts/inputs-before.json').read_bytes() == (W/'receipts/inputs-after.json').read_bytes()
assert sha((W/'receipts/inputs-after.json').read_bytes()) == '14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930'
review_file = D/'outcome-review/closed/attempt-r6-result-review.json'
assert sha(review_file.read_bytes()) == REVIEW_SHA
selected_bytes = sum(p.stat().st_size for group in ('raw','receipts','gates') for p in (W/group).rglob('*') if p.is_file())
free_before = shutil.disk_usage(C.parent).free
incremental_estimate = 2*(selected_bytes+40*1024**2)+16*1024**2
assert free_before >= 6*1024**3+incremental_estimate
os.nice(10)
C.mkdir()
P.mkdir()
entries = []
entry_by_name = {}


def retain(name,data,origin,public=True):
    assert name not in entry_by_name
    write(C/name,data)
    entry = dict(path=name,bytes=len(data),sha256=sha(data),origin=origin,publicMetadata=public)
    entries.append(entry)
    entry_by_name[name] = entry
    if public:
        write(P/name,data)


for group in ('raw','receipts','gates'):
    for path in sorted((W/group).rglob('*')):
        if path.is_file():
            assert not path.is_symlink()
            name = path.relative_to(W).as_posix()
            public = name != 'raw/original-apk' and not name.endswith(('.bin','.apk'))
            retain(name,path.read_bytes(),str(path),public)
for name in ('compatibility-phase.json','Package.swift'):
    retain(name,(W/name).read_bytes(),str(W/name))
for path in sorted(D.iterdir()):
    if path.is_file():
        retain('dispatch/'+path.name,path.read_bytes(),str(path))
for path in sorted((D/'outcome-review').rglob('*')):
    if path.is_file():
        retain('review/'+path.relative_to(D/'outcome-review').as_posix(),path.read_bytes(),str(path))
retain('closure-builder.py',pathlib.Path(__file__).read_bytes(),'Executed read-only closure builder')

binary = W/'build/out/Products/Release/HanlinLinuxUpstreamPOC'
binary_data = binary.read_bytes()
assert len(binary_data) == 35462280 and sha(binary_data) == 'ada06f6934b2fe30c3b68294ff55bbf28f7fa4ecbc31b1ee1c2b2eba47a2e7ab'
retain('binary/HanlinLinuxUpstreamPOC',binary_data,str(binary),False)
source_paths = git('ls-tree','-r','--name-only',CODE,'Scripts/Runtime/linux-poc').decode().splitlines()
for name in source_paths:
    if name.endswith(('.py','.swift','.json','.sh','.js','.txt','.db','.whl')):
        retain('controller-source/'+name,git('show',CODE+':'+name),'git '+CODE+':'+name,False)
spec = git('show',CODE+':'+SPEC_PATH)
assert sha(spec) == SPEC_SHA
retain('source-spec.json',spec,'git '+CODE+':'+SPEC_PATH)
actual = (W/'Sources/HanlinLinuxUpstreamPOC/main.swift').read_bytes()
assert sha(actual) == '4b800f1f7921b6704e15d0a8a4b7a9d05a8a8b283530ee91c502e2d5037f42f0'
assert actual == (C/'controller-source/Scripts/Runtime/linux-poc/Sources/HanlinLinuxUpstreamPOC/main.swift').read_bytes()
source_admission = 'docs/runtime/linux/functional-compatibility-source-20261208/fetch-binding-r6/'
for relative in ('source-review/closed/r6-fetch-binding-source-review.json','preflight/preflight.json','review-preflight-manifest.json'):
    retain('source-admission/'+relative,git('show',DOCS+':'+source_admission+relative),'git '+DOCS+':'+source_admission+relative,False)

phase = read(W/'compatibility-phase.json')
assert phase['run_id'] == 'compatibility-0804-ff770f81-r6'
phase_sha = sha((W/'compatibility-phase.json').read_bytes())
stages = ['cli','indexes','fetch','install','tools','complete']
assert sorted(p.name.removesuffix('.admission.json') for p in (W/'gates').glob('*.admission.json')) == sorted(stages)
for stage in stages:
    request = W/'gates'/(stage+'.request.json')
    admission = read(W/'gates'/(stage+'.admission.json'))
    assert admission['run_id'] == phase['run_id'] and admission['phase_spec_sha256'] == phase_sha
    assert admission['request_sha256'] == sha(request.read_bytes()) and admission['status'] == 'ADMITTED'
    assert (W/'gates'/(stage+'.admission.json')).read_bytes() == (W/'receipts'/('gate-'+stage+'.json')).read_bytes()
commands = {p.name.removesuffix('.command.json'):read(p) for p in (W/'raw').glob('*.command.json')}
assert len(commands) == 22
helps = {'apk-help','apk-help-add','apk-help-query','apk-help-fetch','apk-help-verify'}
for name,row in commands.items():
    expected_exit = 1 if name in helps else 0
    assert row['run_id'] == phase['run_id'] and row['command']['id'] == name
    assert row['shell_exit'] == expected_exit and row['termination'] == 'exited('+str(expected_exit)+')' and not row['timed_out']
    for stream in ('stdout','stderr'):
        item = row[stream]
        retained = entry_by_name[item['path']]
        assert retained['bytes'] == item['bytes'] and retained['sha256'] == item['sha256']
payloads = read(W/'receipts/authenticated-package-payloads.json')
selection = read(W/'receipts/original-solver-admission.json')
payload_request = read(W/'gates/install.request.json')['payloads']
assert len(payloads) == len(selection['packages']) == len(payload_request) == 40
selected = {p['name']+'-'+p['version']+'.apk':p for p in selection['packages']}
actual_payloads = {pathlib.PurePosixPath(p['guest_path']).name:p for p in payload_request}
assert set(actual_payloads) == set(selected) == {p['filename'] for p in payloads}
for item in payloads:
    raw = actual_payloads[item['filename']]
    retained = entry_by_name[raw['path']]
    assert item['bytes'] == raw['bytes'] == retained['bytes'] == selected[item['filename']]['archiveBytesFromMetadata']
    assert item['sha256'] == raw['sha256'] == retained['sha256']
    assert item['index_control_checksum'] == selected[item['filename']]['indexControlChecksum']
assert sum(p['bytes'] for p in payloads) == 65581656
tool_results = read(W/'receipts/tool-results.json')
assert [p['tool'] for p in tool_results] == ['sh','git','bash','python','node','npm','pip']
assert all(p['exit'] == 0 for p in tool_results)
installed = read(W/'raw/apk-installed.stdout')
assert len(installed) == 56 and len({p['name'] for p in installed}) == 56 and all(p['status'] == ['installed'] for p in installed)
binding = read(W/'receipts/fetch-name-binding.json')
assert binding['run_id'] == phase['run_id'] and binding['binding_sha256'] == 'b8bde241f099096f4732970542e4c359a4b58b087847a4146d4f78a9f616dbb6'
assert sha((W/'receipts/fetch-name-binding.json').read_bytes()) == read(W/'gates/fetch.admission.json')['fetch_name_binding_receipt_sha256']
build = read(W/'receipts/compatibility-build.json')
runtime = read(W/'receipts/compatibility-runtime.json')
assert build['exit'] == runtime['exit'] == 0 and not build['timed_out'] and not runtime['timed_out']

summary = dict(schema=1,closedAtUTC=datetime.datetime.now(datetime.timezone.utc).isoformat(),
    status='PASS_ORIGINAL_APK_AND_SEVEN_ORDINARY_TOOL_FIXTURES',
    sentinelJob='job_c81fb48d6e58',controllerRevision=CODE,docsOnlyHeadAtExecution=DOCS,
    sourceProducerRevision='3e36254af48c34214e739f5b5a0c09ae220a49ca',
    sourceReceiptSHA256='630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09',
    startedAtUTC=terminal['startedAtUTC'],finishedAtUTC=terminal['endedAtUTC'],durationSeconds=terminal['seconds'],
    supervisorTimeout=False,automaticRetries=0,automaticPinRefresh=False,specSHA256=SPEC_SHA,
    originalRuntimeSummarySHA256=sha((W/'receipts/compatibility-summary.json').read_bytes()),
    binaryBytes=len(binary_data),binarySHA256=sha(binary_data),consumerBuildSeconds=build['duration_seconds'],
    nativeRuntimeSeconds=runtime['duration_seconds'],engineJITEnabled=False,guestLanguageJITSettings='ordinary package defaults; no fallback',
    actualAdmissionGates=stages,executedCommands=22,nonHelpCommandsExit0=17,qualifiedReadOnlyHelpCommandsExit1=5,
    initialInstalledPackages=16,originalDiscoveryRecords=56,strictAddSimulation='EXECUTED_EXIT0_SIMULATED_ONLY',
    fetchIdentityBindingSHA256=sha((W/'receipts/fetch-name-binding.json').read_bytes()),
    originalSolverSelectionSHA256=sha((W/'receipts/original-solver-admission.json').read_bytes()),
    newPackages=40,actualPackageArchiveBytes=65581656,installedBytesFromMetadata=180502413,
    actualPayloadSHA256Receipt=sha((W/'receipts/authenticated-package-payloads.json').read_bytes()),
    packageStages={n:dict(exit=commands[n]['shell_exit'],seconds=commands[n]['seconds'],stdoutSHA256=commands[n]['stdout']['sha256'],stderrSHA256=commands[n]['stderr']['sha256']) for n in ['apk-fetch','apk-verify','apk-simulate-local','apk-install','apk-installed']},
    finalInstalledPackages=56,finalInstalledStatuses='exact installed',sevenToolResults=tool_results,
    stderrScope='npm pack informational notice and pip root-user warning retained; their actual exit0 and exact fixture outputs passed',
    cleanup=dict(distinctObservedPIDs=14,repeatedIdentityRecords=141,allObservedPIDsAbsent=True,watchdogThreadsClosed=True,receiptSHA256=sha((D/'process-absence.json').read_bytes()),observedAtUTC=cleanup['atUTC']),
    resourceObservations=cleanup['resourceMetrics'],
    originalInputsBeforeAndActualSuccessPathAfterSHA256='14be98be3cd150752e5284af403e2c79fd8a663bf66a6d3e458c37fd06d81930',
    inputCloseoutReceiptSHA256=sha((D/'closeout-original-inputs.json').read_bytes()),
    independentOutcomeReviewSHA256=REVIEW_SHA,
    returnedStructuredSentinelResultSHA256=sha((D/'sentinel-terminal-notification.json').read_bytes()),
    sentinelSerializationScope='Root JSON serialization of actual structured response; output string unchanged; not original transport-byte serialization',
    closureAllocationPlan=dict(freeDiskBeforeBytes=free_before,selectedEvidenceBytes=selected_bytes,incrementalEstimateBytes=incremental_estimate),
    scope='One bounded private macOS native-kernel original0804 ordinary compatibility fixture; no general language/workload compatibility claim',
    productAcceptance=False,physicalDeviceAcceptance=False,distributionAllowed=False,securityClearance=False,licenseClearance=False,
    cloudArchiveUpload='NOT_ATTEMPTED_ROOT_OWNS_ARCHIVE')
retain('attempt-summary.json',encoded(summary),'Derived from exact completed R6 raw evidence and independent outcome review')
readme = '''# Ordinary compatibility R6 — original APK and seven functional fixtures passed

The one root-dispatched R6 operation completed at 20:02:10.361–20:04:07.351 UTC,116.990 seconds, with exit0 and no supervisor timeout or retry. The consumer build took22.874 seconds; the single original source-built0804 native runtime lived92.189 seconds. This is an internal macOS native-kernel observation with the engine JIT option disabled. Guest language runtimes used ordinary package defaults; no fallback was applied.

All six actual admission gates closed: cli,indexes,fetch,install,tools,complete. There are22 real command receipts:17 non-help commands exited0, and the five exact original read-only help commands returned their source-qualified exit1. The original installed query checked16 initial packages, the original world query returned56 qualified records, and the strict original add simulation completed without changing the database/world before fetch.

The new finite fetch proof matched the actual40-package solver result and the exact complete authenticated repository indexes. Fresh repository/config captures matched the intended configuration. Original bare-name fetch downloaded40 packages totaling65,581,656 bytes in6.415 seconds. Original payload signature verification exited0 in4.100 seconds, offline local-file simulation in1.551 seconds, and actual original APK installation in5.848 seconds. The final original installed query and database checks covered exactly56 installed packages. Complete archive SHA256 values are retained separately from the signed-index C:Q1 control checksums. Prefetch receipts correctly retain their historical NOT_DOWNLOADED fields; the later authenticated-package-payloads receipt contains the actual downloaded hashes.

| Tool | Actual bounded workload |
|---|---|
| sh | Arithmetic, pipeline transformation, UTF-8 file I/O and exact output digest |
| git2.56.1 | Fresh local repository, one fixed-date commit, exact file retrieval, no remote |
| bash5.3.9 | Array iteration, arithmetic and exact file output |
| Python3.14.10 | UTF-8 decode, arithmetic, JSON, SHA256 and file round trip |
| Node26.13.1 | Same deterministic UTF-8/arithmetic/JSON/hash/file workload |
| npm12.2.3 | Offline packing/install/import of the owned local fixture, lifecycle scripts disabled |
| pip26.2.1 | No-index/no-dependency install of the owned wheel to the private target and import/file check |

All seven exited0 and produced the exact expected output hashes. npm's package-description notice and pip's generic root-user warning are retained in stderr rather than suppressed. The pip target remained the owned guest directory; no global host Python or external package registry was used.

The runtime's sampled peak owned RSS was1,122,435,072 bytes and allocated workspace size728,379,392 bytes, within the2GiB/1GiB caps. Sampled free disk stayed at or above11,822,137,344 bytes;17 runtime pressure observations reported at least67% free memory. Both watchdog threads closed without a stop reason. One final read-only snapshot found all14 distinct observed process IDs absent;141 is the count of repeated identity records. Actual controller before/after original-input receipts are byte-identical with SHA14be98be…; the historical success-path after receipt is present in this successful attempt.

The private ZIP contains actual raw package/index captures, the executed consumer binary, exact controller/fixture source, command/gate/resource/input receipts and the independent result review. Public Git contains only text/source/metadata; APK payloads, original executable bytes and binary index captures remain private. Prior R1–R5 failures and their reviews remain unchanged. This bounded host observation does not pass product integration, physical-device, full language/workload, licensing, security or distribution gates. Root alone owns any private replica or archive upload.
'''
retain('README.md',readme.encode(),'Authored bounded ordinary compatibility outcome and limits')
manifest = encoded(dict(schema=1,files=entries))
write(C/'manifest.json',manifest)
write(P/'manifest.json',manifest)
archive = C.parent/(C.name+'.zip')
assert not archive.exists()
with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for path in sorted(C.rglob('*')):
        if path.is_file():
            z.write(path,path.relative_to(C).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    for entry in entries:
        with z.open(entry['path']) as stream:
            digest = hashlib.sha256();count = 0
            while True:
                block = stream.read(1024*1024)
                if not block:
                    break
                count += len(block);digest.update(block)
        assert count == entry['bytes'] and digest.hexdigest() == entry['sha256']
archive_receipt = dict(path=str(archive),bytes=archive.stat().st_size,sha256=sha(archive.read_bytes()),
    manifestSHA256=sha(manifest),entryCount=len(entries)+1,allMemberCRCAndSHA256Verified=True,cloudUploadAttempted=False)
write(P/'private-archive.json',encoded(archive_receipt))
for path in C.rglob('*'):
    if path.is_file():
        path.chmod(0o444)
for path in sorted([p for p in C.rglob('*') if p.is_dir()],key=lambda p:len(p.parts),reverse=True):
    path.chmod(0o555)
C.chmod(0o555)
archive.chmod(0o444)
print(json.dumps(dict(docsPath=str(P),summarySHA256=sha((P/'attempt-summary.json').read_bytes()),archive=archive_receipt,status=summary['status'])))
