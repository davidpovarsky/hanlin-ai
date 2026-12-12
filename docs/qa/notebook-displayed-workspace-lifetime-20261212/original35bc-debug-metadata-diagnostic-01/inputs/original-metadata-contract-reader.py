import sys,os,ctypes,hashlib,json,pathlib,stat,subprocess,re,base64
sys.dont_write_bytecode=True
# Reconstructed bounded reader of the original archive metadata contract.
# It is NOT claimed byte-identical to the historical collector.
XATTR_NOFOLLOW=1
lib=ctypes.CDLL('/usr/lib/libSystem.B.dylib',use_errno=True)
lib.listxattr.argtypes=[ctypes.c_char_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_int]
lib.listxattr.restype=ctypes.c_ssize_t
lib.getxattr.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_uint32,ctypes.c_int]
lib.getxattr.restype=ctypes.c_ssize_t
def sha(p):
 h=hashlib.sha256()
 with pathlib.Path(p).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def xattrs(p):
 name=os.fsencode(str(p));ctypes.set_errno(0)
 n=lib.listxattr(name,None,0,XATTR_NOFOLLOW)
 if n<0:raise OSError(ctypes.get_errno(),'listxattr',str(p))
 if not n:return {}
 b=ctypes.create_string_buffer(n);ctypes.set_errno(0)
 got=lib.listxattr(name,b,n,XATTR_NOFOLLOW)
 if got<0:raise OSError(ctypes.get_errno(),'listxattr values',str(p))
 if got!=n:raise RuntimeError('xattr name set changed during snapshot: '+str(p))
 names=b.raw[:got].split(b'\0');assert names[-1]==b'';names=names[:-1]
 assert len(names)==len(set(names)) and all(names)
 out={}
 for key in names:
  ctypes.set_errno(0);size=lib.getxattr(name,key,None,0,0,XATTR_NOFOLLOW)
  if size<0:raise OSError(ctypes.get_errno(),'getxattr size',str(p))
  value=ctypes.create_string_buffer(max(size,1));ctypes.set_errno(0)
  actual=lib.getxattr(name,key,value,size,0,XATTR_NOFOLLOW)
  if actual<0:raise OSError(ctypes.get_errno(),'getxattr value',str(p))
  if actual!=size:raise RuntimeError('xattr value changed during snapshot: '+str(p))
  out[key.decode('utf-8')]=value.raw[:actual]
 return out
def stable(s):
 return (s.st_ino,s.st_mode,s.st_uid,s.st_gid,s.st_flags,s.st_size,s.st_mtime_ns,s.st_ctime_ns)
def collect(root):
 root=pathlib.Path(root);assert root.is_dir() and not root.is_symlink()
 paths=[root]+sorted(root.rglob('*'));entries={};byabs={}
 for p in paths:
  a=str(p);assert '\n' not in a and '\r' not in a and '\t' not in a
  s=p.lstat();row={'kind':None,'mode':s.st_mode&0o7777,'uid':s.st_uid,'gid':s.st_gid,'flags':s.st_flags}
  if stat.S_ISDIR(s.st_mode):row['kind']='directory'
  elif stat.S_ISREG(s.st_mode):row.update(kind='file',bytes=s.st_size,sha256=sha(p))
  elif stat.S_ISLNK(s.st_mode):row.update(kind='symlink',symlink=os.readlink(p))
  else:raise RuntimeError('Unexpected entry type: '+a)
  attrs=xattrs(p);row['xattrs']={k:hashlib.sha256(v).hexdigest() for k,v in sorted(attrs.items())};row['acl']=[]
  assert stable(p.lstat())==stable(s),'Source metadata changed: '+a
  entries[str(p.relative_to(root))]=row;byabs[a]=row
 env=os.environ.copy();env['LC_ALL']='C';env['TZ']='UTC'
 for offset in range(0,len(paths),200):
  batch=paths[offset:offset+200];expected={str(p) for p in batch};seen=set();current=None
  result=subprocess.run(['/bin/ls','-lde']+[str(p) for p in batch],capture_output=True,text=True,env=env,timeout=10)
  assert result.returncode==0,('ACL listing failed',result.stderr)
  for line in result.stdout.splitlines():
   if re.match(r'^\s+\d+: ',line):
    assert current is not None
    byabs[current]['acl'].append(line.strip())
   else:
    pos=line.find(' '+str(root));assert pos>=0,('Ambiguous ACL header',line)
    name=line[pos+1:]
    if name not in expected:
     candidates=[p for p in expected if byabs[p]['kind']=='symlink' and name==p+' -> '+byabs[p]['symlink']]
     assert len(candidates)==1,('Unknown ACL path',name)
     name=candidates[0]
    assert name not in seen;seen.add(name);current=name
  assert seen==expected,('Incomplete ACL entry set',expected-seen)
 root_attrs=xattrs(root)
 assert {k:hashlib.sha256(v).hexdigest() for k,v in root_attrs.items()}==entries['.']['xattrs']
 return {'root':str(root),'entries':entries,'xattrNamesSplitAtNUL':True,'rootXattrs':[{'name':k,'valueBase64':base64.b64encode(v).decode(),'sha256':hashlib.sha256(v).hexdigest()} for k,v in sorted(root_attrs.items())],'collectorProvenance':'Reconstructed read-only original full metadata contract; not historical byte equality'}
if __name__=='__main__':
 assert len(sys.argv)==3 and sys.platform=='darwin'
 out=pathlib.Path(sys.argv[2]);assert not out.exists()
 value=collect(pathlib.Path(sys.argv[1]))
 with out.open('x') as f:json.dump(value,f,indent=2);f.write('\n')
 print(json.dumps({'path':str(out),'sha256':sha(out),'entries':len(value['entries']),'regularFiles':sum(v['kind']=='file' for v in value['entries'].values()),'regularBytes':sum(v.get('bytes',0) for v in value['entries'].values())}))
