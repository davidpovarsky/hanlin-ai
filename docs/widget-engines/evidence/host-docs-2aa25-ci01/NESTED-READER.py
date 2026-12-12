import os,sys,pathlib,stat,json,hashlib,zipfile,io,signal,time,datetime,shutil,resource
d=json.loads(sys.argv[1]);root=pathlib.Path(d["root"]);outer=pathlib.Path(d["outer"]);created=False
LIMIT=64*1024**2;FILE_LIMIT=16*1024**2;RECEIPT_LIMIT=1024**2;WRITTEN_LIMIT=32*1024**2;written=0
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def expire(*_):raise TimeoutError("nested data inspection exceeded75s")
signal.signal(signal.SIGALRM,expire);signal.alarm(75)
resource.setrlimit(resource.RLIMIT_FSIZE,(FILE_LIMIT,FILE_LIMIT))
resource.setrlimit(resource.RLIMIT_AS,(768*1024**2,768*1024**2))
def memory():
 return {k:int(v.strip().split()[0])*1024 for k,v in (x.split(":",1) for x in pathlib.Path("/proc/meminfo").read_text().splitlines())}
def canonical(name):
 p=pathlib.PurePosixPath(name)
 assert isinstance(name,str) and name and not p.is_absolute() and ".." not in p.parts and "\\" not in name
 assert str(p)==name
 return name
def write(name,raw):
 global written
 assert "/" not in name and len(raw)<=FILE_LIMIT and written+len(raw)<=WRITTEN_LIMIT
 p=root/name
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,"wb") as f:f.write(raw)
 assert p.read_bytes()==raw
 written+=len(raw)
 return {"file":name,"path":str(p),"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"gitBlob":hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()}
def js_bytes(value):return json.dumps(value,ensure_ascii=False,separators=(",",":")).encode("utf-8")
def pretty(value):return (json.dumps(value,ensure_ascii=False,indent=2)+"\n").encode("utf-8")
r={"schemaVersion":1,"kind":"CURRENT_HOST_NESTED_DATA_INSPECTION","startedAtUTC":now(),"sourceCommit":d["sourceCommit"],"sourceTree":d["sourceTree"],"run":d["run"],"artifact":d["artifact"],"pid":os.getpid(),"pgid":os.getpgrp(),"root":str(root),"objects":[],"sourceExecution":False,"fingerprintExecution":False,"testReplay":False,"nativeExecution":False,"archiveExtraction":False,"wrapperProvenance":"Explicit new bounded data-only collector; no claim of historical wrapper byte reuse; original product validator remains unchanged"}
print(json.dumps({"kind":"nested_controller","pid":r["pid"],"pgid":r["pgid"],"root":str(root)}),flush=True)
try:
 assert os.getuid()==999 and str(root)=="/dev/shm/shortcuts-host48878622324-nested-3be487f3-01" and not os.path.lexists(root)
 parent=root.parent;ps=parent.lstat()
 assert parent.resolve()==parent and ps.st_uid==0 and stat.S_IMODE(ps.st_mode)==0o1777
 assert any(x.split()[:3]==["tmpfs","/dev/shm","tmpfs"] for x in pathlib.Path("/proc/mounts").read_text().splitlines())
 r["initialTmpfsFreeBytes"]=shutil.disk_usage(parent).free;r["initialAvailableRAM"]=memory()["MemAvailable"]
 assert r["initialTmpfsFreeBytes"]>=640*1024**2 and r["initialAvailableRAM"]>=1024**3
 assert outer.resolve()==outer and outer.parent==pathlib.Path("/dev/shm/shortcuts-host48878622324-custody-3be487f3-01")
 st=outer.lstat();assert stat.S_ISREG(st.st_mode) and st.st_uid==999 and st.st_nlink==1 and st.st_size==d["outerBytes"]
 with outer.open("rb") as f:outer_hash=hashlib.file_digest(f,"sha256").hexdigest()
 assert outer_hash==d["outerSHA256"]
 original_identity=(st.st_dev,st.st_ino,st.st_size,st.st_mtime_ns)
 root.mkdir(mode=0o700);created=True
 assert root.resolve()==root and root.lstat().st_uid==999 and stat.S_IMODE(root.lstat().st_mode)==0o700
 with zipfile.ZipFile(outer) as z:
  info=z.getinfo(d["innerMember"])
  assert info.file_size==d["innerBytes"] and info.file_size<100*1024**2 and not(info.flag_bits&1)
  inner=z.read(info)
 assert len(inner)==d["innerBytes"] and hashlib.sha256(inner).hexdigest()==d["innerSHA256"]
 r["outer"]={"path":str(outer),"bytes":st.st_size,"sha256":outer_hash,"inode":st.st_ino,"mtimeNS":str(st.st_mtime_ns)}
 r["inner"]={"bytes":len(inner),"sha256":d["innerSHA256"]}
 expected_host={x["archivePath"]:x for x in d["expectedSources"]["host"]}
 expected_guides={x["archivePath"]:x for x in d["expectedSources"]["guides"]}
 prepared={"MiniAppSDK/"+x["path"]:x for x in d["expectedSources"]["preparedDocuments"]}
 assert len(expected_host)==48 and len(expected_guides)==27 and len(prepared)==4
 retain={"MiniAppSDK/miniapp-sdk.json",*prepared}
 held={};index=[];host_rows=[];guide_rows=[];prepared_rows=[]
 with zipfile.ZipFile(io.BytesIO(inner)) as z:
  infos=z.infolist();assert 0<len(infos)<=35000 and sum(x.file_size for x in infos)<512*1024**2
  names=[]
  for info in infos:
   name=canonical(info.filename[:-1] if info.is_dir() else info.filename)
   assert not(info.flag_bits&1) and stat.S_IFMT(info.external_attr>>16)!=stat.S_IFLNK
   names.append((name,info.is_dir()))
  assert len(names)==len(set(names)) and len({n for n,_ in names})==len(names)
  files=[x for x in infos if not x.is_dir()]
  actual_modules={x.filename for x in files if "/" not in x.filename and x.filename.endswith(".mjs")}
  expected_modules={x for x in expected_host if x.endswith(".mjs")}
  assert actual_modules==expected_modules and len(actual_modules)==42
  actual_guides={x.filename for x in files if x.filename.startswith("MiniAppSDK/docs/") and x.filename.endswith(".md")}
  assert actual_guides==set(expected_guides)
  for info in infos:
   name=info.filename
   if info.is_dir():
    assert info.file_size==0
    index.append({"path":name,"directory":True,"bytes":0});continue
   assert info.file_size<128*1024**2
   h=hashlib.sha256();git=hashlib.sha1(b"blob "+str(info.file_size).encode()+b"\0")
   size=0;chunks=[];keep=name in retain
   if keep:assert info.file_size<=FILE_LIMIT
   with z.open(info) as f:
    while True:
     b=f.read(1024*1024)
     if not b:break
     size+=len(b);h.update(b);git.update(b)
     if keep:chunks.append(b)
   assert size==info.file_size
   row={"path":name,"bytes":size,"sha256":h.hexdigest(),"crc32":info.CRC,"compressedBytes":info.compress_size,"gitBlob":git.hexdigest()}
   index.append(row)
   if keep:held[name]=b"".join(chunks)
   for expected,target in ((expected_host,host_rows),(expected_guides,guide_rows)):
    if name in expected:
     e=expected[name]
     assert size==e["bytes"] and row["sha256"]==e["sha256"] and row["gitBlob"]==e["gitBlob"]
     target.append({**row,"sourcePath":e["sourcePath"],"expectedExact":True,"sourceKind":e["sourceKind"]})
   if name in prepared:
    e=prepared[name]
    assert size==e["bytes"] and row["sha256"]==e["sha256"] and row["gitBlob"]==e["gitBlob"]
    prepared_rows.append({**row,"sourcePath":e["path"],"expectedDerivedPostimageExact":True})
  assert len(host_rows)==48 and len(guide_rows)==27 and len(prepared_rows)==4
  descriptor_raw=held["MiniAppSDK/miniapp-sdk.json"]
  assert hashlib.sha256(descriptor_raw).hexdigest()==d["descriptorSHA256"]
  sdk=json.loads(descriptor_raw);assert sdk["schemaVersion"]==1 and set(sdk["engines"])=={"expo","nativescript","scriptwidget"}
  source_inputs=sdk["sourceInputs"];assert len(source_inputs)==466 and len({x["path"] for x in source_inputs})==466
  for x in source_inputs:
   assert list(x)==["path","sha256"] and canonical(x["path"])==x["path"] and len(x["sha256"])==64
  source_raw=js_bytes(source_inputs)
  assert len(source_raw)==78357 and hashlib.sha256(source_raw).hexdigest()==sdk["inputSHA256"]==d["inputSHA256"]
  indexed={x["path"]:x for x in index if not x.get("directory")}
  declared=sdk["files"];assert len(declared)==25759 and len({x["path"] for x in declared})==len(declared)
  declared_names=set()
  for item in declared:
   name="MiniAppSDK/"+canonical(item["path"]);row=indexed[name]
   assert row["sha256"]==item["sha256"] and row["bytes"]==item["bytes"]
   declared_names.add(name)
  actual_sdk={name for name in indexed if name.startswith("MiniAppSDK/") and name!="MiniAppSDK/miniapp-sdk.json"}
  assert actual_sdk==declared_names
  for engine in sdk["engines"].values():
   for field in ("typescriptPath","tsconfigPath"):assert "MiniAppSDK/"+canonical(engine[field]) in actual_sdk
  r["inner"].update({"entries":len(infos),"regularFiles":len(files),"expandedBytes":sum(x.file_size for x in infos),"allCRCsAndSHA256Read":True})
  r["descriptor"]={"bytes":len(descriptor_raw),"sha256":d["descriptorSHA256"],"inputSHA256":sdk["inputSHA256"],"sourceInputRows":len(source_inputs),"sourceInputCanonicalBytes":len(source_raw),"sourceInputExpectedExact":True,"declaredPayloadRows":len(declared),"payloadBytesAndSHAExact":True,"noUnexpectedSDKPayloads":True,"engines":list(sdk["engines"])}
  r["hostSources"]=host_rows;r["guides"]=guide_rows;r["preparedDocuments"]=prepared_rows
  r["objects"].append(write("miniapp-sdk.json",descriptor_raw))
  r["objects"].append(write("sdk-source-inputs.json",source_raw))
  r["objects"].append(write("nested-archive-index.json",pretty(index)))
  docs=[{"path":name,"text":held[name].decode("utf-8")} for name in sorted(prepared)]
  r["objects"].append(write("prepared-documents.json",pretty(docs)))
 del inner
 after=outer.lstat();assert original_identity==(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns)
 with outer.open("rb") as f:assert hashlib.file_digest(f,"sha256").hexdigest()==d["outerSHA256"]
 r["originalOuterUnchanged"]=True
 r["status"]="CURRENT_INNER_BYTES_SDK_MEMBERSHIP_SOURCE_VECTOR_HOST48_GUIDES27_EXACT"
 r["scope"]="Independent current bytes and canonical derived-source join; original CI provides execution provenance. No fresh producer/fingerprint process or refetch of every unarchived input is claimed. No Mac importer or native acceptance."
except BaseException as e:
 r["status"]="NESTED_DATA_INSPECTION_FAILED_OR_BLOCKED";r["error"]=type(e).__name__+": "+str(e)
finally:
 signal.alarm(0)
 r["finishedAtUTC"]=now();r["rootCreated"]=created;r["maxRSSBytes"]=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
 r["volatileStorageNotEncryptedArchive"]=True
 if created:
  allocated=sum(p.lstat().st_blocks*512 for p in [root,*root.rglob("*")])
  r["allocatedBeforeReceipt"]=allocated;r["tmpfsFreeAfter"]=shutil.disk_usage(root.parent).free;r["availableRAMAfter"]=memory()["MemAvailable"]
  r["budgetChecks"]={"allocatedWithMaxReceiptWithin64MiB":allocated+RECEIPT_LIMIT<=LIMIT,"freeWithMaxReceiptAtLeast512MiB":r["tmpfsFreeAfter"]-RECEIPT_LIMIT>=512*1024**2,"availableRAMAtLeast1GiB":r["availableRAMAfter"]>=1024**3,"maxRSSWithin512MiB":r["maxRSSBytes"]<=512*1024**2}
  if not all(r["budgetChecks"].values()):r["status"]="NESTED_DATA_INSPECTION_FAILED_OR_BLOCKED";r["budgetFailure"]=True
  raw=pretty(r);assert len(raw)<=RECEIPT_LIMIT and allocated+((len(raw)+4095)//4096)*4096<=LIMIT
  receipt=write("RESULT.json",raw)
  print(json.dumps({"kind":"nested_receipt","receipt":receipt,"allocatedAfter":sum(p.lstat().st_blocks*512 for p in [root,*root.rglob("*")])}),flush=True)
 print(json.dumps(r,ensure_ascii=False),flush=True)
raise SystemExit(0 if r["status"]=="CURRENT_INNER_BYTES_SDK_MEMBERSHIP_SOURCE_VECTOR_HOST48_GUIDES27_EXACT" else 1)
