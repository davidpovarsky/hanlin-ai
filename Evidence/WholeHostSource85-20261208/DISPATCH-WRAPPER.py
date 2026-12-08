from pathlib import Path
import os,json,hashlib,datetime
root=Path("/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3")
c=root/"controller-update85-tip-source02"
expected={"run_update.py":"6d931af8d0fd17fe3cb3e8c52561437519b88a7bd834af92a8140f5e716c63cc","update_source.py":"f1d9aaa6034471638f150d7ef75da09faddf9cc8e6266e78aae84032f7a67e92","phase_guard.py":"2ca6af8fcd0737d9f0b52f3443b7d1e489095c2e8389e314e1f67d5a5292505d","resource_probe.py":"16f51e3b0ef3c1080cc720657f86d1d000dad0501c3345a62cc76dcb4ec37ddd","RUN_CONFIG.json":"2652b28c3df3623f315319f3daa0d07053d17f21ef669e666758d281e7577d62","SOURCE-MANIFEST.json":"b371c0a0108111bce2717451c8c495ee750762c8416039f7a647c80230259bc9"}
for name,want in expected.items():
 p=c/name
 assert p.is_file() and not p.is_symlink(),name
 assert hashlib.sha256(p.read_bytes()).hexdigest()==want,name
assert not (root/"execution-source-update02").exists()
argv=["/opt/homebrew/bin/python3.12",str(c/"run_update.py"),"--phase","source-update","--peer-reserve-bytes","6744440832","--root-admission-sha256","d4c5fed27a7f9f27f904a5f014f056874d02f3875ef961cc0a520414616a62c0","--peer-ledger-reference","root d4c5 minimum5670699008 +1073741824 conservative unresolved-host Cherri prepare12 msg-4d5d4d; VReaderclosed7ff6 retainedfloor; GSDclosed e6ce; priorCherriStage12Mac2 4ed331; owncommit msg-50cafc989dbb4fbd9b692c2512cc7657"]
env=dict(os.environ);env["PYTHONDONTWRITEBYTECODE"]="1"
print(json.dumps({"status":"DISPATCHING_ONE_REVIEWED_SOURCE_UPDATE","pid":os.getpid(),"pgid":os.getpgid(0),"uid":os.getuid(),"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"argv":argv}),flush=True)
os.execve(argv[0],argv,env)
