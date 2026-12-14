import pathlib,json,hashlib,base64,subprocess,datetime,os
root=pathlib.Path('/Users/m1/builds/hanlin-linux-archive-recovery-ff770f81')
run=root/'post-readiness-offload-r1'
s=json.loads((run/'summary.json').read_text())
assert s['status']=='STOPPED_ON_FIRST_ERROR' and len(s['operations'])==1 and s['operations'][0]['stopReason']=='OBSERVED_403_STOP'
rows=[]
for i,x in enumerate(s['objects']):
 p=pathlib.Path(x['source']); st=p.stat()
 row={'path':str(p),'bytes':st.st_size,'expectedBytes':x['bytes'],'regular':p.is_file(),'exists':True}
 if i==0:
  row['sha256']=hashlib.sha256(p.read_bytes()).hexdigest();assert row['sha256']==x['sha256']
 else:row['postFailureSHA256']='NOT_REHASHED; pre-remote identity and prior transfer proofs retained'
 assert st.st_size==x['bytes'];rows.append(row)
processes=subprocess.check_output(['ps','-axo','pid=,ppid=,lstart=,args='],text=True)
owned=[line for line in processes.splitlines() if str(run) in line or ('archive-object.py' in line and 'conv-ff770f81' in line)]
close={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'status':'LOCAL_SOURCES_RETAINED_ARCHIVE_WRITE_BLOCKED','sources':rows,'ownedProcessMatches':owned,'scope':'Exact post-readiness batch path or archive helper with this conversation; not all host jobs','additionalUploads':0,'acceptedOffloads':0,'acceptedExplicitRestores':0,'readinessIsNotWriteCapacity':True}
p=run/'source-retention-closeout.json';assert not p.exists();p.write_text(json.dumps(close,indent=2)+'\n')
files=[]
for p in sorted(run.iterdir()):
 if p.is_file():
  b=p.read_bytes();assert len(b)<500000
  files.append({'name':p.name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'base64':base64.b64encode(b).decode()})
print(json.dumps({'closeout':close,'files':files}))
