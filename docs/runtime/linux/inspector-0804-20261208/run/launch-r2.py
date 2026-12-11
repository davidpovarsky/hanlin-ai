import pathlib,subprocess,json,hashlib,datetime,shutil,re,os,sys
root=pathlib.Path('/Users/m1/builds/hanlin-linux-inspector-0804-ff770f81')
controller=pathlib.Path('/Users/m1/builds/hanlin-linux-source-0804-ff770f81')
runner=controller/'Scripts/Runtime/linux-poc/inspector/run_inspector.py'
assert hashlib.sha256(runner.read_bytes()).hexdigest()=='39790a6a239e8c50421ba34ab8c62176b1264e33159974c55b44f3e78b585906'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=controller,text=True).strip()=='cc9fa3d4fd4ac0d88b0cd639fe3f0299a8daae58'
rows=[]
for argv in [['/usr/bin/memory_pressure','-Q'],['/usr/sbin/sysctl','vm.swapusage'],['/usr/bin/vm_stat'],['/bin/df','-k','/System/Volumes/Data']]:
 result=subprocess.run(argv,capture_output=True,text=True,timeout=10)
 rows.append({'argv':argv,'exitCode':result.returncode,'stdout':result.stdout,'stderr':result.stderr})
free=shutil.disk_usage(root).free
receipt={'observedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'raw':rows,'freeDiskBytes':free,'compilerActivityIsNotAdmissionGate':True,'niceLevel':19,'goParallelism':1}
p=root/'launch-preflight-r2.json';assert not p.exists();p.write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n')
assert all(x['exitCode']==0 for x in rows)
assert int(re.search(r'System-wide memory free percentage: (\d+)%',rows[0]['stdout']).group(1))>=30
assert free>=(12+1.5+1)*1024**3, 'Measured incremental phase and concurrent-growth allowance do not fit'
os.execv(sys.executable,[sys.executable,str(runner),'--spec',str(root/'spec-r2.json')])
