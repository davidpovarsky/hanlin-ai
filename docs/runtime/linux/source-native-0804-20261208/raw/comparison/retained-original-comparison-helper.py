import pathlib,json,struct,hashlib,zipfile,collections
root=pathlib.Path("/Users/m1/builds/hanlin-linux-admission-ff770f81")
out=root/"docs/runtime/linux/integration-validation"
(out/"compare-framework-macho-sections.py").write_text(pathlib.Path(__file__).read_text())
native=pathlib.Path("/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native")
original=pathlib.Path("/Users/m1/builds/hanlin-linux-poc-ff770f81/build/artifacts/swiptermkit")
def ar(data):
 assert data[:8]==b"!<arch>\n";offset=8;result=[]
 while offset<len(data):
  h=data[offset:offset+60];offset+=60;assert h[-2:]==b"`\n";n=int(h[48:58]);b=data[offset:offset+n];name=h[:16].decode().strip()
  if name.startswith("#1/"):
   k=int(name[3:]);name=b[:k].rstrip(b"\0").decode();b=b[k:]
  result.append((name,b));offset+=n+(n%2)
 assert offset==len(data);return result
def sections(data):
 if data[:4]!=b"\xcf\xfa\xed\xfe":return None
 magic,cpu,sub,filetype,ncmds,sizeofcmds,flags,reserved=struct.unpack_from("<8I",data)
 assert ncmds<=4096 and sizeofcmds<=len(data)-32;offset=32;rows=[]
 for _ in range(ncmds):
  cmd,size=struct.unpack_from("<II",data,offset);assert size>=8 and offset+size<=32+sizeofcmds
  if cmd==0x19:
   assert size>=72;nsects=struct.unpack_from("<I",data,offset+64)[0];assert 72+80*nsects<=size
   for i in range(nsects):
    s=struct.unpack_from("<16s16sQQIIIIIIII",data,offset+72+i*80);name=s[0].rstrip(b"\0").decode();segment=s[1].rstrip(b"\0").decode();length=s[3];start=s[4];flags=s[8];kind=flags&0xff
    if kind in (1,12,18):digest=None
    else:
     assert start+length<=len(data);digest=hashlib.sha256(data[start:start+length]).hexdigest()
    relocOffset,relocCount=s[6],s[7];assert relocOffset+relocCount*8<=len(data)
    rows.append({"segment":segment,"section":name,"size":length,"sha256":digest,"relocationsSHA256":hashlib.sha256(data[relocOffset:relocOffset+relocCount*8]).hexdigest(),"relocationCount":relocCount})
  offset+=size
 assert offset==32+sizeofcmds
 return rows
results=[];diffcounts=collections.Counter()
for lib in ("LibSwipterm","LibSwiptermKernel"):
 with zipfile.ZipFile(native/"payload/build"/(lib+".xcframework.zip")) as z:
  for sl in ("macos-arm64","ios-arm64","ios-arm64-simulator"):
   part="Versions/A/" if sl=="macos-arm64" else ""
   member=lib+".xcframework/"+sl+"/"+lib+".framework/"+part+lib
   a=ar((original/lib/(lib+".xcframework")/sl/(lib+".framework")/lib).read_bytes());b=ar(z.read(member));assert len(a)==len(b)
   records=[]
   for index,((name,x),(name2,y)) in enumerate(zip(a,b)):
    assert name==name2
    sx,sy=sections(x),sections(y)
    if sx is None or sy is None:
     records.append({"name":name,"kind":"NON_MACHO","payloadIdentical":x==y});continue
    assert len(sx)==len(sy)
    deltas=[]
    for ax,bx in zip(sx,sy):
     assert (ax["segment"],ax["section"])==(bx["segment"],bx["section"])
     if ax!=bx:
      deltas.append({"published":ax,"rebuilt":bx});diffcounts[(ax["segment"],ax["section"])]+=1
    records.append({"name":name,"kind":"MACHO64","payloadIdentical":x==y,"sectionsIdentical":not deltas,"differentSections":deltas})
   results.append({"library":lib,"slice":sl,"members":records})
summary={"runID":48047989349,"scope":"Section payload/relocation comparison without rewriting either artifact; not a canonical binary reproduction","differentSectionCounts":[{"segment":s,"section":n,"count":c} for (s,n),c in diffcounts.items()],"frameworks":[{"library":r["library"],"slice":r["slice"],"machOMembers":sum(m["kind"]=="MACHO64" for m in r["members"]),"identicalSectionMembers":sum(m.get("sectionsIdentical",False) for m in r["members"]),"nonDebugDifferences":[{"member":m["name"],"sections":[x["published"]["segment"]+","+x["published"]["section"] for x in m.get("differentSections",[]) if x["published"]["segment"]!="__DWARF"]} for m in r["members"] if any(x["published"]["segment"]!="__DWARF" for x in m.get("differentSections",[]))]} for r in results]}
(out/"source-ci2-macho-section-comparison.json").write_text(json.dumps({"summary":summary,"details":results},indent=2)+"\n")
print(json.dumps(summary))
