import pathlib,json,hashlib,base64,subprocess,os,stat,time,datetime,shutil,signal,tarfile,io
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/expo-miniapp-commit-ack-source01");D=E/'Tooling/base64-js-1.5.1-recovery01'
assert not D.exists();D.mkdir(parents=True,mode=0o700)
plan=json.loads((E/'DEPENDENCY-DISCOVERY01.json').read_text());lock=plan['lock']['selectedPackages']['node_modules/base64-js']
url=lock['resolved'];expected=lock['integrity'];assert url=='https://registry.npmjs.org/base64-js/-/base64-js-1.5.1.tgz'
curl=shutil.which('curl');assert curl
free=shutil.disk_usage(str(D)).free;assert free>=1024*1024*1024
curlBytes=pathlib.Path(curl).read_bytes();cap=1024*1024
tarPath=D/'base64-js-1.5.1.tgz';headers=D/'HTTP-HEADERS.raw';errors=D/'stderr.log'
argv=[curl,'--fail','--silent','--show-error','--location','--proto','=https','--proto-redir','=https','--connect-timeout','5','--max-time','20','--max-filesize',str(cap),'--dump-header',str(headers),'--output','-',url]
pre={'url':url,'expectedIntegrity':expected,'maximumBytes':cap,'maximumSeconds':20,'argv':argv,'curlSHA256':hashlib.sha256(curlBytes).hexdigest(),'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'freeBytes':free}
(D/'PRE-RUN.json').write_text(json.dumps(pre,indent=2)+'\n')
start=time.monotonic();signals=[];timedout=False
with tarPath.open('xb') as out,errors.open('xb') as err:
 p=subprocess.Popen(argv,stdout=out,stderr=err,stdin=subprocess.DEVNULL,start_new_session=True)
 pid=p.pid;pgid=os.getpgid(pid)
 try:p.wait(timeout=20)
 except subprocess.TimeoutExpired:
  timedout=True;os.killpg(pgid,signal.SIGTERM);signals.append('SIGTERM')
  try:p.wait(timeout=1)
  except subprocess.TimeoutExpired:os.killpg(pgid,signal.SIGKILL);signals.append('SIGKILL');p.wait(timeout=1)
elapsed=time.monotonic()-start
data=tarPath.read_bytes();actual='sha512-'+base64.b64encode(hashlib.sha512(data).digest()).decode()
closure={}
for k,f in [('pid',lambda:os.kill(pid,0)),('pgid',lambda:os.killpg(pgid,0))]:
 try:f();closure[k]='PRESENT'
 except ProcessLookupError:closure[k]='ESRCH'
 except PermissionError:closure[k]='EPERM'
result={**pre,'pid':pid,'pgid':pgid,'exit':p.returncode,'elapsedSeconds':elapsed,'timedOut':timedout,'signals':signals,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'actualIntegrity':actual,'integrityMatches':actual==expected,'headersSHA256':hashlib.sha256(headers.read_bytes()).hexdigest() if headers.exists() else None,'stderrSHA256':hashlib.sha256(errors.read_bytes()).hexdigest(),'closure':closure,'atEnd':datetime.datetime.now(datetime.timezone.utc).isoformat()}
(D/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
assert p.returncode==0 and not timedout and not signals and len(data)<=cap and actual==expected,result
with tarfile.open(fileobj=io.BytesIO(data),mode='r:gz') as tf:
 members=tf.getmembers();assert 0<len(members)<=100
 names=[m.name for m in members];assert len(names)==len(set(names))
 assert sum(m.size for m in members)<=cap
 rows=[]
 for m in members:
  parts=pathlib.PurePosixPath(m.name).parts
  assert parts and parts[0]=='package' and not m.name.startswith('/') and '..' not in parts and '\\' not in m.name
  assert m.isfile() or m.isdir(),m.name
  assert not m.issym() and not m.islnk() and not m.isdev()
  assert m.mode in (0o644,0o755), (m.name,m.mode)
  raw=tf.extractfile(m).read() if m.isfile() else b''
  assert len(raw)==m.size if m.isfile() else m.size==0
  rows.append({'path':m.name,'bytes':m.size,'mode':m.mode,'regular':m.isfile(),'sha256':hashlib.sha256(raw).hexdigest() if m.isfile() else None})
 (D/'ARCHIVE-MEMBERS.json').write_text(json.dumps({'archiveSHA256':hashlib.sha256(data).hexdigest(),'integrity':actual,'rows':rows},indent=2)+'\n')
 dest=D/'extracted';dest.mkdir(mode=0o755);created={dest}
 for m in members:
  target=dest.joinpath(*pathlib.PurePosixPath(m.name).parts)
  for parent in reversed(target.parents):
   if parent==dest.parent:continue
   if parent==dest or dest in parent.parents:
    if parent not in created:
     parent.mkdir(mode=0o755);created.add(parent)
  if m.isdir():
   if target not in created:target.mkdir(mode=m.mode);created.add(target)
  else:
   fd=os.open(target,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,m.mode)
   with os.fdopen(fd,'wb') as f:f.write(tf.extractfile(m).read())
   os.chmod(target,m.mode)
 checked=[]
 for row in rows:
  target=dest/row['path'];st=target.lstat()
  assert not target.is_symlink()
  if row['regular']:
   b=target.read_bytes();assert stat.S_ISREG(st.st_mode) and st.st_nlink==1 and len(b)==row['bytes'] and hashlib.sha256(b).hexdigest()==row['sha256'] and stat.S_IMODE(st.st_mode)==row['mode']
   checked.append({**row,'actualPath':str(target),'uid':st.st_uid,'nlink':st.st_nlink})
pkg=json.loads((dest/'package/package.json').read_text());assert pkg['name']=='base64-js' and pkg['version']=='1.5.1' and pkg['main']=='index.js'
qualification={'schema':'LOCKED_EXISTING_BASE64_RECOVERY_1','sourceLock':plan['lock'],'downloadResultSHA256':hashlib.sha256((D/'RESULT.json').read_bytes()).hexdigest(),'packagePath':str(dest/'package'),'package':{k:pkg.get(k) for k in ['name','version','main','dependencies']},'files':checked,'npmExecuted':False,'sharedCacheWritten':False,'globalConfigChanged':False,'loaded':False,'newDependency':False,'meaning':'Recovered the exact existing lock-declared dependency into new owned evidence; complete archive integrity authenticated before absent-only extraction.'}
(D/'QUALIFICATION.json').write_text(json.dumps(qualification,indent=2)+'\n')
for q in D.iterdir():
 if q.is_file():os.chmod(q,0o644)
print(json.dumps({'result':result,'package':qualification['package'],'packagePath':qualification['packagePath'],'memberCount':len(rows),'unpackedBytes':sum(r['bytes'] for r in checked),'qualificationSHA256':hashlib.sha256((D/'QUALIFICATION.json').read_bytes()).hexdigest()}))
