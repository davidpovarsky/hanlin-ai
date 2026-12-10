from pathlib import Path
import json,hashlib,subprocess,shlex,fnmatch,datetime
root=Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01/consumer-framework02")
D=root/"build02-product-review";p=D/"PRODUCT-SIGNATURE-SUPPORT-REVIEW.json"
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
 return h.hexdigest()
assert sha(p)=="221edb2346120e3d15c3760c4b9b0e8a16e63b7a032be05a5054a6e71b4304ba"
r=json.loads(p.read_text());products=Path(r["productRoot"])
app=products/"Debug-iphonesimulator/HanlinRequestFileHost.app"
copies=[]
for row in r["actualCopyAndCodeSignLogRecords"]:
 text=row["text"].strip()
 if not text.startswith("builtin-copy "):continue
 args=shlex.split(text)
 if len(args)<3:continue
 source=Path(args[-2]);destination=Path(args[-1])
 if destination!=app/"Frameworks":continue
 if not str(source).startswith("/Applications/Xcode_27.2.app/Contents/Developer/"):continue
 copies.append({"line":row["line"],"argv":args,"source":source,"destination":destination/source.name})
outrows=[]
for item in r["supportFiles"]:
 target=products/item["path"]
 matches=[x for x in copies if x["destination"]==target];assert len(matches)==1,(target,len(matches))
 copy=matches[0];source=copy["source"];args=copy["argv"]
 excluded=[args[i+1] for i,x in enumerate(args[:-1]) if x=="-exclude"]
 srcbinary=source/source.stem if source.is_dir() else source
 dstbinary=products/item["binary"]
 if source.is_dir():
  source_files={q.relative_to(source).as_posix():q for q in source.rglob("*") if q.is_file()}
  destination_files={q.relative_to(target).as_posix():q for q in target.rglob("*") if q.is_file()}
 else:source_files={source.name:source};destination_files={source.name:target}
 comparisons=[{"relative":key,"sourceBytes":source_files[key].stat().st_size if key in source_files else None,"destinationBytes":q.stat().st_size,"sourceSHA256":sha(source_files[key]) if key in source_files else None,"destinationSHA256":sha(q),"modeExact":key in source_files and source_files[key].stat().st_mode&0o777==q.stat().st_mode&0o777} for key,q in sorted(destination_files.items())]
 omitted=[]
 for key in sorted(set(source_files)-set(destination_files)):
  components=Path(key).parts
  patterns=[pattern for pattern in excluded if any(fnmatch.fnmatchcase(c,pattern) for c in components)]
  omitted.append({"relative":key,"matchingActualCopyExclusions":patterns})
 signature=None
 if item["signature"]["returncode"]:
  s=subprocess.run(["/usr/bin/codesign","--verify","--strict","--verbose=2",str(source)],text=True,capture_output=True,timeout=8)
  signature={"argv":s.args,"returncode":s.returncode,"stdout":s.stdout,"stderr":s.stderr}
 missing=[]
 for line in item["signature"]["stdout"].splitlines():
  if line.startswith("file missing: "):
   candidate=Path(line[len("file missing: "):])
   missing.append(candidate.relative_to(target).as_posix())
 outrows.append({"name":target.name,"source":str(source),"destination":str(target),"copyLogLine":copy["line"],"actualCopyArgv":args,"actualCopyExclusions":excluded,
 "sourceBinarySHA256":sha(srcbinary),"destinationBinarySHA256":sha(dstbinary),"binaryByteExact":sha(srcbinary)==sha(dstbinary),"copiedFiles":comparisons,
 "allCopiedFilesByteExact":all(x["sourceSHA256"]==x["destinationSHA256"] and x["sourceBytes"]==x["destinationBytes"] for x in comparisons),"sourceOmittedFiles":omitted,"allOmittedFilesExplainedByActualExclusions":all(x["matchingActualCopyExclusions"] for x in omitted),
 "outputStrictSignatureReturnCode":item["signature"]["returncode"],"outputSignatureMissingPaths":missing,"missingPathsAreOmittedHeadersOrModules":all(x in {y["relative"] for y in omitted} and Path(x).parts[0] in {"Headers","PrivateHeaders","Modules"} for x in missing),
 "completeSourceStrictSignature":signature})
report={"schema":1,"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"owner":"/root/miniapps_share","sourceCommit":r["sourceCommit"],"originalProductReviewSHA256":sha(p),"nativeLogSHA256":r["nativeLogSHA256"],
 "scope":"Read-only provenance of actual Xcode support copies. Output framework strict failures are retained; byte-exact code and explicit header/module exclusions do not assert runtime success.",
 "supports":outrows,"supportCount":len(outrows),"manualCopiesOrSignatures":0,"runtimeTests":0}
dest=D/"APPLE-SUPPORT-COPY-PROVENANCE.json"
with dest.open("x") as f:f.write(json.dumps(report,indent=2)+"\n")
print(json.dumps({"path":str(dest),"sha256":sha(dest),"supports":[{"name":x["name"],"copyLogLine":x["copyLogLine"],"source":x["source"],"binaryByteExact":x["binaryByteExact"],"allCopiedFilesByteExact":x["allCopiedFilesByteExact"],"omittedCount":len(x["sourceOmittedFiles"]),"allOmissionsExplained":x["allOmittedFilesExplainedByActualExclusions"],"outputStrictExit":x["outputStrictSignatureReturnCode"],"completeSourceStrictExit":x["completeSourceStrictSignature"]["returncode"] if x["completeSourceStrictSignature"] else None,"missingPathsOnlyOriginalHeadersModules":x["missingPathsAreOmittedHeadersOrModules"],"exclusions":x["actualCopyExclusions"]} for x in outrows]},indent=2))
