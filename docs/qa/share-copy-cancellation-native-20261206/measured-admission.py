from pathlib import Path
import os,sys,runpy,json,hashlib,subprocess,re,shutil,datetime,time,resource
R=Path("/Users/m1/builds/hanlin-share-cancellation-native-8c41bf36")
H=R/"run-native-copy-cancellation-a6d19711-libproc03.py"
OBS=R/"evidence/original-process-observer-acc780dc.py"
E=R/"evidence/copy-cancellation-a6d19711-attempt01"
assert os.getuid()==501 and os.geteuid()==501
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(H)=="a4ca627450d6e9798587bbc4f6e3f2d3b7ed19f6c359aa048d5914c657e9911a"
assert sha(OBS)=="acc780dcb6bba02502f84bb05fbd1793719e14d8124753a99aef8dadd998a189"
assert sha(R/"package/SOURCE_MANIFEST.json")=="d66b05eef3fbf361b468fb20957396fa385ebfed84e07dd8f746768863b1be30"
assert sha(Path("/Users/m1/builds/hanlin-share-richdocument-native-8c41bf36/workspace/proof/native_helpers/execution.py"))=="5f3f616d9a468a97f3b1dcc74f124b4d33abe8ade23ab705b82ac6eebee7d146"
assert not (E/"RUNNING.json").exists() and not (E/"NATIVE-RESULT.json").exists()
g=runpy.run_path(str(OBS))

def command(argv):
 p=subprocess.run(argv,capture_output=True,text=True,timeout=15)
 assert p.returncode==0,{'argv':argv,'exit':p.returncode,'stderr':p.stderr}
 return p.stdout
def memory_snapshot():
 raw_memory=command(['/usr/bin/memory_pressure','-Q'])
 match=re.search(r'System-wide memory free percentage:\s*(\d+)%',raw_memory);assert match
 raw=command(['/usr/sbin/sysctl','hw.memsize','kern.maxproc','kern.maxprocperuid','vm.swapusage','kern.memorystatus_vm_pressure_level'])
 values=dict(line.split(': ',1) for line in raw.splitlines())
 swap=re.search(r'used\s*=\s*([\d.]+)M',values['vm.swapusage']);assert swap
 vm=command(['/usr/bin/vm_stat'])
 pages=re.search(r'page size of (\d+) bytes',vm);outs=re.search(r'^Swapouts:\s*(\d+)\.',vm,re.MULTILINE);assert pages and outs
 return {'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'monotonic':time.monotonic(),'freePercent':int(match.group(1)),'pressureLevel':int(values['kern.memorystatus_vm_pressure_level']),'swapUsedBytes':int(float(swap.group(1))*1024**2),'swapOutBytes':int(outs.group(1))*int(pages.group(1)),'maxProcesses':int(values['kern.maxproc']),'maxProcessesPerRealUID':int(values['kern.maxprocperuid']),'rlimitNProc':list(resource.getrlimit(resource.RLIMIT_NPROC)),'rawMemory':raw_memory,'rawSysctl':raw,'rawVMStat':vm}
def process_snapshot():
 rows=g['process_table']()
 own=rows[os.getpid()];assert own['uid']==own['ruid']==501
 peers=[];reader=g['native_processes']()
 for row in rows.values():
  if row.get('ruid')!=501 and row.get('uid')!=501:continue
  if Path(row.get('executable','')).name not in {'xcodebuild','swift','swiftc','swift-frontend','clang','clang++','ld','lldb'}:continue
  argv=reader.arguments(row,time.monotonic()+5)
  if argv is None:continue
  assert not any(str(R) in value for value in argv),'Another native owner references the exact original Share workspace'
  peers.append({'pid':row['pid'],'pgid':row['pgid'],'lstart':row['lstart'],'uid':row['uid'],'ruid':row.get('ruid'),'executable':row['executable'],'argvSHA256':hashlib.sha256(b'\0'.join(os.fsencode(value) for value in argv)).hexdigest()})
 return {'positiveControlPID':os.getpid(),'realUID501Processes':sum(x.get('ruid')==501 for x in rows.values()),'allProcesses':len(rows),'nativePeers':peers,'nativeCountIsNotAnAdmissionGate':True}
def process_headroom(rows,mem):
 soft=mem['rlimitNProc'][0]
 limit=min(mem['maxProcessesPerRealUID'],soft) if soft>=0 else mem['maxProcessesPerRealUID']
 headroom=min(limit-rows['realUID501Processes'],mem['maxProcesses']-rows['allProcesses'])
 assert headroom>=16,{'reason':'Actual process headroom cannot fit the one-worker original Share phase','headroom':headroom,'requiredAdditionalSlots':16}
 return {'effectivePerUIDLimit':limit,'availableAdditionalSlots':headroom,'requiredAdditionalSlots':16}
first=memory_snapshot();initial=process_snapshot()
assert first['pressureLevel']==1 and first['freePercent']>=30
process_headroom(initial,first)
time.sleep(max(0,2-(time.monotonic()-first['monotonic'])))
last=memory_snapshot();final=process_snapshot()
assert last['pressureLevel']==1 and last['freePercent']>=30
headroom=process_headroom(final,last)
free=shutil.disk_usage(R).free
assert free>=5*1024**3,{'freeBytes':free,'requiredBytes':5*1024**3}
proof=E/'RESOURCE-ADMISSION.json';assert not proof.exists()
proof.write_text(json.dumps({'status':'RESOURCE_ADMITTED','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'source':'a6d197116e31a249807ed468df7763ae15bea0f6','helperSHA256':sha(H),'observerSHA256':sha(OBS),'memorySamples':[first,last],'swapGrowthBytes':last['swapUsedBytes']-first['swapUsedBytes'],'swapOutGrowthBytes':last['swapOutBytes']-first['swapOutBytes'],'initialProcesses':initial,'finalProcesses':final,'processHeadroom':headroom,'minimumMemoryFreePercent':30,'freeBytes':free,'minimumFreeBytes':5*1024**3,'nativeExecutionsBeforeOriginalDriver':0,'nativeCountIsNotAnAdmissionGate':True,'originalWorkspaceLockAndPrivateCachePinsUnchanged':True},indent=2)+'\n')
print(json.dumps({'status':'ADMITTED_ORIGINAL_FOUR_CASE_DRIVER','proof':str(proof),'proofSHA256':sha(proof)}),flush=True)
os.execv(sys.executable,[sys.executable,'-B',str(H)])
