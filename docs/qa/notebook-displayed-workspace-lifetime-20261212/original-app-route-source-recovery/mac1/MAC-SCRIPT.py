import pathlib,subprocess,hashlib,json,datetime,time,os,sys,importlib.util,re
begin=time.monotonic();started=time.time()
assert started<1797049886.6829515
sys.dont_write_bytecode=True
helper=pathlib.Path('/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/native-uikit-reload-ui01/run_uikit4.py')
assert hashlib.sha256(helper.read_bytes()).hexdigest()=='b06485698cf0274ebe5705e14379e099e972cc08f2a169b04c5785132746f5fa'
spec=importlib.util.spec_from_file_location('original_uikit_custody',helper);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
def read(cmd):return subprocess.run(cmd,check=True,capture_output=True,text=True,timeout=5).stdout
assert os.getuid()==501
processes=read(['/bin/ps','-A','-o','pid=,comm=']).splitlines()
heavy=[l for l in processes if pathlib.Path(l.split(None,1)[1]).name in {'xcodebuild','swift-frontend','swift-driver','swiftc','clang','clang++','ld','xctest','swift-test'}]
assert not heavy,'Actual foreign compiler/test admission: '+repr(heavy)
disk=os.statvfs('/System/Volumes/Data');free=disk.f_bavail*disk.f_frsize
mem=int(read(['/usr/sbin/sysctl','-n','hw.memsize']))
pressure=int(read(['/usr/sbin/sysctl','-n','kern.memorystatus_vm_pressure_level']))
report=read(['/usr/bin/memory_pressure','-Q']);match=re.search(r'System-wide memory free percentage:\s*(\d+)%',report);assert match
available=mem*int(match.group(1))//100
assert pressure<4 and free>=int(4.5*1024**3)+8*1024**2 and available>=int(3.25*1024**3),(free,available,pressure)
env=m.original_environment();dest=pathlib.Path('/Users/m1/builds/notebook-editor-uikit-5d1c1ec6/original-full-application-route-read-01');dest.mkdir(exist_ok=False);evidence=dest/'evidence';evidence.mkdir()
m.EV=evidence;m.PHASE='original-full-application-source-read01'
manifest=[{'name': 'original_28_current_product.py', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_28_current_product.py', 'sha256': 'cc6c122d4cc7f3a5da9a07f740ca08ca842226b001da40d520663da6658af81d', 'bytes': 61531}, {'name': 'original_contract.json', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_contract.json', 'sha256': '09987696479c780b4415b0938fef5b4f3624a0352d431dc7479fc4d0f7275bcf', 'bytes': 43112}, {'name': 'original_selected_composer.py', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-composer-740b-native-v1/original_selected_composer.py', 'sha256': 'bf0dfa802ffdb2afe5b51129fc7a71c3fca55011a1af0283cb5f7f09b7e8297e', 'bytes': 65196}]
m.save('SOURCE-MANIFEST.json',manifest)
entry={'at':m.utc(),'startedEpoch':started,'wholeDeadlineEpoch':started+60,'identity':m.process_identity(os.getpid()),'phase':m.PHASE,'freeDiskBytes':free,'availableRAMBytes':available,'pressure':pressure,'ownForecastRAMBytes':268435456,'ownForecastNEWBytes':8388608,'peerP2CurrentRAMBytes':0,'peerP2CurrentNEWBytes':0,'peerP2FullSHA256':'b0d3c7066a095a6c3cf7e68286d206bde81e3b8f6720865dff338162460b0612','rootParseFullSHA256':'7a3dcca21731d4accf730d35d810c1acfaa515b7140998b57765eb6a49f9c69c','noForeignCompilerOrTests':True,'foreignControllersExecuted':False}
m.save('ENTRY.json',entry)
failure=None;code=None;closure=None
try:
 remaining=min(30,60-(time.monotonic()-begin)-22);assert remaining>0
 code,closure=m.run_owned(['/usr/bin/python3','-c',"import pathlib,json,hashlib,base64,stat\nfiles=[{'name': 'original_28_current_product.py', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_28_current_product.py', 'sha256': 'cc6c122d4cc7f3a5da9a07f740ca08ca842226b001da40d520663da6658af81d', 'bytes': 61531}, {'name': 'original_contract.json', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-app28-current-7c03877b-v1/original_contract.json', 'sha256': '09987696479c780b4415b0938fef5b4f3624a0352d431dc7479fc4d0f7275bcf', 'bytes': 43112}, {'name': 'original_selected_composer.py', 'path': '/Users/m1/sentinelx/uploads/hanlin-ui-sdk-release-f0c3921f/original-composer-740b-native-v1/original_selected_composer.py', 'sha256': 'bf0dfa802ffdb2afe5b51129fc7a71c3fca55011a1af0283cb5f7f09b7e8297e', 'bytes': 65196}]\nout=[]\nfor row in files:\n p=pathlib.Path(row['path']);before=p.lstat();assert stat.S_ISREG(before.st_mode) and not p.is_symlink()\n data=p.read_bytes();after=p.lstat()\n fields=lambda s:(s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_gid,s.st_size,s.st_mtime_ns)\n assert fields(before)==fields(after) and len(data)==row['bytes'] and hashlib.sha256(data).hexdigest()==row['sha256'],row['name']\n out.append({**row,'mode':stat.S_IMODE(before.st_mode),'identityBefore':fields(before),'identityAfter':fields(after),'base64':base64.b64encode(data).decode()})\nprint(json.dumps({'sourceFiles':out,'foreignControllersExecuted':False}))\n"],str(dest),env,remaining,phase=m.PHASE)
 assert code==0
 packet=json.loads((evidence/(m.PHASE+'.log')).read_text())
 assert len(packet['sourceFiles'])==3 and not packet['foreignControllersExecuted']
except BaseException as error:failure=repr(error)
unchanged=all(hashlib.sha256(pathlib.Path(row['path']).read_bytes()).hexdigest()==row['sha256'] and pathlib.Path(row['path']).stat().st_size==row['bytes'] for row in manifest)
result={'at':m.utc(),'phase':m.PHASE,'error':failure,'returncode':code,'closure':closure,'sourceUnchanged':unchanged,'foreignControllersExecuted':False,'sourceBytes':169839,'seconds':time.monotonic()-begin,'helperUnchanged':hashlib.sha256(helper.read_bytes()).hexdigest()=='b06485698cf0274ebe5705e14379e099e972cc08f2a169b04c5785132746f5fa'}
m.save('RESULT.json',result)
print(json.dumps({'entry':entry,'result':result,'evidence':str(evidence)}),flush=True)
