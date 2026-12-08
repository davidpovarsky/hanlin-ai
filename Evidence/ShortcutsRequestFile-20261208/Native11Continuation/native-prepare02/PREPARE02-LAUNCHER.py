import os,sys,pathlib,hashlib,json,datetime
r=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01")
expected={"source-update-prepare02-originals/RESULT.json":"cf4adb2b9b78e43577b909515909ffd6d42f781f17556f4dd88a729a463d580b","controller/RUN_CONFIG.json":"6ed78e62270224b34f86d139dbfac8090bc6c58b72db5c6b0377966b6d7566c8","controller/run_phase.py":"7d7345065bd42d02bb75180a6124ce64dfc3710e4cc6ec4fb6cdfe940fdbc8b8","controller/prepare_native.py":"27d3f03669be9c0d22745b59ffafacdd9e4c95070937e5cafa9556f4c2433be3","fixture/FIXTURE_COMPLETE_MANIFEST.json":"9e32d76c1f9b21d1871eb908da3bbe902de671adb6328dc2e00f1dfc73cdd6b8","fixture/SOURCE_MANIFEST.json":"943548709c0bb1d02232b786d2c49541ccfd3efb887be61b54e79bf4a55c2727","execution-prepare01/RESULT.json":"9c4c3d80590b500f2c453c6350145014c86ad9c660fd45753981a2abb3b0286c","SUCCESSOR-MANIFEST.json":"19c14a755ee5f2ef429025fc4cd67fface10355f1d5b84d23a992e65377cfe4c"}
assert os.getuid()==501 and r.resolve()==r and not r.is_symlink()
for name,digest in expected.items():
 p=r/name;assert not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==digest,name
receipt=json.loads((r/"source-update-prepare02-originals/RESULT.json").read_text())
assert receipt["status"]=="CLOSED_SOURCE_DELTA_MATERIALIZED_ONLY" and receipt["allUnrelatedExistingFilesBytesModesUnchanged"] and receipt["all32PartialCopiesBytesModesUnchanged"] and receipt["all7ReplacedOriginalsBackedUpVerified"]
assert json.loads((r/"controller/RUN_CONFIG.json").read_text())["nativeBuildAuthorized"] is False
assert not (r/"execution-prepare02").exists() and not (r/"PREPARED_INPUTS.json").exists()
print(json.dumps({"event":"DISPATCH_REVIEWED_PREPARE02_ONLY","utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"pid":os.getpid(),"sourceCommit":"af437518b474f38bacec7325d0fc888d1b79483c","peerReserveBytes":34359738368,"nativeBuildAuthorized":False,"phaseBudgetSeconds":90}),flush=True)
os.execv(sys.executable,[sys.executable,str(r/"controller/run_phase.py"),"--phase","prepare","--attempt","02","--peer-reserve-bytes","34359738368"])
