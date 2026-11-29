from pathlib import Path
import datetime,difflib,hashlib,json,re
ROOT=Path("/workspace/scratch/d49eec8920ef/organizer-approved-followups-r1")
OUT=ROOT/"independent-w2-review-r1"
TEST="AI_HLYTests/HanlinOrganizerDockParityTests.swift"
def sha(b):return hashlib.sha256(b).hexdigest()
def descriptor(p):
 b=p.read_bytes()
 return {"path":str(p),"bytes":len(b),"sha256":sha(b)}
original=(ROOT/"original"/TEST).read_bytes()
candidate=(ROOT/"candidate"/TEST).read_bytes()
patch=(ROOT/"test-source.patch").read_bytes()
assert sha(original)=="d090962be655a754cda61d861a1cf86989191f2befe206e6ccc2520c9ba9a8de"
assert sha(candidate)=="a6f92485c8a196cea7fd6d2f65bc2f127d9f6603a2b2a4cc84a9a757cc0d056e"
assert sha(patch)=="44bd10dc817d29081e283b013e2deca3f6e8e6d43952225527446324bf028d35"
def apply_unified(source,raw,reverse=False):
 lines=source.decode().splitlines(True); ps=raw.decode().splitlines(True)
 out=[]; pos=0; j=2; hunks=[]
 assert ps[0]=="--- a/"+TEST+"\n" and ps[1]=="+++ b/"+TEST+"\n"
 while j<len(ps):
  m=re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@\n",ps[j]);assert m,ps[j]
  oldstart,oldcount,newstart,newcount=(int(m.group(1)),int(m.group(2) or 1),int(m.group(3)),int(m.group(4) or 1))
  start,count=(newstart,newcount) if reverse else (oldstart,oldcount)
  assert start-1>=pos
  out.extend(lines[pos:start-1]);pos=start-1;j+=1; consumed=0; emitted=0
  while j<len(ps) and not ps[j].startswith("@@ "):
   sign,text=ps[j][0],ps[j][1:]
   assert sign in " +-"
   if reverse:sign={" ":" ","+":"-","-":"+"}[sign]
   if sign in " -":assert lines[pos]==text,(pos,lines[pos],text);pos+=1;consumed+=1
   if sign in " +":out.append(text);emitted+=1
   j+=1
  assert consumed==count
  assert emitted==(oldcount if reverse else newcount)
  hunks.append({"originalStart":oldstart,"originalCount":oldcount,"candidateStart":newstart,"candidateCount":newcount})
 out.extend(lines[pos:]);return "".join(out).encode(),hunks
forward,hunks=apply_unified(original,patch)
inverse,_=apply_unified(candidate,patch,True)
assert forward==candidate and inverse==original
assert "".join(difflib.unified_diff(original.decode().splitlines(True),candidate.decode().splitlines(True),fromfile="a/"+TEST,tofile="b/"+TEST)).encode()==patch
orig=original.decode();cand=candidate.decode()
def functions(s):
 out=[]
 for m in re.finditer(r"^    (?:(?:private|static|mutating|nonisolated)\s+)*func\s+([A-Za-z0-9_]+)\s*\(",s,re.M):
  end=s.find("\n    }\n",m.end());assert end>=0
  body=s[m.start():end+7]
  out.append({"name":m.group(1),"start":m.start(),"end":end+7,"body":body})
 return out
of,cf=functions(orig),functions(cand)
oldkeys=[x["name"] for x in of];newkeys=[x["name"] for x in cf]
assert len(set(oldkeys))==len(oldkeys)
assert len(set(newkeys))==len(newkeys)
assert [k for k in newkeys if k not in oldkeys]==["applyingApprovedFollowupAmendment"]
changed=[]
for o in of:
 c=next(x for x in cf if x["name"]==o["name"])
 if o["body"]!=c["body"]:changed.append(o["name"])
assert changed==["preservationContract","approvedSourceAmendmentRejectsUnreviewedTransitions"],changed
oldtests=re.findall(r"^[ \t]*@Test[^\n]*",orig,re.M)
newtests=re.findall(r"^[ \t]*@Test[^\n]*",cand,re.M)
assert oldtests==newtests
oldAssertions=[l for l in orig.splitlines() if "#expect" in l or "#require" in l]
newAssertions=[l for l in cand.splitlines() if "#expect" in l or "#require" in l]
cursor=0
for line in oldAssertions:
 while cursor<len(newAssertions) and newAssertions[cursor]!=line:cursor+=1
 assert cursor<len(newAssertions),line
 cursor+=1
oldValidator=next(x["body"] for x in of if x["name"]=="applyingApprovedAmendment")
assert next(x["body"] for x in cf if x["name"]=="applyingApprovedAmendment")==oldValidator
oldnegative=next(x["body"] for x in of if x["name"]=="approvedSourceAmendmentRejectsUnreviewedTransitions")
newnegative=next(x["body"] for x in cf if x["name"]=="approvedSourceAmendmentRejectsUnreviewedTransitions")
assert newnegative.startswith(oldnegative[:-6])
basePath="docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json"
baseSha="169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3"
previousPath="docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_467cfcab.json"
previousSha="75c2332849daa13718451e8bdf6695901fe9e0af8176fbb70669d07523da2e8b"
table=cand.split("    private static let approvedSourceFollowups: [ApprovedSourceFollowup] = [\n",1)[1].split("\n    ]",1)[0]
regex=r'documentPath: "([^"]+)",\s*sourceCommit: "([^"]+)",\s*sourcePatchSHA256: "([^"]+)",\s*documentSHA256: "([^"]+)",\s*from: \.init\(normalizedBytes: (\d+),\s*normalizedSHA256: "([^"]+)"\),\s*to: \.init\(normalizedBytes: (\d+),\s*normalizedSHA256: "([^"]+)"\)'
entries=re.findall(regex,table)
assert len(entries)==2
expected=[
 ("b8fbe35c424b7e43a6bf70b9f793e1637d8c9b54","d7440d8758f807b24b4f5828e10ab3aac599dfc76dd980ab5ef80b9feed3faf2",226115,"fa423e890c1447a77dd8c978bc3124e9385d12098b04aec472303562d312be25",227762,"d7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02"),
 ("8afb193e3ee67492ca4e6b8b750bf76efe4ded0c","0b1d89172705b253c6d63e3180f3cb6fcd10de6d5151416e5985eea09a999eae",227762,"d7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02",232119,"6830f2541fb965402b0f86ddbd9ce278591151a184314fcfcdd66a4010541d84")]
documents=[]
for e,want in zip(entries,expected):
 path,commit,sourcePatch,docSha,fromBytes,fromSha,toBytes,toSha=e
 assert (commit,sourcePatch,int(fromBytes),fromSha,int(toBytes),toSha)==want
 p=ROOT/"candidate"/path;raw=p.read_bytes();doc=json.loads(raw)
 assert sha(raw)==docSha
 assert doc["schemaVersion"]==1 and doc["baseContractPath"]==basePath and doc["baseContractSHA256"]==baseSha
 assert doc["previousAmendmentPath"]==previousPath and doc["previousAmendmentSHA256"]==previousSha
 assert doc["acceptedSourceCommit"]==commit and doc["approvedSourcePatchSHA256"]==sourcePatch
 assert len(doc["transitions"])==1
 t=doc["transitions"][0]
 assert t=={"path":"AI_HLY/Services/ChatServices/APIManager.swift","from":{"normalizedBytes":int(fromBytes),"normalizedSHA256":fromSha},"to":{"normalizedBytes":int(toBytes),"normalizedSHA256":toSha}}
 documents.append({**descriptor(p),"acceptedSourceCommit":commit,"approvedSourcePatchSHA256":sourcePatch,"from":t["from"],"to":t["to"],"previousAmendmentPath":previousPath,"previousAmendmentSHA256":previousSha})
 previousPath,previousSha=path,docSha
inputs=[descriptor(p) for p in sorted(ROOT.rglob("*")) if p.is_file() and OUT not in p.parents]
mechanical={"recordedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"kind":"independent static source verification, not test execution","inputs":inputs,"wholeFileForwardExact":True,"wholeFileInverseExact":True,"independentlyRegeneratedPatchExact":True,"hunks":hunks,"originalFunctionCount":len(of),"candidateFunctionCount":len(cf),"modifiedOriginalFunctions":changed,"newFunctions":["applyingApprovedFollowupAmendment"],"byteExactOtherOriginalFunctionCount":len(of)-len(changed),"originalTestAnnotations":len(oldtests),"candidateTestAnnotations":len(newtests),"originalTestAnnotationsExact":True,"originalExpectRequireLines":len(oldAssertions),"candidateExpectRequireLines":len(newAssertions),"originalExpectRequireLinesPreservedInOrder":True,"original467ValidatorWholeBodyExact":True,"original93NegativePrefixExact":True,"documents":documents,"compilerTestsNativeInvocations":0,"proposalInputsModified":False}
OUT.mkdir(exist_ok=True)
p=OUT/"mechanical-verification.json";p.write_text(json.dumps(mechanical,indent=2)+"\n")
print(json.dumps({"receipt":descriptor(p),"originalFunctionCount":len(of),"candidateFunctionCount":len(cf),"modified":changed,"tests":len(oldtests),"assertionLinesBeforeAfter":[len(oldAssertions),len(newAssertions)],"documents":documents}))

