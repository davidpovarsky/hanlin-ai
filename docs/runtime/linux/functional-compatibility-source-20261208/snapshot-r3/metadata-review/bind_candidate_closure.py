import datetime,hashlib,json
from pathlib import Path
root=Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81-r3');p=root/'closure-manifest.json';data=p.read_bytes();expected='0d36e42fde8f23e89ef7b3693280f6839f81179899cd9c1e95e3662208155c3d';sha=lambda b:hashlib.sha256(b).hexdigest();assert sha(data)==expected
m=json.loads(data);assert m['privateRoot']==str(root) and len(m['files'])==23
seen=set();total=0;writable=[]
for row in m['files']:
 rel=Path(row['path']);assert not rel.is_absolute() and '..' not in rel.parts and row['path'] not in seen;seen.add(row['path'])
 q=root/rel;assert q.is_file() and not q.is_symlink() and q.resolve().is_relative_to(root.resolve()) and q.stat().st_size==row['bytes']
 assert sha(q.read_bytes())==row['sha256'];total+=row['bytes']
 if q.stat().st_mode & 0o222:writable.append(row['path'])
assert total==18319729 and not writable
old=Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81');run=Path('/Users/m1/builds/hanlin-linux-compatibility-0804-ff770f81-r2');obs=Path('/Users/m1/builds/hanlin-linux-compatibility-index-drift-ff770f81-r2')
origin={
 'community/APKINDEX':obs/'APKINDEX','community/APKINDEX.tar.gz':run/'raw/cache-update-0.bin','community/DESCRIPTION':obs/'DESCRIPTION','community/authentication.json':obs/'observation.json','community/index.signature':obs/'index.signature','community/index.signed.gz':obs/'index.signed.gz','community/verify.stdout':obs/'verify.stdout','community/verify.stderr':obs/'verify.stderr',
 'comparison/catalog-invariance.json':obs/'catalog-invariance.json','comparison/full-index-delta.json':obs/'full-index-delta.json',
 'main/APKINDEX':old/'main/APKINDEX','main/APKINDEX.tar.gz':run/'raw/cache-update-1.bin','main/DESCRIPTION':old/'main/DESCRIPTION','main/authentication.json':old/'main/authentication.json',
 'original-update/apk-update.command.json':run/'raw/apk-update.command.json','original-update/apk-update.stdout':run/'raw/apk-update.stdout','original-update/apk-update.stderr':run/'raw/apk-update.stderr','original-update/cli.admission.json':run/'gates/cli.admission.json','original-update/indexes.request.json':run/'gates/indexes.request.json','original-update/inputs-before.json':run/'receipts/inputs-before.json',
 'trusted-rootfs-keys/alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub':old/'trusted-rootfs-keys/alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub','trusted-rootfs-keys/alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub':old/'trusted-rootfs-keys/alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub'}
bound=[]
for name,source in origin.items():
 b=(root/name).read_bytes();assert b==source.read_bytes();bound.append({'candidate':name,'originalPath':str(source),'bytes':len(b),'sha256':sha(b)})
resources=json.loads((run/'receipts/compatibility-runtime-resource-summary.json').read_text())
result={'schema':1,'status':'SELECTED_CANDIDATE_METADATA_BYTES_BOUND','reviewedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'candidateRoot':str(root),'closureManifestSHA256':expected,'selectedFiles':23,'selectedBytes':total,'writableSelectedFiles':writable,'exactCopiesBoundToRetainedOriginals':bound,'derivedSnapshotOriginSHA256':sha((root/'snapshot-origin.json').read_bytes()),'independentIndexReviewSHA256':'2e6b4c2a2bd591d6ad5c793ca91d5080c676e70bdc26739111c64947a4666787','hostGateStopReason':resources['caller_cancellation_callback_error'],'candidateExecuted':False,'newSignatureCommandExecuted':False,'packagePayloadsPresentInSelectedManifest':False,'promotionAllowed':False,'sourceOrSpecificationChangedByReviewer':False}
print(json.dumps(result,indent=2,sort_keys=True))