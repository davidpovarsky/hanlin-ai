import pathlib,os,stat,json,hashlib,subprocess,datetime,sys
x=json.loads(sys.argv[1]);base=pathlib.Path(x['evidence']);assert not base.exists();base.mkdir()
record={'schema':1,'scope':'FINITE_EXPAT_R1_ORIGINAL_STORE_ENVIRONMENT_AND_OUTPUT_QUALIFICATION','recordedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'exporterSubmitted':False,'calls':[]}
exitcode=0
try:
 expected=x['environment'];observed={k:os.environ.get(k) for k in expected};record['effectiveSelectedEnvironment']=observed
 record['expectedSelectedEnvironment']=expected
 extra=sorted(k for k in os.environ if k.startswith('GIT_') and k not in expected);record['unexpectedGitEnvironmentKeys']=extra
 assert observed==expected and not extra,'effective original offline environment mismatch'
 repo=pathlib.Path('/mnt/development/projects/hanlin-linux-source-authority-ff770f81.git')
 out=pathlib.Path('/mnt/development/projects/hanlin-linux-expat-ci-git-source-ff770f81-r1')
 s=repo.lstat();assert stat.S_ISDIR(s.st_mode) and not stat.S_ISLNK(s.st_mode)
 assert str(repo.resolve(strict=True))==str(repo)
 record['sourceStore']={'path':str(repo),'dev':str(s.st_dev),'ino':str(s.st_ino),'mode':str(s.st_mode)}
 record['exclusiveOutputAbsent']=not os.path.lexists(out);assert record['exclusiveOutputAbsent']
 for rel in ('objects','config'):
  p=repo/rel;t=p.lstat();assert not stat.S_ISLNK(t.st_mode)
  assert stat.S_ISDIR(t.st_mode) if rel=='objects' else stat.S_ISREG(t.st_mode)
 record['alternateFilesAbsent']={}
 for rel in ('objects/info/alternates','objects/info/http-alternates','info/grafts'):
  absent=not os.path.lexists(repo/rel);record['alternateFilesAbsent'][rel]=absent;assert absent,'unexpected original store alternate/graft configuration'
 def git(args,cap=16384):
  p=subprocess.run(['/usr/bin/git','--git-dir='+str(repo),*args],capture_output=True,timeout=10)
  record['calls'].append({'argv':args,'returncode':p.returncode,'stdout':p.stdout.decode('utf-8'),'stderr':p.stderr.decode('utf-8'),'stdoutBytes':len(p.stdout),'stderrBytes':len(p.stderr)})
  assert p.returncode==0 and not p.stderr and len(p.stdout)<=cap
  return p.stdout
 keys=git(['config','--local','--no-includes','--name-only','--list']).decode().splitlines()
 record['localConfigKeys']=keys
 allowed={'core.repositoryformatversion','core.filemode','core.bare','remote.origin.url','remote.origin.fetch'}
 unexpected=sorted(set(k.lower() for k in keys)-allowed);record['unexpectedLocalConfigKeys']=unexpected;assert not unexpected,'unexpected local Git config key'
 record['isBareRepository']=git(['rev-parse','--is-bare-repository']).decode().strip();assert record['isBareRepository']=='true'
 record['objectFormat']=git(['rev-parse','--show-object-format']).decode().strip();assert record['objectFormat']=='sha1'
 for oid,kind,size in [('24aa7058009ff57c1d0363cb8846a91b1dff87ae','commit','294'),('4dbcbe5d5768fdf8b0b5c0458aa2e01fc280e2d5','commit','294'),('965e7628836e00c6701be858451e58509774c03d','blob','613061')]:
  assert git(['cat-file','-t',oid],64).decode().strip()==kind
  assert git(['cat-file','-s',oid],64).decode().strip()==size
 record['state']='QUALIFIED_FOR_ROOT_SELECTED_FINITE_ENTRY_ONLY'
except BaseException as e:
 record['state']='STOP_QUALIFICATION_EXPORTER_NOT_SUBMITTED';record['exceptionType']=type(e).__name__;record['exception']=str(e);exitcode=1
record['completedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
raw=(json.dumps(record,indent=2,sort_keys=True)+'\n').encode();p=base/'qualification.original.json'
with p.open('xb') as f:f.write(raw)
print(json.dumps({'identity':{'path':str(p),'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest()},'data':record}))
sys.exit(exitcode)
