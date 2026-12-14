import subprocess,json,hashlib,posixpath
REF="964d79ac701676fb11605236c7fb8b24806e3b09"
PREFIX="docs/runtime/linux/libffi-python-brotli-results-20261209"
def read(path):
    if path.startswith("/") or ".." in path.split("/"):raise ValueError("unsafe path")
    p=subprocess.run(["git","show",REF+":"+PREFIX+"/"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
    if len(p.stdout)>1000000:raise ValueError("bounded text")
    return p.stdout
def ident(b):return {"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()}
out={"revision":REF,"prefix":PREFIX,"files":{}}
for path in ("manifest.json","closure.json","ledger-delta.json","canonical-input-references.json","copy-map.json","README.md"):
    b=read(path)
    if path.endswith(".json"):
        o=json.loads(b)
        out["files"][path]={"identity":ident(b),"keys":list(o)}
        if path=="manifest.json":
            out["files"][path]["count"]=len(o["files"])
            out["files"][path]["paths"]=[r["path"] for r in o["files"]]
            out["files"][path]["totals"]={k:v for k,v in o.items() if k!="files"}
        elif path in ("closure.json","ledger-delta.json","canonical-input-references.json"):
            out["files"][path]["record"]=o
        elif path=="copy-map.json":
            out["files"][path]["totals"]={k:v for k,v in o.items() if k!="copies"}
            out["files"][path]["copiesCount"]=len(o.get("copies",[]))
    else:out["files"][path]={"identity":ident(b),"text":b.decode()}
print(json.dumps(out,sort_keys=True))
