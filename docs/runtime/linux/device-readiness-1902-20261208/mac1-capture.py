HOST_LABEL="Mac1"
import os,json,subprocess,hashlib,datetime,time,stat
from pathlib import Path
ROOT=Path('/Users/m1/builds/hanlin-linux-device-readiness-20261208T190001Z-ff770f81')
assert not ROOT.exists()
ROOT.mkdir()
(ROOT/'.storage-pin').write_text(json.dumps({'project':'hanlin-ai','conversation_id':'conv-ff770f81be75451e8b0afb40f1d7e7da','owner':'/root/mac2_inventory','private_device_identifiers':True,'do_not_cleanup':True})+'\n')
(ROOT/'observation-reader.py').write_bytes(Path(__file__).read_bytes())
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
commands=[]
def command(name,argv,timeout):
 start=now();before=time.monotonic();timed=False;code=None
 try:
  r=subprocess.run(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=timeout,check=False)
  stdout,stderr,code=r.stdout,r.stderr,r.returncode
 except subprocess.TimeoutExpired as e:
  stdout,stderr=e.stdout or b'',e.stderr or b'';timed=True
 (ROOT/(name+'.stdout')).write_bytes(stdout)
 (ROOT/(name+'.stderr')).write_bytes(stderr)
 row={'name':name,'argv':argv,'startedUTC':start,'finishedUTC':now(),'durationSeconds':time.monotonic()-before,'returnCode':code,'timedOut':timed,'timeoutSeconds':timeout,'stdout':{'path':name+'.stdout','bytes':len(stdout),'sha256':hashlib.sha256(stdout).hexdigest()},'stderr':{'path':name+'.stderr','bytes':len(stderr),'sha256':hashlib.sha256(stderr).hexdigest()}}
 commands.append(row)
 return row,stdout
started=now()
find,found=command('find-devicectl',['/usr/bin/xcrun','--find','devicectl'],5)
tool=None;versionText=None;jsonOutcome=None;safeRows=[];parseError=None
if find['returnCode']==0:
 tool=found.decode().strip()
 assert os.path.isabs(tool) and Path(tool).name=='devicectl' and Path(tool).is_file()
 version,versionBytes=command('devicectl-version',[tool,'--version'],5)
 versionText=versionBytes.decode('utf-8','replace').strip()
 listing,_=command('device-list',[tool,'list','devices','--timeout','15','--json-output',str(ROOT/'device-list.json')],20)
 if (ROOT/'device-list.json').is_file():
  try:
   data=json.loads((ROOT/'device-list.json').read_bytes());jsonOutcome=data.get('info',{}).get('outcome')
   devices=data.get('result',{}).get('devices')
   if not isinstance(devices,list):raise ValueError('No result.devices array')
   for i,device in enumerate(devices):
    hardware=device.get('hardwareProperties',{});connection=device.get('connectionProperties',{});properties=device.get('deviceProperties',{})
    safeRows.append({'row':i+1,'reality':hardware.get('reality'),'deviceType':hardware.get('deviceType'),'platform':hardware.get('platform'),'hardwareModel':hardware.get('hardwareModel'),'pairingState':connection.get('pairingState'),'tunnelState':connection.get('tunnelState'),'transportType':connection.get('transportType'),'authenticationType':connection.get('authenticationType'),'developerModeStatus':properties.get('developerModeStatus'),'ddiServicesAvailable':properties.get('ddiServicesAvailable'),'explicitConnectionIndicators':{k:connection[k] for k in ['isConnected','connected','isUSBConnected'] if k in connection},'explicitLockIndicators':{k:properties[k] for k in ['isLocked','isUnlocked','lockState','unlockState'] if k in properties},'connectionKeys':sorted(connection),'devicePropertyKeys':sorted(properties)})
  except Exception as error:parseError=type(error).__name__+': '+str(error)
receipt={'schemaVersion':1,'hostLabel':HOST_LABEL,'startedUTC':started,'finishedUTC':now(),'scope':'One read-only Apple devicectl physical device listing; no polling, device info action, boot, install, build, signing, trust change or simulator acceptance','toolPath':tool,'toolVersion':versionText,'commands':commands,'jsonOutcome':jsonOutcome,'parseError':parseError,'deviceRowsWithoutPrivateIdentifiers':safeRows,'rawIdentifiersRetainedPrivately':True,'physicalExecutionPerformed':False,'readyForPhysicalAcceptance':False,'readinessLimit':'Listing and pairing metadata do not prove current unlocked/trusted execution readiness; use explicit observed fields only.'}
(ROOT/'observation.json').write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n')
manifest={'schemaVersion':1,'hostLabel':HOST_LABEL,'privateDeviceIdentifiers':True,'files':[]}
for p in sorted(ROOT.iterdir()):
 if not p.is_file() or p.name=='.storage-pin':continue
 b=p.read_bytes();manifest['files'].append({'path':p.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()})
(ROOT/'manifest.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n')
for p in ROOT.iterdir():
 if p.is_file() and p.name!='.storage-pin':os.chmod(p,0o444)
print(json.dumps({'hostLabel':HOST_LABEL,'directory':str(ROOT),'startedUTC':started,'finishedUTC':receipt['finishedUTC'],'toolPath':tool,'toolVersion':versionText,'commands':[{'name':c['name'],'returnCode':c['returnCode'],'timedOut':c['timedOut'],'startedUTC':c['startedUTC'],'finishedUTC':c['finishedUTC']} for c in commands],'jsonOutcome':jsonOutcome,'parseError':parseError,'deviceRowsWithoutPrivateIdentifiers':safeRows,'observationSHA256':hashlib.sha256((ROOT/'observation.json').read_bytes()).hexdigest(),'manifestSHA256':hashlib.sha256((ROOT/'manifest.json').read_bytes()).hexdigest(),'rawIdentifiersRetainedPrivately':True}))
