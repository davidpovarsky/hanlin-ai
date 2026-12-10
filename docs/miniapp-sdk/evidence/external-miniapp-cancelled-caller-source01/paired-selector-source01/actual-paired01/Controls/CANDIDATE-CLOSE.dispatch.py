import os,sys,pathlib,hashlib,json,resource
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_FSIZE,(8*1024*1024,8*1024*1024))
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
def write_new(p,b):
 assert p.is_absolute() and E in p.parents
 p.parent.mkdir(parents=True,exist_ok=True)
 fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o644)
 with os.fdopen(fd,'wb') as f:f.write(b)
 assert p.read_bytes()==b
assert len(sys.argv)==2 and E.resolve()==E
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME')
assert hashlib.sha256((E/'CLOSE.py').read_bytes()).hexdigest()=='0282e07838cdf648b26bc9e291edcb68f6b7d64b885db7f7e9221d67348162f3'
assert hashlib.sha256((E/'actual-candidate01/RESULT.json').read_bytes()).hexdigest()=='e33d51a3555461f92006b5e4bf3177570f2c1fe11c964d285abde7b080882a80'
b=sys.argv[1].encode();assert hashlib.sha256(b).hexdigest()=="90d47d03cb030f9624a96e74404282df413861682d6f4c8587976e3d3b82482a"
x=json.loads(b);assert x['job']['id']=='job_009c7e72260b' and x['job']['exit_code']==0 and x['job']['status']=='succeeded'
write_new(E/'actual-candidate01/PROVIDER-TERMINAL.json',b)
os.execv('/usr/bin/python3',['/usr/bin/python3','-B',str(E/'CLOSE.py'),'candidate'])
