import os,json,pathlib,hashlib,sys,shutil
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/scriptwidget-file-readjson-types-source01')
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert shutil.disk_usage(E).free>=5*1024**3
assert int(next(x.split()[1] for x in pathlib.Path('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')))*1024>=1024**3
assert not (E/'actual-candidate01').exists()
c=json.loads((E/'actual-generator01/PAIRED-CLOSURE.json').read_bytes());assert c['commandExit']==0 and all(all(v=='ESRCH' for v in o['closure'].values()) for o in c['observations'])
assert sha(E/'GENERATED-OUTPUT-CHECKS.json')=='ca70179f9b32d847c8dc5bcaa4aed61145d3379a9820a70a8860b63b8a4b00c0'
a=json.loads((E/'AUTHORITY-baseline.json').read_bytes());a.update({'phase':'candidate','freezeSHA256':sha(E/'GENERATED-SOURCE-FREEZE.json'),'priorResultSHA256':sha(E/'actual-generator01/RESULT.json'),'priorClosureSHA256':sha(E/'actual-generator01/PAIRED-CLOSURE.json'),'generatedOutputChecksSHA256':sha(E/'GENERATED-OUTPUT-CHECKS.json'),'baselineFailurePreserved':True})
with (E/'AUTHORITY-candidate.json').open('xb') as f:f.write((json.dumps(a,ensure_ascii=False,indent=2)+'\n').encode())
p=E/'DriverSource/RUN.py';assert sha(p)=='b46b9b8757ef4b919bb0963605a48de0ef335e39649ff299da4085cb7363a765'
os.execv(sys.executable,[sys.executable,str(p),'candidate'])
