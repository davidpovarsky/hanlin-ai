"""One ordinary compatibility extension of the existing original native POC.

The unchanged shared watchdog owns all child cleanup. Fixed private-file gates
admit only retained original-apk metadata/results, never arbitrary commands.
"""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import platform
import signal
import shutil
import subprocess
import tarfile
import threading
import time

import compatibility_contract as c
import pairing_driver as original
import run_poc as poc

SOURCE_FILES = {'compatibility_driver.py','compatibility_contract.py','run_poc.py','vmm_driver.py',
                'pairing_driver.py','candidate_identity.py','rehearsal_driver.py',
                'Sources/HanlinLinuxUpstreamPOC/main.swift','compatibility/catalog.json','compatibility/fixtures.json',
                'compatibility/installed-rootfs.db','compatibility/fetch-name-bindings.json'}


def save(path, value):
    """Expose a complete immutable receipt atomically, with no overwrite."""
    path.parent.mkdir(parents=True,exist_ok=True)
    temporary = path.with_name(path.name+'.writing')
    data = (json.dumps(value,indent=2,sort_keys=True,allow_nan=False)+'\n').encode()
    with temporary.open('xb') as output:
        output.write(data)
        output.flush()
        os.fsync(output.fileno())
    os.link(temporary,path)
    temporary.unlink()


def read_spec(path, source):
    spec = c.json_bytes(c.bounded_file(path,65536))
    c.require(spec.get('schema') == 1 and spec.get('purpose') == c.PURPOSE, 'explicit ordinary fixture specification required')
    c.require(spec.get('source_revision') == c.SOURCE and spec.get('source_receipt_sha256') == c.SOURCE_RECEIPT, 'only closed original source0804 is allowed')
    c.require(spec.get('watchdog_limits') == c.CAPS and spec.get('limits') == c.LIMITS, 'reviewed resource/time limits changed')
    c.require(type(spec.get('run_id')) is str and original.SAFE_ID.fullmatch(spec['run_id']) is not None, 'bounded run ID required')
    c.require(spec.get('input_closure_sha256') == c.INPUT_CLOSURE_SHA and spec.get('rootfs_sha256') == c.ROOTFS_SHA, 'authenticated metadata/rootfs binding changed')
    hashes = spec.get('source_files_sha256',{})
    c.require(set(hashes) == SOURCE_FILES, 'all consumed controller files must be frozen')
    for name,digest in hashes.items():
        c.require(poc.digest(source/name) == digest, 'frozen source changed: '+name)
    c.require(hashes['vmm_driver.py'] == c.GUARD_SHA, 'shared watchdog must remain unchanged')
    manifest = c.json_bytes(c.bounded_file(source/'compatibility/fixtures.json',65536))
    fixtures = source/'compatibility/fixtures'
    actual = {p.relative_to(fixtures).as_posix() for p in fixtures.rglob('*') if p.is_file()}
    c.require(actual == set(manifest['files']), 'fixture set differs')
    for name,identity in manifest['files'].items():
        data = c.bounded_file(fixtures/name,65536)
        c.require(len(data) == identity['bytes'] and c.sha(data) == identity['sha256'], 'fixture content changed: '+name)
    return spec, manifest


def verify_metadata(source):
    root = c.INPUT_ROOT
    closure_data = c.bounded_file(root/'closure-manifest.json',65536)
    c.require(c.sha(closure_data) == c.INPUT_CLOSURE_SHA, 'input closure changed')
    closure = c.json_bytes(closure_data)
    c.require(closure['privateRoot'] == str(root) and len(closure['files']) == 23, 'metadata ownership/count differs')
    for item in closure['files']:
        path = root/item['path']
        c.require(path.resolve().is_relative_to(root) and not path.is_symlink(), 'metadata path escapes closed root')
        data = c.bounded_file(path,16*1024**2)
        c.require(len(data) == item['bytes'] and c.sha(data) == item['sha256'], 'authenticated metadata bytes changed')
    archive = original.BASE/'functional'/poc.ROOTFS_NAME
    c.require(poc.digest(archive) == c.ROOTFS_SHA, 'rootfs changed before metadata derivation')
    with tarfile.open(archive,'r:gz') as tar:
        members = {m.name.lstrip('./'):m for m in tar.getmembers()}
        member = members['lib/apk/db/installed']
        c.require(member.isfile() and member.size == 15104, 'original installed database shape differs')
        installed = tar.extractfile(member).read()
        c.require(installed == c.bounded_file(source/'compatibility/installed-rootfs.db',65536), 'retained rootfs metadata fixture changed')
        world_member = members['etc/apk/world']
        c.require(world_member.isfile() and world_member.size <= 65536 and tar.extractfile(world_member).read() == c.INITIAL_WORLD,
                  'original world constraints differ')
        for name,(size,digest) in c.KEYS.items():
            member = members['etc/apk/keys/'+name]
            c.require(member.isfile() and member.size == size, 'original rootfs key shape differs')
            data = tar.extractfile(member).read()
            c.require(c.sha(data) == digest and data == (root/'trusted-rootfs-keys'/name).read_bytes(), 'trusted key not rooted in the original rootfs')
    catalog = c.json_bytes(c.bounded_file(source/'compatibility/catalog.json',131072))
    c.qualify_catalog(catalog,{r:(root/r/'APKINDEX').read_bytes() for r in c.INDEXES},installed)
    return catalog, dict(input_closure_sha256=c.INPUT_CLOSURE_SHA, initial_database_sha256=c.sha(installed),
                         index_archives={r:dict(bytes=v[0],sha256=v[1]) for r,v in c.INDEXES.items()},
                         original_apk_solver_executed=False, package_payloads_downloaded=False)


def verify_fetch_inputs(binding):
    """Rebind full closed index bytes; no signature replay or provider scan."""
    root = c.INPUT_ROOT
    c.require(c.sha(c.bounded_file(root/'closure-manifest.json',65536)) == c.INPUT_CLOSURE_SHA,
              'fetch metadata closure changed')
    result = {}
    for repo,item in binding['indexes'].items():
        result[repo] = {}
        for kind in ('archive','plaintext','authentication_receipt'):
            expected = item[kind]
            path = root/expected['path']
            c.require(path.resolve().is_relative_to(root) and not path.is_symlink(), 'fetch metadata path escapes closed input')
            data = c.bounded_file(path,16*1024**2)
            c.require(len(data) == expected['bytes'] and c.sha(data) == expected['sha256'], 'fetch complete index or authentication bytes changed')
            result[repo][kind] = expected
    return result


@contextmanager
def cancellation(deadline):
    event = threading.Event()
    previous = {s:signal.getsignal(s) for s in (signal.SIGTERM,signal.SIGINT)}
    def requested(signum, frame):
        event.set()
    for sig in previous:
        signal.signal(sig,requested)
    def reason():
        if event.is_set():
            return 'SIGTERM'
        return 'campaign_deadline' if time.monotonic() >= deadline else None
    try:
        yield reason
    finally:
        for sig,handler in previous.items():
            signal.signal(sig,handler)


class Admission:
    """Six fixed single-use stage gates; original apk alone chooses packages."""
    def __init__(self,work,phase,catalog,manifest,phase_sha,cancel,fetch_proof=None):
        self.work,self.phase,self.catalog,self.manifest = work,phase,catalog,manifest
        self.phase_sha,self.cancel = phase_sha,cancel
        self.fetch_proof = fetch_proof
        self.commands = {p['id']:p for p in phase['commands']}
        self.done = []
        self.selection = None
        self.payloads = None
        self.tool_results = None
        self.runtime_started = time.monotonic()
        self.phase_clock = None
        self.phase_started = self.runtime_started

    def records(self,ids):
        return {cid:c.command_evidence(self.work,cid,self.commands[cid],self.phase['run_id']) for cid in ids}

    def file(self,request,label,guest_path,maximum):
        row = request['files'][label]
        c.require(row['guest_path'] == guest_path, 'guest evidence identity differs: '+label)
        return c.evidence_file(self.work,row,maximum)

    def __call__(self):
        reason = self.cancel()
        if reason:
            return reason
        # Fixed phase markers bound the long-lived process without a second
        # process monitor. This is called by the unchanged shared watchdog.
        for number,name in enumerate(('boot','package','tools')):
            marker = self.work/'gates'/(name+'.phase.json')
            if not marker.exists():
                continue
            row = c.json_bytes(c.bounded_file(marker,4096))
            c.require(row == dict(run_id=self.phase['run_id'],phase_spec_sha256=self.phase_sha,phase=name), 'phase clock identity differs')
            if self.phase_clock is None or number > self.phase_clock:
                c.require(number == (0 if self.phase_clock is None else self.phase_clock+1), 'runtime skipped a bounded phase')
                self.phase_clock = number
                self.phase_started = self.runtime_started if number == 0 else time.monotonic()
                save(self.work/'receipts'/('phase-clock-'+name+'.json'),dict(phase=name,observed_at=poc.utc_now(),
                    scope='host monotonic observation; native also checks completed phase duration',source_marker_sha256=c.sha(c.bounded_file(marker,4096))))
        budget = (45,180,90)[self.phase_clock or 0]
        c.require(time.monotonic()-self.phase_started <= budget, 'bounded runtime phase exceeded its deadline')
        if len(self.done) == len(c.STAGES):
            return None
        stage = c.STAGES[len(self.done)]
        path = self.work/'gates'/(stage+'.request.json')
        if not path.exists():
            return None
        raw = c.bounded_file(path,131072)
        request = c.json_bytes(raw)
        c.require(request.get('stage') == stage and request.get('run_id') == self.phase['run_id'] and
                  request.get('phase_spec_sha256') == self.phase_sha and request.get('schema') == 1,
                  'stage request is stale or bound to another run')
        result = dict(schema=1,stage=stage,run_id=self.phase['run_id'],phase_spec_sha256=self.phase_sha,
                      request_sha256=c.sha(raw),status='ADMITTED',commands=[])
        if stage == 'cli':
            outputs = self.records(['apk-version','apk-help',*['apk-help-'+n for n in ('add','query','fetch','verify')]])
            c.qualify_help(outputs)
            c.require(c.sha(self.file(request,'initial-db','/lib/apk/db/installed',65536)) == c.INITIAL_DB_SHA,'fresh root database differs')
            c.require(self.file(request,'initial-world','/etc/apk/world',65536) == c.INITIAL_WORLD,'fresh root world differs')
            c.require(c.sha(self.file(request,'apk','/sbin/apk',256*1024)) == c.APK_SHA,'actual original apk executable differs')
            c.require(self.file(request,'apk-config',c.GUEST+'/apk.conf',4096) == b'', 'APK_CONFIG must be an existing empty file')
            c.require(self.file(request,'repositories',c.GUEST+'/repositories',4096) == c.REPOSITORIES,'repository override differs')
            for name,(size,digest) in c.KEYS.items():
                data = self.file(request,name,'/etc/apk/keys/'+name,2048)
                c.require(len(data) == size and c.sha(data) == digest,'guest trusted key differs')
        elif stage == 'indexes':
            self.records(['apk-update'])
            c.qualify_indexes(request['indexes'],self.work)
        elif stage == 'fetch':
            records = self.records(['apk-installed-before','apk-query','apk-simulate'])
            c.qualify_indexes(request['indexes'],self.work)
            c.require(c.sha(self.file(request,'simulated-db','/lib/apk/db/installed',65536)) == c.INITIAL_DB_SHA and
                      self.file(request,'simulated-world','/etc/apk/world',65536) == c.INITIAL_WORLD,
                      'original simulation changed database or world')
            c.require(request.get('payload_files_before_fetch') == [], 'payloads appeared before solver admission')
            c.require(self.file(request,'fetch-repositories',c.GUEST+'/repositories',4096) == c.REPOSITORIES,
                      'repository configuration changed before fetch')
            c.require(self.file(request,'fetch-apk-config',c.GUEST+'/apk.conf',4096) == b'',
                      'APK_CONFIG changed before fetch')
            c.qualify_installed_query(records['apk-installed-before'][0],self.catalog,{'packages':[]})
            self.selection = c.qualify_solver(records['apk-query'][0],self.catalog)
            self.selection['initial_installed_status_stdout_sha256'] = c.sha(records['apk-installed-before'][0])
            binding = c.qualify_fetch_names(self.selection,self.fetch_proof)
            binding['closed_inputs_observed'] = verify_fetch_inputs(binding)
            binding.update(run_id=self.phase['run_id'],phase_spec_sha256=self.phase_sha,request_sha256=c.sha(raw),
                           original_query_stdout_sha256=c.sha(records['apk-query'][0]))
            save(self.work/'receipts/fetch-name-binding.json',binding)
            save(self.work/'receipts/original-solver-admission.json',self.selection)
            names = [p['name'] for p in binding['packages']]
            paths = [c.GUEST+'/payload/'+p['name']+'-'+p['version']+'.apk' for p in self.selection['packages']]
            result['packages'] = [dict(name=p['name'],version=p['version'],bytes=p['archiveBytesFromMetadata']) for p in self.selection['packages']]
            result['fetch_name_binding_receipt_sha256'] = poc.digest(self.work/'receipts/fetch-name-binding.json')
            result['commands'] = [c.command('apk-fetch',c.apk(['fetch','--output',c.GUEST+'/payload',*names],offline=False),90),
                                  c.command('apk-verify',c.apk(['verify',*paths]),45),
                                  c.command('apk-simulate-local',c.apk(['--simulate','add',*paths]),30)]
        elif stage == 'install':
            self.records(['apk-fetch','apk-verify','apk-simulate-local'])
            self.payloads = c.qualify_payloads(request['payloads'],self.work,self.selection)
            c.qualify_indexes(request['indexes'],self.work,self.payloads)
            save(self.work/'receipts/authenticated-package-payloads.json',self.payloads)
            paths = [c.GUEST+'/payload/'+p['filename'] for p in self.payloads]
            names = sorted(set(self.catalog['installed_names']) | {p['name'] for p in self.selection['packages']})
            result['commands'] = [c.command('apk-install',c.apk(['add',*paths]),90),
                                  c.command('apk-installed',c.apk(['query','--installed','--format','json','--fields',c.FIELDS,*names]),30)]
        elif stage == 'tools':
            records = self.records(['apk-install','apk-installed'])
            c.qualify_indexes(request['indexes'],self.work,self.payloads)
            c.qualify_installed(self.file(request,'installed-db','/lib/apk/db/installed',8*1024**2),self.catalog,self.selection)
            c.qualify_installed_query(records['apk-installed'][0],self.catalog,self.selection)
        else:
            self.tool_results = c.qualify_tools(self.work,self.commands,self.phase['run_id'],self.manifest,request['outputs'])
            c.qualify_installed(self.file(request,'final-db','/lib/apk/db/installed',8*1024**2),self.catalog,self.selection)
            c.qualify_indexes(request['indexes'],self.work,self.payloads)
            save(self.work/'receipts/tool-results.json',self.tool_results)
        for item in result['commands']:
            c.require(item['id'] not in self.commands,'command identity reused')
            self.commands[item['id']] = item
        save(self.work/'receipts'/('gate-'+stage+'.json'),result)
        save(self.work/'gates'/(stage+'.admission.json'),result)
        self.done.append(stage)
        return None


def run(args,source):
    operation_started = time.monotonic()
    spec,manifest = read_spec(args.compatibility_spec,source)
    work = args.workspace.expanduser().absolute()
    plan = dict(purpose=c.PURPOSE,workspace=str(work),specification=spec,one_original_native_runtime=True,
                new_guest_root=True,library_rebuilds=0,canonical_suite_replays=0,automatic_retries=0,
                registry_downloads=False,original_apk_solver=True,package_execution_authorized_by_this_code=False)
    if args.dry_run:
        print(json.dumps(plan,indent=2))
        return 0
    c.require(platform.system() == 'Darwin' and platform.machine() == 'arm64','Apple Silicon host required')
    c.require(not work.exists() and not work.is_symlink() and work.parent.is_dir(),'one new owned workspace required')
    c.require(shutil.disk_usage(work.parent).free >= 8*1024**3,'measured disk margin insufficient')
    c.require(args.rootfs_archive is None or args.rootfs_archive.resolve() == original.BASE/'functional'/poc.ROOTFS_NAME,'no alternate rootfs')
    inputs = original.verify_original_inputs()
    catalog,metadata = verify_metadata(source)
    fetch_proof = c.bounded_file(source/'compatibility/fetch-name-bindings.json',131072)
    c.require(c.sha(fetch_proof) == c.FETCH_BINDING_SHA,'fetch identity proof changed before execution')
    from vmm_driver import guarded_invoke
    work.mkdir(mode=0o700)
    for name in ('receipts','raw','gates','fixtures'):
        (work/name).mkdir()
    save(work/'.storage-pin',dict(owner='upstream_gate',purpose=c.PURPOSE,conversation_id='conv-ff770f81be75451e8b0afb40f1d7e7da'))
    save(work/'receipts/plan.json',plan)
    save(work/'receipts/inputs-before.json',inputs)
    save(work/'receipts/metadata-before.json',metadata)
    for name in manifest['files']:
        target = work/'fixtures'/name
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes((source/'compatibility/fixtures'/name).read_bytes())
    target = work/'Sources/HanlinLinuxUpstreamPOC/main.swift'
    target.parent.mkdir(parents=True)
    target.write_bytes((source/'Sources/HanlinLinuxUpstreamPOC/main.swift').read_bytes())
    shutil.copyfile(original.BASE/'functional/Package.swift',work/'Package.swift')
    c.require(poc.digest(work/'Package.swift') == original.CONSUMER_PACKAGE_SHA,'copied consumer manifest changed')
    env = original.minimal_environment(work)
    save(work/'receipts/allowed-environment.json',env)
    result = dict(status='RUNNING',started_at=poc.utc_now(),purpose=c.PURPOSE,source_revision=c.SOURCE,
                  source_receipt_sha256=c.SOURCE_RECEIPT,specification_sha256=poc.digest(args.compatibility_spec),
                  product_acceptance=False,physical_device_acceptance=False,distribution_allowed=False)
    start = operation_started
    try:
        with cancellation(start+c.LIMITS['outer_seconds']-20) as cancel:
            build = ['/usr/bin/nice','-n','19','xcrun','swift','build','--package-path',str(work),
                     '--scratch-path',str(work/'build'),'--cache-path',str(work/'spm-cache'),
                     '--config-path',str(work/'spm-config'),'--security-path',str(work/'spm-security'),'-c','release','-j','2']
            result['build'] = guarded_invoke(build,work,env,180,'compatibility-build',limits=c.CAPS,cancellation_requested=cancel)
            c.require(cancel() is None,'canceled after build')
            discovery = subprocess.run(build+['--show-bin-path'],cwd=work,env=env,capture_output=True,text=True,check=True,timeout=15)
            binary = Path(discovery.stdout.strip().splitlines()[-1])/'HanlinLinuxUpstreamPOC'
            c.require(binary.is_file() and binary.resolve().is_relative_to(work),'binary outside owned workspace')
            result['binary_sha256'] = poc.digest(binary)
            phase = dict(schema=1,purpose=c.PURPOSE,run_id=spec['run_id'],source_revision=c.SOURCE,
                         source_receipt_sha256=c.SOURCE_RECEIPT,rootfs=str(original.BASE/'functional'/poc.ROOTFS_NAME),
                         rootfs_sha256=c.ROOTFS_SHA,root=str(work/'guest-root'),work=str(work),limits=c.LIMITS,
                         commands=list(c.fixed_commands(catalog).values()),fixtures=manifest['files'],
                         trusted_keys=list(c.KEYS),tool_order=list(c.TOOLS),environment=c.GUEST_ENVIRONMENT)
            phase_path = work/'compatibility-phase.json'
            save(phase_path,phase)
            admission = Admission(work,phase,catalog,manifest,poc.digest(phase_path),cancel,fetch_proof)
            result['runtime'] = guarded_invoke(['/usr/bin/nice','-n','19',str(binary),'compatibility',str(phase_path)],
                work,env,330,'compatibility-runtime',limits=c.CAPS,cancellation_requested=admission)
            c.require(cancel() is None and admission.done == list(c.STAGES),'all six fixed admissions must close')
            rows = [c.json_bytes(line) for line in c.bounded_file(work/'receipts/compatibility-runtime.stdout.log',4*1024**2).splitlines() if line]
            finished = [r for r in rows if r.get('check') == 'compatibility_finish']
            c.require(len(finished) == 1 and finished[0].get('status') == 'completed' and finished[0].get('run_id') == spec['run_id'] and
                      finished[0].get('phase_spec_sha256') == poc.digest(phase_path),'native completion identity missing')
            c.require(poc.digest(binary) == result['binary_sha256'],'executed binary changed')
            after = original.verify_original_inputs()
            save(work/'receipts/inputs-after.json',after)
            c.require(after == inputs,'original inputs changed')
            read_spec(args.compatibility_spec,source)
            c.require(poc.digest(target) == spec['source_files_sha256']['Sources/HanlinLinuxUpstreamPOC/main.swift'],'compiled source changed')
            result.update(status='ORDINARY_APK_AND_SEVEN_TOOL_FIXTURES_PASSED',new_packages=len(admission.payloads),
                          package_archive_bytes=sum(r['bytes'] for r in admission.payloads),tool_results=admission.tool_results,
                          source_inputs_unchanged=True,guest_language_jit_settings='ordinary package defaults; no fallback')
            return 0
    except BaseException as error:
        result.update(status='FAILED',error=type(error).__name__+': '+str(error))
        raise
    finally:
        result.update(finished_at=poc.utc_now(),duration_seconds=time.monotonic()-start)
        save(work/'receipts/compatibility-summary.json',result)
        print(json.dumps(dict(status=result['status'],receipts=str(work/'receipts'),product_acceptance=False)))
