import pathlib,json,hashlib,ast,copy
root=pathlib.Path("/Users/m1/builds/hanlin-linux-remaining53-source-review-ff770f81")
S=json.loads((root/"observations/01-frozen-source-map.json").read_text());F={x["path"]:x for x in S["files"]}
old=json.loads(pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/01-frozen-source-payload-map.json").read_text())["records"]["BASELINE"]
assert old["sha256"]=="6017fd1cffa47b46995cd72091972c97df38bda3f4cc6e5e14f940075c49d9eb"
base=ast.parse(old["text"])
def nodes(tree):return {n.name:n for n in tree.body if isinstance(n,(ast.FunctionDef,ast.ClassDef))}
def dump(n):return ast.dump(n,include_attributes=False)
def segment(text,n):return "\n".join(text.splitlines()[n.lineno-1:n.end_lineno])
class Strings(ast.NodeTransformer):
    def visit_Constant(self,n):
        return ast.copy_location(ast.Constant(value="<FIXED_STRING>"),n) if isinstance(n.value,str) else n
bd=nodes(base);profiles={}
for name in ("ada","bash","gcc-01","gcc-02","git","openssl","zstd"):
    text=F[name+"/collect_support.py"]["text"];t=ast.parse(text);d=nodes(t)
    assert set(d)==set(bd)
    same=[k for k in bd if dump(bd[k])==dump(d[k]) and segment(old["text"],bd[k])==segment(text,d[k])]
    changed=[k for k in bd if k not in same]
    assert len(same)==18 and set(changed)=={"validate_spec","run"}
    assert [dump(x) for x in base.body if isinstance(x,(ast.Import,ast.ImportFrom))]==[dump(x) for x in t.body if isinstance(x,(ast.Import,ast.ImportFrom))]
    assert dump(Strings().visit(copy.deepcopy(bd["run"])))==dump(Strings().visit(copy.deepcopy(d["run"])))
    profiles[name]={"sourceSHA256":F[name+"/collect_support.py"]["sha256"],"unchangedDefinitions":same,"changedDefinitions":changed,"importsUnchanged":True,"runControlASTUnchangedAfterOnlyFixedStringNormalization":True,"validateSpec":segment(text,d["validate_spec"]),"run":segment(text,d["run"]),"delta":F[name+"/collector-delta.patch"]["text"],"assignments":{n.targets[0].id:segment(text,n) for n in t.body if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name)},"references":json.loads(F[name+"/reference-bindings.json"]["text"]),"scope":json.loads(F[name+"/source-scope.json"]["text"]),"plan":json.loads(F[name+"/plan.json"]["text"]),"specification":json.loads(F[name+"/specification.json"]["text"])}
out={"schema":1,"baseline":{k:old[k] for k in ("bytes","sha256","gitBlobID")},"profiles":profiles,"README":F["README.md"]["text"],"ceilingReference":json.loads(F["original-request-ceiling-reference.json"]["text"]),"cumulativeSchema":list(json.loads(F["cumulative-custody-binding.json"]["text"]))}
p=root/"observations/02-source-parity-and-deltas.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode()
with p.open("xb") as f:f.write(b)
print(json.dumps({"observation":{"path":str(p),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"baseline":out["baseline"],"allSeven18HelpersImportsRunParity":True,"adaDelta":profiles["ada"]["delta"],"gcc01Delta":profiles["gcc-01"]["delta"],"gcc02Plan":profiles["gcc-02"]["plan"],"ceilingReference":out["ceilingReference"],"cumulativeSchema":out["cumulativeSchema"]},sort_keys=True))
