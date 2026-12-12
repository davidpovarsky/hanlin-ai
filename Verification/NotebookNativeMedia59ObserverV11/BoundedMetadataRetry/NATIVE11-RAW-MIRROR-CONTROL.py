import pathlib,tarfile,io,json,hashlib,stat,os,socket,fcntl,sys,datetime
assert os.getuid()==501 and socket.gethostname()=='b9c3396a-d75c-4700-870e-9cb7387c97ae'
r=pathlib.Path('/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6');e=r/'original59-native-mac2-11'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(e/'RESULT.json')=='20716bf0192de70633c85d4ad99c77386aa165cdaf839c6fc603e5e5176065ed'
assert sha(e/'PHYSICAL-INDEPENDENT-01.json')=='58b46af89ab71994f7d7d855fff035c56641e938ce27da4f085dfb44c37db590'
lock=(r/'operation.lock').open('r+');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
records=[];directories=[]
for p in sorted(e.rglob('*')):
 st=p.lstat()
 assert not p.is_symlink() and (stat.S_ISREG(st.st_mode)or stat.S_ISDIR(st.st_mode)),str(p)
 if stat.S_ISDIR(st.st_mode):directories.append(p);continue
 records.append({'path':str(p.relative_to(e)),'bytes':st.st_size,'sha256':sha(p),'mode':stat.S_IMODE(st.st_mode)})
assert len(records)==82 and sum(x['bytes']for x in records)==1686343
manifest={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'root':str(e),'sourceClosedFullSHA256':sha(e/'PHYSICAL-INDEPENDENT-01.json'),'fileCount':len(records),'totalBytes':sum(x['bytes']for x in records),'files':records}
mb=(json.dumps(manifest,indent=2)+'\n').encode();buffer=io.BytesIO()
with tarfile.open(fileobj=buffer,mode='w:gz')as t:
 t.add(e,arcname=e.name,recursive=False)
 for p in directories:t.add(p,arcname=e.name+'/'+str(p.relative_to(e)),recursive=False)
 for row in records:t.add(e/row['path'],arcname=e.name+'/'+row['path'],recursive=False)
 info=tarfile.TarInfo(e.name+'/_MAC-CLOSED-MANIFEST.json');info.size=len(mb);info.mode=0o644;t.addfile(info,io.BytesIO(mb))
for row in records:assert sha(e/row['path'])==row['sha256']
blob=buffer.getvalue();assert len(blob)<4*1024**2
receipt={'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'archiveSHA256':hashlib.sha256(blob).hexdigest(),'bytes':len(blob),'fileCount':len(records),'manifestSHA256':hashlib.sha256(mb).hexdigest(),'sourceAfterExact':True,'nativeDispatched':False}
fcntl.flock(lock,fcntl.LOCK_UN);lock.close()
sys.stderr.write(json.dumps(receipt)+'\n');sys.stdout.buffer.write(blob)
