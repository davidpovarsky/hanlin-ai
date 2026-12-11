"""Authenticate the closed fresh Products custody and its named retention boundary.

Saved authority never grants live Products equality. The original caller still
performs both complete manifests, all critical-file checks and its source gates.
"""
from pathlib import Path
import hashlib,json,os,stat,time

B=Path('/Users/m1/builds/hanlin-miniapps-release-8c41bf36')
E=B/'evidence/mini8403-products13-fresh-custody-source01'
F=B/'evidence/mini8403-products13-fresh-custody-runtime01'
A=B/'evidence/mini8403-products13-fresh-custody01-actual-closure01'
SOURCE='22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3'
TREE='b9f96d9a621b12306c191abe453993d93960984c'
FIXED_SHA='ad0f88452bef01bd61374943237f457b0a39d17093f8456582f748b406856450'
FIXED_BYTES=6977823
SOURCE_MANIFEST={'path':str(E/'MANIFEST.json'),'sha256':'0e27650764724d4affa425e0b48c1b1b5e692086c99117e1cf1c7d5ae612f231','bytes':19778}
SOURCE_PLAN={'path':str(E/'PLAN.json'),'sha256':'4dbc21df156cea3139e4e4930bc9994fd7ab56f8c872e39ad8c7eb2a9d286b43','bytes':70303}
READER_SHA='938fd91961d7de032578c393df29c3fdb8c9c80ef3ab534dc1e386779ccaab29'
OUTER_KEEP={'path':str(B/'.storage-keep'),'sha256':'5a8847dcbf56baffae7ac503e9ad80cac70e53ca8b31cdf5d19c912b257fedc0','bytes':914}

def native(info):
    return (info.st_dev,info.st_ino,info.st_mode,info.st_uid,info.st_gid,
            info.st_nlink,info.st_size,info.st_mtime_ns,info.st_ctime_ns,
            getattr(info,'st_flags',0))

def saved_bytes(row,deadline):
    assert time.monotonic()<deadline and set(row)=={'path','sha256','bytes'}
    path=Path(row['path'])
    assert path.is_absolute() and path.is_relative_to(B/'evidence') and path.resolve(strict=True)==path
    before=native(path.lstat());parent=native(path.parent.lstat())
    assert stat.S_ISREG(before[2]) and before[3]==501 and before[5]==1
    assert type(row['bytes'])is int and before[6]==row['bytes'] and 0<=before[6]<=20*1024**2
    assert len(row['sha256'])==64 and all(c in '0123456789abcdef'for c in row['sha256'])
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC)
    try:
        assert native(os.fstat(fd))==before
        chunks=[];size=0;digest=hashlib.sha256()
        while size<before[6]:
            assert time.monotonic()<deadline
            part=os.read(fd,min(65536,before[6]-size));assert part
            size+=len(part);chunks.append(part);digest.update(part)
        assert not os.read(fd,1) and native(os.fstat(fd))==before and native(path.lstat())==before
        assert native(path.parent.lstat())==parent
    finally:os.close(fd)
    assert digest.hexdigest()==row['sha256']
    return b''.join(chunks)

def saved_object(row,deadline):
    value=json.loads(saved_bytes(row,deadline));assert isinstance(value,dict);return value

def authenticate_fresh_custody(authority_row,consumer_manifest_sha,consumer_peer_sha,prior,deadline):
    authority=saved_object(authority_row,deadline)
    assert authority_row['path']==str(A/'FRESH-PRODUCTS-CUSTODY-AUTHORITY.json')
    assert authority['schema']=='HANLIN_MINI_FRESH_COMPLETE_PRODUCTS_CUSTODY_AUTHORITY_V1'
    assert authority['status']=='ACTUAL_CLOSED_FRESH_COMPLETE_PRODUCTS_CUSTODY_AUTHORITY'
    assert authority['source']==SOURCE and authority['sourceManifest']==SOURCE_MANIFEST and authority['sourcePlan']==SOURCE_PLAN
    assert consumer_manifest_sha==SOURCE_MANIFEST['sha256']
    assert authority['sourcePeer']['path']==str(E/'REVIEW.json') and authority['sourcePeer']['sha256']==consumer_peer_sha
    manifest=saved_object(SOURCE_MANIFEST,deadline);peer=saved_object(authority['sourcePeer'],deadline);plan=saved_object(SOURCE_PLAN,deadline)
    assert manifest['source']==peer['source']==plan['source']==SOURCE and manifest['tree']==plan['tree']==TREE
    assert peer['status']=='SOURCE_PROCEDURE_PEER_PASS' and peer['sourceManifestSHA256']==consumer_manifest_sha
    for key in ('productsProducerSHA256','closedBuildGuardSHA256','productsAdmissionSHA256','darwinXattrsSHA256','currentCacheHelperSHA256','freshCustodyContractSHA256','planSHA256'):
        assert peer[key]==manifest[key]
    assert manifest['planSHA256']==SOURCE_PLAN['sha256']
    assert authority['fixedManifestSHA256']==FIXED_SHA and authority['fixedManifestBytes']==FIXED_BYTES
    assert authority['newRuntimeRoot']==str(F) and authority['newPreservedRoot']==str(F/'Products')
    assert authority['historicalDamagedRoot']==str(B/'evidence/mini8403-original-bft-runtime13/Products')
    assert authority['historicalDamagedCopyMutated']is False and authority['historicalStrictPreservedEqualityRestored']is False
    assert authority['newCloneOnly']is True and authority['newBuilds']==authority['newResolves']==authority['newUIInvocations']==0
    assert authority['allRecordedGroupsClosed']is True and authority['allReaderGroupsClosed']is True
    assert authority['actualClosure']['path']==str(A/'CLOSURE.json') and authority['actualReadback']['path']==str(A/'READBACK.json')
    closed=saved_object(authority['actualClosure'],deadline);readback=saved_object(authority['actualReadback'],deadline)
    assert closed['status']=='ACTUAL_FRESH_PRODUCTS13_CUSTODY_CLOSED' and closed['ProductsCustodyAccepted']is True
    assert closed['allOriginalCapturedGroupsClosed']is True and closed['readback']==authority['actualReadback']
    assert readback['status']=='ACTUAL_PRODUCTS13_SAVED_RECEIPTS_AND_MANIFESTS_AUTHENTICATED' and readback['ProductsCustodyAccepted']is True
    for key in ('source','manifest','peer','freshCustodyPlan','state','custody','savedFullManifests','freshRuntimeOwnership','freshSourcePhysicalBoundary','currentPackageCacheAuthority','currentCacheWitnesses'):
        assert closed[key]==readback[key]
    assert closed['source']==SOURCE and closed['manifest']==SOURCE_MANIFEST and closed['peer']==authority['sourcePeer'] and closed['freshCustodyPlan']==SOURCE_PLAN
    assert closed['state']==authority['creationState'] and closed['custody']==authority['custody']
    assert authority['creationState']['path']==str(F/'custody/STATE.json') and authority['custody']['path']==str(F/'PRODUCTS-CUSTODY.json')
    state=saved_object(authority['creationState'],deadline);custody=saved_object(authority['custody'],deadline)
    assert custody==prior and state['status']=='FIXED_CURRENT_PRODUCTS_NEW_NAMESPACE_CUSTODY_VERIFIED'
    assert state['source']==custody['source']==SOURCE and state['phase']=='custody'
    assert state['custodySHA256']==authority['custody']['sha256'] and state['producerSHA256']==manifest['productsProducerSHA256']
    assert state['allCommandGroupsClosed']is True and 'activeCommand'not in state and 'error'not in state
    assert state['newNativeBuildInvocations']==state['newTestInvocations']==state['newResolveInvocations']==0
    assert custody['status']=='ORIGINAL_PRODUCTS_APFS_CUSTODY_VERIFIED' and custody['allOwnGroupsClosed']is True
    assert custody['original']==plan['freshCustody']['currentRoot'] and custody['preserved']==str(F/'Products')
    assert custody['freshNamespaceRecovery']==state['freshCustodyContract']==plan['freshCustody']
    assert state['historicalPreservedTreeMutated']is False
    assert custody['historicalStrictPreservedEqualityRestored']is False and state['historicalStrictPreservedEqualityRestored']is False
    assert custody['cloneResult']['return_code']==0 and custody['cloneResult']['data_bytes_copied']==0
    assert custody['cloneResult']['events']['data_fallback_attempts']==custody['cloneResult']['events']['callback_errors']==0
    assert custody['cloneResult']['events']['deadline_abort']is False
    rows=authority['savedFullManifests']
    assert rows==closed['savedFullManifests'] and len(rows)==3
    for row,name in zip(rows,('full-products-before.json','full-products-source-after.json','full-products-preserved.json')):
        assert row=={'path':str(F/'custody'/name),'sha256':FIXED_SHA,'bytes':FIXED_BYTES}
    assert custody['fullProductsManifest']['path']==rows[0]['path'] and custody['fullProductsManifest']['sha256']==FIXED_SHA
    assert custody['sourceAfterManifestSHA256']==custody['preservedManifestSHA256']==FIXED_SHA
    assert custody['fullProductsManifest']['entries']==18978 and custody['fullProductsManifest']['files']==16112 and custody['fullProductsManifest']['logicalBytes']==3278085369
    assert authority['runtimeOwnership']==closed['freshRuntimeOwnership']==state['runtimeOwnershipAfter']
    assert authority['sourcePhysicalBoundary']==closed['freshSourcePhysicalBoundary']==state['sourcePhysicalBefore']==state['sourcePhysicalImmediatelyBeforeClone']==state['sourcePhysicalAfter']
    assert authority['currentPackageCacheAuthority']==closed['currentPackageCacheAuthority']==plan['currentPackageCacheAuthority']
    assert authority['currentCacheWitnesses']==closed['currentCacheWitnesses']==state['currentCacheWitnesses']==custody['currentCacheWitnesses']
    assert closed['nativeCloneInvoked']is True and closed['currentPhaseResourceAdmissionPassed']is True
    assert closed['currentSourceAndMarkersCheckedByOriginalProducer']is True and closed['rootExitCode']==0
    assert closed['capturedGroups']==len(closed['closedReceipts']) and closed['rawStreams']==2*closed['capturedGroups']
    assert all(row['recordedGroupEmpty']is True and row['raw']['exit_code']==0 and row['raw']['timed_out']is False and row['raw']['termination']['owned_process_group_empty']is True for row in closed['closedReceipts'])
    own=closed['ownReader']
    assert own['groupsClosed']==1 and own['streamsClosed']==2
    assert own['raw']['exit_code']==0 and own['raw']['timed_out']is False and own['raw']['timeout_seconds']==180
    assert own['raw']['termination']['owned_process_group_empty']is True
    assert own['raw']['argv'][2]==str(A/'read_actual_fresh_products_custody01.py')
    reader_row={'path':str(A/'read_actual_fresh_products_custody01.py'),'sha256':READER_SHA,'bytes':24498}
    saved_bytes(reader_row,deadline)
    return {'authorityRef':authority_row,'authority':authority,'custody':custody,'fixedManifest':rows[0],'recordedRuntimeOwnership':authority['runtimeOwnership'],'recordedSourcePhysicalBoundary':authority['sourcePhysicalBoundary'],'liveProductsEqualityGranted':False}

def require_fresh_runtime_ownership(context,deadline):
    assert time.monotonic()<deadline
    expected=context['recordedRuntimeOwnership']
    assert expected['status']=='EXCLUSIVELY_CREATED_RUNTIME_PARENT_AND_PERSISTENT_KEEP_VERIFIED' and expected['runtimeRoot']==str(F)
    assert expected['persistentMarkerRetainedOnSuccessAndFailure']is True and expected['ProductsMarkersCreated']==0
    assert expected['existingOuterKeep']['ref']==OUTER_KEEP
    assert expected['keep']['path']==str(F/'.storage-keep') and 0<expected['keep']['bytes']<=4096
    assert F.resolve(strict=True)==F and F.parent.resolve(strict=True)==F.parent
    fds=[];observed={}
    try:
        for key,path in (('parent',F.parent),('root',F),('keep',F/'.storage-keep')):
            before=native(path.lstat())
            assert before[3]==501 and list(before[:5])==expected['nativeRows'][key][:5]
            if key=='keep':
                assert stat.S_ISREG(before[2]) and before[5]==1 and list(before)==expected['nativeRows'][key]
                flags=os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC
            else:
                assert stat.S_ISDIR(before[2]);flags=os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW|os.O_CLOEXEC
            fd=os.open(path,flags);fds.append((fd,path,before))
            assert native(os.fstat(fd))==before
            observed[key]=list(before)
            if key=='keep':
                raw=os.read(fd,expected['keep']['bytes']+1)
                assert len(raw)==expected['keep']['bytes'] and not os.read(fd,1)
                assert hashlib.sha256(raw).hexdigest()==expected['keep']['sha256']
                marker=json.loads(raw)
                assert marker['owner']=='/root/miniapps_release' and marker['source']==SOURCE and marker['root']==str(F)
        outer=Path(OUTER_KEEP['path']);before=native(outer.lstat())
        assert stat.S_ISREG(before[2]) and before[3]==501 and before[5]==1 and before[6]==OUTER_KEEP['bytes']
        fd=os.open(outer,os.O_RDONLY|os.O_NOFOLLOW|os.O_CLOEXEC);fds.append((fd,outer,before))
        assert native(os.fstat(fd))==before
        raw=os.read(fd,OUTER_KEEP['bytes']+1)
        assert len(raw)==OUTER_KEEP['bytes'] and not os.read(fd,1) and hashlib.sha256(raw).hexdigest()==OUTER_KEEP['sha256']
        for fd,path,before in fds:
            assert native(os.fstat(fd))==before and native(path.lstat())==before
    finally:
        for fd,_,_ in reversed(fds):os.close(fd)
    assert time.monotonic()<deadline
    return {'status':'CURRENT_FRESH_CUSTODY_PARENT_AND_KEEP_VERIFIED','authority':context['authorityRef'],'runtimeRoot':str(F),'nativeRows':observed,'keep':expected['keep'],'existingOuterKeep':OUTER_KEEP,'ProductsPayloadRead':False,'ProductsEqualityGranted':False,'timestampWrites':0}

class FreshPreservedDirectoryGuard:
    """Retain exact fresh source-root/parent descriptors across the original clone."""
    def __init__(self,path,deadline):
        self.path=Path(path);self.parent=self.path.parent;self.deadline=deadline;self.fds=[]
        assert self.path==F/'Products' and time.monotonic()<deadline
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
