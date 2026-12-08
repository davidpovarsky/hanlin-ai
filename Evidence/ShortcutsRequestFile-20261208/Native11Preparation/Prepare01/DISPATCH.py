
import os,sys,pathlib,hashlib,json,datetime
r=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
expected={"MATERIALIZATION.json":"9c1bc7ccfb980fd61d98c355e1df4ba92ddec403bf8384f08d2f7fb48bbcd1b7","controller/RUN_CONFIG.json":"75b812d0e465d9f0d69d7012c38d2871a41880dffcbdfa176ba485963993fcab","controller/run_phase.py":"7c6b71f65c97ca0a3550b5573e7729ee2a30b144a060c1c93c9a9db38a77f481","controller/prepare_native.py":"a309e5a52785f82e0f866e5457030058830f39679e4c2638f176eccecba34b79","fixture/FIXTURE_COMPLETE_MANIFEST.json":"737a8de6ee29ff4e12b85af258029dfa629e22889730e13145be5b6a9645b966","fixture/SOURCE_MANIFEST.json":"943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727"}
assert os.getuid()==501 and r.resolve()==r and not r.is_symlink()
for name,digest in expected.items():assert hashlib.sha256((r/name).read_bytes()).hexdigest()==digest,name
assert json.loads((r/"controller/RUN_CONFIG.json").read_text())["nativeBuildAuthorized"] is False
assert not (r/"execution-prepare01").exists() and not (r/"PREPARED_INPUTS.json").exists()
print(json.dumps({"event":"DISPATCH_ORIGINAL_PREPARE_ONLY","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"pid":os.getpid(),"sourceCommit":"af437518b474f38bacec7325d0fc888d1b79483c","peerReserveBytes":34359738368,"nativeBuildAuthorized":False,"phaseBudgetSeconds":90}),flush=True)
os.execv(sys.executable,[sys.executable,str(r/"controller/run_phase.py"),"--phase","prepare","--peer-reserve-bytes","34359738368"])
