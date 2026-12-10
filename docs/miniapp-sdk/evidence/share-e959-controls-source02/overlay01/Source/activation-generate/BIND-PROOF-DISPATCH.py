"""GCP data-only binding of exact source and full proof bytes to the existing SSH-stdin script; never invokes it."""
from pathlib import Path
import argparse,base64,hashlib,json,os,shlex,stat
SOURCE_ROOT = Path('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/share-system-fixture-e959-apple-controls-source01/immutable02/Source/activation-generate')
SOURCE_SHA256 = 'b0951c240fe319c8d7c8d9222de31f0bde41ed7ed5a9322be239307b606894a6'
PREFIX_SHA256 = 'fd6556e8f80a66bb4a2cc5a9f5905faa2d7a415b2efa0e29b17d12c420a6d062'
PROOF_LIMIT = 2097152
DISPATCH_LIMIT = 4194304
ARGV_LIMIT=128*1024
FLAGS=['--new-config-base64','--new-config-sha256','--root-admission-sha256','--root-authority-base64','--activation-authority-sha256','--activation-authority-base64','--proofs-sha256','--peer-reserve-bytes','--peer-ledger-reference']
PYTHON='/opt/homebrew/opt/python@3.12/libexec/bin/python3'
ap=argparse.ArgumentParser();ap.add_argument('--binding-json',required=True);ap.add_argument('--output',required=True)
args=ap.parse_args()
binding=json.loads(Path(args.binding_json).read_bytes())
target=Path(args.output)
assert target.is_absolute() and target.parent.resolve(strict=True)==target.parent and not os.path.lexists(target)
assert str(target).startswith('/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3/')
assert binding['dataBindingAuthorizedByRoot'] is True and binding['dispatchAuthorizedByThisBinder'] is False
source=(SOURCE_ROOT/'ACTIVATE.py').read_bytes();prefix=(SOURCE_ROOT/'PROOF-STDIN-PREFIX.TEMPLATE.py').read_bytes()
assert hashlib.sha256(source).hexdigest()==SOURCE_SHA256 and hashlib.sha256(prefix).hexdigest()==PREFIX_SHA256
raw=Path(binding['proofBundlePath']).read_bytes()
assert 0<len(raw)<=PROOF_LIMIT and hashlib.sha256(raw).hexdigest()==binding['proofBundleSHA256']
proofs=json.loads(raw)
expected_roles={'stageClosure','stageRootAcceptance','qualificationRootAcceptance','manualRootAcceptance','peerLedger'}
assert isinstance(proofs,dict) and set(proofs)==expected_roles
for role,item in proofs.items():
 assert set(item)=={'sha256','base64'}
 proof=base64.b64decode(item['base64'],validate=True)
 assert 0<len(proof)<=(1024*1024 if role in ('stageClosure','generationClosure') else 65536) and hashlib.sha256(proof).hexdigest()==item['sha256']
 assert isinstance(json.loads(proof),dict)
argv=binding['activationArguments']
assert isinstance(argv,list) and len(argv)==18 and argv[::2]==FLAGS and all(isinstance(x,str) for x in argv)
assert sum(len(x.encode())+1 for x in [PYTHON,'-S','-B','-u','-',*argv])<=ARGV_LIMIT
assert argv[13]==binding['proofBundleSHA256'] and '--proofs-base64' not in argv
authority_raw=base64.b64decode(argv[11],validate=True)
assert 0<len(authority_raw)<=65536 and hashlib.sha256(authority_raw).hexdigest()==argv[9]
authority=json.loads(authority_raw)
assert authority['proofBundleSHA256']==binding['proofBundleSHA256']
assert authority['proofSHA256s']=={role:item['sha256'] for role,item in proofs.items()}
assert authority['authorized'] is True and authority['approved'] is True and authority['allPrerequisitesRootAccepted'] is True
assert authority['scope']=='SDK_ORIGINAL_GENERATE_CONFIG_ACTIVATION_ONLY'
assert authority['oldConfigSHA256']=='6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c'
assert authority['newConfigSHA256']==argv[3] and authority['generationAuthoritySHA256']==argv[5]
build_raw=base64.b64decode(argv[7],validate=True)
assert 0<len(build_raw)<=65536 and hashlib.sha256(build_raw).hexdigest()==argv[5]
build_authority=json.loads(build_raw)
assert build_authority['scope']=='SDK_ORIGINAL_GENERATE_ONLY'
assert build_authority['sourceCommit']=='1f1d8cdc7523b12baec3f85fc6c159535cb4e7b8'
new_config=base64.b64decode(argv[1],validate=True)
assert 0<len(new_config)<=16384 and hashlib.sha256(new_config).hexdigest()==argv[3]
replacements={
 b'_bound_proof_base64 = None':('_bound_proof_base64 = '+repr(base64.b64encode(raw).decode())).encode(),
 b'_bound_proof_sha256 = None':('_bound_proof_sha256 = '+repr(binding['proofBundleSHA256'])).encode(),
 b'_bound_proof_bytes = None':('_bound_proof_bytes = '+str(len(raw))).encode()}
bound=prefix
for old,new in replacements.items():
 assert bound.count(old)==1;bound=bound.replace(old,new)
reverse=bound
for old,new in reversed(list(replacements.items())):
 assert reverse.count(new)==1;reverse=reverse.replace(new,old)
assert reverse==prefix
marker='SDK_SHARE_GENERATE_EXACT_ACTIVATION_WITH_BOUND_PROOF'
assert marker.encode() not in source and marker.encode() not in bound
command='exec '+' '.join(shlex.quote(x) for x in [PYTHON,'-S','-B','-u','-',*argv])+" <<'"+marker+"'\n"
dispatch=command.encode()+bound+b'\n'+source+b'\n'+marker.encode()+b'\n'
assert len(dispatch)<=DISPATCH_LIMIT
source_start=len(command.encode())+len(bound)+1
assert dispatch[source_start:source_start+len(source)]==source
assert dispatch[source_start+len(source):]==b'\n'+marker.encode()+b'\n'
receipt={'status':'EXACT_DATA_BOUND_ONLY_NOT_DISPATCHED','sourcePath':str(SOURCE_ROOT/'ACTIVATE.py'),'sourceSHA256':SOURCE_SHA256,'sourceBytes':len(source),'prefixTemplateSHA256':PREFIX_SHA256,'boundPrefixSHA256':hashlib.sha256(bound).hexdigest(),'proofBundleSHA256':binding['proofBundleSHA256'],'proofBundleBytes':len(raw),'aggregateProofLimitBytes':PROOF_LIMIT,'individualProofLimitBytesByRole':{role:(1024*1024 if role in ('stageClosure','generationClosure') else 65536) for role in expected_roles},'kernelArgvBytes':sum(len(x.encode())+1 for x in [PYTHON,'-S','-B','-u','-',*argv]),'kernelArgvLimitBytes':ARGV_LIMIT,'proofPayloadCarriedInSSHStdin':True,'parserUnchanged':True,'dispatchSHA256':hashlib.sha256(dispatch).hexdigest(),'dispatchBytes':len(dispatch),'dispatchByteLimit':DISPATCH_LIMIT,'metadataBodySeconds':15,'transportOuterSeconds':45,'MacCalls':0,'dispatchAuthorized':False,'threePrefixLiteralInversesExact':True}
target.mkdir()
files={'PROOF-STDIN-PREFIX.py':bound,'DISPATCH.sh':dispatch,'BINDING-RECEIPT.json':(json.dumps(receipt,indent=2)+'\n').encode()}
for name,data in files.items():
 p=target/name;fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
 with os.fdopen(fd,'wb') as f:f.write(data)
 assert p.read_bytes()==data and stat.S_IMODE(p.lstat().st_mode)==0o644
print(json.dumps(receipt))
