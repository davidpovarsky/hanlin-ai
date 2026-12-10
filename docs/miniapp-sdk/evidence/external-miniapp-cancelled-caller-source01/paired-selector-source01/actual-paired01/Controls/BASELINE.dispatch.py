import os,sys,pathlib,hashlib,json,shutil,datetime
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert len(sys.argv)==1 and E.resolve()==E
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME') and os.environ.get('PYTHONDONTWRITEBYTECODE')=='1'
assert sha(E/'RUN.py')=='d61336fd4676293c3f725b2540f233ceceb6e52a53bcee838f84a492a5eb509c'
assert sha(E/'stage01/RESULT.json')=='9753425dc69aa765b08cc8d384f2ba5f160b2357b37f8e8ad0b2e427b956d026'
assert sha(E/'stage01/PAIRED-CLOSURE.json')=='b47500a66ea705c15faa650d678dc4b355a5f969c67074dba30af9aacd36fbfd'
assert sha(E/'stage01/PROVIDER-TERMINAL.json')=='7d964c9ff7891eb20d59d5a10028f2b086e5d7d3cc62f677263bdf73069ad45c'
assert sha(E/'AUTHORITY-baseline.json')=='5f61b5c9c457e08fae2a885593ed7aa911bd381eb297a8a771e95d4b90451b05'
assert not(E/'actual-baseline01').exists() and not(E/'actual-candidate01').exists() and not(E/'AUTHORITY-candidate.json').exists()
mem=int(next(l.split()[1] for l in pathlib.Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:')))*1024
free=shutil.disk_usage(E).free
assert free>=7660476826 and mem>=6710886400,(free,mem)
assert free>=5368709120 and mem>=1073741824
os.execv('/usr/bin/python3',['/usr/bin/python3','-B',str(E/'RUN.py'),'baseline'])
