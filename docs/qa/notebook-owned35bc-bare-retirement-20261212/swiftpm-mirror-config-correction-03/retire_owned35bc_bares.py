#!/usr/bin/env python3
"""One conditional retirement of seven closed35bc source bare-cache duplicates.
New source-bound utility, reusing six original f9a custody functions verbatim.
No checkout, source, Products, canonical cache, lease or raw-evidence mutation.
A missing/uncertain proof preserves the candidate; there is no automatic retry.
Invoke with PEER-JOIN SHA256 and the SAME absolute 180-second outer deadline.
Invoke --close with that same deadline only after this worker naturally returns.
"""
from pathlib import Path
from urllib.parse import urlsplit
import base64, configparser, ctypes, datetime, fcntl, hashlib, json, os, re, shutil, signal, stat, subprocess, sys, time

ROOT = Path("/Users/m1/builds/hanlin-reviewed-mediab318-5d1c1ec6")
E = ROOT / "owned35bc-source-bare-retirement-03"
D = Path("/Users/m1/caches/managed/derived/35bc46f414164281a2585ee3")
SOURCE = Path("/Users/m1/caches/managed/sources/35bc46f414164281a2585ee3")
CANONICAL = Path("/Users/m1/caches/managed/packages/384e31e70e439aa2cde56b91")
LEASE = Path("/Users/m1/.local/state/mac-storage/leases/35bc46f414164281a2585ee3.json")
PLAN = ROOT / "original59-build-01/MANAGED-PLAN.json"
STATE = SOURCE / "workspace-state.json"
DESCRIPTOR = D / "Build/Products/HanlinReviewedMediaPolicyNativeHost_iphonesimulator27.0-arm64.xctestrun"
APP_LOCK = ROOT / "native-original59/HanlinReviewedMediaPolicyNativeHost.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
INPUT_LOCK = ROOT / "inputs/APP20-Package.resolved"
LOCKS = [ROOT / "operation.lock",Path("/Users/m1/builds/notebook-hanlin-appb318-5d1c1ec6/operation.lock"),
    Path("/Users/m1/.local/state/mac-storage/locks/d31d589ce47bdf6e89138469.workspace.lock"),
    Path("/Users/m1/.local/state/mac-storage/locks/35bc46f414164281a2585ee3.lock"),
    Path("/Users/m1/.local/state/mac-storage/locks/384e31e70e439aa2cde56b91.packages.lock")]
PROTECTED = {
    str(PLAN):"7bf5701cbedd4c54e9583e114da54c871710f7270f5944c4826583b2cd75f49b",
    str(STATE):"cbad29b7aae0b01e59d77b923a4c21c9d22c7645c76061dc622b2284a6a965df",
    str(LEASE):"8c70df96218f8909ff839eb5df5e1d750bc23927c0f0cfbfd1b4ce20c3bb27e9",
    str(DESCRIPTOR):"294eec253be1b2b15d1e1e03067a88b94e024f2e25e4300821e7361d51d162fb",
    str(APP_LOCK):"1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108",
    str(INPUT_LOCK):"1aa0548b051f41eb79b1b3bb5892c98f30b99fef176756fd695de21dd8eb4108",
}
TARGETS = [
 ("maktabah","Maktabah-7323c00d","https://github.com/davidpovarsky/Maktabah.git","a2a44d34d312fa2eb229a6b4e003ed88b068faad"),
 ("swiftmath","SwiftMath-843ed1ef","https://github.com/mgriebling/SwiftMath","fa8244ed032f4a1ade4cb0571bf87d2f1a9fd2d7"),
 ("swiftsoup","SwiftSoup-04d4e63a","https://github.com/scinfu/SwiftSoup.git","8397a860c6955924b584c50c5265c6aac0970015"),
 ("torahinspectorkit","TorahInspectorKit-776a6c0e","https://github.com/davidpovarsky/TorahInspectorKit.git","fc4b0aca347e6ad9f9172231b3f06d0fba184fea"),
 ("beautiful-mermaid-swift","beautiful-mermaid-swift-b33dfee2","https://github.com/lukilabs/beautiful-mermaid-swift","6a23a29e91af8f5b3e9fc09945332ca193bd69ec"),
 ("elk-swift","elk-swift-c0e11bee","https://github.com/lukilabs/elk-swift","32f8042e3509a4819f00ff9cd46e829ec2b26da0"),
 ("zstd","zstd-bc97cb5e","https://github.com/facebook/zstd.git","f8745da6ff1ad1e7bab384bd1f9d742439278e99"),
]
GIB = 1024 ** 3
DEADLINE_EPOCH = float(sys.argv[-1])
deadline = time.monotonic() + max(0, DEADLINE_EPOCH-time.time())
assert 0 < deadline-time.monotonic() <= 181
assert sys.platform == "darwin" and os.getuid() == 501
assert os.uname().nodename == "109bcd84-6a7a-475f-9c53-0cf427912d04"
assert not ROOT.is_symlink() and ROOT.resolve() == ROOT
assert not E.is_symlink() and E.resolve() == E
active_deadline = deadline - 35
tree_entry_count = 0
proof_bytes = 0

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def save(name, value):
    path = E / name
    with path.open("x") as stream:
        json.dump(value, stream, indent=2)
        stream.write("\n")

def metadata(path):
    path = Path(path)
    try:
        s = path.lstat()
    except FileNotFoundError:
        return {"path":str(path),"exists":False}
    return {"path":str(path),"exists":True,"mode":stat.S_IMODE(s.st_mode),
            "uid":s.st_uid,"gid":s.st_gid,"dev":s.st_dev,"ino":s.st_ino,
            "bytes":s.st_size,"allocatedBytes":s.st_blocks * 512,
            "symlink":stat.S_ISLNK(s.st_mode),"directory":stat.S_ISDIR(s.st_mode)}

def acquire():
    held = []
    try:
        for p in LOCKS:
            assert p.is_file() and not p.is_symlink(), str(p)
            f = p.open("rb")
            try:
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BaseException:
                f.close()
                raise
            held.append(f)
        return held
    except BaseException:
        for f in reversed(held):
            f.close()
        raise

def run_read(argv, maximum=3):
    remaining = active_deadline - time.monotonic()
    assert remaining > 0.25, "Bounded read phase exhausted; no additional command admitted"
    index = len(result["commands"])
    child = subprocess.Popen(argv,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
                             env=env,start_new_session=True)
    item = {"index":index,"pid":child.pid,"pgid":child.pid,"argv":argv,"at":now()}
    result["commands"].append(item)
    save("PROCESS-%02d.json" % index,item)
    try:
        out, err = child.communicate(timeout=min(maximum,remaining))
    except subprocess.TimeoutExpired:
        os.killpg(child.pid,signal.SIGTERM)
        try:
            out, err = child.communicate(timeout=10)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid,signal.SIGKILL)
            out, err = child.communicate(timeout=10)
        item["timedOut"] = True
    item["returncode"] = child.returncode
    item["childReaped"] = child.returncode is not None
    save("EXIT-%02d.json" % index,{"pid":child.pid,"returncode":child.returncode,
         "childReaped":item["childReaped"],"timedOut":item.get("timedOut",False)})
    item["stdoutSHA256"] = hashlib.sha256(out).hexdigest()
    item["stderrSHA256"] = hashlib.sha256(err).hexdigest()
    assert not item.get("timedOut"), "Owned read command timed out"
    return child.returncode, out.decode("utf-8",errors="replace"), err.decode("utf-8",errors="replace")


def budget(reserve=0.0):
    assert time.monotonic() + reserve < active_deadline, "Qualification budget exhausted; preserve unretired candidates"

def save_proof(name, value):
    global proof_bytes
    size = len((json.dumps(value,indent=2)+"\n").encode())
    assert proof_bytes+size <= 8*1024*1024, "Small-proof disk budget exceeded before additional mutation"
    save(name,value)
    proof_bytes += size

def real_directory(path):
    p = Path(path)
    s = p.lstat()
    assert stat.S_ISDIR(s.st_mode) and not stat.S_ISLNK(s.st_mode), "Not a real directory: "+str(p)
    assert p.resolve() == p and s.st_uid == 501 and s.st_gid == 20, "Directory custody mismatch: "+str(p)
    return s

_darwin_listxattr = None

def list_xattrs_nofollow(path):
    """One bounded public Darwin read; unknown/error metadata never becomes empty."""
    global _darwin_listxattr
    encoded = os.fsencode(path)
    assert b"\0" not in encoded, "NUL in metadata path"
    if _darwin_listxattr is None:
        function = ctypes.CDLL("/usr/lib/libSystem.B.dylib",use_errno=True).listxattr
        function.argtypes = [ctypes.c_char_p,ctypes.c_void_p,ctypes.c_size_t,ctypes.c_int]
        function.restype = ctypes.c_ssize_t
        _darwin_listxattr = function
    names_buffer = ctypes.create_string_buffer(64*1024)
    ctypes.set_errno(0)
    # Public sys/xattr.h: NOFOLLOW=0x0001; SHOWCOMPRESSION=0x0020.
    # Include compression metadata; never request authorization bypass.
    size = _darwin_listxattr(encoded,names_buffer,len(names_buffer),0x0001 | 0x0020)
    if size < 0:
        code = ctypes.get_errno()
        raise OSError(code,os.strerror(code),os.fspath(path))
    assert size <= len(names_buffer), "Extended-attribute name list exceeded bounded buffer"
    if size == 0:
        return []
    raw = names_buffer.raw[:size]
    assert raw.endswith(b"\0"), "Incomplete extended-attribute name list"
    names = raw[:-1].split(b"\0")
    assert all(names) and len(names)==len(set(names)), "Invalid extended-attribute name list"
    return [name.decode("utf-8") for name in names]

def retained_metadata(path):
    p = Path(path)
    s = p.lstat()
    assert stat.S_ISDIR(s.st_mode) or stat.S_ISREG(s.st_mode), "Unsupported entry type: "+str(p)
    assert not p.is_symlink() and p.resolve() == p, "Noncanonical entry: "+str(p)
    assert s.st_uid == 501 and s.st_gid == 20, "Entry owner mismatch: "+str(p)
    return {"dev":s.st_dev,"ino":s.st_ino,"mode":stat.S_IMODE(s.st_mode),"uid":s.st_uid,"gid":s.st_gid,
            "bytes":s.st_size,"allocatedBytes":s.st_blocks*512,"links":s.st_nlink,
            "mtime_ns":s.st_mtime_ns,"ctime_ns":s.st_ctime_ns,"flags":getattr(s,"st_flags",0),
            "kind":"directory" if stat.S_ISDIR(s.st_mode) else "file",
            "xattrs":sorted(list_xattrs_nofollow(p))}

def hash_stream(path, expected):
    """Bounded one-MiB buffer; never use the inherited read_bytes SHA for packs."""
    p = Path(path)
    budget()
    digest = hashlib.sha256()
    fd = os.open(p,os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        s = os.fstat(fd)
        assert (s.st_dev,s.st_ino,s.st_size) == (expected["dev"],expected["ino"],expected["bytes"])
        while True:
            budget()
            block = os.read(fd,1024*1024)
            if not block:
                break
            digest.update(block)
        assert retained_metadata(p) == expected, "Entry changed while hashing: "+str(p)
    finally:
        os.close(fd)
    return digest.hexdigest()

def allowed_git_path(relative, kind):
    if relative == ".":
        return kind == "directory"
    parts = relative.split("/")
    assert all(x and x not in (".","..") and not x.endswith(".lock") for x in parts)
    assert not any(x in ("worktrees","commondir","shallow","promisor") for x in parts)
    if kind == "directory":
        return (relative in ("objects","objects/info","objects/pack","refs","hooks","info","branches","logs")
                or bool(re.fullmatch(r"objects/[0-9a-f]{2}",relative))
                or (parts[0] in ("refs","logs") and bool(re.fullmatch(r"[A-Za-z0-9_.\-/]+",relative))))
    if relative in ("HEAD","config","description","packed-refs","FETCH_HEAD","info/exclude","info/refs",
                    "objects/info/packs","objects/info/commit-graph","objects/info/alternates","logs/HEAD"):
        return True
    return (bool(re.fullmatch(r"objects/[0-9a-f]{2}/[0-9a-f]{38}",relative))
            or bool(re.fullmatch(r"objects/pack/pack-[0-9a-f]{40}\.(?:pack|idx|rev|bitmap)",relative))
            or bool(re.fullmatch(r"hooks/[A-Za-z0-9-]+\.sample",relative))
            or (parts[0] == "refs" and len(parts)>1 and bool(re.fullmatch(r"[A-Za-z0-9_.\-/]+",relative)))
            or (relative.startswith("logs/refs/") and bool(re.fullmatch(r"[A-Za-z0-9_.\-/]+",relative))))

def inventory_bare(root):
    global tree_entry_count
    real_directory(root)
    rows = {}
    pending = [root]
    while pending:
        budget(4)
        path = pending.pop()
        tree_entry_count += 1
        assert tree_entry_count <= 8192, "Bounded total bare-tree entry limit; no truncated proof"
        relative = str(path.relative_to(root)) if path != root else "."
        item = retained_metadata(path)
        assert item["dev"] == root.lstat().st_dev
        assert allowed_git_path(relative,item["kind"]), "Unknown bare metadata: "+relative
        assert item["flags"] == 0 and not item["xattrs"], "Flags or extended metadata require separate preservation"
        assert item["mode"] & 0o022 == 0, "Group/world-writable candidate is outside closed cache custody"
        if item["kind"] == "file":
            assert item["links"] == 1, "Linked file is not an independently owned duplicate"
            if relative == "objects/info/alternates":
                assert item["bytes"] == 0, "Alternate object store prevents complete local preservation proof"
            item["sha256"] = hash_stream(path,item)
        else:
            children = []
            with os.scandir(path) as entries:
                for entry in entries:
                    budget(4)
                    assert len(children) + tree_entry_count < 8192, "Bounded flat-directory limit"
                    children.append(Path(entry.path))
            pending.extend(sorted(children,reverse=True))
        rows[relative] = item
    # The standard public ls ACL display is checked for every entry. Any ACL,
    # xattr or incomplete output refuses this repository; no chmod/chflags.
    ordered = [root if r=="." else root/r for r in sorted(rows)]
    for start in range(0,len(ordered),80):
        batch = ordered[start:start+80]
        rc,out,err = run_read(["/bin/ls","-lde"]+[str(p) for p in batch],maximum=3)
        assert rc == 0 and not err and len(out.splitlines()) == len(batch), "Incomplete ACL inventory"
        assert all(re.fullmatch(r"[d-][rwxStTs-]{9}",line.split()[0]) for line in out.splitlines()), "Extended ACL/metadata is not eligible"
    return rows

def assert_inventory_unchanged(root, rows, closing=False):
    current_names = set()
    pending = [root]
    while pending:
        assert time.monotonic()+3 < (deadline if closing else active_deadline), "Inventory recheck deadline"
        path = pending.pop()
        relative = str(path.relative_to(root)) if path != root else "."
        assert relative in rows, "New entry appeared after qualification"
        expected = {k:v for k,v in rows[relative].items() if k!="sha256"}
        assert retained_metadata(path) == expected, "Qualified entry changed: "+str(path)
        current_names.add(relative)
        if expected["kind"] == "directory":
            with os.scandir(path) as entries:
                for entry in entries:
                    assert time.monotonic()+3 < (deadline if closing else active_deadline), "Inventory recheck deadline"
                    assert len(pending)+len(current_names) <= 8192
                    pending.append(Path(entry.path))
    assert current_names == set(rows), "Qualified entry disappeared"

def git_read(repo, arguments, maximum=4):
    rc,out,err = run_read(["/usr/bin/git","--no-optional-locks","--git-dir",str(repo)]+arguments,maximum=maximum)
    assert rc == 0 and not err, "Original Git read failed: "+arguments[0]
    return out

def bare_contract(repo, origin, pin):
    assert git_read(repo,["rev-parse","--is-bare-repository"]).strip() == "true"
    assert git_read(repo,["rev-parse","--is-shallow-repository"]).strip() == "false"
    raw = git_read(repo,["config","--local","--no-includes","--null","--list"])
    config = {}
    for entry in raw.split("\0"):
        if not entry:
            continue
        key,value = entry.split("\n",1)
        assert key not in config, "Duplicate config key is not an original bare clone"
        config[key] = value
    allowed = {
        "core.repositoryformatversion":{"0"},"core.filemode":{"true"},"core.bare":{"true"},
        "core.ignorecase":{"true","false"},"core.precomposeunicode":{"true","false"},
        "core.logallrefupdates":{"false"},
        "core.symlinks":{"true"},"core.fsmonitor":{"false"},"core.longpaths":{"true"},
        "remote.origin.tagopt":{"--no-tags"},
        "remote.origin.url":{origin},"remote.origin.mirror":{"true"},
        "remote.origin.fetch":{"+refs/*:refs/*","+refs/heads/*:refs/remotes/origin/*"},
    }
    assert all(k in allowed and v in allowed[k] for k,v in config.items()), "Unknown/custom bare configuration"
    assert config.get("core.bare") == "true" and config.get("remote.origin.url") == origin
    assert git_read(repo,["rev-parse","--verify",pin+"^{commit}"]).strip() == pin
    refs_raw = git_read(repo,["for-each-ref","--format=%(refname)%00%(objectname)%00%(objecttype)"])
    assert len(refs_raw.encode()) <= 512*1024
    refs = {}
    for line in refs_raw.splitlines():
        name,oid,kind = line.split("\0")
        assert name not in refs and re.fullmatch(r"[0-9a-f]{40}",oid)
        refs[name] = {"object":oid,"type":kind}
    return {"origin":origin,"requiredPin":pin,"refs":refs,"configSHA256":sha(repo/"config"),
            "HEAD":(repo/"HEAD").read_text()}

def no_open_holders(path):
    rc,out,err = run_read(["/usr/sbin/lsof","-nP","-Fpn","+D",str(path)],maximum=5)
    assert rc == 1 and not out.strip() and not err.strip(), "An open holder or incomplete lsof scan prevents retirement"

def checkouts_and_borrowers(state, pins):
    by_identity = {p["identity"]:p for p in pins}
    by_url = {p["location"]:p for p in pins}
    assert len(by_url) == 20
    dependencies = state["object"]["dependencies"]
    assert state["version"] == 7 and isinstance(dependencies,list)
    declared = {}
    for item in dependencies:
        if item["packageRef"]["kind"] != "remoteSourceControl":
            continue
        ident = item["packageRef"]["identity"]
        pin = by_identity[ident]
        assert ident not in declared and item["packageRef"]["location"] == pin["location"]
        assert item["state"]["name"] == "sourceControlCheckout"
        assert item["state"]["checkoutState"]["revision"] == pin["state"]["revision"]
        name = item["subpath"]
        assert name == Path(name).name and name not in (".","..") and name
        declared[ident] = name
    assert set(declared) == set(by_identity) and len(declared) == 20
    files, roots, namespaces, nodes = {}, {}, {}, {}
    borrowed = {target[0]:[] for target in TARGETS}
    unknown = []
    source_objects = {str(SOURCE/"repositories"/t[1]/"objects"):t[0] for t in TARGETS}

    def keep_directory(path):
        real_directory(path)
        roots[str(path)] = {"exists":True,"metadata":retained_metadata(path)}

    def keep_file(path, maximum=128*1024):
        if not os.path.lexists(path):
            files[str(path)] = {"exists":False}
            return None
        info = retained_metadata(path)
        assert info["kind"] == "file" and info["bytes"] <= maximum
        files[str(path)] = {"exists":True,"metadata":info,"sha256":hash_stream(path,info)}
        return path.read_bytes()

    def add_object_store(gitdir, label):
        # An objects symlink itself is a borrower even without an alternates
        # file. Require actual canonical object/info directories before reads.
        objects = gitdir/"objects"
        keep_directory(objects)
        info = objects/"info"
        if os.path.lexists(info):
            keep_directory(info)
        else:
            roots[str(info)] = {"exists":False}
        for special in ("commondir","worktrees"):
            if os.path.lexists(gitdir/special):
                unknown.append({"owner":label,"reason":"Common directory or registered worktree requires separate borrower proof"})
        alternate = objects/"info/alternates"
        data = keep_file(alternate,64*1024)
        http_data = keep_file(objects/"info/http-alternates",64*1024)
        if http_data:
            unknown.append({"owner":label,"reason":"External HTTP alternate is outside these authenticated stores"})
        nodes[str(objects)] = {"owner":label,"alternates":[] if data is None else data.decode("utf-8").splitlines()}
        assert len(nodes) <= 60, "Original20 source/canonical/checkout graph bound"

    # Flat namespace enumeration is only to identify reverse borrowers from
    # the other original13 stores. No other objects are hashed or deleted.
    # Every name and public origin must join the authentic APP20; unknown
    # entries refuse the operation rather than expand its deletion scope.
    for base in (SOURCE,CANONICAL):
        folder = base/"repositories"
        real_directory(folder)
        names = []
        with os.scandir(folder) as entries:
            for entry in entries:
                budget()
                assert len(names) < 20, "Additional bare namespace member lacks original APP20 authority"
                names.append(entry.name)
        namespaces[str(folder)] = sorted(names)
        seen = set()
        for name in sorted(names):
            budget()
            repo = folder/name
            keep_directory(repo)
            config_bytes = keep_file(repo/"config")
            assert config_bytes is not None
            config = configparser.RawConfigParser(strict=True)
            config.read_string(config_bytes.decode("utf-8"))
            assert config.get("core","bare",fallback="").strip().lower() == "true"
            origin = config.get('remote "origin"',"url",fallback="").strip()
            assert origin in by_url, "Unrecognized bare origin is not a known APP20 borrower"
            pin = by_url[origin]
            ident = pin["identity"]
            assert ident not in seen, "Duplicate original identity in owned namespace"
            seen.add(ident)
            prefix = Path(urlsplit(origin).path).name
            if prefix.endswith(".git"):
                prefix = prefix[:-4]
            assert re.fullmatch(re.escape(prefix)+r"-[0-9a-f]{8}",name), "Bare basename/origin mismatch"
            add_object_store(repo,str(base.name)+":"+ident)

    checkout_root = SOURCE/"checkouts"
    real_directory(checkout_root)
    actual_names = set()
    with os.scandir(checkout_root) as entries:
        for item in entries:
            budget()
            assert len(actual_names) < 20
            actual_names.add(item.name)
    assert actual_names <= set(declared.values()), "Unrecorded checkout borrower"
    for ident,name in sorted(declared.items()):
        root = checkout_root/name
        if not os.path.lexists(root):
            roots[str(root)] = {"exists":False}
            continue
        keep_directory(root)
        gitdir = root/".git"
        keep_directory(gitdir)
        for rel in ("HEAD","config","index","packed-refs","commondir"):
            keep_file(gitdir/rel,32*1024*1024)
        add_object_store(gitdir,"checkout:"+ident)

    graph = {}
    for node,row in nodes.items():
        graph[node] = []
        for line in row["alternates"]:
            budget()
            if not line:
                continue
            target = Path(line)
            target = target if target.is_absolute() else Path(node)/target
            normalized = Path(os.path.normpath(str(target)))
            resolved = target.resolve()
            if normalized != resolved or str(resolved) not in nodes:
                unknown.append({"owner":row["owner"],"reason":"Alternate leaves authenticated real original20 stores or uses a symlink"})
            else:
                graph[node].append(str(resolved))
    # Reverse/transitive reachability: any other retained object store or
    # checkout reaching a candidate makes that candidate ineligible. We never
    # assume another candidate will also be deleted to make a dependency safe.
    for origin in graph:
        pending = list(graph[origin])
        visited = set()
        while pending:
            budget()
            target = pending.pop()
            if target in visited:
                continue
            visited.add(target)
            assert len(visited) <= 60
            if target == origin:
                unknown.append({"owner":nodes[origin]["owner"],"reason":"Alternate cycle"})
                continue
            if target in source_objects:
                ident = source_objects[target]
                if nodes[origin]["owner"] not in borrowed[ident]:
                    borrowed[ident].append(nodes[origin]["owner"])
            pending.extend(graph[target])
    return {"declaredCheckouts":declared,"namespaces":namespaces,"roots":roots,"files":files,
            "objectGraph":graph,"objectOwners":{p:r["owner"] for p,r in nodes.items()},
            "borrowers":borrowed,"unknown":unknown}

def verify_checkouts(proof, work_budget=True, retired=()):
    permitted = {str(SOURCE/"repositories"/t[1]) for t in TARGETS}
    assert set(retired) <= permitted
    def removed(path):
        return any(path == target or path.startswith(target+"/") for target in retired)
    def check_time():
        assert time.monotonic()+3 < (active_deadline if work_budget else deadline), "Borrower recheck deadline"
    for folder,expected_names in proof["namespaces"].items():
        check_time()
        names = set()
        with os.scandir(folder) as entries:
            for entry in entries:
                check_time()
                assert len(names) < 20
                names.add(entry.name)
        expected = {name for name in expected_names if str(Path(folder)/name) not in retired}
        assert names == expected, "Bare borrower namespace changed"
    for path,row in proof["roots"].items():
        check_time()
        p = Path(path)
        if removed(path) or not row["exists"]:
            assert not os.path.lexists(p), "Previously absent or retired borrower path appeared"
        else:
            assert retained_metadata(p) == row["metadata"], "Checkout/bare borrower identity changed"
    for path,row in proof["files"].items():
        check_time()
        p = Path(path)
        if removed(path) or not row["exists"]:
            assert not os.path.lexists(p), "Previously absent or retired Git metadata appeared"
        else:
            assert retained_metadata(p) == row["metadata"], "Checkout/bare borrower Git metadata changed"
            if work_budget:
                assert hash_stream(p,row["metadata"]) == row["sha256"], "Checkout/bare borrower bytes changed"

def verify_retention(record):
    # Worker already authenticated every source byte against canonical bytes.
    # Independent closer rechecks complete retained canonical metadata and exact
    # checkout/administrative identities under the same normal locks; it never
    # rereads a 737 MB pack through the inherited read_bytes helper.
    proof_name = record.get("retentionProof")
    if proof_name is None:
        assert not record.get("retired"), "Retirement without retained proof"
        return True
    proof_path = E/proof_name
    assert sha(proof_path) == record["retentionProofSHA256"]
    proof = json.loads(proof_path.read_bytes())
    verify_checkouts(proof["checkouts"],work_budget=False,retired=record.get("retired",[]))
    for item in proof["canonical"]:
        root = Path(item["root"])
        assert_inventory_unchanged(root,item["entries"],closing=True)
    for path in record.get("retired",[]):
        assert not os.path.lexists(path), "Retired source path reappeared"
    return True

def protected_unchanged():
    for path,expected in PROTECTED.items():
        p = Path(path)
        assert p.is_file() and not p.is_symlink() and p.resolve()==p
        assert sha(p) == expected, "Protected original input changed: "+path

def retire_qualified(root, entries):
    # stdlib fd-based safe rmtree, never shell rm/globs or modified flags.
    assert shutil.rmtree.avoids_symlink_attacks
    assert root.parent == SOURCE/"repositories" and root.name in {t[1] for t in TARGETS}
    assert root.resolve() == root and not root.is_symlink()
    assert_inventory_unchanged(root,entries)
    budget(12)
    shutil.rmtree(root)
    assert not os.path.lexists(root), "Exact source repository was not fully removed"


def close_worker():
    record = {"state":"CLOSURE_NOT_PROVEN","startedAt":now(),"samples":[]}
    held = []
    try:
        result = json.loads((E / "RESULT.json").read_bytes())
        entry = json.loads((E / "ENTRY.json").read_bytes())
        assert sha(__file__) == entry["scriptSHA256"]
        assert result["pid"] == entry["pid"] > 1
        assert result["pgid"] == entry["pgid"] == entry["pid"]
        assert result["normalLocksReleased"] is True
        assert result["allStartedChildrenReaped"] is True
        pids, groups = {entry["pid"]}, {entry["pgid"]}
        processes = sorted(E.glob("PROCESS-*.json"))
        assert len(processes) == len(result["commands"])
        for p in processes:
            started = json.loads(p.read_bytes())
            ended = json.loads((E / p.name.replace("PROCESS-","EXIT-")).read_bytes())
            assert started["pid"] > 1 and started["pgid"] == started["pid"]
            assert ended["pid"] == started["pid"] and ended["childReaped"] is True
            assert isinstance(ended["returncode"], int)
            pids.add(started["pid"]); groups.add(started["pgid"])
        assert len(list(E.glob("EXIT-*.json"))) == len(processes)
        held = acquire()
        assert [metadata(p) for p in LOCKS] == entry["lockMetadata"]
        for i in range(2):
            assert deadline - time.monotonic() > 3
            ps = subprocess.run(["/bin/ps","-axo","pid=,pgid="],
                                capture_output=True,text=True,timeout=2)
            assert ps.returncode == 0
            matching = []
            for line in ps.stdout.splitlines():
                a, b = map(int,line.split())
                if a in pids or b in groups:
                    matching.append({"pid":a,"pgid":b})
            record["samples"].append({"at":now(),"matched":matching})
            assert not matching
            if i == 0:
                time.sleep(1)
        current = {p:sha(p) if Path(p).is_file() and not Path(p).is_symlink() else None
                   for p in result.get("protectedHashes",{})}
        record["protectedFilesUnchanged"] = current == result.get("protectedHashes",{})
        assert record["protectedFilesUnchanged"]
        record["retainedCacheAndCheckoutMetadataUnchanged"] = verify_retention(result)
        record.update(state="PHYSICALLY_CLOSED",resultSHA256=sha(E/"RESULT.json"),
                      qualificationStatus=result["status"],pids=sorted(pids),
                      processGroups=sorted(groups),allNormalLocksAvailable=True,
                      nextPhaseAllocation=0,freeBytes=os.statvfs("/System/Volumes/Data").f_bavail *
                          os.statvfs("/System/Volumes/Data").f_frsize)
    except BaseException as error:
        record["error"] = repr(error)
    finally:
        for f in reversed(held):
            f.close()
        record["normalLocksReleased"] = True
        record["endedAt"] = now()
        save("PHYSICAL-CLOSURE.json",record)
        print(json.dumps(record),flush=True)
    return 0 if record["state"] == "PHYSICALLY_CLOSED" else 1


if "--close" in sys.argv:
    raise SystemExit(close_worker())

if os.getpgrp() != os.getpid():
    os.setsid()
assert os.getpgrp() == os.getpid()
E.mkdir(exist_ok=True)
assert not (E/"ENTRY.json").exists() and not (E/"RESULT.json").exists()
entry = {"pid":os.getpid(),"pgid":os.getpgrp(),"at":now(),"scriptSHA256":sha(__file__),
         "deadlineEpoch":DEADLINE_EPOCH,"lockMetadata":[metadata(p) for p in LOCKS]}
save("ENTRY.json",entry)
print(json.dumps({"entry":entry,"RAMGiB":0.5,"NEWBytes":16*1024**2}),flush=True)
result = {"status":"RETIREMENT_REFUSED","pid":os.getpid(),"pgid":os.getpgrp(),"startedAt":entry["at"],
          "commands":[],"protectedHashes":{},"candidates":[],"retired":[],"freeSpaceCredit":0,
          "nativeAcceptance":"NOT_RUN","canonicalCacheModified":False,"checkoutModified":False}
held = []
env = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
env.update(GIT_OPTIONAL_LOCKS="0",GIT_NO_LAZY_FETCH="1",GIT_CONFIG_NOSYSTEM="1",GIT_CONFIG_GLOBAL="/dev/null")
retention = None
try:
    for path in (ROOT,D,SOURCE,CANONICAL,SOURCE/"repositories",CANONICAL/"repositories"):
        real_directory(path)
    for path in LOCKS:
        assert path.resolve() == path and not path.is_symlink()
    held = acquire()
    assert [metadata(p) for p in LOCKS] == entry["lockMetadata"]
    peer_path = E/"PEER-JOIN.json"
    assert peer_path.is_file() and not peer_path.is_symlink() and sha(peer_path) == sys.argv[1]
    peer = json.loads(peer_path.read_bytes())
    assert 0 <= time.time()-peer["observedAtEpoch"] < 180
    assert time.time() <= peer["startByEpoch"]
    assert peer["ownRAMGiB"] == 0.5 and peer["ownNEWBytes"] == 16*1024**2
    assert peer["osDiskGiB"] >= 4 and peer["osRAMGiB"] >= 2.5
    assert peer["ordinaryDiskGiB"] >= 0.5 and peer["ordinaryRAMGiB"] >= 0.5
    assert peer["owner"] == "agent-0e80c0871bea4a80bdf397acc3a9c03c"
    assert peer["scope"] == "owned35bc-source-bare-retirement-01"
    assert peer["custodyReceipt"], "Existing closed owner/lease/normal-lock custody receipt is required"
    assert all(x["RAMGiB"]>=0 and x["NEWBytes"]>=0 and x["receipt"] for x in peer["actualPeers"])
    st = os.statvfs("/System/Volumes/Data")
    free = st.f_bavail*st.f_frsize
    need = (peer["osDiskGiB"]+peer["ordinaryDiskGiB"])*GIB+peer["ownNEWBytes"]+sum(x["NEWBytes"] for x in peer["actualPeers"])
    assert free >= need, ("disk",free,need)
    rc,pressure,_ = run_read(["/usr/sbin/sysctl","-n","kern.memorystatus_vm_pressure_level"])
    assert rc == 0 and pressure.strip() == "1"
    rc,vm,_ = run_read(["/usr/bin/vm_stat"])
    assert rc == 0
    page = int(re.search(r"page size of (\d+) bytes",vm).group(1))
    pages = {m.group(1):int(m.group(2)) for m in re.finditer(r"(?m)^([^:]+):\s+(\d+)\.",vm)}
    available = page*sum(pages[k] for k in ("Pages free","Pages inactive","Pages speculative"))
    ram = max(3.5,peer["osRAMGiB"]+peer["ordinaryRAMGiB"]+peer["ownRAMGiB"]+sum(x["RAMGiB"] for x in peer["actualPeers"]))*GIB
    result["capacity"] = {"freeBytesBefore":free,"requiredDiskBytes":int(need),
                          "availableRAMBytes":available,"requiredRAMBytes":int(ram),"pressure":1,
                          "peerSHA256":sha(peer_path)}
    assert available >= ram
    protected_unchanged()
    result["protectedHashes"] = dict(PROTECTED)
    plan = json.loads(PLAN.read_bytes())
    lease = json.loads(LEASE.read_bytes())
    assert plan["workspace"] == str(ROOT) and plan["sources"] == str(SOURCE) and plan["packages"] == str(CANONICAL)
    assert plan["job_key"] == "35bc46f414164281a2585ee3" and plan["package_key"] == "384e31e70e439aa2cde56b91"
    assert lease["state"] == "finished" and lease["derived"] == str(D)
    for key in ("workspace","project","profile","job_key","package_key","sources","packages"):
        if key in lease:
            assert lease[key] == plan[key]
    pins = json.loads(INPUT_LOCK.read_bytes())["pins"]
    assert len(pins) == 20 and len({p["identity"] for p in pins}) == 20
    pinmap = {p["identity"]:p for p in pins}
    for ident,name,url,pin in TARGETS:
        assert pinmap[ident]["location"] == url and pinmap[ident]["state"]["revision"] == pin
        assert pinmap[ident]["kind"] == "remoteSourceControl"
    checkout_proof = checkouts_and_borrowers(json.loads(STATE.read_bytes()),pins)
    save_proof("CHECKOUT-BORROWER-PROOF.json",checkout_proof)
    assert not checkout_proof["unknown"], "Unknown/transitive checkout borrower; preserve all candidates"
    qualified = []
    for ident,name,url,pin in TARGETS:
        item = {"identity":ident,"source":str(SOURCE/"repositories"/name),
                "canonical":str(CANONICAL/"repositories"/name),"status":"PRESERVED_UNQUALIFIED"}
        result["candidates"].append(item)
        try:
            budget(20)
            assert not checkout_proof["borrowers"][ident], "A preserved checkout borrows this source object store"
            source = Path(item["source"])
            canonical = Path(item["canonical"])
            assert source.exists() and canonical.exists(), "Missing exact source or retained counterpart"
            source_rows = inventory_bare(source)
            canonical_rows = inventory_bare(canonical)
            assert source_rows["."]["dev"] == canonical_rows["."]["dev"]
            assert source_rows["."]["ino"] != canonical_rows["."]["ino"]
            assert set(source_rows) <= set(canonical_rows), "Canonical repository lacks source metadata or objects"
            for relative,source_row in source_rows.items():
                kept = canonical_rows[relative]
                for key in ("kind","mode","uid","gid"):
                    assert source_row[key] == kept[key], "Canonical metadata differs: "+relative
                if source_row["kind"] == "file":
                    assert source_row["bytes"] == kept["bytes"] and source_row["sha256"] == kept["sha256"], "Unique source bytes: "+relative
                    assert (source_row["dev"],source_row["ino"]) != (kept["dev"],kept["ino"]), "Shared inode is not an independent duplicate"
            source_contract = bare_contract(source,url,pin)
            canonical_contract = bare_contract(canonical,url,pin)
            assert source_contract["HEAD"] == canonical_contract["HEAD"]
            assert all(canonical_contract["refs"].get(k)==v for k,v in source_contract["refs"].items()), "A source ref is not retained"
            # Connectivity validates references and the original required pin.
            # Complete streamed file equality above separately preserves ALL
            # loose and packed objects, including unreachable objects.
            rc,fsck_out,fsck_err = run_read(["/usr/bin/git","--no-optional-locks","--git-dir",str(canonical),
                                          "fsck","--connectivity-only","--no-reflogs"],maximum=12)
            assert rc == 0 and not fsck_err.strip(), "Canonical Git connectivity incomplete"
            no_open_holders(source)
            no_open_holders(canonical)
            proof = {"identity":ident,"source":str(source),"canonical":str(canonical),
                     "sourceEntries":source_rows,"canonicalEntries":canonical_rows,
                     "sourceContract":source_contract,"canonicalContract":canonical_contract,
                     "unreachableObjectPreservation":"Every source loose/packed object file has an identical full-byte retained canonical counterpart",
                     "sourceAllocatedFileBytes":sum(r["allocatedBytes"] for r in source_rows.values() if r["kind"]=="file"),
                     "canonicalConnectivityExit":rc,"canonicalConnectivityOutputSHA256":hashlib.sha256(fsck_out.encode()).hexdigest()}
            proof_name = "QUALIFIED-"+ident+".json"
            assert len(json.dumps(proof).encode()) <= 4*1024*1024
            save_proof(proof_name,proof)
            item.update(status="QUALIFIED_NOT_RETIRED",proof=proof_name,proofSHA256=sha(E/proof_name),
                        allocatedFileBytes=proof["sourceAllocatedFileBytes"])
            qualified.append((item,source_rows,canonical_rows))
        except BaseException as error:
            item["reason"] = repr(error)
    # Preserve proof before the first possible unlink. This is not admission
    # of unknown borrowers: original owner custody, all five locks, registered
    # worktrees, known checkout alternate graphs and holders must all be clear.
    retention = {"checkouts":checkout_proof,"canonical":[
        {"root":item["canonical"],"entries":canonical_rows} for item,_,canonical_rows in qualified]}
    assert len(json.dumps(retention).encode()) <= 4*1024*1024
    save_proof("RETENTION-PROOF.json",retention)
    result["retentionProof"] = "RETENTION-PROOF.json"
    result["retentionProofSHA256"] = sha(E/"RETENTION-PROOF.json")
    for item,source_rows,canonical_rows in qualified:
        try:
            budget(20)
            protected_unchanged()
            verify_checkouts(checkout_proof,retired=result["retired"])
            source,canonical = Path(item["source"]),Path(item["canonical"])
            assert_inventory_unchanged(canonical,canonical_rows)
            assert_inventory_unchanged(source,source_rows)
            no_open_holders(source)
            no_open_holders(canonical)
            save_proof("RETIRE-START-"+item["identity"]+".json",{"at":now(),"source":str(source),
                 "proofSHA256":item["proofSHA256"],"sourceRoot":source_rows["."],"canonicalRoot":canonical_rows["."]})
            retire_qualified(source,source_rows)
            result["retired"].append(str(source))
            item["status"] = "RETIRED"
            assert_inventory_unchanged(canonical,canonical_rows)
            save_proof("RETIRED-"+item["identity"]+".json",{"at":now(),"path":str(source),"absent":True,
                 "canonicalMetadataUnchanged":True,"bytesFreedClaimed":0})
        except BaseException as error:
            item["retirementError"] = repr(error)
            present = os.path.lexists(item["source"])
            item["sourcePresentAfterError"] = present
            if present:
                item["status"] = "PRESERVED_OR_PARTIALLY_REMOVED_SEE_ORIGINAL_TREE"
            else:
                item["status"] = "REMOVAL_OBSERVED_COMPLETE_POSTCHECK_FAILED"
                if item["source"] not in result["retired"]:
                    result["retired"].append(item["source"])
            # Actual absence is recorded even if interruption happened between
            # rmtree returning and retired.append. It is not a success claim.
            # Any mutation error stops subsequent deletions; no automatic retry.
            raise
    protected_unchanged()
    verify_checkouts(checkout_proof,retired=result["retired"])
    for item,_,canonical_rows in qualified:
        assert_inventory_unchanged(Path(item["canonical"]),canonical_rows)
    result["status"] = "RETIRED_ELIGIBLE_SUBSET" if result["retired"] else "NO_ELIGIBLE_REPOSITORY"
except BaseException as error:
    result["status"] = "RETIREMENT_INCOMPLETE" if result["retired"] or any("retirementError" in x for x in result["candidates"]) else "RETIREMENT_REFUSED"
    result["error"] = repr(error)
finally:
    for f in reversed(held):
        f.close()
    result["normalLocksReleased"] = True
    result["allStartedChildrenReaped"] = all(x.get("childReaped") is True for x in result["commands"])
    result["endedAt"] = now()
    st = os.statvfs("/System/Volumes/Data")
    result["freeBytesAfter"] = st.f_bavail*st.f_frsize
    result["observedVolumeDeltaBytes"] = result["freeBytesAfter"]-result.get("capacity",{}).get("freeBytesBefore",result["freeBytesAfter"])
    result["exclusiveAttributionClaimed"] = False
    result["mutations"] = "Only exact qualified source bare repositories and this operation's small receipts; no chmod/chflags, checkout/canonical/source/Products changes"
    save("RESULT.json",result)
    print(json.dumps({"status":result["status"],"error":result.get("error"),"retired":result["retired"],
                      "resultSHA256":sha(E/"RESULT.json"),"pid":result["pid"],"pgid":result["pgid"],
                      "normalLocksReleased":True,"nativeAcceptance":"NOT_RUN"}),flush=True)
raise SystemExit(0 if result["status"] in ("RETIRED_ELIGIBLE_SUBSET","NO_ELIGIBLE_REPOSITORY") else 1)
