import pathlib,json,hashlib,datetime
H=pathlib.Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
B=pathlib.Path("/mnt/development/projects/evidence/hanlin-shortcuts-request-file-3be487f3")
D=B/"external-miniapp-generation-fence-source01/immutable01"
def sha(b):return hashlib.sha256(b).hexdigest()
p=H/"presentation-a2ui-original-extraction-source03/SOURCE-FILES.json"
b=p.read_bytes();assert len(b)==4679 and sha(b)=="818268e6f1db7757d9e0bfb5329bf89894be8245f910901c145951d3cca237a4"
j=json.loads(b);sets=[(k,v) for k,v in j.items() if isinstance(v,list) and len(v)==14] if isinstance(j,dict) else [("root",j)]
assert len(sets)==1 and len(sets[0][1])==14
paths=["AI_HLY/Downstream/ProductSplitIntegration/HanlinExternalMiniAppSession.swift","HanlinMiniAppsTests/CrossAppInvocationTests.swift"]
hits=[r for r in sets[0][1] if (r if isinstance(r,str) else r.get("path")) in paths]
assert hits==[]
post=[]
for rel,expected in [("MANIFEST.json","227186fb1c0240c749cc6ea8861d6a6c85c683d923c55a2d278fa7437e349064"),("Source/"+paths[0],"28e760cb64a67f024c9e4c721e373a1ad2d88be61be4e5f702550160e79d3213"),("Source/"+paths[1],"5486ef02a8bf7f68a2f0ab306ec2318f30b5e8f08983bbd6c6be1950e4e30ceb")]:
 q=D/rel;raw=q.read_bytes();assert sha(raw)==expected;post.append({"path":str(q),"bytes":len(raw),"sha256":sha(raw)})
rpath=D.parent/"IMMUTABLE01-READBACK.json";rb=rpath.read_bytes();assert sha(rb)=="3c831ea235adfa6e272c4edfc4975b6bd945924dce37a0361e82a73082664504"
print(json.dumps({"status":"PASS_STATIC_MEMBERSHIP_AND_POSTREAD","observedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"authored14":{"path":str(p),"bytes":len(b),"sha256":sha(b),"arrayField":sets[0][0],"paths":[r if isinstance(r,str) else r.get("path") for r in sets[0][1]],"intersection":hits},"candidatePostread":post,"authorSeparateReadback":{"path":str(rpath),"bytes":len(rb),"sha256":sha(rb),"body":json.loads(rb)},"sourceMutations":0,"tests":0,"macCalls":0},ensure_ascii=False))
