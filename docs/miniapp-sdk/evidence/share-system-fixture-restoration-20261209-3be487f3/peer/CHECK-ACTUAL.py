import pathlib,json,hashlib,stat,os,subprocess,resource,datetime
resource.setrlimit(resource.RLIMIT_AS,(128*1024**2,128*1024**2))
A=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/share-system-fixture-restoration-source01/immutable01")
P=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3/share-system-fixture-source-restoration-proposal01/immutable01")
W=pathlib.Path("/mnt/development/projects/worktrees/hanlin-share-system-fixture-oracle-3be487f3")
E=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/peer-share-system-fixture-restoration01")
base="0ea778e8f98f528e87e0bb901826d1c5b2a3a496"
def sha(b):return hashlib.sha256(b).hexdigest()
def read(p):
 s=p.lstat(); assert stat.S_ISREG(s.st_mode) and not p.is_symlink(),str(p)
 b=p.read_bytes();t=p.lstat()
 assert (s.st_dev,s.st_ino,s.st_size,s.st_mtime_ns)==(t.st_dev,t.st_ino,t.st_size,t.st_mtime_ns),str(p)
 return b,{"bytes":len(b),"sha256":sha(b),"mode":format(stat.S_IMODE(s.st_mode),"04o"),"uid":s.st_uid,"nlink":s.st_nlink,"device":s.st_dev,"inode":s.st_ino,"mtimeNS":s.st_mtime_ns}
env=dict(os.environ,GIT_OPTIONAL_LOCKS="0",GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL="/dev/null",GIT_NO_REPLACE_OBJECTS="1")
def git(*args):
 p=subprocess.run(["git","--no-optional-locks","-c","core.packedGitWindowSize=8m","-c","core.packedGitLimit=16m","-c","core.preloadIndex=false","-c","index.threads=1","-C",str(W),*args],stdin=subprocess.DEVNULL,capture_output=True,env=env,timeout=8)
 assert p.returncode==0,(args,p.returncode,p.stderr.decode(errors="replace")[:300])
 return p.stdout
mf,md=read(A/"MANIFEST.json"); assert md["sha256"]=="14ab3ede2d0b8e4256c69fd8bbb9157925b0f7cdcb64d01570303586b66a4171"
M=json.loads(mf); rows=M["files"]
assert M["base"]==base and len(rows)==83 and len({r["path"] for r in rows})==83
assert {str(p.relative_to(A)) for p in A.rglob("*") if p.is_file() or p.is_symlink()}=={r["path"] for r in rows}|{"MANIFEST.json"}
total=0
for r in rows:
 b,s=read(A/r["path"]);assert (len(b),sha(b),s["mode"])==(r["bytes"],r["sha256"],r["mode"]),r["path"]
 total+=len(b)
assert total==M["payloadBytes"]==740506
origins=json.loads((A/"ORIGIN-COPIES.json").read_bytes());assert len(origins)==68
for r in origins:
 cb,cs=read(A/r["copy"]);ob,os_=read(pathlib.Path(r["origin"]))
 assert cb==ob and (len(ob),sha(ob),os_["mode"],os_["nlink"],cs["mode"])==(r["bytes"],r["sha256"],r["originMode"],r["originNlink"],r["copyMode"]),r["copy"]
for r in json.loads((P/"MANIFEST.json").read_bytes())["files"]:
 assert (A/"Proposal"/r["path"]).read_bytes()==(P/r["path"]).read_bytes(),r["path"]
assert (A/"Proposal/MANIFEST.json").read_bytes()==(P/"MANIFEST.json").read_bytes()
live=json.loads((A/"LIVE-GIT-STATE.json").read_bytes());source=live["actualSource"];paths=[r["path"] for r in source]
assert len(paths)==3 and paths==live["stagedPaths"]
gd=pathlib.Path(git("rev-parse","--absolute-git-dir").decode().strip())
common=pathlib.Path(git("rev-parse","--git-common-dir").decode().strip())
if not common.is_absolute():common=(W/common).resolve()
metadataPaths=[gd/"index",gd/"HEAD",gd/"config.worktree",gd/"info/sparse-checkout",common/"config"]
metadataBefore={str(p):read(p)[1] for p in metadataPaths}
headBefore=git("rev-parse","HEAD").decode().strip();branchBefore=git("rev-parse","--abbrev-ref","HEAD").decode().strip()
assert headBefore==base and branchBefore==live["branch"]
statusBefore=git("status","--porcelain=v1","-z","--untracked-files=all")
assert statusBefore.decode()==live["statusPorcelainZ"]
assert git("diff","--name-only","-z")==b""
changed=git("diff","--cached","--name-only","-z").decode().strip("\x00").split("\x00");assert changed==paths
indexrows=git("ls-files","--stage","--",*paths).decode();assert indexrows==live["index"]
patch=git("diff","--cached","--no-ext-diff","--binary","--full-index","--",*paths);assert patch==(A/"PRODUCT.patch").read_bytes()
assert sha(patch)=="01e0603b46a6517785c58c0634c4dd2e6974037072a471c4fa80207ec4fba7f3"
srcChecks=[]
for r in source:
 b,s=read(W/r["path"]);cb,cs=read(A/"Source"/r["path"]);pb,_=read(P/"Proposed"/r["path"])
 ib=git("show",":"+r["path"]);blob=git("rev-parse",":"+r["path"]).decode().strip()
 assert b==cb==pb==ib
 assert (len(b),sha(b),s["mode"],s["nlink"],cs["mode"],blob)==(r["bytes"],r["sha256"],r["physicalMode"],r["physicalNlink"],r["evidenceMode"],r["GitBlob"])
 srcChecks.append({"path":r["path"],"physical":s,"GitBlob":blob,"GitMode":r["GitMode"],"frozenProposalAndIndexEqual":True})
revChecks=[]
for r in json.loads((P/"REVERSE-OPERATIONS.json").read_bytes())["operations"]:
 if "fromUTF8" in r:
  b=(A/"Source"/r["path"]).read_bytes();assert b.count(r["fromUTF8"].encode())==1
  rev=b.replace(r["fromUTF8"].encode(),r["toUTF8"].encode())
  if r["kind"]=="semanticInverseToAuthenticatedHistoricalFixture":ob=(P/"OriginalAudit/OriginalFixture/HanlinSystemShareLab.swift").read_bytes()
  else:ob=git("show",base+":"+r["path"])
  assert rev==ob and sha(rev)==r["originalSHA256"]
  revChecks.append({"path":r["path"],"reverseSHA256":sha(rev),"wholeOriginalEqual":True})
 else:
  assert git("ls-tree",base,"--",r["path"])==b""
baseDoc=json.loads((A/"CURRENT-BASE-AND-TEST-TARGET.json").read_bytes())
consumerChecks=[]
for r in baseDoc["currentConsumersExactToAcceptedReadset"]:
 b=git("show",base+":"+r["path"]);i=git("show",":"+r["path"])
 assert b==i==(A/r["exactPriorCopy"]).read_bytes()
 assert len(b)==r["bytes"] and sha(b)==r["sha256"]
 assert git("rev-parse",base+":"+r["path"]).decode().strip()==r["GitBlob"]
 consumerChecks.append({"path":r["path"],"bytes":len(b),"sha256":sha(b),"indexAndFixedBaseAndAcceptedReadsetEqual":True})
targetChecks=[]
for r in baseDoc["existingTestTargetRows"]:
 b=git("show",base+":"+r["path"]);i=git("show",":"+r["path"])
 assert b==i and len(b)==r["bytes"] and sha(b)==r["sha256"]
 assert git("rev-parse",base+":"+r["path"]).decode().strip()==r["GitBlob"]
 targetChecks.append({"path":r["path"],"bytes":len(b),"sha256":sha(b),"GitBlob":r["GitBlob"],"indexEqualsFixedBase":True,"physicalPresent":(W/r["path"]).exists()})
tree=git("ls-tree","-r","--name-only",base,"--","Packages/HanlinAppExtensionsSDK/Tests/HanlinMiniAppShareUITests").decode().splitlines()
assert tree==[r["path"] for r in baseDoc["existingTestTargetRows"]]
host=paths[1];oldHost=(P/"OriginalAudit/OriginalFixture/HanlinSystemShareLab.swift").read_bytes()
assert (W/host).read_bytes().splitlines(keepends=True)[59]==oldHost.splitlines(keepends=True)[59]==b"        \n"
whitespace=json.loads((A/"WHITESPACE-AND-MODE-NOTE.json").read_bytes())
assert whitespace["actualSourceDiffCheck"]["returncode"]==2
assert whitespace["actualSourceDiffCheck"]["stdout"]==host+":60: trailing whitespace.\n+        \n"
result=json.loads((A/"Actual/source-operation02/RESULT.json").read_bytes())
term=json.loads((A/"Actual/SOURCE-OPERATION-TERMINAL.json").read_bytes())
assert term["ok"] is True and term["returncode"]==0 and json.loads(term["output"])==result
failed=json.loads((A/"Actual/FAILED-OPERATION-TERMINAL.json").read_bytes())
assert failed["ok"] is False and failed["returncode"]==1 and "FileExistsError" in failed["output"]
metadataAfter={str(p):read(p)[1] for p in metadataPaths}
assert metadataBefore==metadataAfter
assert git("rev-parse","HEAD").decode().strip()==headBefore
assert git("rev-parse","--abbrev-ref","HEAD").decode().strip()==branchBefore
assert git("status","--porcelain=v1","-z","--untracked-files=all")==statusBefore
assert read(common/"config")[1]["sha256"]==live["commonConfigSHA256"]
for r in srcChecks:assert read(W/r["path"])[1]==r["physical"]
report={"schemaVersion":1,"owner":"/root/shortcuts_source","checkedAtUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"kind":"INDEPENDENT_ACTUAL_SOURCE_AND_EVIDENCE_JOIN","scope":"read-only author worktree and fixed Git; own small evidence only","manifest":{"path":str(A/"MANIFEST.json"),**md},"payloadCount":len(rows),"payloadBytes":total,"fullMembershipBytesModesExact":True,"originCopiesExact":len(origins),"proposalFilesAndManifestExact":55,"worktree":str(W),"gitDirectory":str(gd),"base":base,"branch":branchBefore,"head":headBefore,"stagedPaths":changed,"indexRows":indexrows,"statusPorcelainZ":statusBefore.decode(),"unstagedDiffEmpty":True,"metadataBeforeAfterUnchanged":metadataBefore,"source":srcChecks,"actualPatch":{"path":str(A/"PRODUCT.patch"),"bytes":len(patch),"sha256":sha(patch),"exactCurrentGitDiff":True},"wholeReversals":revChecks,"currentConsumerCount":len(consumerChecks),"currentConsumers":consumerChecks,"unchangedOriginalTestTargetCount":len(targetChecks),"originalTestTarget":targetChecks,"targetScope":"Fixed Git/index only where sparse files are absent; no physical-presence claim for skipped files","rawWhitespace":{"returncode":2,"originalHostLine":60,"originalAndCandidateLineEqual":True,"whitespaceWasNotChanged":True},"sourceOperation":{"terminalPath":str(A/"Actual/SOURCE-OPERATION-TERMINAL.json"),"naturalReturncode":0,"resultSHA256":sha((A/"Actual/source-operation02/RESULT.json").read_bytes()),"initialSparseFailurePreserved":True,"qualification":"source staging only; no tests/native"},"newCandidateUI11":"NOT_RUN","priorWait19":"NOT_RUN preserved","compilerTestsProducerMacCalls":0,"readerResource":{"memoryLimitBytes":128*1024**2,"maxRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss},"copyingLargePriorCohorts":False}
out=(json.dumps(report,indent=2,sort_keys=True)+"\n").encode()
with (E/"ACTUAL-CHECKS.json").open("xb") as f:f.write(out)
print(json.dumps({"path":str(E/"ACTUAL-CHECKS.json"),"bytes":len(out),"sha256":sha(out),"payloadCount":len(rows),"payloadBytes":total,"originCopies":len(origins),"stagedPaths":changed,"source":srcChecks,"testTarget":targetChecks,"metadataUnchanged":True,"memory":report["readerResource"]}))
