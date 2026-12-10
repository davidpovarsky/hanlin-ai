import pathlib,json,hashlib,subprocess,datetime,resource,sys
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3");B=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3")
D=H/"legacy-wait-cancellation-root-integration01";E=H/"peer-root-docs-wait-reach-integration01"
G=pathlib.Path("/mnt/development/projects/git-mirrors/hanlin-ai.git")
M="7c2454c971953e31fa08090cbcec19e534f13123";P="1d2b5a48faa0d927bf5484e6e2ae539fe5883e40";C="79033c4ff9715d5f3a87acd93fe598d46668a525"
sha=lambda b:hashlib.sha256(b).hexdigest()
with (E/"REVIEWER-INITIAL-MERGE-CHECK.py").open("xb") as f:f.write(sys.argv[1].encode())
with (E/"REVIEWER-MERGE-DIGEST-PARSE-DIAGNOSTIC.json").open("xb") as f:f.write((json.dumps(json.loads(sys.argv[2]),ensure_ascii=False,indent=2)+"\n").encode())
def git(*args,input=None):
 r=subprocess.run(["git","--no-optional-locks","--git-dir",str(G),*args],input=input,capture_output=True,timeout=20);assert r.returncode==0,(args,r.stderr.decode());return r.stdout
raw=(D/"POSTMERGE-SPARSE-DIAGNOSTIC.json").read_bytes();assert sha(raw)=="c3a7ea7b57a88c6aa38b0ed77f1b82535e523928b878a10a0479339326f8defc";diag=json.loads(raw)
with (E/"RootWait-POSTMERGE-SPARSE-DIAGNOSTIC.json").open("xb") as f:f.write(raw)
araw=(B/"legacy-wait-cancellation-source01/publication01/LOCAL-COMMIT.json").read_bytes();assert sha(araw)=="666730bc08f3e2c4601d4381f58e630b698ab6c9488f6707f6f1f9e53c69a5e6";author=json.loads(araw)
parents=git("show","-s","--format=%P",M).decode().split();assert parents==[P,C]
tree=git("rev-parse",M+"^{tree}").decode().strip();assert tree=="b45c2d5425e2e9d7c164ad95457108830155efb7"
paths=[x for x in git("diff-tree","--no-commit-id","--name-only","-r","-z",P,M).decode().split("\0") if x]
donorPaths=[x for x in git("diff-tree","--no-commit-id","--name-only","-r","-z",C).decode().split("\0") if x]
assert paths==donorPaths and len(paths)==67
rows=[]
for p in paths:
 m=git("rev-parse",M+":"+p).decode().strip();d=git("rev-parse",C+":"+p).decode().strip();assert m==d,p
 rows.append({"path":p,"mergeBlob":m,"acceptedDonorBlob":d,"exact":True})
docsReceipt=json.loads((H/"openui-expo-root-integration02/publication01/LOCAL-COMMIT.json").read_bytes())
preserved=[]
for r in docsReceipt["rows"]:
 oid=git("rev-parse",M+":"+r["path"]).decode().strip();assert oid==r["blob"],r["path"]
 preserved.append({"path":r["path"],"blob":oid,"unchanged":True})
pre=json.loads((H/"media-taskworkspace-root-integration01/PREMERGE.json").read_bytes());sources=pre["all104AuditSourceHashes"];assert len(sources)==104
specs=[M+":"+p for p in sources]
b=git("cat-file","--batch",input=("\n".join(specs)+"\n").encode());at=0;sourceRows=[]
for p,h in sources.items():
 end=b.index(b"\n",at);hdr=b[at:end].decode().split();at=end+1;assert hdr[1]=="blob";n=int(hdr[2]);body=b[at:at+n];at+=n;assert b[at:at+1]==b"\n";at+=1
 assert sha(body)==h,p
 sourceRows.append({"path":p,"bytes":n,"sha256":h,"mergeBlob":hdr[0],"matchesPremerge":True})
assert at==len(b)
result={"atUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"merge":M,"parents":parents,"tree":tree,"changedAgainstFirstParent":67,"all67AcceptedDonorBlobsExact":True,"donor":C,"donorLocalReceiptSHA256":sha(araw),"rows":rows,"all98DocsCommitPathsPreserved":True,"preservedDocsCommitRows":preserved,"all104InventoryInputsExact":True,"sourceRows":sourceRows,"actualJobBoundary":"Original merge job43d995cf5bec committed this merge, then failed its post-merge physical file read in the existing sparse checkout. This fixed-Git verification does not relabel that job PASS, replay the merge or imply materialization completed.","physicalMaterialization":"Pending Root's separate authentic receipt; this check does not read or mutate moving ROOTW physical files.","priorWaitAcceptance":"Exact source6f073/test6fed accepted through original2ee990 and peers939ea235/5627a8aa. All10 methods/19 authored cases remain NOT_RUN.","resources":{"selfMaxRSSBytes":resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024,"childMaxRSSBytes":resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss*1024}}
rb=(json.dumps(result,ensure_ascii=False,indent=2)+"\n").encode()
with (E/"WAIT-MERGE-GIT-CHECKS.json").open("xb") as f:f.write(rb)
with (E/"WAIT-MERGE-GIT-READ.py").open("xb") as f:f.write(pathlib.Path(__file__).read_bytes())
listing=[]
for p in sorted(D.iterdir()):
 if p.is_file():
  bb=p.read_bytes();listing.append({"name":p.name,"bytes":len(bb),"sha256":sha(bb)})
outline={}
for k,v in diag.items():
 if isinstance(v,list):outline[k]={"count":len(v),"first":v[0] if v else None}
 elif isinstance(v,dict):outline[k]={"keys":list(v)}
 elif isinstance(v,str) and len(v)>256:outline[k]={"stringBytes":len(v.encode()),"sha256":sha(v.encode())}
 else:outline[k]=v
print(json.dumps({"receipt":{"path":str(E/"WAIT-MERGE-GIT-CHECKS.json"),"bytes":len(rb),"sha256":sha(rb)},"merge":M,"parents":parents,"tree":tree,"all67DonorPathsExact":True,"all98DocsPathsUnchanged":True,"all104SourcesExact":True,"diagnostic":{"path":str(D/"POSTMERGE-SPARSE-DIAGNOSTIC.json"),"bytes":len(raw),"sha256":sha(raw),"outline":outline},"rootDirectory":listing,"resources":result["resources"]},ensure_ascii=False))