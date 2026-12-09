from pathlib import Path
import subprocess,json,hashlib,datetime,shutil,re,sys
root=Path('/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81')
prep=Path('/Users/m1/builds/hanlin-linux-sim-0804-r5-outer-preparation-ff770f81')
base=root/'Scripts/Runtime/linux-poc/simulator/candidate-0804'
outer=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r5')
workspace=Path('/Users/m1/builds/hanlin-linux-sim-0804-ff770f81-r5')
history=Path('/Users/m1/builds/hanlin-linux-sim-0804-outer-ff770f81-r4/preflight.json')
def sha(b):return hashlib.sha256(b).hexdigest()
def git(*args):return subprocess.check_output(['git','-C',str(root)]+list(args),timeout=10)
def command(label,args):
 p=subprocess.run(args,capture_output=True,timeout=5)
 (prep/(label+'.stdout')).write_bytes(p.stdout);(prep/(label+'.stderr')).write_bytes(p.stderr)
 (prep/(label+'.command.json')).write_text(json.dumps({'argv':args,'exitCode':p.returncode,'timeoutSeconds':5,'stdoutSHA256':sha(p.stdout),'stderrSHA256':sha(p.stderr)},indent=2,sort_keys=True)+'\n')
 assert p.returncode==0,label
 return p.stdout.decode()
assert not (prep/'root-preflight-source.py').exists()
(prep/'root-preflight-source.py').write_bytes(Path(__file__).read_bytes())
assert sha(history.read_bytes())=='57a2ec8de340277b0d59c32a4c14bfb1399d2b5a2e6620af5db5631c0fcbfb59'
prior=json.loads(history.read_text())
assert not outer.exists() and not outer.is_symlink() and not workspace.exists() and not workspace.is_symlink()
assert git('rev-parse','HEAD').decode().strip()=='6f90ae7ffeea94661a6d019f4cfef69b34b6ff5e'
status=git('status','--porcelain','--untracked-files=all').decode().splitlines();assert status in ([],['?? .storage-pin'])
specbytes=(base/'dispatch-specification-r5.json').read_bytes();assert sha(specbytes)=='8ebae96babb18c98d0320f9561bf19622aa65a9c1a44905aab66b3a38ceb91f6'
spec=json.loads(specbytes);limits=dict(spec['limits']);assert limits.pop('device_probe_seconds')==5 and limits==prior['resourceBudget']
review=root/'docs/runtime/linux/simulator-0804-r5-source-20261208/source-review/closed/simulator-0804-r5-source-review.json'
assert sha(review.read_bytes())=='1f014f500922db2de64d4eb119ace02f50e63c98aeaf627b7f84f9c5557addca'
files=[]
for path,digest in sorted(spec['sourceFiles'].items()):
 p=root/path;v=p.read_bytes();assert sha(v)==digest and v==git('show','f85b80ef69daf6dad2ec0786eb342ce9d08ccefc:'+path)
 files.append({'path':path,'bytes':len(v),'sha256':digest})
pressure=command('root-preflight-memory',['/usr/bin/memory_pressure','-Q'])
values=re.findall(r'System-wide memory free percentage:\s*(\d+)%',pressure);assert len(values)==1;freePercent=int(values[0])
physical=int(command('root-preflight-physical-memory',['/usr/sbin/sysctl','-n','hw.memsize']).strip())
ps=command('root-preflight-processes',['/bin/ps','-axo','pid=,ppid=,comm='])
processes=[]
for line in ps.splitlines():
 parts=line.strip().split(None,2)
 if len(parts)==3 and any(t in parts[2] for t in ['Xcode','xcodebuild','swift','CoreSimulator','Simulator','simctl','devicectl','hanlin-linux']):
  processes.append({'pid':int(parts[0]),'ppid':int(parts[1]),'executable':parts[2]})
freeDisk=shutil.disk_usage('/Users/m1/builds').free
minimum=limits['host_free_disk_bytes']+limits['workspace_allocated_bytes']+limits['simulator_allocated_bytes']
assert minimum==prior['minimumPhaseEnvelopeAndReserveBytes']==10737418240
capacity=freeDisk>=minimum and freePercent>=prior['entryMemoryFreePercentMinimum']==40
rec={'schema':1,'observedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':'/root','sourceHead':'6f90ae7ffeea94661a6d019f4cfef69b34b6ff5e','controllerRevision':'f85b80ef69daf6dad2ec0786eb342ce9d08ccefc','fullStatus':status,'sourceFiles':files,'specSHA256':sha(specbytes),'reviewSHA256':sha(review.read_bytes()),'sourceReviewConsumedWithoutDuplicateAnalysis':True,'workspace':str(workspace),'workspaceAbsent':True,'freeDiskBytes':freeDisk,'physicalMemoryBytes':physical,'memoryPressureFreePercent':freePercent,'memoryPressureRaw':pressure,'entryMemoryFreePercentMinimum':40,'minimumPhaseEnvelopeAndReserveBytes':minimum,'resourceBudget':spec['limits'],'currentBuildAndSimulatorProcesses':processes,'cpuLoadOrJobCountUsedAsGate':False,'capacityPass':capacity,'actualDispatcherWillRecheck':True,'nativeActionsExecutedByPreflight':0,'rootAuthorizedOneBoundedAttempt':capacity,'productionOrDistributionAuthorized':False,'originalSwiftPMSandboxEnabled':True,'otherOwnersTargeted':False,'latestVerifiedOfficialMetadataObservationUTC':'2026-12-08T23:42:19.821027+00:00','latestVerifiedOfficialMetadataReceipt':'docs/runtime/linux/current-candidate-publication-r4-20261208/current-metadata.json','history':'R1-R4 actual outcomes remain unchanged. This new read-only observation does not reset, reuse, delete, erase or restart any device/service. Prior results do not qualify R5.','preflightAuthoringCustody':{'priorR4ReceiptSHA256':sha(history.read_bytes()),'priorAuthoringSourceRetained':False,'currentSourceSHA256':sha((prep/'root-preflight-source.py').read_bytes()),'currentReaderIsByteIdenticalToPriorAuthoringSourceClaimed':False,'basis':'Same original source/hash, clean-head,40percent-memory and10GiB phase-envelope gates from retained R4 receipt and unchanged original dispatcher. New one-off read-only observer is explicitly retained; production/inner guard behavior unchanged.'}}
p=prep/'root-fresh-preflight.json';assert not p.exists();p.write_text(json.dumps(rec,indent=2,sort_keys=True)+'\n')
if capacity:
 outer.mkdir(mode=0o700)
 (outer/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da root-owned R5 execution evidence\n')
 (outer/'preflight.json').write_bytes(p.read_bytes())
 (outer/'independent-source-review.json').write_bytes(review.read_bytes())
 (outer/'preflight-source.py').write_bytes((prep/'root-preflight-source.py').read_bytes())
print(json.dumps({'preflightSHA256':sha(p.read_bytes()),'sourceSHA256':sha((prep/'root-preflight-source.py').read_bytes()),'observedAtUTC':rec['observedAtUTC'],'capacityPass':capacity,'freeDiskBytes':freeDisk,'memoryPressureFreePercent':freePercent,'minimumPhaseEnvelopeAndReserveBytes':minimum,'processObservations':len(processes),'outerPrepared':capacity,'nativeActionsExecuted':0}))
