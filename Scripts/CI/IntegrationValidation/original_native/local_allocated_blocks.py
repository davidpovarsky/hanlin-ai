#!/usr/bin/env python3
"""Sample allocated blocks without following links; report vanished owned test paths."""
from pathlib import Path
import argparse, errno, json, os, stat, sys, time

def sample(roots, volatile, seconds):
    deadline=time.monotonic()+seconds
    seen=set()
    visited=0
    transient=[]
    transient_count=0
    def check():
        if time.monotonic()>=deadline:
            raise TimeoutError("Allocated-block sampling deadline reached")
    def vanished(path, error):
        nonlocal transient_count
        if error.errno!=errno.ENOENT or not any(path!=v and path.is_relative_to(v) for v in volatile):
            raise error
        transient_count+=1
        if len(transient)>=10000:
            raise RuntimeError("Finite volatile-path inventory exceeded")
        transient.append({"path":str(path),"event":"ENOENT-after-directory-enumeration"})
    def count(st):
        key=(st.st_dev,st.st_ino)
        if not stat.S_ISDIR(st.st_mode) and st.st_nlink>1:
            if key in seen:
                return 0
            seen.add(key)
        return st.st_blocks*512
    def walk(fd, path, depth=0):
        nonlocal visited
        check()
        if depth>256:
            raise RuntimeError("Unexpected allocation traversal depth")
        total=count(os.fstat(fd))
        with os.scandir(fd) as entries:
            for entry in entries:
                visited+=1
                if visited%128==0:
                    check()
                p=path/entry.name
                try:
                    st=os.stat(entry.name,dir_fd=fd,follow_symlinks=False)
                except OSError as error:
                    vanished(p,error)
                    continue
                if stat.S_ISDIR(st.st_mode):
                    try:
                        child=os.open(entry.name,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=fd)
                    except OSError as error:
                        vanished(p,error)
                        continue
                    try:
                        actual=os.fstat(child)
                        if (actual.st_dev,actual.st_ino)!=(st.st_dev,st.st_ino):
                            raise RuntimeError("Directory identity changed during allocation sample: "+str(p))
                        total+=walk(child,p,depth+1)
                    finally:
                        os.close(child)
                else:
                    total+=count(st)
        return total
    rows=[]
    for root in roots:
        if not root.is_absolute() or root.resolve()!=root or not root.is_dir() or root.is_symlink():
            raise RuntimeError("Unexpected allocation root: "+str(root))
        before=os.stat(root,follow_symlinks=False)
        fd=os.open(root,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
        try:
            actual=os.fstat(fd)
            if (actual.st_dev,actual.st_ino)!=(before.st_dev,before.st_ino):
                raise RuntimeError("Root identity changed during allocation sample: "+str(root))
            allocated=walk(fd,root)
        finally:
            os.close(fd)
        rows.append({"path":str(root),"allocatedBytes":allocated})
    check()
    return {"method":"descriptor-relative-lstat-allocated-blocks","roots":rows,
            "totalAllocatedBytes":sum(r["allocatedBytes"] for r in rows),
            "visitedEntries":visited,"multiplyLinkedInodes":len(seen),
            "knownVolatileENOENTCount":transient_count,"knownVolatileENOENTExamples":transient,
            "unknownErrorsAccepted":False,"symlinksFollowed":False,"atomicSnapshotClaimed":False}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",action="append",required=True)
    p.add_argument("--volatile-root",action="append",required=True)
    p.add_argument("--deadline-seconds",type=float,default=20)
    a=p.parse_args()
    if not 0<a.deadline_seconds<=25:
        raise RuntimeError("Invalid finite sampling deadline")
    roots=[Path(x) for x in a.root]
    if len(roots)!=len(set(roots)) or len(roots)>4 or any(x!=y and x.is_relative_to(y) for x in roots for y in roots):
        raise RuntimeError("Invalid allocation root set")
    volatile=[Path(x) for x in a.volatile_root]
    if len(volatile)>2 or len(volatile)!=len(set(volatile)) or any(not v.is_absolute() or v.resolve()!=v or not v.is_dir() or v.is_symlink() or not any(v.is_relative_to(x) for x in roots) for v in volatile):
        raise RuntimeError("Unexpected volatile test root")
    print(json.dumps(sample(roots,volatile,a.deadline_seconds),sort_keys=True))
    return 0

if __name__=="__main__":
    raise SystemExit(main())
