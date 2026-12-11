"""Fixed-source fresh Products custody; no repair or adoption of the damaged copy."""
from pathlib import Path
import hashlib,json,os,stat,time

SOURCE='22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3'
TREE='b9f96d9a621b12306c191abe453993d93960984c'
B=Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36')
CURRENT=Path('/Users/m1/caches/managed/derived/2161a5230c399ca602d47aa6/Build/Products')
OLD=B/'evidence/mini8403-original-bft-runtime13/Products'
NEW=B/'evidence/mini8403-products13-fresh-custody-runtime01/Products'
FIXED='ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450'

def native(info):
    return (info.st_dev,info.st_ino,info.st_mode,info.st_uid,info.st_gid,
            info.st_nlink,info.st_size,info.st_mtime_ns,info.st_ctime_ns,
            getattr(info,'st_flags',0))

def read_bound(row,deadline):
    p=Path(row['path'])
    assert p.is_absolute() and p.is_relative_to(B/'evidence') and p.resolve(strict=True)==p
    assert time.monotonic()<deadline and type(row['bytes'])is int and 0<=row['bytes']<=20*1024**2
    before=native(p.lstat());parent=native(p.parent.lstat())
    assert stat.S_ISREG(before[2]) and before[3]in(0,501) and before[5]==1 and before[6]==row['bytes']
    fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC);parts=[];h=hashlib.sha256()
    try:
        assert native(os.fstat(fd))==before
        remaining=row['bytes']
        while remaining:
            assert time.monotonic()<deadline
            chunk=os.read(fd,min(65536,remaining))
            assert chunk
            remaining-=len(chunk);parts.append(chunk);h.update(chunk)
        assert os.read(fd,1)==b'' and native(os.fstat(fd))==before
    finally:
        os.close(fd)
    assert native(p.lstat())==before and native(p.parent.lstat())==parent
    assert h.hexdigest()==row['sha256']
    return json.loads(b''.join(parts))

def expected_current(plan,deadline):
    assert plan['schema']=='HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_PLAN_V1'
    assert plan['source']==SOURCE and plan['tree']==TREE
    recovery=plan['freshCustody']
    assert recovery['currentRoot']==str(CURRENT) and recovery['historicalPreservedRoot']==str(OLD)
    assert recovery['newPreservedRoot']==str(NEW) and NEW!=OLD and NEW!=CURRENT
    assert recovery['historicalCopyMutations']==0 and recovery['filesystemTimestampAdjustments']==0
    row=recovery['fixedCurrentManifest']
    assert row=={'path':str(B/'evidence/mini8403-products13-verification-diagnostic-runtime05/current-products.json'),
                 'sha256':FIXED,'bytes':6977823}
    expected=read_bound(row,deadline)
    assert expected['entries']==len(expected['records'])==18978
    assert expected['files']==16112 and expected['logicalBytes']==3278085369
    assert set(expected)=={'entries','files','logicalBytes','records'}
    closed=read_bound(recovery['failedUIClosure'],deadline)
    assert closed['status']=='ACTUAL_UI16_RUNTIME_FAILURE_CLOSED'
    assert closed['allRecordedGroupsClosed']is True and closed['allReaderGroupsClosed']is True
    assert closed['totalRecordedGroups']==5 and closed['totalRecordedStreams']==9
    assert closed['qualifiedCurrentCases']==0 and closed['productsGateQualified']is False
    comparison=read_bound(recovery['comparisonReadback'],deadline)
    assert comparison['status']=='COMPLETE_TWO_SAVED_PRESERVED_PRODUCTS_MANIFEST_COMPARISON_NO_CURRENT_QUERY'
    assert comparison['source']==SOURCE
    assert comparison['pairwiseComparison']['ref']==recovery['completeDifference']
    summary=comparison['summary']
    assert summary['recordedCurrentManifest']==row
    assert summary['currentSideEqualityPassedBySavedOriginalControlFlow']is True
    assert summary['historicalPreservedBaselineRetained']is True and summary['baselineMutation']is False
    pair=summary['pair']
    assert pair['missingPaths']==324 and pair['addedPaths']==0 and pair['changedPaths']==462
    assert pair['changedFieldCounts']=={'mtimeNs':462}
    assert pair['allSharedFileContentBytesAndSHAEqual']is True and pair['fullManifestEqual']is False
    proof=read_bound(recovery['comparisonClosure'],deadline)
    assert proof['readback']==recovery['comparisonReadback']
    assert proof['pairwiseComparison']==recovery['completeDifference']
    assert proof['allCommandGroupsClosed']is True and proof['groupCount']==1 and proof['streamCount']==2
    assert proof['raw']['exit_code']==0 and proof['raw']['termination']['owned_process_group_empty']is True
    return expected

class SourceDirectoryGuard:
    """Retain exact fresh source-root/parent descriptors across the original clone."""
    def __init__(self,path,deadline):
        self.path=Path(path);self.parent=self.path.parent;self.deadline=deadline;self.fds=[]
        assert self.path==CURRENT and time.monotonic()<deadline
        try:
            self.before={}
            for label,p in [('parent',self.parent),('source',self.path)]:
                assert p.resolve(strict=True)==p and not p.is_symlink()
                row=native(p.lstat())
                assert stat.S_ISDIR(row[2]) and row[3]==501
                fd=os.open(p,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
                self.fds.append((label,p,fd))
                assert native(os.fstat(fd))==row==native(p.lstat())
                self.before[label]=list(row)
            self.observe()
        except BaseException:
            self.close()
            raise
    def observe(self):
        assert time.monotonic()<self.deadline
        rows={}
        for label,p,fd in self.fds:
            assert p.resolve(strict=True)==p and not p.is_symlink()
            row=list(native(os.fstat(fd)))
            assert row==self.before[label]==list(native(p.lstat()))
            rows[label]=row
        assert set(rows)=={'parent','source'}
        return {'status':'FRESH_SOURCE_NAME_AND_DIRECTORY_FDS_STABLE','path':str(self.path),
                'parent':str(self.parent),'nativeRows':rows}
    def close(self):
        while self.fds:
            _,_,fd=self.fds.pop()
            os.close(fd)

class RuntimeRetention:
    """Own a fresh parent and retained keep marker; Products contains no marker."""
    def __init__(self,plan,manifest_sha,peer_sha,plan_sha,deadline):
        self.path=NEW.parent;self.parent=self.path.parent;self.deadline=deadline
        self.fds=[];self.keep_bytes=None;self.keep_native=None
        retention=plan['freshCustody']['retention']
        assert retention['newMarkerPath']==str(self.path/'.storage-keep')
        assert retention['newMarkersCreated']==1 and retention['newMarkersInsideProducts']==0
        old=retention['existingOuterKeep']
        assert old=={'path':str(B/'.storage-keep'),'sha256':'5a8847dcbf56baffae7ac503e9ad80cac70e53ca8b31cdf5d19c912b257fedc0','bytes':914}
        assert time.monotonic()<deadline
        p=Path(old['path']);before=native(p.lstat());parent=native(p.parent.lstat())
        assert p.resolve(strict=True)==p and stat.S_ISREG(before[2]) and before[3]==501 and before[5]==1 and before[6]==914
        fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC)
        try:
            assert native(os.fstat(fd))==before
            data=os.read(fd,915)
            assert len(data)==914 and os.read(fd,1)==b'' and hashlib.sha256(data).hexdigest()==old['sha256']
            assert native(os.fstat(fd))==before
        finally:
            os.close(fd)
        assert native(p.lstat())==before and native(p.parent.lstat())==parent
        self.outer_keep={'ref':old,'nativeIdentity':list(before)}
        try:
            assert self.parent==B/'evidence' and self.parent.resolve(strict=True)==self.parent
            parentfd=os.open(self.parent,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC)
            self.fds.append(('parent',self.parent,parentfd))
            parentrow=native(os.fstat(parentfd))
            assert stat.S_ISDIR(parentrow[2]) and parentrow[3]==501 and parentrow==native(self.parent.lstat())
            assert not os.path.lexists(self.path)
            os.mkdir(self.path.name,mode=0o700,dir_fd=parentfd)
            rootfd=os.open(self.path.name,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC,dir_fd=parentfd)
            self.fds.append(('root',self.path,rootfd))
            rootrow=native(os.fstat(rootfd))
            assert stat.S_ISDIR(rootrow[2]) and rootrow[3]==501 and stat.S_IMODE(rootrow[2])==0o700
            assert rootrow==native(os.stat(self.path.name,dir_fd=parentfd,follow_symlinks=False))
            self.identities={'parent':list(parentrow[:5]),'root':list(rootrow[:5])}
            marker={'owner':'/root/miniapps_release','conversation':'conv-8c41bf36fbf9486abf72060e38d617e3','source':SOURCE,
                    'root':str(self.path),'purpose':'Fresh whole Products clone custody; retain this parent and all partial evidence through original Mini UI/archive/TestFlight or explicit owner handoff',
                    'sourceManifestSHA256':manifest_sha,'sourcePeerSHA256':peer_sha,'planSHA256':plan_sha,
                    'newPreservedRoot':str(NEW),'historicalDamagedCopyMutated':False,
                    'activeOperationAuthority':'Original workspace exclusive lock and captured active-command STATE; marker is persistent retention, not a process lease',
                    'atUTC':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())}
            self.keep_bytes=(json.dumps(marker,indent=2,sort_keys=True)+'\n').encode()
            assert len(self.keep_bytes)<=4096
            keepfd=os.open('.storage-keep',os.O_RDWR|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC,0o600,dir_fd=rootfd)
            self.fds.append(('keep',self.path/'.storage-keep',keepfd))
            written=0
            while written<len(self.keep_bytes):
                assert time.monotonic()<deadline
                count=os.write(keepfd,self.keep_bytes[written:]);assert count>0;written+=count
            os.fsync(keepfd)
            self.keep_native=list(native(os.fstat(keepfd)))
            assert stat.S_ISREG(self.keep_native[2]) and self.keep_native[3]==501 and self.keep_native[5]==1 and self.keep_native[6]==len(self.keep_bytes)
            self.observe()
        except BaseException:
            self.close()
            raise
    def observe(self):
        assert time.monotonic()<self.deadline
        rows={}
        for label,p,fd in self.fds:
            assert p.resolve(strict=True)==p and not p.is_symlink()
            row=list(native(os.fstat(fd)))
            assert row==list(native(p.lstat()))
            if label=='keep':
                assert row==self.keep_native
                assert os.pread(fd,len(self.keep_bytes)+1,0)==self.keep_bytes
            else:
                assert row[:5]==self.identities[label]
            rows[label]=row
        assert set(rows)=={'parent','root','keep'}
        return {'status':'EXCLUSIVELY_CREATED_RUNTIME_PARENT_AND_PERSISTENT_KEEP_VERIFIED',
                'runtimeRoot':str(self.path),'nativeRows':rows,'existingOuterKeep':self.outer_keep,
                'keep':{'path':str(self.path/'.storage-keep'),'sha256':hashlib.sha256(self.keep_bytes).hexdigest(),'bytes':len(self.keep_bytes)},
                'ProductsMarkersCreated':0,'persistentMarkerRetainedOnSuccessAndFailure':True,
                'protectionLimit':'Only cleanup paths honoring retained ancestor-marker semantics; actor and universal protection remain unproved.'}
    def close(self):
        while self.fds:
            _,_,fd=self.fds.pop()
            os.close(fd)
