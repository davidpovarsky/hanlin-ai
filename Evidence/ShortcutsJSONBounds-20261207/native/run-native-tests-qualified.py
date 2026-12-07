import pathlib,subprocess,json,hashlib,zlib,base64,time,datetime,shutil,sys
p=pathlib.Path("/Users/m1/builds/hanlin-jsonbounds-eb540-3be487f3")
source=p/"source";e=p/"evidence/attempt02";e.mkdir();native=p/"native";native.mkdir(exist_ok=True)
obj=json.loads(zlib.decompress((p/"source-bundle.json.zlib").read_bytes()))
correction=json.loads((p/"evidence/harness-correction.json").read_text())
assert obj["files"]["Package.swift"]["sha256"]==correction["beforeSHA256"]
obj["files"]["Package.swift"]["sha256"]=correction["afterSHA256"]
for n,x in obj["files"].items():
 assert hashlib.sha256((source/n).read_bytes()).hexdigest()==x["sha256"],n
freeBefore=shutil.disk_usage(p).free
assert freeBefore>3*1024**3, "Measured phase1GiB plus2GiB OS margin cannot fit"
cmd=["/usr/bin/nice","-n","10","xcrun","swift","test","--package-path",str(source),"--scratch-path",str(native/"spm"),"--cache-path",str(native/"package-cache"),"--jobs","1","-Xswiftc","-module-cache-path","-Xswiftc",str(native/"module-cache"),"--filter","HanlinPlatformContractsTests","--xunit-output",str(e/"test-results.xml")]
start=time.time();status="UNKNOWN";exitcode=None
with (e/"native-tests.log").open("wb") as log:
 try:
  r=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,timeout=360)
  exitcode=r.returncode;status="PASS" if exitcode==0 else "FAIL"
 except subprocess.TimeoutExpired:
  status="TIMEOUT";exitcode=124
log=(e/"native-tests.log").read_bytes()
hashes={n:hashlib.sha256((source/n).read_bytes()).hexdigest() for n in obj["files"]}
unchanged=all(hashes[n]==x["sha256"] for n,x in obj["files"].items())
nativeBytes=sum(q.stat().st_size for q in native.rglob("*") if q.is_file())
products={}
for q in native.rglob("*"):
 if q.is_file() and (q.suffix in [".swiftmodule",".xctest",".dylib"] or (".xctest/" in str(q) and q.name not in ["Info.plist"])):
  b=q.read_bytes();products[str(q.relative_to(p))]={"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()}
receipt={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"phase":"Original native HanlinPlatformContracts tests","command":cmd,"status":status,"exit":exitcode,"seconds":time.time()-start,"nativeBytes":nativeBytes,"freeBefore":freeBefore,"freeAfter":shutil.disk_usage(p).free,"sourceInputsUnchanged":unchanged,"sourceFileCount":len(hashes),"sourceManifestSHA256":hashlib.sha256(json.dumps(hashes,sort_keys=True).encode()).hexdigest(),"logSHA256":hashlib.sha256(log).hexdigest(),"simulator":False,"fullIntentRuntime":"NOT_RUN","budgetStatus":"WITHIN" if nativeBytes<=1073741824 else "OVER_ESTIMATE"}
(e/"native-tests.json").write_text(json.dumps(receipt,indent=2)+"\n")
(e/"native-products.json").write_text(json.dumps(products,indent=2)+"\n")
print(json.dumps(receipt),flush=True)
print(log.decode(errors="replace")[-22000:],flush=True)
if not unchanged:sys.exit(125)
sys.exit(exitcode)
