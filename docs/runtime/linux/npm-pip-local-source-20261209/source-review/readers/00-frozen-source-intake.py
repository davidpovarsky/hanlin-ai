import pathlib,subprocess,json,hashlib,stat,datetime
repo=pathlib.Path("/Users/m1/builds/hanlin-linux-ci-controls-ff770f81")
revision="a69f2a2c34c51d64daaf2e19266d7e105434c39c"
prefix="docs/runtime/linux/npm-pip-local-source-20261209"
R=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-source-review-ff770f81")
if R.exists():raise SystemExit("Review directory exists")
(R/"observations").mkdir(parents=True);(R/"readers").mkdir()
def git(args):
 p=subprocess.run(["git",*args],cwd=repo,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=20,check=True)
 if len(p.stdout)+len(p.stderr)>1024*1024:raise ValueError("Oversized immutable source read")
 return p.stdout
raw=git(["ls-tree","-r","-z","--full-tree",revision,"--",prefix])
entries=[];texts={};total=0
for item in raw.split(b"\0"):
 if not item:continue
 header,name=item.split(b"\t",1);mode,kind,oid=header.decode().split();path=name.decode()
 if mode!="100644" or kind!="blob" or not path.startswith(prefix+"/"):raise ValueError("Unexpected frozen entry")
 b=git(["cat-file","blob",oid]);s=b.decode("utf-8")
 if len(b)>512*1024:raise ValueError("Oversized frozen blob")
 if hashlib.sha1(("blob "+str(len(b))+"\0").encode()+b).hexdigest()!=oid:raise ValueError("Git blob mismatch")
 p=repo/path
 if not stat.S_ISREG(p.lstat().st_mode):raise ValueError("Worktree entry is not regular")
 w=p.read_bytes()
 if w!=b:raise ValueError("Frozen Git/worktree mismatch: "+path)
 total+=len(b);rel=path[len(prefix)+1:]
 entries.append({"path":rel,"gitID":oid,"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()})
 texts[rel]=s
if len(entries)!=21 or total!=174695:raise ValueError("Frozen prefix count/bytes mismatch")
head=git(["rev-parse","HEAD"]).decode().strip()
parent=git(["rev-parse",revision+"^"]).decode().strip()
if not parent.startswith("964d79ac"):raise ValueError("Parent mismatch")
out={"schema":1,"scope":"Immutable Git and exact selected worktree text only","observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"revision":revision,"parent":parent,"worktreeHEAD":head,"prefix":prefix,"fileCount":len(entries),"totalBytes":total,"files":entries,"texts":texts}
dest=R/"observations/00-frozen-source-intake.json"
with dest.open("x") as f:json.dump(out,f,ensure_ascii=False,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"review":str(R),"revision":revision,"parent":parent,"head":head,"files":entries,"observationSHA256":hashlib.sha256(dest.read_bytes()).hexdigest(),"topLevelTexts":{k:v for k,v in texts.items() if "/" not in k and k.endswith(".md")}},ensure_ascii=False))
