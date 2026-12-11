
import pathlib,subprocess,json,time,hashlib,zlib,tarfile,io,base64,struct,lzma,re
ROOT=pathlib.Path("/Users/m1/builds/hanlin-linux-vmm-0804-ff770f81")
DEST=ROOT/"qualification"
DEST.mkdir(exist_ok=True)
(DEST/"qualify_kernel.py").write_bytes(pathlib.Path(__file__).read_bytes())
download=json.loads((ROOT/"package-download.json").read_text())
assert download["rc"]==0 and download["sizeMatchesSignedIndex"]
path=ROOT/"inputs"/"linux-virt-7.3.8-r0.apk"
raw=path.read_bytes()
assert len(raw)==43258262 and hashlib.sha256(raw).hexdigest()=="367cb89d78bd84e7ac79775344236c7e4721378e799aff425f1b79bb5cb48bad"
parts=[];offset=0
while offset<len(raw):
    assert len(parts)<3
    dec=zlib.decompressobj(31);plain=dec.decompress(raw[offset:],160*1024*1024)
    assert dec.eof and not dec.unconsumed_tail
    size=len(raw)-offset-len(dec.unused_data)
    part=raw[offset:offset+size]
    parts.append((part,plain,offset))
    offset+=size
assert len(parts)==3
out={"schema":1,"timeUTC":time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime()),
     "scope":"Offline APK signature, signed index identity, compressed payload integrity, file inventory and source-level VMM layout qualification. No native loader, compile or guest run.",
     "package":{"path":str(path),"sizeBytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()},
     "members":[],"checks":{}}
for i,(compressed,plain,start) in enumerate(parts):
    out["members"].append({"index":i,"offset":start,"compressedBytes":len(compressed),"uncompressedBytes":len(plain),
                           "compressedSha256":hashlib.sha256(compressed).hexdigest()})
with tarfile.open(fileobj=io.BytesIO(parts[0][1]),mode="r:") as tf:
    sm=tf.getmembers();assert len(sm)==1
    assert sm[0].name==".SIGN.RSA.alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub"
    signature=tf.extractfile(sm[0]).read()
key=ROOT/"inputs"/"trusted-rootfs-keys"/"alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub"
assert hashlib.sha256(key.read_bytes()).hexdigest()=="d11f6b21c61b4274e182eb888883a8ba8acdbf820dcc7a6d82a7d9fc2fd2836d"
sigpath=DEST/"package.signature";sigpath.write_bytes(signature)
controlpath=DEST/"package.control.gz";controlpath.write_bytes(parts[1][0])
cmd=["/usr/bin/openssl","dgst","-sha1","-verify",str(key),"-signature",str(sigpath),str(controlpath)]
r=subprocess.run(cmd,capture_output=True,text=True,timeout=8)
out["packageSignature"]={"argv":cmd,"rc":r.returncode,"stdout":r.stdout,"stderr":r.stderr,
                         "algorithm":"RSA-PKCS1-v1_5/SHA1","keySha256":hashlib.sha256(key.read_bytes()).hexdigest(),
                         "signatureSha256":hashlib.sha256(signature).hexdigest()}
assert r.returncode==0
with tarfile.open(fileobj=io.BytesIO(parts[1][1]),mode="r:") as tf:
    metadata=tf.extractfile(".PKGINFO").read().decode()
    out["controlEntries"]=[{"name":m.name,"sizeBytes":m.size} for m in tf.getmembers()]
(DEST/"PKGINFO.txt").write_text(metadata)
fields={}
for line in metadata.splitlines():
    if " = " in line and not line.startswith("#"):
        k,v=line.split(" = ",1);fields.setdefault(k,[]).append(v)
out["metadata"]=fields
assert fields["pkgname"]==["linux-virt"] and fields["pkgver"]==["7.3.8-r0"] and fields["arch"]==["aarch64"]
assert fields["commit"]==[download["indexFields"]["c"]]
index_checksum="Q1"+base64.b64encode(hashlib.sha1(parts[1][0]).digest()).decode()
datahash=hashlib.sha256(parts[2][0]).hexdigest()
out["checks"].update({"indexControlChecksum":{"expected":download["indexFields"]["C"],"actual":index_checksum},
                      "signedDataHash":{"expected":fields["datahash"][0],"actual":datahash}})
assert index_checksum==download["indexFields"]["C"] and datahash==fields["datahash"][0]
inventory=[];selected={}
with tarfile.open(fileobj=io.BytesIO(parts[2][1]),mode="r:") as tf:
    members=tf.getmembers();assert len(members)<10000
    seen=set()
    for m in members:
        name=m.name.removeprefix("./")
        assert name not in seen and not name.startswith("/") and ".." not in pathlib.PurePosixPath(name).parts
        seen.add(name)
        item={"path":name,"sizeBytes":m.size,"type":m.type.decode(errors="replace"),"linkName":m.linkname}
        if m.isfile():
            data=tf.extractfile(m).read()
            assert len(data)==m.size
            item["sha256"]=hashlib.sha256(data).hexdigest()
            if name.startswith("boot/") or re.fullmatch(r"lib/modules/[^/]+/modules\.(dep|builtin|softdep|alias|order)",name) or name.endswith("/kernel-suffix"):
                selected[name]=data
        inventory.append(item)
(DEST/"package-member-inventory.json").write_text(json.dumps(inventory,indent=2)+"\n")
out["inventory"]={"count":len(inventory),"regularBytes":sum(x["sizeBytes"] for x in inventory if x["type"]=="0"),
                   "sha256":hashlib.sha256((DEST/"package-member-inventory.json").read_bytes()).hexdigest()}
release=[n.split("/")[2] for n in selected if re.fullmatch(r"lib/modules/[^/]+/modules.dep",n)]
assert len(release)==1
release=release[0];out["release"]=release
dep_text=selected["lib/modules/"+release+"/modules.dep"].decode()
builtin_text=selected["lib/modules/"+release+"/modules.builtin"].decode()
required=["virtio_mmio","virtio_blk","ext4","vmw_vsock_virtio_transport"]
def modname(p):
    n=pathlib.PurePosixPath(p).name
    n=re.sub(r"\.ko(?:\.(?:gz|xz|zst))?$","",n)
    return n.replace("-","_")
deps={};paths={}
for line in dep_text.splitlines():
    path,tail=line.split(":",1);name=modname(path)
    assert name not in deps
    deps[name]=tail.split();paths[name]=path
builtin={modname(n) for n in builtin_text.splitlines()}
regular={x["path"] for x in inventory if x["type"]=="0"}
def closure(name,visiting,done):
    if name in builtin:return
    assert name in deps,("required module missing",name)
    assert name not in visiting,("module dependency cycle",name)
    path="lib/modules/"+release+"/"+paths[name]
    assert path in regular,("module file missing",path)
    if name in done:return
    visiting.add(name)
    for dep in deps[name]:
        closure(modname(dep),visiting,done)
    visiting.remove(name);done.add(name)
needed=set()
for name in required:closure(name,set(),needed)
out["requiredModules"]=[{"name":name,"builtin":name in builtin,"path":None if name in builtin else paths[name]} for name in required]
out["requiredDependencyClosure"]=[{"name":name,"path":paths[name]} for name in sorted(needed)]
out["moduleIndexBytes"]={n:len(selected[n]) for n in selected if "/modules." in n}
image=selected["boot/vmlinuz-virt"]
out["image"]={"archivePath":"boot/vmlinuz-virt","sizeBytes":len(image),"sha256":hashlib.sha256(image).hexdigest(),"first64Hex":image[:64].hex()}
payload=image
if len(image)>=64 and image[:2]==b"MZ" and image[4:8]==b"zimg":
    off,size=struct.unpack_from("<II",image,8);kind=image[24:56].split(b"\0",1)[0].decode()
    assert off>=64 and size>0 and off+size<=len(image)
    out["image"]["zboot"]={"codec":kind,"payloadOffset":off,"payloadBytes":size}
    payload=image[off:off+size]
    if kind.startswith("gzip"):
        d=zlib.decompressobj(31);payload=d.decompress(payload,192*1024*1024);assert d.eof and not d.unconsumed_tail
    elif kind.startswith(("xz","lzma")):
        d=lzma.LZMADecompressor();payload=d.decompress(payload,max_length=192*1024*1024);assert d.eof
    else:
        raise AssertionError(("codec requires separate qualification",kind))
elif image[:2]==b"\x1f\x8b":
    d=zlib.decompressobj(31);payload=d.decompress(image,192*1024*1024);assert d.eof and not d.unconsumed_tail
magic=struct.unpack_from("<I",payload,0x38)[0]
flags=struct.unpack_from("<Q",payload,0x18)[0]
page=(flags>>1)&3
assert magic==0x644d5241 and not (flags&1) and page in (0,1,2)
assert ("Linux version "+release+" ").encode() in payload
out["image"]["unwrappedHeader"]={"sizeBytes":len(payload),"sha256":hashlib.sha256(payload).hexdigest(),"first64Hex":payload[:64].hex(),
                               "magic":hex(magic),"flags":flags,"pageSizeBytes":16384 if page==2 else 4096,
                               "matchingLinuxReleaseBanner":True}
out["checks"]["requiredModulesPresent"]=True
out["checks"]["imageHeaderMatchesOriginalSourcePredicate"]=True
out["status"]="SOURCE_LAYOUT_AUTHENTICATED_NOT_BOOTED"
out["limitations"]=["Static format/header/dependency checks are not original loader execution or VMM boot proof.",
 "APK dependency initramfs-generator is not installed by this auditor. The original boot resolver constructs its own boot initramfs.",
 "Package scripts were inventoried but not executed; no rootfs or kernel file was modified.",
 "Package/rootfs licensing and distribution approval remain open; no legal clearance inferred."]
(ROOT/"package-authentication.json").write_text(json.dumps(out,indent=2)+"\n")
print(json.dumps(out))
