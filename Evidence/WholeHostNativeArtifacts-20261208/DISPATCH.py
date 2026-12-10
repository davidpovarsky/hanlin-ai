from pathlib import Path
import os,json,hashlib,datetime,stat
root=Path("/Users/m1/builds/hanlin-response-wholehost-47b3-3be487f3")
c=root/"controller-artifacts01"
def exact(p,want,mode=None):
 assert p.is_file() and not p.is_symlink(),str(p)
 assert hashlib.sha256(p.read_bytes()).hexdigest()==want,str(p)
 if mode is not None:assert stat.S_IMODE(p.stat().st_mode)==mode,str(p)
expected={"run_artifacts.py":"1b4d5f84be3390dc30f777d05dfd0d3c452f8c35454d271493891b2d7fe0ee3f","install_artifacts.py":"6372493fa9a7af88dfa1c67dafd32a494001184bdf316eb92dde1d5773172af8","phase_guard.py":"3d132b47e30307b5388facf884518b97e5d589be0bb60727f066c00ac289784c","resource_probe.py":"16f51e3b0ef3c1080cc720657f86d1d000dad0501c3345a62cc76dcb4ec37ddd","RUN_CONFIG.json":"3cb9bc22c07b7a8a2d7d8085088a8132388753280a2de4a6f2c1c6b0b478911f","SOURCE-UPDATE02-ACCEPTANCE.json":"8b9bb0575c84bf9c3a617436ddd7a5a4ae41ecf4b49b3eb0e5452fd18c645caf"}
for name,want in expected.items():exact(c/name,want,0o644)
exact(c/"MATERIALIZATION.json","02fc8382f0397637707a7c4975b2dbf2c7be761c9ab3e9c7b41dcb6364fc1883",0o644)
exact(c/"MATERIALIZATION-INDEPENDENT-CLOSURE.json","d8ec70d12cbe455b0eb157eb24c321dcd22d960f3fa8cb7d21d9d1a12d4a5f54",0o644)
a=c/"activation-install01"
exact(a/"RESULT.json","37011066ba011fb692be846af26dd623cfda8496f0ea31f3797c96048c71d994",0o644)
exact(a/"RUN_CONFIG.previous.json","7586be82bea0ab0bdf8e27781c174a7c0e18e00d67e107dee48b936279367b03",0o644)
cfg=json.loads((c/"RUN_CONFIG.json").read_bytes())
old=json.loads((a/"RUN_CONFIG.previous.json").read_bytes())
assert {k:[old.get(k),cfg.get(k)] for k in set(old)|set(cfg) if old.get(k)!=cfg.get(k)}=={"installAuthorized":[False,True]}
assert len(cfg["acceptedS1Proof"])==8
for row in cfg["acceptedS1Proof"]:exact(root/row["path"],row["sha256"])
u=root/"controller-update85-tip-source02"
exact(u/"RUN_CONFIG.json","2652b28c3df3623f315319f3daa0d07053d17f21ef669e666758d281e7577d62",0o644)
prior=json.loads((u/"RUN_CONFIG.json").read_bytes())
assert len(prior["retainedAttempt01Proof"])==15
for row in prior["retainedAttempt01Proof"]:
 p=root/row["path"];exact(p,row["sha256"],row.get("mode"))
 if "bytes" in row:assert p.stat().st_size==row["bytes"]
for name,key in [("RESULT.json","resultSHA256"),("SOURCE-CUSTODY.json","custodySHA256"),("INDEPENDENT-CLOSURE.json","closureSHA256")]:exact(root/"execution-source-update02"/name,cfg["acceptedSourceUpdate"][key])
assert (root/"source/.git/HEAD").read_text().strip()==cfg["sourceCommit"]=="85f65dcc13da3810dc8bd59d1b9fc8ecc9afd005"
assert not os.path.lexists(root/"execution-artifacts01")
assert not os.path.lexists(root/"native-artifact-cache")
assert not os.path.lexists(root/"source/.hanlin-sdk/native-artifacts-installed.json")
argv=["/opt/homebrew/bin/python3.12",str(c/"run_artifacts.py"),"--phase","artifacts","--peer-reserve-bytes","7549747200","--root-admission-sha256","1099f7e2c11aaafb9d3914386dbd5c771bdf765fd111034cbb3fd75b8e4f38fd","--peer-ledger-reference","root1099 minimum6073352192; freshGSD msg-8a765e893b5646edb2467408f8b9768f max4GiB + Pinkha544MiB + protected2085unknown2GiB +512MiBheadroom =7549747200; VReader8791/LorvexMac1closed; Mac2excluded; owncommit msg-53efdd4ed75c49139b21c2773b1e7ccd"]
env=dict(os.environ);env["PYTHONDONTWRITEBYTECODE"]="1"
print(json.dumps({"status":"DISPATCHING_ONE_ORIGINAL_ARTIFACT_SEQUENCE","pid":os.getpid(),"pgid":os.getpgid(0),"uid":os.getuid(),"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"argv":argv,"historicalSourceFencesVerified":23,"rootActivationSHA256":"37011066ba011fb692be846af26dd623cfda8496f0ea31f3797c96048c71d994"}),flush=True)
os.execve(argv[0],argv,env)
