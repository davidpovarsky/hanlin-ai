import ast,base64,hashlib,json,os,pathlib,resource,subprocess,sys,time,datetime
assert os.getuid()==999
gh=pathlib.Path("/usr/bin/gh")
h=hashlib.sha256()
with gh.open("rb") as f:
 for b in iter(lambda:f.read(1048576),b""):h.update(b)
assert gh.stat().st_size==41373856 and h.hexdigest()=="8b9e0e460b7373a42296b83d2683b12af7f2c6e0c7007d01252fc066acbf83cb"
spec=[
("Scripts/ProductSplit/run_paired_acceptance.py","c146fdebe3a372b263ba1a92ee897435769c4f9f",135799,"e4444e542b34c7773148a0072b8bb7fc71e4d07c40eb847f64143e8100253406"),
("Scripts/ProductSplit/observe_shortcut_surfaces.py","2d88d78d6470285f25431ea578ec6de8786a5597",102376,"b130a1da8312bb4ed3fa54727a616ea7f175008f3db7b1a6b3ccb11b44e44bee")]
inputs=[]
for path,git,size,sha in spec:
 p=subprocess.run([str(gh),"api","--method","GET","repos/davidpovarsky/hanlin-ai/git/blobs/"+git],capture_output=True,timeout=12)
 assert p.returncode==0,p.stderr.decode()
 j=json.loads(p.stdout);assert j["sha"]==git and j["encoding"]=="base64"
 b=base64.b64decode(j["content"])
 assert len(b)==size and hashlib.sha256(b).hexdigest()==sha
 assert hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()==git
 inputs.append((path,git,size,sha,b.decode("utf-8")))
resource.setrlimit(resource.RLIMIT_AS,(256*1024*1024,256*1024*1024))
resource.setrlimit(resource.RLIMIT_CPU,(8,8))
start=time.monotonic();rows=[]
for path,git,size,sha,text in inputs:
 tree=ast.parse(text,filename=path)
 compiled=compile(tree,path,"exec",dont_inherit=True,optimize=0)
 rows.append({"path":path,"git":git,"bytes":size,"sha256":sha,"AST":"PASS","bytecodeCompile":"PASS","topLevelFunctions":len([x for x in tree.body if isinstance(x,(ast.FunctionDef,ast.AsyncFunctionDef))]),"executed":False})
print(json.dumps({"schema":"snippet-five-source-inert-python-syntax.v1","atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"python":sys.version,"executable":sys.executable,"rows":rows,"elapsedSeconds":time.monotonic()-start,"maxRSSKiB":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss,"sourceExecution":False,"sourceImport":False,"portableTestsExecuted":0,"nativeCommandsExecuted":0,"ASTBudgetCPUSeconds":8,"ASTAddressSpaceBytes":268435456},ensure_ascii=False))
