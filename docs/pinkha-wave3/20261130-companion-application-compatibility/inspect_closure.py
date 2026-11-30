"""Static declared-source closure; never evaluates a Swift manifest or invokes Xcode."""
import ast,json,re
from pathlib import Path

B=Path(__file__).resolve().parent
S=B/'source'
def split_top(text):
    out=[];start=0;stack=[];quote=False;escape=False;comment=None;i=0
    pairs={')':'(',']':'[','}':'{'}
    while i<len(text):
        c=text[i];pair=text[i:i+2]
        if comment=='line':
            if c=='\n':comment=None
        elif comment=='block':
            if pair=='*/':comment=None;i+=1
        elif quote:
            if escape:escape=False
            elif c=='\\':escape=True
            elif c=='"':quote=False
        elif pair=='//':comment='line';i+=1
        elif pair=='/*':comment='block';i+=1
        elif c=='"':quote=True
        elif c in '([{':stack.append(c)
        elif c in ')]}':assert stack.pop()==pairs[c]
        elif c==',' and not stack:out.append(text[start:i].strip());start=i+1
        i+=1
    assert not stack and not quote
    if text[start:].strip():out.append(text[start:].strip())
    return out

def balanced(text,start):
    opening=text[start];closing={'[':']','(':')','{':'}'}[opening]
    depth=0;quote=False;escape=False
    for i in range(start,len(text)):
        c=text[i]
        if quote:
            if escape:escape=False
            elif c=='\\':escape=True
            elif c=='"':quote=False
            continue
        if c=='"':quote=True
        elif c==opening:depth+=1
        elif c==closing:
            depth-=1
            if depth==0:return text[start+1:i],i+1
    raise ValueError('Unterminated source declaration')

def call(text):
    text=re.sub(r'^\s*//[^\n]*\n','',text).strip()
    found=re.match(r'\.([A-Za-z]+)\(',text);assert found,text[:60]
    content,end=balanced(text,found.end()-1);assert not text[end:].strip()
    result={'kind':found.group(1),'raw':text}
    for item in split_top(content):
        m=re.match(r'([a-zA-Z_]+):\s*([\s\S]+)',item)
        if m is None:
            assert result['kind']=='package',item[:80]
            result.setdefault('positional',[]).append(item);continue
        assert m[1] not in result;result[m[1]]=m[2]
    return result

def array(raw):
    assert raw[0]=='[' and raw[-1]==']';return split_top(raw[1:-1])
def literal(raw):return json.loads(raw)

def manifest(path):
    text=path.read_text();result={}
    for label in ('products','dependencies','targets'):
        m=re.search(r'^    '+label+r': \[',text,re.M);assert m
        content,end=balanced(text,m.end()-1)
        result[label]=[call(x) for x in split_top(content)]
    targets={literal(x['name']):x for x in result['targets']}
    products={literal(x['name']):[literal(s) for s in array(x['targets'])] for x in result['products']}
    assert len(targets)==len(result['targets'])==121 and len(products)==52
    return {'targets':targets,'products':products,'dependencies':result['dependencies']}

scope={'re':re}
tree=ast.parse((S/'IntegrationValidation__project_graph.py').read_bytes())
node=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='parse_project')
exec(compile(ast.Module(body=[node],type_ignores=[]),'original-project-parser','exec'),scope)
project=scope['parse_project']((S/'project-before.pbxproj').read_text())
objects=project['objects'];targets={v['name']:(k,v) for k,v in objects.items() if v.get('isa')=='PBXNativeTarget'}
mini_id,mini=targets['HanlinMiniApps']
owned=[mini_id]+[objects[x]['target'] for x in mini['dependencies']]
project_rows=[];roots=[];remote=[]
for target_id in owned:
    target=objects[target_id];products=[]
    for ref in target.get('packageProductDependencies',[]):
        p=objects[ref];package=objects[p['package']]
        record={'name':p['productName'],'package':package}
        products.append(record)
        (roots if package.get('relativePath')=='.' else remote).append(p['productName'])
    phases=[]
    for pid in target['buildPhases']:
        phase=objects[pid];rows=[]
        for f in phase.get('files',[]):
            row=objects[f];referenced=row.get('fileRef',row.get('productRef'))
            rows.append({'build':row,'reference':objects[referenced] if referenced else None})
        phases.append({'id':pid,'phase':phase,'resolvedFiles':rows})
    project_rows.append({'name':target['name'],'id':target_id,'products':products,'phases':phases,
        'synchronizedGroups':[objects[g] for g in target.get('fileSystemSynchronizedGroups',[])]})

manifests={name:manifest(S/('root-'+name+'.swift')) for name in ('before','current')}
closures={}
for version,m in manifests.items():
    pending=[n for p in sorted(set(roots)) for n in m['products'][p]];seen=set();upstreams=[];edges=[]
    while pending:
        name=pending.pop()
        if name in seen:continue
        seen.add(name);node=m['targets'][name]
        for raw in array(node.get('dependencies','[]')):
            dep=call(raw)
            if dep['kind']=='target':
                to=literal(dep['name']);pending.append(to);edges.append({'from':name,'to':to})
            else:
                assert dep['kind']=='product';upstreams.append({'from':name,'product':literal(dep['name']),
                    'package':literal(dep['package']),'condition':dep.get('condition')})
    closures[version]={'products':sorted(set(roots)),'targets':{n:m['targets'][n] for n in sorted(seen)},
        'edges':sorted(edges,key=lambda x:(x['from'],x['to'])),'upstreamProducts':upstreams,
        'extraProjectProducts':sorted(set(remote))}
changed_targets=[n for n in manifests['before']['targets'] if manifests['before']['targets'][n]!=manifests['current']['targets'][n]]
result={'schema':'hanlin-miniapps-static-target-closure-v1','sourceEvaluation':'NOT_RUN',
    'projectTargets':project_rows,'closures':closures,'changedRootTargetDeclarations':changed_targets,
    'closureTargetSetUnchanged':set(closures['before']['targets'])==set(closures['current']['targets']),
    'closureDeclarationChanges':[n for n in closures['before']['targets'] if n in changed_targets]}
(B/'declared-closure.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'projectTargets':[r['name'] for r in project_rows],
    'rootProducts':closures['before']['products'],'targetCount':len(closures['before']['targets']),
    'targets':sorted(closures['before']['targets']),
    'upstreamPackages':sorted({r['package'] for r in closures['before']['upstreamProducts']}),
    'extraProjectProducts':sorted(set(remote)),
    'changedRootTargets':changed_targets,'changedClosureTargets':result['closureDeclarationChanges']},indent=2))
