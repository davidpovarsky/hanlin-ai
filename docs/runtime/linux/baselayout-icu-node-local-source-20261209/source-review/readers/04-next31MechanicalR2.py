import json,pathlib,hashlib,ast,copy,datetime
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
history=json.loads("{\"schema\":1,\"kind\":\"REVIEWER_METADATA_SERIALIZATION_FAILURE\",\"returncode\":1,\"output\":\"Traceback (most recent call last):\\n  File \\\"<string>\\\", line 1, in <module>\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/runpy.py\\\", line 268, in run_path\\n    return _run_module_code(code, init_globals, run_name,\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/runpy.py\\\", line 97, in _run_module_code\\n    _run_code(code, mod_globals, init_globals,\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/runpy.py\\\", line 87, in _run_code\\n    exec(code, run_globals)\\n  File \\\"/Users/m1/sentinelx/uploads/.sentinelx_uploads/script_job_17ccafc60b4241028c9609e3835acd46/script.py\\\", line 28, in <module>\\n    q=root/\\\"observations/02-source-ast-and-validator-deltas.json\\\";b=(json.dumps(out,indent=2,sort_keys=True,default=json_default)+\\\"\\\\n\\\").encode();q.write_bytes(b)\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/__init__.py\\\", line 234, in dumps\\n    return cls(\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 201, in encode\\n    chunks = list(chunks)\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 431, in _iterencode\\n    yield from _iterencode_dict(o, _current_indent_level)\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 405, in _iterencode_dict\\n    yield from chunks\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 405, in _iterencode_dict\\n    yield from chunks\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 405, in _iterencode_dict\\n    yield from chunks\\n  [Previous line repeated 1 more time]\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 438, in _iterencode\\n    o = _default(o)\\n  File \\\"/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/json/encoder.py\\\", line 179, in default\\n    raise TypeError(f'Object of type {o.__class__.__name__} '\\nTypeError: Object of type set is not JSON serializable\",\"stage\":\"After source AST parity assertions, before writing the intended observation\",\"cause\":\"A statically extracted Python set literal was not JSON serializable.\",\"correction\":\"Serialize set literals with an explicit type label and sorted items; use the already saved immutable source record.\",\"collectorImportedOrExecuted\":false,\"sourceOrGitReadRepeated\":false,\"testsOrRequestsRepeated\":false}")
with (root/"observations/02a-metadata-serialization-history.json").open("x") as stream:json.dump(history,stream,indent=2,sort_keys=True);stream.write("\n")
def json_default(v):
    if isinstance(v,set):return {"pythonLiteralType":"set","items":sorted(v)}
    raise TypeError(type(v).__name__)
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
print(json.dumps({"observation":{"path":str(q),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"baselineDefinitions":out["baselineDefinitions"],"mechanical":{p:{k:v for k,v in row.items() if k not in ["constants","validateSpecText","runText","rawDeltaText","reusedDefinitionHashes"]} for p,row in out["profiles"].items()},"baselineValidateSpec":text_of(base,bd["validate_spec"]),"baselayoutDelta":out["profiles"]["alpine-baselayout"]["rawDeltaText"]},sort_keys=True,default=json_default))
