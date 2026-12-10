"""Finite Root-only original Share archive packing; inert until RESOURCE_NOTICE is bound.
Reuses the exact existing graph controller process block and original archive_packet.
No Mac, upload, generation, SDK checkout, cache or native operation.
"""
import pathlib,json,hashlib,subprocess,os,signal,time,datetime,shutil,sys,stat,resource,ast
RESOURCE_NOTICE="msg-2152a9ac67a94fae819dbe9e7c2dc5b6"
PRODUCER="\"\"\"Proposed Root-only use of the original archive_packet for two fixed Share archives.\nNo Mac, upload, extraction to a worktree, SDK generator or native action occurs.\nRESOURCE_NOTICE is an inert literal until Root separately admits actual packing.\n\"\"\"\nfrom pathlib import Path\nimport ast,io,gzip,tarfile,json,hashlib,stat,os,datetime,resource,sys,zlib\nH=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')\nE=H/'share-system-fixture-e959-apple-generation-source01'\nR=Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-source-archives01')\nRESOURCE_NOTICE=None\nRETAINED_LIMIT=24*1024**2\nMEMORY_FORECAST=512*1024**2\nIDENTITIES_LIMIT=2*1024**2\nRECEIPT_LIMIT=65536\nEXPECTED={\n 'host':{'name':'SHARE-HOST-SOURCES.tar.gz','members':53,'payloadBytes':346357,'rawTarBytes':389120,'bytes':85267,'sha256':'f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff'},\n 'profile':{'name':'HANLIN-SELECTED-PROFILE.tar.gz','members':1204,'payloadBytes':37727278,'rawTarBytes':38645760,'bytes':17536936,'sha256':'9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5'}\n}\ndef archive_packet(blobs):\n    raw_tar = io.BytesIO()\n    with tarfile.open(fileobj=raw_tar, mode='w', format=tarfile.USTAR_FORMAT) as archive:\n        for name, b in blobs.items():\n            member = tarfile.TarInfo(name)\n            member.size = len(b)\n            member.mode = 0o644\n            member.uid = member.gid = member.mtime = 0\n            member.uname = member.gname = ''\n            archive.addfile(member, io.BytesIO(b))\n    packet = gzip.compress(raw_tar.getvalue(), mtime=0)\n    return packet\ndef read(p):\n s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_nlink==1\n b=p.read_bytes();a=p.lstat()\n assert(s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(a.st_dev,a.st_ino,a.st_mode,a.st_uid,a.st_nlink,a.st_size,a.st_mtime_ns)\n return b\ndef exclusive(name,b):\n p=R/name;fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)\n with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())\n p.chmod(0o600);x=p.lstat();assert stat.S_ISREG(x.st_mode) and x.st_uid==0 and x.st_nlink==1 and x.st_dev==rs.st_dev\n assert read(p)==b\n return {'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'mode':stat.S_IMODE(x.st_mode),'uid':x.st_uid,'nlink':x.st_nlink,'device':x.st_dev,'inode':x.st_ino,'mtimeNS':x.st_mtime_ns}\nassert isinstance(RESOURCE_NOTICE,str) and RESOURCE_NOTICE.startswith('msg-')\nassert os.geteuid()==0\nassert sys.version.split()[0]=='3.12.3' and zlib.ZLIB_RUNTIME_VERSION=='1.3'\nresource.setrlimit(resource.RLIMIT_AS,(MEMORY_FORECAST,MEMORY_FORECAST))\nrs=Path('/dev/shm').lstat();sv=os.statvfs('/dev/shm')\nassert stat.S_ISDIR(rs.st_mode) and rs.st_uid==0 and rs.st_dev==26 and rs.st_dev!=os.stat('/mnt/development').st_dev\nassert 0<sv.f_frsize<=4096\nmem={line.split(':',1)[0]:int(line.split()[1])*1024 for line in Path('/proc/meminfo').read_text().splitlines() if line.split(':',1)[0]=='MemAvailable'}\nassert mem['MemAvailable']>=1024**3 and sv.f_bavail*sv.f_frsize>=RETAINED_LIMIT\nassert not os.path.lexists(R)\norigin=read(H/'sdk-b4c-native-bindings-source01/producer03/DATA-PRODUCER.py')\nassert hashlib.sha256(origin).hexdigest()=='97bc39c80da07d0766d448d11dc5ea3b3a184be5bbc0eb5e1f0415e70176b326'\ntext=origin.decode();node=next(n for n in ast.parse(text).body if isinstance(n,ast.FunctionDef) and n.name=='archive_packet')\nassert hashlib.sha256(ast.get_source_segment(text,node).encode()).hexdigest()=='89a06b61f3a8cff8b7af99b25b8e96dad24825ee6e5355cd3d7de873cc64396e'\nmapraw=read(E/'ARCHIVE-MEMBER-MAP02.json');inventoryraw=read(E/'SOURCE-TRANSFER-INVENTORY.json');sizeraw=read(E/'ARCHIVE-SIZE-COMPUTATION02.json')\nassert len(mapraw)==1051398 and hashlib.sha256(mapraw).hexdigest()=='abbe75e75ac41747b1092d6e1123f9508de6c8439847b4e59ab7c007e92da47c'\nassert len(inventoryraw)==1194200 and hashlib.sha256(inventoryraw).hexdigest()=='340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'\nassert len(sizeraw)==2520 and hashlib.sha256(sizeraw).hexdigest()=='8f7567d2577a5bf6650e17f18c0620949c0f2643c4726363369dadf2a69c7f46'\nmapping=json.loads(mapraw);inventory=json.loads(inventoryraw);sizing=json.loads(sizeraw)\nassert len(inventory['rows'])==1257 and sum(r['bytes'] for r in inventory['rows'])==38073635\ngroups={'host':[],'profile':[]}\nfor row in inventory['rows']:\n member={k:row[k] for k in ('sourcePath','destinationRelativePath','bytes','sha256','destinationMode')}\n member['archiveMember']=row['destinationRelativePath']\n role='profile' if row['role'] in ('installed-selected-target-source','accepted-installed-profile-or-receipt') else 'host'\n groups[role].append(member)\nassert groups['host']==mapping['host']['members'] and groups['profile']==mapping['profile']['members']\nassert len({r['archiveMember'] for role in groups for r in groups[role]})==1257\nassert len({r['archiveMember'].casefold() for role in groups for r in groups[role]})==1257\nidentities=[];packets={};archive_rows=[]\nfor role in ('host','profile'):\n rows=groups[role];expected=EXPECTED[role]\n assert len(rows)==expected['members'] and sum(r['bytes'] for r in rows)==expected['payloadBytes']\n assert mapping[role]['archiveName']==expected['name'] and mapping[role]['mountRelativePath']==''\n blobs={}\n for row in rows:\n  assert row['archiveMember']==row['destinationRelativePath'] and row['destinationMode']==0o644\n  name=row['archiveMember'];assert name and not name.startswith('/') and all(p not in ('','.','..') for p in name.split('/'))\n  p=Path(row['sourcePath']);s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_size==row['bytes']\n  body=read(p);assert len(body)==row['bytes'] and hashlib.sha256(body).hexdigest()==row['sha256']\n  a=p.lstat();assert(s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(a.st_dev,a.st_ino,a.st_mode,a.st_uid,a.st_nlink,a.st_size,a.st_mtime_ns)\n  assert name not in blobs;blobs[name]=body\n  identities.append({'role':role,'archiveMember':name,'path':str(p),'bytes':len(body),'sha256':row['sha256'],'mode':stat.S_IMODE(a.st_mode),'uid':a.st_uid,'nlink':a.st_nlink,'device':a.st_dev,'inode':a.st_ino,'mtimeNS':a.st_mtime_ns})\n packet=archive_packet(blobs)\n assert len(packet)==expected['bytes'] and hashlib.sha256(packet).hexdigest()==expected['sha256']\n with tarfile.open(fileobj=io.BytesIO(packet),mode='r:gz') as archive:\n  members=archive.getmembers();assert [m.name for m in members]==list(blobs)\n  for member in members:\n   assert member.isfile() and member.mode==0o644 and member.uid==member.gid==member.mtime==0 and member.uname==member.gname=='' and not member.pax_headers\n   assert archive.extractfile(member).read()==blobs[member.name]\n packets[role]=packet\n archive_rows.append({'role':role,**expected,'gitBlob':hashlib.sha1(b'blob '+str(len(packet)).encode()+b'\\0'+packet).hexdigest()})\n del blobs,body,packet\nfor row in identities:\n s=Path(row['path']).lstat()\n assert (s.st_dev,s.st_ino,stat.S_IMODE(s.st_mode),s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(row['device'],row['inode'],row['mode'],row['uid'],row['nlink'],row['bytes'],row['mtimeNS'])\nproof={'status':'EXACT_SELECTED_ARCHIVE_INPUTS_READ_STABLY','memberMapSHA256':hashlib.sha256(mapraw).hexdigest(),'sourceInventorySHA256':hashlib.sha256(inventoryraw).hexdigest(),'orderedCount':len(identities),'files':identities}\nproofraw=(json.dumps(proof,indent=2,sort_keys=True)+'\\n').encode();assert len(proofraw)<=IDENTITIES_LIMIT\nprojected=sum(((len(b)+4095)//4096)*4096 for b in packets.values())+IDENTITIES_LIMIT+RECEIPT_LIMIT+8192\nassert projected==19795968 and projected<=RETAINED_LIMIT\nassert not os.path.lexists(R)\nR.mkdir(mode=0o700);s=R.lstat();assert s.st_uid==0 and stat.S_IMODE(s.st_mode)==0o700 and s.st_dev==rs.st_dev\noutputs={}\nfor role in ('host','profile'):outputs[role]=exclusive(EXPECTED[role]['name'],packets[role])\ninputs_identity=exclusive('INPUT-IDENTITIES.json',proofraw)\nreceipt={'status':'ORIGINAL_SELECTED_ARCHIVES_ASSEMBLED_AND_READ_BACK','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'rootResourceNotice':RESOURCE_NOTICE,'originalProducerSHA256':hashlib.sha256(origin).hexdigest(),'originalFunction':'archive_packet','archiveFunctionSHA256':'89a06b61f3a8cff8b7af99b25b8e96dad24825ee6e5355cd3d7de873cc64396e','archiveSizeComputationSHA256':hashlib.sha256(sizeraw).hexdigest(),'archives':archive_rows,'outputs':outputs,'inputIdentities':inputs_identity,'memberCount':1257,'payloadBytes':38073635,'compressedBytes':17622203,'sourceInputsMutated':False,'controlPacketMutated':False,'GCPProjectWrites':0,'MacCalls':0,'uploadCalls':0,'generatorCalls':0,'retainedLimitBytes':RETAINED_LIMIT,'projectedAllocatedCeiling':projected,'memoryForecastBytes':MEMORY_FORECAST,'addressSpaceLimitBytes':MEMORY_FORECAST,'peakProcessRSSKiB':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,'MemAvailableBefore':mem['MemAvailable'],'tmpfsDevice':rs.st_dev,'tmpfsFreeBefore':sv.f_bavail*sv.f_frsize,'noNativeAcceptance':True}\nraw=(json.dumps(receipt,indent=2,sort_keys=True)+'\\n').encode();assert len(raw)<=RECEIPT_LIMIT\nreceipt_identity=exclusive('ARCHIVE-ASSEMBLY.json',raw)\nallocated=R.stat().st_blocks*512+sum(p.stat().st_blocks*512 for p in R.iterdir())\nassert allocated<=RETAINED_LIMIT\nprint(json.dumps({'receipt':receipt_identity,'archives':outputs,'inputIdentities':inputs_identity,'allocatedBytes':allocated,'sourceOnlyScopeNotReused':True,'MacCalls':0,'uploadCalls':0},sort_keys=True))\n"
PRODUCER_SHA256="a852750b482ec3aaefd63b84b5949cbfa871083126715a8fc883e875d557229c"
E=pathlib.Path("/dev/shm")
R=E/"shortcuts-share-e959-1f1-3be487f3-source-archives01"
D=E/"shortcuts-share-e959-1f1-3be487f3-archive-execution01"
W=E
sha=lambda b:hashlib.sha256(b).hexdigest()
now=lambda:datetime.datetime.now(datetime.timezone.utc).isoformat()
resource.setrlimit(resource.RLIMIT_AS,(128*1024**2,512*1024**2))
resource.setrlimit(resource.RLIMIT_FSIZE,(32*1024**2,32*1024**2))
def raw_write(name,b):
 p=D/name
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(b);f.flush();os.fsync(f.fileno())
 s=p.lstat()
 assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_uid==0 and s.st_dev==26 and stat.S_IMODE(s.st_mode)==0o600
 assert p.read_bytes()==b
 return sha(b)
def write(n,d):
 return raw_write(n,(json.dumps(d,ensure_ascii=False,indent=2)+"\n").encode())
def resources():
 mem=int(next(l.split()[1] for l in pathlib.Path("/proc/meminfo").read_text().splitlines() if l.startswith("MemAvailable:")))*1024
 return {"tmpfsFreeBytes":shutil.disk_usage(E).free,"MemAvailableBytes":mem,"mntFreeBytes":shutil.disk_usage("/mnt/development").free}
def admitted():
 r=resources()
 assert r["tmpfsFreeBytes"]>=3408*1024**2 and r["MemAvailableBytes"]>=6656*1024**2,r
 return r
assert os.geteuid()==0 and sys.version.split()[0]=="3.12.3"
assert isinstance(RESOURCE_NOTICE,str) and RESOURCE_NOTICE.startswith("msg-")
assert sha(PRODUCER.encode())==PRODUCER_SHA256
assert PRODUCER.count("\nRESOURCE_NOTICE=None\n")==1
assert E.resolve(strict=True)==E and E.lstat().st_dev==26 and E.lstat().st_uid==0
assert any(row.split()[1:3]==["/dev/shm","tmpfs"] for row in pathlib.Path("/proc/mounts").read_text().splitlines())
assert not os.path.lexists(R) and not os.path.lexists(D)
assert pathlib.Path("/usr/bin/python3").resolve(strict=True)==pathlib.Path("/usr/bin/python3.12")
python=pathlib.Path("/usr/bin/python3.12");pybefore=python.lstat()
pyhash=sha(python.read_bytes())
assert pyhash=="6aadb2fdb67d93edade833a074619e6be6b060d25ef47b0cebb6f0aa952bd410" and pybefore.st_size==8025024 and stat.S_IMODE(pybefore.st_mode)==493 and pybefore.st_uid==0 and pybefore.st_nlink==1
before=admitted()
bound=PRODUCER.replace("\nRESOURCE_NOTICE=None\n","\nRESOURCE_NOTICE="+repr(RESOURCE_NOTICE)+"\n",1)
assert bound.replace("\nRESOURCE_NOTICE="+repr(RESOURCE_NOTICE)+"\n","\nRESOURCE_NOTICE=None\n",1)==PRODUCER
compile(bound,"bound-original-archive-producer","exec")
D.mkdir(mode=0o700)
assert stat.S_IMODE(D.lstat().st_mode)==0o700 and D.lstat().st_uid==0 and D.lstat().st_dev==26
driverraw=pathlib.Path(__file__).read_bytes()
raw_write("RUN.py",driverraw)
boundSHA=raw_write("SOURCE-PRODUCER.py",bound.encode())
pre={"atUTC":now(),"resourceNotice":RESOURCE_NOTICE,"rootAgent":"agent-d14b8a6f85cc47e1a22c53d1d47477a3","conversation":"conv-3be487f363704f81bcec61339386b15f","driverSHA256":sha(driverraw),"unboundProducerSHA256":PRODUCER_SHA256,"boundProducerSHA256":boundSHA,"resourceBefore":before,"resourceBeforePopen":admitted(),"minimumTmpfsFreeBytes":3408*1024**2,"minimumMemAvailableBytes":6656*1024**2,"combinedRetainedCapBytes":24*1024**2,"producerProjectedAllocationBytes":19795968,"controllerRetentionForecastBytes":1024**2,"rootAggregateRAMForecastBytes":768*1024**2,"rootStandingRAMReplacedBytes":256*1024**2,"childAddressSpaceBytes":512*1024**2,"controllerAddressSpaceSoftBytes":128*1024**2,"perFileCapBytes":32*1024**2,"childSeconds":60,"termDrainSeconds":5,"killWaitSeconds":2,"outerSeconds":180,"originalGraphDriverGit":"3741fdf8836600ddd7a4d4b908748f7d7a66c982","originalMntSourceWriteFloorUnchangedBytes":5*1024**3,"pythonResolvedPath":str(python),"pythonSHA256":pyhash,"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"MacCalls":0,"uploadCalls":0,"nativeAcceptance":False}
write("PRE.json",pre)
assert sha((D/"SOURCE-PRODUCER.py").read_bytes())==boundSHA
admitted()
commands=[("archive-packing",["/usr/bin/python3","-B",str(D/"SOURCE-PRODUCER.py")])]
records=[]
for name,argv in commands:
 started=now();t=time.monotonic();signals=[];timed=False
 with (D/(name+".stdout")).open("xb") as out,(D/(name+".stderr")).open("xb") as err:
  child=subprocess.Popen(argv,cwd=W,stdout=out,stderr=err,start_new_session=True,env={**os.environ,"PYTHONDONTWRITEBYTECODE":"1"})
  pgid=os.getpgid(child.pid)
  try:rc=child.wait(timeout=60)
  except subprocess.TimeoutExpired:
   timed=True;signals.append("TERM");os.killpg(pgid,signal.SIGTERM)
   try:rc=child.wait(timeout=5)
   except subprocess.TimeoutExpired:
    signals.append("KILL");os.killpg(pgid,signal.SIGKILL);rc=child.wait(timeout=2)
 closure={}
 for kind,ident in [("pid",child.pid),("pgid",pgid)]:
  try:
   if kind=="pid":os.kill(ident,0)
   else:os.killpg(ident,0)
   closure[kind]="PRESENT"
  except ProcessLookupError:closure[kind]="ESRCH"
 stdout=(D/(name+".stdout")).read_bytes();stderr=(D/(name+".stderr")).read_bytes()
 rec={"argv":argv,"cwd":str(W),"startedUTC":started,"endedUTC":now(),"elapsedSeconds":time.monotonic()-t,"pid":child.pid,"pgid":pgid,"knownClosure":closure,"returncode":rc,"timedOut":timed,"signals":signals,"stdoutSHA256":sha(stdout),"stderrSHA256":sha(stderr),"stdout":stdout.decode(),"stderr":stderr.decode()}
 h=write(name+".json",rec);records.append({"name":name,"resultSHA256":h,"returncode":rc,"knownClosure":closure})
 print(json.dumps({"name":name,"returncode":rc,"elapsedSeconds":rec["elapsedSeconds"],"resultSHA256":h,"stdout":rec["stdout"]}),flush=True)
 if rc or timed or closure!={"pid":"ESRCH","pgid":"ESRCH"}:
  write("FAILED.json",{"atUTC":now(),"records":records,"nativeAcceptance":False});raise SystemExit(1)
assert len(records)==1 and records[0]["returncode"]==0 and records[0]["knownClosure"]=={"pid":"ESRCH","pgid":"ESRCH"}
assert R.resolve(strict=True)==R and R.lstat().st_uid==0 and R.lstat().st_dev==26 and stat.S_IMODE(R.lstat().st_mode)==0o700
assert sorted(p.name for p in R.iterdir())==["ARCHIVE-ASSEMBLY.json","HANLIN-SELECTED-PROFILE.tar.gz","INPUT-IDENTITIES.json","SHARE-HOST-SOURCES.tar.gz"]
receiptRaw=(R/"ARCHIVE-ASSEMBLY.json").read_bytes();assert len(receiptRaw)<=65536
receipt=json.loads(receiptRaw)
assert receipt["status"]=="ORIGINAL_SELECTED_ARCHIVES_ASSEMBLED_AND_READ_BACK" and receipt["rootResourceNotice"]==RESOURCE_NOTICE
assert receipt["memberCount"]==1257 and receipt["payloadBytes"]==38073635 and receipt["MacCalls"]==receipt["uploadCalls"]==0
actual=[]
for role,wanted in [("host",{"name":"SHARE-HOST-SOURCES.tar.gz","bytes":85267,"sha256":"f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff"}),("profile",{"name":"HANLIN-SELECTED-PROFILE.tar.gz","bytes":17536936,"sha256":"9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5"})]:
 p=R/wanted["name"];s=p.lstat()
 assert stat.S_ISREG(s.st_mode) and s.st_uid==0 and s.st_nlink==1 and s.st_dev==26 and stat.S_IMODE(s.st_mode)==0o600
 h=hashlib.sha256()
 with p.open("rb") as f:
  for chunk in iter(lambda:f.read(65536),b""):h.update(chunk)
 assert s.st_size==wanted["bytes"] and h.hexdigest()==wanted["sha256"]
 actual.append({"role":role,**wanted})
assert sha((D/"SOURCE-PRODUCER.py").read_bytes())==boundSHA and sha((D/"RUN.py").read_bytes())==sha(driverraw)
pyafter=python.lstat()
assert (pybefore.st_dev,pybefore.st_ino,pybefore.st_size,pybefore.st_mode,pybefore.st_uid,pybefore.st_nlink,pybefore.st_mtime_ns)==(pyafter.st_dev,pyafter.st_ino,pyafter.st_size,pyafter.st_mode,pyafter.st_uid,pyafter.st_nlink,pyafter.st_mtime_ns)
assert sha(python.read_bytes())==pyhash
for n in ("archive-packing.stdout","archive-packing.stderr"):assert (D/n).stat().st_size<=65536
allocated=sum(p.lstat().st_blocks*512 for base in (R,D) for p in [base,*base.rglob("*")])
assert allocated+65536<=24*1024**2
summary={"atUTC":now(),"success":True,"scope":"SOURCE_ARCHIVE_PACKING_ONLY","records":records,"archives":actual,"assemblyReceiptSHA256":sha(receiptRaw),"sourceIdentitySHA256":sha((R/"INPUT-IDENTITIES.json").read_bytes()),"allocatedBeforeSummaryBytes":allocated,"resourceAfter":resources(),"controllerPID":os.getpid(),"controllerPGID":os.getpgrp(),"maxChildRSSKiB":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,"controllerPeakRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"resourceNotice":RESOURCE_NOTICE,"MacCalls":0,"uploadCalls":0,"nativeAcceptance":False,"independentRootClosureRequired":True}
h=write("SUMMARY.json",summary)
print(json.dumps({"summarySHA256":h,"success":True,"archives":actual,"nativeAcceptance":False}),flush=True)
