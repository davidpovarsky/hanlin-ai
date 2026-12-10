import os,sys,pathlib,hashlib,json,shutil,datetime
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-caller-paired-selector-tests-actual01")
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert len(sys.argv)==1 and E.resolve()==E
assert not os.environ.get('PYTHONPATH') and not os.environ.get('PYTHONHOME') and os.environ.get('PYTHONDONTWRITEBYTECODE')=='1'
assert datetime.datetime.now(datetime.timezone.utc)<datetime.datetime.fromisoformat('2026-12-10T18:55:00+00:00')
assert sha(E/'RUN.py')=='d61336fd4676293c3f725b2540f233ceceb6e52a53bcee838f84a492a5eb509c'
assert sha(E/'stage01/PAIRED-CLOSURE.json')=='b47500a66ea705c15faa650d678dc4b355a5f969c67074dba30af9aacd36fbfd'
assert sha(E/'actual-baseline01/RESULT.json')=='3b643314091ac2f6e41b736986829216b3e28d471d94c83847a8150dba91e7f4'
assert sha(E/'actual-baseline01/PAIRED-CLOSURE.json')=='a34d8006ee355d045478b0fab0e99c023b245d95d0e2ce209223a45b3465b51f'
assert sha(E/'ROOT-BASELINE-CLASSIFICATION.json')=='cafb370c610c833b1d3aa9cad53a0c72861977ca96aba8db7fee0db077a1882d'
assert sha(E/'ROOT-CANDIDATE-AUTHORITY.original.json')=='e7e22971e9843b94461d48cfd0b5011b2039bb95cf984be6c839e4fde461fac8'
assert sha(E/'AUTHORITY-candidate.json')=='62b0ab9c1f8968ae69ccb45cf0b00084ec7449e5e29682146bf982094be02ecb'
assert not(E/'actual-candidate01').exists()
mem=int(next(l.split()[1] for l in pathlib.Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:')))*1024
free=shutil.disk_usage(E).free
assert free>=7660476826 and mem>=6710886400,(free,mem)
assert free>=5368709120 and mem>=1073741824
os.execv('/usr/bin/python3',['/usr/bin/python3','-B',str(E/'RUN.py'),'candidate'])
