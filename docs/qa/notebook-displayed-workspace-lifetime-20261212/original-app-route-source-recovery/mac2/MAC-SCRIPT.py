import pathlib,subprocess,hashlib,json,time,os,sys,importlib.util,re,signal,stat
begin=time.monotonic();started=time.time()
INPUT=json.loads('{"manifest": [{"name": "original_28_current_product.py", "path": "/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_28_current_product.py", "sha256": "cc6c122d4cc7f3a5da9a07f740ca08ca842226b001da40d520663da6658af81d", "bytes": 61531}, {"name": "original_contract.json", "path": "/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_contract.json", "sha256": "09987696479c780b4415b0938fef5b4f3624a0352d431dc7479fc4d0f7275bcf", "bytes": 43112}, {"name": "original_selected_composer.py", "path": "/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-composer-740b-native-v1/original_selected_composer.py", "sha256": "bf0dfa802ffdb2afe5b51129fc7a71c3fca55011a1af0283cb5f7f09b7e8297e", "bytes": 65196}], "startByEpoch": 1797050449.540192, "peerRAMBytes": 1610612736, "peerNEWBytes": 608174080, "peerEvidence": {"MainGet": {"status": "FULL", "reference": "bf806 at04:30:28 / originalGET8f99 FULL61f911", "returnedRAMBytes": 805306368, "returnedNEWReservationBytes": 1743804514}, "MiniInstall": {"status": "FULL", "reference": "msg-60364b919f65471d879717049f24a02e; PID20362 and SSH20539 FULL04:30:15.994"}, "MainProductsRead": {"status": "PHYSICAL_PENDING", "pids": [20232, 20234, 20236], "RAMBytes": 268435456, "NEWBytes": 67108864}, "MiniUnknownHreq": {"status": "UNRESOLVED", "RAMBytes": 268435456, "NEWBytes": 4194304}, "MiniRestore": {"status": "LATEST_REPORTED_UNENTERED_CONSERVATIVE_ALLOWANCE_ONLY", "reference": "msg-cbb15a91ab9a4df4b151b304cd38947a", "RAMBytes": 1073741824, "NEWBytes": 536870912, "notClaimedActive": true}, "UIRetirement": {"status": "UNENTERED_ZERO", "latestDirectOwnerMessage": true}, "MainNextAudit": {"status": "PROPOSAL_ONLY_NOT_CHARGED", "RAMBytes": 0, "NEWBytes": 0}, "OriginalMac1ReadFull": "8ac93bb32f87dc6e98aa89d105e133972e3ec934595b44cca28a678afb042780", "NoUIKitHeavyGrant": true}}')
assert sys.platform=='darwin' and os.getuid()==501 and started<=INPUT['startByEpoch']
if os.getsid(0)!=os.getpid():os.setsid()
assert os.getpid()==os.getpgrp()==os.getsid(0)
sys.dont_write_bytecode=True
helper=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6/retire-closed-native11-7d8-mac2-ui12ad-01-control/run_uikit4.py')
helper_sha='6fd1f74ed5a78111368e8f1d8d15ebb58bf5f98a951faf5f4e1142b55c8a85ff'
assert hashlib.sha256(helper.read_bytes()).hexdigest()==helper_sha
spec=importlib.util.spec_from_file_location('original_uikit_custody',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def read(cmd):return subprocess.run(cmd,check=True,capture_output=True,text=True,timeout=5).stdout
processes=read(['/bin/ps','-A','-o','pid=,comm=']).splitlines()
heavy=[line for line in processes if pathlib.Path(line.split(None,1)[1]).name in {'xcodebuild','swift-frontend','swift-driver','swiftc','clang','clang++','ld','xctest','swift-test'}]
disk=os.statvfs('/System/Volumes/Data');free=disk.f_bavail*disk.f_frsize
mem=int(read(['/usr/sbin/sysctl','-n','hw.memsize']))
pressure=int(read(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
report=read(['/usr/bin/memory_pressure','-Q']);match=re.search(r'System-wide memory free percentage:\s*(\d+)%',report);assert match
available=mem*int(match.group(1))//100
required_disk=int(6.5*1024**3)+8*1024**2+INPUT['peerNEWBytes']
required_ram=int(3.25*1024**3)+INPUT['peerRAMBytes']
dest=pathlib.Path('/Users/m1/builds/notebook-editor-source-read-5d1c1ec6/original-full-application-route-read-mac2-01')
dest.mkdir(parents=True,exist_ok=False);evidence=dest/'evidence';evidence.mkdir()
m.EV=evidence;m.PHASE='original-full-application-source-read-mac2-01'
manifest=INPUT['manifest'];m.save('SOURCE-MANIFEST.json',manifest);m.save('INPUTS.json',INPUT)
entry={'at':m.utc(),'startedEpoch':started,'wholeDeadlineEpoch':started+60,'identity':m.process_identity(os.getpid()),'phase':m.PHASE,'state':'ADMISSION','host':'Mac2','freeDiskBytes':free,'availableRAMBytes':available,'pressure':pressure,'ownForecastRAMBytes':268435456,'ownForecastNEWBytes':8388608,'requiredDiskBytes':required_disk,'requiredRAMBytes':required_ram,'originalOSDiskGiB':6,'originalOSRAMGiB':2.5,'ordinaryRAMAndNEWGiB':.5,'peers':INPUT['peerEvidence'],'unjoinedHeavy':heavy,'foreignControllersExecuted':False}
m.save('ENTRY.json',entry);print(json.dumps({'entry':entry}),flush=True)
failure=None;code=None;closure=None;packet=None
try:
 assert not heavy and pressure<4 and free>=required_disk and available>=required_ram,(heavy,free,required_disk,available,required_ram,pressure)
 entry['state']='ENTERED_EXACT_SOURCE_READ';m.save('ENTRY.json',entry)
 remaining=min(30,60-(time.monotonic()-begin)-20);assert remaining>0
 child="import pathlib,json,hashlib,base64,stat\nfiles="+repr(manifest)+r"""
out=[]
def fields(s):return [s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_gid,s.st_size,s.st_mtime_ns]
for row in files:
 p=pathlib.Path(row['path'])
 try:before=p.lstat()
 except FileNotFoundError:
  out.append(dict(row,status='ABSENT'));continue
 assert stat.S_ISREG(before.st_mode) and not p.is_symlink(),row['name']
 data=p.read_bytes();after=p.lstat()
 assert fields(before)==fields(after),row['name']
 actual=hashlib.sha256(data).hexdigest()
 out.append(dict(row,status='CAPTURED' if len(data)==row['bytes'] and actual==row['sha256'] else 'HASH_OR_SIZE_MISMATCH',actualSHA256=actual,actualBytes=len(data),mode=stat.S_IMODE(before.st_mode),identityBefore=fields(before),identityAfter=fields(after),base64=base64.b64encode(data).decode()))
print(json.dumps({'sourceFiles':out,'foreignControllersExecuted':False}))
"""
 code,closure=m.run_owned(['/usr/bin/python3','-c',child],str(dest),dict(os.environ,DEVELOPER_DIR='/Applications/Xcode.app/Contents/Developer'),remaining,phase=m.PHASE)
 assert code==0 and closure['childReaped'] and closure['ownedGroupClosed']
 packet=json.loads((evidence/(m.PHASE+'.log')).read_text())
 assert len(packet['sourceFiles'])==3 and not packet['foreignControllersExecuted']
except BaseException as error:failure=repr(error)
checks=[]
if packet:
 for row in packet['sourceFiles']:
  p=pathlib.Path(row['path'])
  if row['status']=='ABSENT':checks.append({'path':str(p),'status':'ABSENT','unchanged':not p.exists() and not p.is_symlink()})
  else:
   info=p.lstat();fields=[info.st_dev,info.st_ino,info.st_mode,info.st_uid,info.st_gid,info.st_size,info.st_mtime_ns]
   checks.append({'path':str(p),'status':row['status'],'unchanged':fields==row['identityBefore']==row['identityAfter'] and hashlib.sha256(p.read_bytes()).hexdigest()==row['actualSHA256']})
result={'at':m.utc(),'phase':m.PHASE,'error':failure,'returncode':code,'closure':closure,'sourceChecks':checks,'sourceUnchanged':len(checks)==3 and all(x['unchanged'] for x in checks),'foreignControllersExecuted':False,'capturedExpectedSources':sum(x['status']=='CAPTURED' for x in checks),'sourceBytesExpected':169839,'seconds':time.monotonic()-begin,'helperUnchanged':hashlib.sha256(helper.read_bytes()).hexdigest()==helper_sha,'state':'READ_COMPLETE' if failure is None else 'READ_OR_ADMISSION_REFUSED'}
m.save('RESULT.json',result);print(json.dumps({'result':result,'evidence':str(evidence)}),flush=True)
