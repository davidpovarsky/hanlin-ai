import pathlib,json,hashlib,re,subprocess,ast
E=pathlib.Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/presentation-openui-authoring-source01')
D=E/'candidate-source03';W=pathlib.Path('/mnt/development/projects/worktrees/hanlin-openui-authoring-contract-3be487f3')
P='AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs';T='AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-authoring.test.mjs'
sha=lambda b:hashlib.sha256(b).hexdigest()
src=(D/P).read_bytes();test=(D/T).read_bytes();old=(E/'candidate-source02'/P).read_bytes();ot=(E/'candidate-source02'/T).read_bytes()
assert sha(src)=='3df2eabc8a3dfca2e422b5bed491c21482af36ede02d3cf826d7a151b790c08e'
assert sha(test)=='2bdcd4613f3b24926ed28106f5c33bcb0ca71d07de883b51909bee02b467fc1a'
rev=src.decode();counts=[]
for op in reversed(json.loads((D/'REVERSAL.json').read_bytes())['operations']):
 n=rev.count(op['new']);assert n==1;rev=rev.replace(op['new'],op['old'],1);counts.append(n)
assert rev.encode()==old
for op in reversed(json.loads((E/'candidate-source02/REVERSAL.json').read_bytes())['operations']):
 assert rev.count(op['new'])==1;rev=rev.replace(op['new'],op['old'],1)
pred=(E/'immutable01/candidate-source01'/P).read_bytes();assert rev.encode()==pred
for op in reversed(json.loads((E/'immutable01/REVERSAL.json').read_bytes())['operations']):
 assert rev.count(op['after'])==1;rev=rev.replace(op['after'],op['before'],1)
orig=(E/'immutable01/original'/P).read_bytes();assert rev.encode()==orig
base_test=(E/'immutable01/original'/T).read_bytes()
assert len(ot)==51582 and test[:len(ot)]==ot and test[:len(base_test)]==base_test
def named_functions(b):
 lines=b.splitlines(keepends=True);starts=[]
 for i,line in enumerate(lines):
  m=re.match(rb'(?:export )?(?:async )?function ([A-Za-z0-9_]+)\(',line)
  if m:starts.append((i,m.group(1).decode()))
 return {n:b''.join(lines[i:(starts[k+1][0] if k+1<len(starts) else len(lines))]) for k,(i,n) in enumerate(starts)}
sf,of=named_functions(src),named_functions(old);assert sf.keys()==of.keys()
changed=[n for n in sf if sf[n]!=of[n]];assert changed==['copyNativePresentationSources'],changed
inside=lambda b:re.search(rb'const inside = \(root, file\) => \{.*?\n\};',b,re.S).group(0)
assert inside(src)==inside(old)
assert sf['child']==of['child']
names=lambda b:re.findall(rb"^test\('([^'\n]+)'",b,re.M)
assert len(names(base_test))==27 and len(names(ot))==35 and len(names(test))==37 and names(test)[:35]==names(ot)
policy=E/'immutable01/readset/Packages/HanlinPlatform/Sources/HanlinScriptCompiler/HanlinArchivePolicy.swift'
assert sha(policy.read_bytes())=='57b142d4770a8f8916d3d651f1a727a0ae55254cc05a082db12e1c5d22f30ba2'
plan=json.loads((E/'SUCCESSOR03-PLAN.json').read_bytes())
original_driver=(E/'execution-source/REMAINING-WIDGET03.py').read_bytes()
driver_checks=[]
for row in plan['driverRecords']:
 b=pathlib.Path(row['path']).read_bytes();assert sha(b)==row['sha256'];rv=b.decode();cc=[]
 for a,z in reversed(row['replacements']):
  n=rv.count(z);assert n==1,(row['path'],z,n);rv=rv.replace(z,a,1);cc.append(n)
 assert rv.encode()==original_driver
 ast.parse(b)
 driver_checks.append({'path':row['path'],'bytes':len(b),'sha256':sha(b),'sixInversesExact':len(cc)==6,'originalWholeDriverExact':True})
live=[]
for rel in [P,T]:
 b=(W/rel).read_bytes();assert b==(D/rel).read_bytes()
 live.append({'path':rel,'bytes':len(b),'sha256':sha(b),'gitPhysicalSourceExact':True})
patch=subprocess.run(['git','--no-optional-locks','-C',str(W),'diff','--no-ext-diff','--no-textconv','HEAD','--',P,T],capture_output=True,check=True,timeout=10).stdout
assert patch==(D/'PRODUCT.patch').read_bytes()
out={'sourceSHA256':sha(src),'testSHA256':sha(test),'predecessorSHA256':sha(old),'originalSHA256':sha(orig),'reverseGroups':[1,10,2],'wholeReverseChainExact':True,'prefixBytes':51582,'prefixExact':True,'originalPrefixBytes':len(base_test),'originalPrefixExact':True,'methods':{'original':27,'source02':35,'source03':37},'changedTopLevelFunctions':changed,'unchangedTopLevelFunctions':[{'name':n,'bytes':len(sf[n]),'sha256':sha(sf[n])} for n in sf if n not in changed],'insideExact':True,'childExact':True,'policySHA256':sha(policy.read_bytes()),'drivers':driver_checks,'live':live,'fullCurrentGitDiffExact':True,'fullProductPatchSHA256':sha(patch),'candidateExecution':False,'testExecution':False,'MacCalls':0}
print(json.dumps(out,ensure_ascii=False))
