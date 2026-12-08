from pathlib import Path
import subprocess,json,hashlib,datetime,os
os.umask(0o077)
out=Path('/mnt/development/projects/evidence/hanlin-linux-freshness-r4-final-ff770f81')
assert not out.exists();out.mkdir(mode=0o700)
(out/'.storage-pin').write_text('conv-ff770f81be75451e8b0afb40f1d7e7da /root/mac2_inventory final read-only coordination checkpoint; retain\n')
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def identity(b):return {'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
for n in ('heartbeat-source.json','heartbeat-capture.json','inbox.stdout','inbox.stderr','inbox.command.json','capture_coordination_r2.py'):assert not (out/n).exists(),n
(out/'capture_coordination_r2.py').write_bytes(Path(__file__).read_bytes())
p=Path('/var/lib/project-heartbeat/latest.json');assert p.stat().st_size<=4*1024*1024
started=now();b=p.read_bytes();finished=now();(out/'heartbeat-source.json').write_bytes(b);h=json.loads(b)
meta={'schema':1,'sourcePath':str(p),**identity(b),'startedUTC':started,'finishedUTC':finished,'sourceSchema':h.get('schema'),'sourceCollectedAt':h.get('collected_at'),'topKeys':list(h),'sudoSupportedReadRoute':True,'priorUnprivilegedFailurePreservedInHistoricalCheckpoint':True}
(out/'heartbeat-capture.json').write_text(json.dumps(meta,indent=2,sort_keys=True)+'\n')
argv=['/usr/bin/python3','/opt/project-heartbeat/agent_inbox.py','list','--agent','/root/mac2_inventory','--conversation','conv-ff770f81be75451e8b0afb40f1d7e7da','--limit','50']
started=now()
try:r=subprocess.run(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=8);code=r.returncode;stdout=r.stdout;stderr=r.stderr;failure=None
except subprocess.TimeoutExpired as e:code=None;stdout=e.stdout or b'';stderr=e.stderr or b'';failure='TimeoutExpired'
(out/'inbox.stdout').write_bytes(stdout);(out/'inbox.stderr').write_bytes(stderr)
im={'argv':argv,'exitCode':code,'failure':failure,'startedUTC':started,'finishedUTC':now(),'stdout':identity(stdout),'stderr':identity(stderr),'cliSHA256':hashlib.sha256(Path('/opt/project-heartbeat/agent_inbox.py').read_bytes()).hexdigest(),'scope':'Read-only list; no send, acknowledgement, claim or clear.'}
(out/'inbox.command.json').write_text(json.dumps(im,indent=2,sort_keys=True)+'\n')
projects=h.get('projects');convs=h.get('conversations')
shape={'projectsType':type(projects).__name__,'projectsSampleKeys':list(projects[0] if isinstance(projects,list) and projects else next(iter(projects.values())) if isinstance(projects,dict) and projects else {}),'conversationsType':type(convs).__name__,'conversationSampleKeys':list(convs[0] if isinstance(convs,list) and convs else next(iter(convs.values())) if isinstance(convs,dict) and convs else {})}
print(json.dumps({'capture':meta,'inbox':im,'shape':shape},sort_keys=True))
