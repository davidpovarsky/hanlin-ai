
from pathlib import Path
import json,hashlib,subprocess,os
base=Path("/Users/m1/builds/hanlin-linux-sim-r3-r5-diagnosis-preparation-ff770f81")
old=base/"closed";new=base/"closed-with-telemetry-addendum"
assert not new.exists()
def sha(d):return hashlib.sha256(d).hexdigest()
def js(x):return (json.dumps(x,indent=2,sort_keys=True)+"\n").encode()
manifest=json.loads((old/"manifest.json").read_bytes())
files={}
for item in manifest["files"]:
 d=(old/item["path"]).read_bytes();assert len(d)==item["bytes"] and sha(d)==item["sha256"]
 files[item["path"]]=d
assert sha(files["analysis.json"])=="2029a00e2f8966f763225152da28fc3562cd21d8b9e390b8119e90f990f10dee"
inputs=json.loads(files["retained-inputs.json"])["inputs"]
path="docs/runtime/linux/simulator-0804-attempt-r4-20261208/inner/receipts/simulator-readiness-resources.jsonl"
entry=[x for x in inputs if x["path"]==path]
assert len(entry)==1
entry=entry[0]
env={"HOME":os.environ["HOME"],"PATH":"/usr/bin:/bin:/usr/sbin:/sbin","GIT_CONFIG_GLOBAL":"/dev/null","GIT_CONFIG_NOSYSTEM":"1"}
r=subprocess.run(["/usr/bin/git","-C","/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81","show",entry["revision"]+":"+path],capture_output=True,timeout=10,env=env,check=True)
assert len(r.stdout)==entry["bytes"] and sha(r.stdout)==entry["sha256"]
rows=[json.loads(x) for x in r.stdout.decode().splitlines()]
telemetry=[x for x in rows if "telemetry_error" in x]
assert len(rows)==6 and len(telemetry)==1
analysis=json.loads(files["analysis.json"])
row=[x for x in analysis["attempts"] if x["attempt"]==4][0]
assert row["resource"]["readiness"]["error_rows"]==[]
assert row["resource"]["readiness"]["raw_rows"]==6 and row["resource"]["readiness"]["successful_rows"]==5
row["resource"]["readiness"]["error_rows"]=telemetry
correction={"schema":1,"scope":"Narrow saved-text projection correction only, not a repeated native run or capture","initialPrivateProjection":str(old),"initialAnalysisSHA256":"2029a00e2f8966f763225152da28fc3562cd21d8b9e390b8119e90f990f10dee","initialManifestSHA256":"165a231788ee2f066c0e2b9a51e20863a9ad0250fccebdb5d319e93d4803e1b5","initialProjectorSHA256":"3799cc2f535a0e61012c5a0bf2384c757f1a5c3a593748c8749f4137f84a0444","issue":"Initial generic error_rows projection checked literal key error and omitted the differently named R4 telemetry_error field. Counts already retained6 raw/5 successful and the separate callback error.","correctedField":"R4.resource.readiness.error_rows","exactInput":entry,"retainedTelemetryRows":telemetry,"interpretation":"This earlier three-second ps telemetry observation recovered; the separate later du callback failure remains the recorded stop. No causal relation between them is established.","otherCalculatedFieldsChanged":False,"actualWorkloadOrCaptureRepeated":False}
analysis["projectionCorrection"]=correction
files["analysis.json"]=js(analysis)
files["projection-correction.json"]=js(correction)
files["apply_saved_telemetry_addendum.py"]=Path(__file__).read_bytes()
files["README.md"]+=b"\n## Narrow saved-text projection correction\n\nThe first projection counted all six R4 resource rows and five successful samples, but its generic error list inspected only the literal error key. The canonical analysis additionally retains the original telemetry_error row: the earlier three-second ps observation timeout recovered before the separate later du callback failure. The original private projection and its hashes remain unchanged. This one-field correction reads only that frozen resource record; it repeats no workload or capture, changes no acceptance and establishes no causal link between the two observed errors.\n"
new.mkdir()
for name,d in files.items():
 with (new/name).open("xb") as f:f.write(d)
m={"schema":1,"scope":"Saved-record diagnosis plus narrow telemetry-field addendum; excludes this manifest","files":[{"path":n,"bytes":len(d),"sha256":sha(d)} for n,d in sorted(files.items())]}
with (new/"manifest.json").open("xb") as f:f.write(js(m))
print(json.dumps({"output":str(new),"files":len(files)+1,"bytes":sum(map(len,files.values()))+len(js(m)),"analysisSHA256":sha(files["analysis.json"]),"manifestSHA256":sha(js(m)),"correctionSHA256":sha(files["projection-correction.json"]),"noRuntimeOrCaptureReplay":True}))
