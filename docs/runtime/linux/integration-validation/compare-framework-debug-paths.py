import ast,struct,zipfile,json,hashlib
from pathlib import Path
repo=Path('/Users/m1/builds/hanlin-linux-admission-ff770f81')
out=repo/'docs/runtime/linux/integration-validation'
original=Path('/Users/m1/builds/hanlin-linux-poc-ff770f81/build/artifacts/swiptermkit')
native=Path('/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native')
tree=ast.parse((out/'compare-framework-macho-sections.py').read_text())
func=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=='ar')
exec(compile(ast.Module(body=[func],type_ignores=[]),'retained_ar_parser','exec'))
def strings(b):
 if b[:4]!=b'\xcf\xfa\xed\xfe':return None
 count=struct.unpack_from('<I',b,16)[0];off=32
 for _ in range(count):
  cmd,size=struct.unpack_from('<II',b,off)
  if cmd==0x19:
   n=struct.unpack_from('<I',b,off+64)[0]
   for i in range(n):
    s=struct.unpack_from('<16s16sQQIIIIIIII',b,off+72+i*80)
    if s[0].rstrip(b'\0')==b'__debug_str' and s[1].rstrip(b'\0')==b'__DWARF':
     assert s[4]+s[3]<=len(b)
     return b[s[4]:s[4]+s[3]].split(b'\0')
  off+=size
 return None
rows=[];replacements={}
for lib in ['LibSwipterm','LibSwiptermKernel']:
 with zipfile.ZipFile(native/'payload/build'/(lib+'.xcframework.zip')) as z:
  for sl in ['macos-arm64','ios-arm64','ios-arm64-simulator']:
   part='Versions/A/' if sl=='macos-arm64' else ''
   path=lib+'.xcframework/'+sl+'/'+lib+'.framework/'+part+lib
   a=ar((original/lib/(lib+'.xcframework')/sl/(lib+'.framework')/lib).read_bytes());b=ar(z.read(path))
   for (name,x),(name2,y) in zip(a,b):
    assert name==name2
    sx,sy=strings(x),strings(y)
    if sx==sy:continue
    assert sx is not None and sy is not None
    assert len(sx)==len(sy)
    changes=[]
    for idx,(ax,bx) in enumerate(zip(sx,sy)):
     if ax!=bx:
      pair=(ax.decode('utf-8'),bx.decode('utf-8'));replacements[pair]=replacements.get(pair,0)+1
      changes.append({'index':idx,'published':pair[0],'rebuilt':pair[1]})
    rows.append({'library':lib,'slice':sl,'member':name,'changes':changes})
summary={'runID':48047989349,'changedDebugStringMembers':len(rows),'distinctReplacements':[{'published':a,'rebuilt':b,'count':n} for (a,b),n in replacements.items()],'scope':'Exact __DWARF,__debug_str entry comparisons. Does not compare all Mach-O metadata, imply whole-binary identity or assert complete causation of other DWARF/index deltas.'}
(out/'source-ci2-debug-path-comparison.json').write_text(json.dumps({'summary':summary,'members':rows},indent=2)+'\n')
(out/'compare-framework-debug-paths.py').write_text(Path(__file__).read_text())
print(json.dumps(summary))
