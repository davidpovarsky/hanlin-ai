import json,pathlib,hashlib,ast,copy,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
records=json.loads((root/"observations/01-frozen-source-payload-map.json").read_text())["records"]
base=records["BASELINE"]["text"];bt=ast.parse(base)
def defs(t):return {x.name:x for x in t.body if isinstance(x,(ast.FunctionDef,ast.AsyncFunctionDef,ast.ClassDef))}
def text_of(s,n):return "".join(s.splitlines(keepends=True)[n.lineno-1:n.end_lineno])
def dump(n):return ast.dump(n,include_attributes=False)
class StringNormalize(ast.NodeTransformer):
    def visit_Constant(self,n):
        if isinstance(n.value,str):return ast.copy_location(ast.Constant(value="<STRING>"),n)
        return n
bd=defs(bt);bi=[dump(x) for x in bt.body if isinstance(x,(ast.Import,ast.ImportFrom))]
out={"schema":1,"observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"baselineSHA256":records["BASELINE"]["sha256"],"baselineDefinitions":list(bd),"profiles":{}}
for p in ["alpine-baselayout","icu","nodejs"]:
    s=records[p+"/collect_support.py"]["text"];t=ast.parse(s);d=defs(t)
    assert set(d)==set(bd)
    unchanged=[n for n in bd if dump(bd[n])==dump(d[n]) and text_of(base,bd[n])==text_of(s,d[n])]
    changed=[n for n in bd if n not in unchanged]
    imports=[dump(x) for x in t.body if isinstance(x,(ast.Import,ast.ImportFrom))]
    runNormal=dump(StringNormalize().visit(copy.deepcopy(bd["run"])))==dump(StringNormalize().visit(copy.deepcopy(d["run"])))
    assert len(unchanged)==18 and set(changed)=={"validate_spec","run"} and imports==bi and runNormal
    constants={}
    for n in t.body:
        if isinstance(n,ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name):
            try:constants[n.targets[0].id]=ast.literal_eval(n.value)
            except (ValueError,TypeError):constants[n.targets[0].id]={"nonliteralAST":dump(n.value)}
    out["profiles"][p]={"sourceSHA256":records[p+"/collect_support.py"]["sha256"],"definitionNamesUnchangedInASTAndBytes":unchanged,"changedDefinitions":changed,"importsASTIdentical":True,"runControlASTIdenticalAfterOnlyStringNormalization":runNormal,"entireValidatorLiteralOnly":False,"constants":constants,"validateSpecText":text_of(s,d["validate_spec"]),"runText":text_of(s,d["run"]),"rawDeltaText":records[p+"/collector-delta.patch"]["text"],"reusedDefinitionHashes":{n:hashlib.sha256(text_of(s,d[n]).encode()).hexdigest() for n in unchanged}}
q=root/"observations/02-source-ast-and-validator-deltas.json";b=(json.dumps(out,indent=2,sort_keys=True)+"\n").encode();q.write_bytes(b)
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"baselineDefinitions":out["baselineDefinitions"],"mechanical":{p:{k:v for k,v in row.items() if k not in ["constants","validateSpecText","runText","rawDeltaText","reusedDefinitionHashes"]} for p,row in out["profiles"].items()},"baselineValidateSpec":text_of(base,bd["validate_spec"]),"baselayoutDelta":out["profiles"]["alpine-baselayout"]["rawDeltaText"]},sort_keys=True))
