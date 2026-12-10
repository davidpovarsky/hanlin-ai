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
assert hashlib.sha256((E/'actual-baseline01/RESULT.json').read_bytes()).hexdigest()=='3b643314091ac2f6e41b736986829216b3e28d471d94c83847a8150dba91e7f4'
b=sys.argv[1].encode();assert hashlib.sha256(b).hexdigest()=="a94e8608cd4aeb542c96fb8275f00d6ce56d882de7a9aab40c2f496502b7a114"
x=json.loads(b);assert x['job']['id']=='job_d948b44fb875' and x['job']['exit_code']==0 and x['job']['status']=='succeeded'
write_new(E/'actual-baseline01/PROVIDER-TERMINAL.json',b)
os.execv('/usr/bin/python3',['/usr/bin/python3','-B',str(E/'CLOSE.py'),'baseline'])
