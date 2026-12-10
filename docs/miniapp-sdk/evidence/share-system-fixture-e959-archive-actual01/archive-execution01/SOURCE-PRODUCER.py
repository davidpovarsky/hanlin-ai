"""Proposed Root-only use of the original archive_packet for two fixed Share archives.
No Mac, upload, extraction to a worktree, SDK generator or native action occurs.
RESOURCE_NOTICE is an inert literal until Root separately admits actual packing.
"""
from pathlib import Path
import ast,io,gzip,tarfile,json,hashlib,stat,os,datetime,resource,sys,zlib
H=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3')
E=H/'share-system-fixture-e959-apple-generation-source01'
R=Path('/dev/shm/shortcuts-share-e959-1f1-3be487f3-source-archives01')
RESOURCE_NOTICE='msg-2152a9ac67a94fae819dbe9e7c2dc5b6'
RETAINED_LIMIT=24*1024**2
MEMORY_FORECAST=512*1024**2
IDENTITIES_LIMIT=2*1024**2
RECEIPT_LIMIT=65536
EXPECTED={
 'host':{'name':'SHARE-HOST-SOURCES.tar.gz','members':53,'payloadBytes':346357,'rawTarBytes':389120,'bytes':85267,'sha256':'f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff'},
 'profile':{'name':'HANLIN-SELECTED-PROFILE.tar.gz','members':1204,'payloadBytes':37727278,'rawTarBytes':38645760,'bytes':17536936,'sha256':'9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5'}
}
def archive_packet(blobs):
    raw_tar = io.BytesIO()
    with tarfile.open(fileobj=raw_tar, mode='w', format=tarfile.USTAR_FORMAT) as archive:
        for name, b in blobs.items():
            member = tarfile.TarInfo(name)
            member.size = len(b)
            member.mode = 0o644
            member.uid = member.gid = member.mtime = 0
            member.uname = member.gname = ''
            archive.addfile(member, io.BytesIO(b))
    packet = gzip.compress(raw_tar.getvalue(), mtime=0)
    return packet
def read(p):
 s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_nlink==1
 b=p.read_bytes();a=p.lstat()
 assert(s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(a.st_dev,a.st_ino,a.st_mode,a.st_uid,a.st_nlink,a.st_size,a.st_mtime_ns)
 return b
def exclusive(name,b):
 p=R/name;fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
 p.chmod(0o600);x=p.lstat();assert stat.S_ISREG(x.st_mode) and x.st_uid==0 and x.st_nlink==1 and x.st_dev==rs.st_dev
 assert read(p)==b
 return {'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'mode':stat.S_IMODE(x.st_mode),'uid':x.st_uid,'nlink':x.st_nlink,'device':x.st_dev,'inode':x.st_ino,'mtimeNS':x.st_mtime_ns}
assert isinstance(RESOURCE_NOTICE,str) and RESOURCE_NOTICE.startswith('msg-')
assert os.geteuid()==0
assert sys.version.split()[0]=='3.12.3' and zlib.ZLIB_RUNTIME_VERSION=='1.3'
resource.setrlimit(resource.RLIMIT_AS,(MEMORY_FORECAST,MEMORY_FORECAST))
rs=Path('/dev/shm').lstat();sv=os.statvfs('/dev/shm')
assert stat.S_ISDIR(rs.st_mode) and rs.st_uid==0 and rs.st_dev==26 and rs.st_dev!=os.stat('/mnt/development').st_dev
assert 0<sv.f_frsize<=4096
mem={line.split(':',1)[0]:int(line.split()[1])*1024 for line in Path('/proc/meminfo').read_text().splitlines() if line.split(':',1)[0]=='MemAvailable'}
assert mem['MemAvailable']>=1024**3 and sv.f_bavail*sv.f_frsize>=RETAINED_LIMIT
assert not os.path.lexists(R)
origin=read(H/'sdk-b4c-native-bindings-source01/producer03/DATA-PRODUCER.py')
assert hashlib.sha256(origin).hexdigest()=='97bc39c80da07d0766d448d11dc5ea3b3a184be5bbc0eb5e1f0415e70176b326'
text=origin.decode();node=next(n for n in ast.parse(text).body if isinstance(n,ast.FunctionDef) and n.name=='archive_packet')
assert hashlib.sha256(ast.get_source_segment(text,node).encode()).hexdigest()=='89a06b61f3a8cff8b7af99b25b8e96dad24825ee6e5355cd3d7de873cc64396e'
mapraw=read(E/'ARCHIVE-MEMBER-MAP02.json');inventoryraw=read(E/'SOURCE-TRANSFER-INVENTORY.json');sizeraw=read(E/'ARCHIVE-SIZE-COMPUTATION02.json')
assert len(mapraw)==1051398 and hashlib.sha256(mapraw).hexdigest()=='abbe75e75ac41747b1092d6e1123f9508de6c8439847b4e59ab7c007e92da47c'
assert len(inventoryraw)==1194200 and hashlib.sha256(inventoryraw).hexdigest()=='340bd7f900c4c0d51e771b3d421c13463c02f46caed0cf299ed3ab2701052a54'
assert len(sizeraw)==2520 and hashlib.sha256(sizeraw).hexdigest()=='8f7567d2577a5bf6650e17f18c0620949c0f2643c4726363369dadf2a69c7f46'
mapping=json.loads(mapraw);inventory=json.loads(inventoryraw);sizing=json.loads(sizeraw)
assert len(inventory['rows'])==1257 and sum(r['bytes'] for r in inventory['rows'])==38073635
groups={'host':[],'profile':[]}
for row in inventory['rows']:
 member={k:row[k] for k in ('sourcePath','destinationRelativePath','bytes','sha256','destinationMode')}
 member['archiveMember']=row['destinationRelativePath']
 role='profile' if row['role'] in ('installed-selected-target-source','accepted-installed-profile-or-receipt') else 'host'
 groups[role].append(member)
assert groups['host']==mapping['host']['members'] and groups['profile']==mapping['profile']['members']
assert len({r['archiveMember'] for role in groups for r in groups[role]})==1257
assert len({r['archiveMember'].casefold() for role in groups for r in groups[role]})==1257
identities=[];packets={};archive_rows=[]
for role in ('host','profile'):
 rows=groups[role];expected=EXPECTED[role]
 assert len(rows)==expected['members'] and sum(r['bytes'] for r in rows)==expected['payloadBytes']
 assert mapping[role]['archiveName']==expected['name'] and mapping[role]['mountRelativePath']==''
 blobs={}
 for row in rows:
  assert row['archiveMember']==row['destinationRelativePath'] and row['destinationMode']==0o644
  name=row['archiveMember'];assert name and not name.startswith('/') and all(p not in ('','.','..') for p in name.split('/'))
  p=Path(row['sourcePath']);s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_nlink==1 and s.st_size==row['bytes']
  body=read(p);assert len(body)==row['bytes'] and hashlib.sha256(body).hexdigest()==row['sha256']
  a=p.lstat();assert(s.st_dev,s.st_ino,s.st_mode,s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(a.st_dev,a.st_ino,a.st_mode,a.st_uid,a.st_nlink,a.st_size,a.st_mtime_ns)
  assert name not in blobs;blobs[name]=body
  identities.append({'role':role,'archiveMember':name,'path':str(p),'bytes':len(body),'sha256':row['sha256'],'mode':stat.S_IMODE(a.st_mode),'uid':a.st_uid,'nlink':a.st_nlink,'device':a.st_dev,'inode':a.st_ino,'mtimeNS':a.st_mtime_ns})
 packet=archive_packet(blobs)
 assert len(packet)==expected['bytes'] and hashlib.sha256(packet).hexdigest()==expected['sha256']
 with tarfile.open(fileobj=io.BytesIO(packet),mode='r:gz') as archive:
  members=archive.getmembers();assert [m.name for m in members]==list(blobs)
  for member in members:
   assert member.isfile() and member.mode==0o644 and member.uid==member.gid==member.mtime==0 and member.uname==member.gname=='' and not member.pax_headers
   assert archive.extractfile(member).read()==blobs[member.name]
 packets[role]=packet
 archive_rows.append({'role':role,**expected,'gitBlob':hashlib.sha1(b'blob '+str(len(packet)).encode()+b'\0'+packet).hexdigest()})
 del blobs,body,packet
for row in identities:
 s=Path(row['path']).lstat()
 assert (s.st_dev,s.st_ino,stat.S_IMODE(s.st_mode),s.st_uid,s.st_nlink,s.st_size,s.st_mtime_ns)==(row['device'],row['inode'],row['mode'],row['uid'],row['nlink'],row['bytes'],row['mtimeNS'])
proof={'status':'EXACT_SELECTED_ARCHIVE_INPUTS_READ_STABLY','memberMapSHA256':hashlib.sha256(mapraw).hexdigest(),'sourceInventorySHA256':hashlib.sha256(inventoryraw).hexdigest(),'orderedCount':len(identities),'files':identities}
proofraw=(json.dumps(proof,indent=2,sort_keys=True)+'\n').encode();assert len(proofraw)<=IDENTITIES_LIMIT
projected=sum(((len(b)+4095)//4096)*4096 for b in packets.values())+IDENTITIES_LIMIT+RECEIPT_LIMIT+8192
assert projected==19795968 and projected<=RETAINED_LIMIT
assert not os.path.lexists(R)
R.mkdir(mode=0o700);s=R.lstat();assert s.st_uid==0 and stat.S_IMODE(s.st_mode)==0o700 and s.st_dev==rs.st_dev
outputs={}
for role in ('host','profile'):outputs[role]=exclusive(EXPECTED[role]['name'],packets[role])
inputs_identity=exclusive('INPUT-IDENTITIES.json',proofraw)
receipt={'status':'ORIGINAL_SELECTED_ARCHIVES_ASSEMBLED_AND_READ_BACK','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'rootResourceNotice':RESOURCE_NOTICE,'originalProducerSHA256':hashlib.sha256(origin).hexdigest(),'originalFunction':'archive_packet','archiveFunctionSHA256':'89a06b61f3a8cff8b7af99b25b8e96dad24825ee6e5355cd3d7de873cc64396e','archiveSizeComputationSHA256':hashlib.sha256(sizeraw).hexdigest(),'archives':archive_rows,'outputs':outputs,'inputIdentities':inputs_identity,'memberCount':1257,'payloadBytes':38073635,'compressedBytes':17622203,'sourceInputsMutated':False,'controlPacketMutated':False,'GCPProjectWrites':0,'MacCalls':0,'uploadCalls':0,'generatorCalls':0,'retainedLimitBytes':RETAINED_LIMIT,'projectedAllocatedCeiling':projected,'memoryForecastBytes':MEMORY_FORECAST,'addressSpaceLimitBytes':MEMORY_FORECAST,'peakProcessRSSKiB':resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,'MemAvailableBefore':mem['MemAvailable'],'tmpfsDevice':rs.st_dev,'tmpfsFreeBefore':sv.f_bavail*sv.f_frsize,'noNativeAcceptance':True}
raw=(json.dumps(receipt,indent=2,sort_keys=True)+'\n').encode();assert len(raw)<=RECEIPT_LIMIT
receipt_identity=exclusive('ARCHIVE-ASSEMBLY.json',raw)
allocated=R.stat().st_blocks*512+sum(p.stat().st_blocks*512 for p in R.iterdir())
assert allocated<=RETAINED_LIMIT
print(json.dumps({'receipt':receipt_identity,'archives':outputs,'inputIdentities':inputs_identity,'allocatedBytes':allocated,'sourceOnlyScopeNotReused':True,'MacCalls':0,'uploadCalls':0},sort_keys=True))
