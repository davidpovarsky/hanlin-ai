import os,json,pathlib,hashlib,stat,subprocess,shutil,datetime,time,signal,sys,resource,argparse,ast,base64,locale
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def snap(p,rel):
 s=p.lstat();assert stat.S_ISREG(s.st_mode)
 return {'path':rel,'bytes':s.st_size,'sha256':sha(p),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns}
assert sys.executable=='/usr/bin/python3',sys.executable
root=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-exact-invocation-cancellation-resources-actual01')
assert root.parent.is_dir()
paths={pathlib.Path('/usr/bin/python3').resolve(),pathlib.Path('/usr/bin/sudo').resolve(),pathlib.Path('/usr/bin/gh').resolve()}
modules=[];cached=[]
for name,module in sorted(sys.modules.items()):
 f=getattr(module,'__file__',None);spec=getattr(module,'__spec__',None)
 item={'name':name,'origin':str(getattr(spec,'origin',None))}
 if f:
  p=pathlib.Path(f)
  if p.is_file():paths.add(p.resolve());item['path']=str(p.resolve())
 c=getattr(module,'__cached__',None)
 if c and pathlib.Path(c).is_file():
  paths.add(pathlib.Path(c).resolve());cached.append(str(pathlib.Path(c).resolve()))
 modules.append(item)
mapped=[]
for line in pathlib.Path('/proc/self/maps').read_text().splitlines():
 fields=line.split(maxsplit=5)
 if len(fields)==6 and fields[5].startswith('/'):
  p=pathlib.Path(fields[5])
  assert p.is_file(),fields[5]
  if p not in paths:mapped.append(str(p.resolve()))
  paths.add(p.resolve())
links=[]
for requested in ['/usr/bin/python3','/usr/bin/sudo','/usr/bin/gh']:
 p=pathlib.Path(requested);s=p.lstat()
 if stat.S_ISLNK(s.st_mode):
  links.append({'path':str(p),'target':os.readlink(p),'resolvedPath':str(p.resolve()),'mode':oct(stat.S_IMODE(s.st_mode)),'uid':s.st_uid,'nlink':s.st_nlink,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns})
 else:assert stat.S_ISREG(s.st_mode)
rows=[snap(p,str(p)) for p in sorted(paths,key=str)]
out={'schemaVersion':1,'kind':'READ_ONLY_PYTHON_RESOURCE_PRODUCER_DEPENDENCY_QUALIFICATION','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'requestedPython':'/usr/bin/python3','resolvedPython':str(pathlib.Path('/usr/bin/python3').resolve()),'pythonVersion':sys.version,'defaultEncoding':locale.getpreferredencoding(False),'filesystemEncoding':sys.getfilesystemencoding(),'rows':rows,'toolLinks':links,'loadedModuleOrigins':modules,'existingCachedFiles':sorted(set(cached)),'mappedFilePaths':sorted(set(mapped)),'producerOrTestsImported':False,'producerOrTestsExecuted':False,'ghExecuted':False,'projectFilesWritten':False,'proposedRoot':str(root),'proposedRootAbsent':not root.exists() and not root.is_symlink(),'diskFreeBytes':shutil.disk_usage(root.parent).free,'memAvailableBytes':int(next(l.split()[1] for l in pathlib.Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:')))*1024}
print(json.dumps(out,indent=2,ensure_ascii=False))
