from pathlib import Path
import ast,json,hashlib,resource,signal
resource.setrlimit(resource.RLIMIT_AS,(128*1024**2,128*1024**2));signal.alarm(45)
f=Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-system-fixture-e959-apple-controls-source01/immutable01')
p=f/'Proof/SOURCE-ASSEMBLY.py';raw=p.read_bytes()
assert hashlib.sha256(raw).hexdigest()=='8d92a1cf433aa60ec72d508c4c7934e933704fcd78541e93a0d656344747cfec'
s=raw.decode()
start=s.index('from pathlib import Path\nimport ast,datetime,difflib')
end=s.index('# Prewrite requalification and absent-only source publication.')
body=s[start:end]
transforms=[
 ("F=C/'immutable01'","F=C/'immutable02'"),
 ("'checkAuthorized':False,'files':control_rows","'checkAuthorized':False,'globalMaintenanceAuthorized':False,'files':control_rows"),
 ("SDK_ORIGINAL_GENERATION_KNOWN_SCOPE_CLOSED_AND_CUSTODY_VERIFIED","SDK_GENERATOR_KNOWN_SCOPE_CLOSED_AND_OUTPUT_CUSTODY_VERIFIED")
]
history_start=body.index('\nDIAGNOSTICS')
active=body[:history_start];history=body[history_start:]
changes=[]
for old,new in transforms:
 count=active.count(old);assert count==(2 if old.startswith('SDK_') else 1),(old,count)
 active=active.replace(old,new)
 changes.append({'old':old,'new':new,'count':count})
body=active+history
assert body[body.index('\nDIAGNOSTICS'):]==history
tree=ast.parse(body)
assert not any(isinstance(n,ast.Call) and isinstance(n.func,ast.Attribute) and n.func.attr in ('mkdir','write_bytes','write_text','chmod','unlink','rename','rmdir') for n in ast.walk(tree))
scope={'__file__':str(p),'__name__':'source_data_assembly_only'}
exec(compile(body,'<original-source-data-construction-only>','exec'),scope)
new=scope['payload'];mr=(f/'MANIFEST.json').read_bytes()
assert hashlib.sha256(mr).hexdigest()=='030a5c8ca40a325a4fbdfbd879d3890d958778b94789751d4686b98bb87d0849'
mf=json.loads(mr);index={r['path']:r for r in mf['files']}
# Data-only inspection of the derived virtual packet; no files or Git objects are written.
print(json.dumps({'status':'IN_MEMORY_SOURCE_ONLY','parentManifestSHA256':hashlib.sha256(mr).hexdigest(),'virtualProjection':str(scope['F']),'rows':[{'path':name,'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()} for name,b in sorted(new.items())]},indent=2))
