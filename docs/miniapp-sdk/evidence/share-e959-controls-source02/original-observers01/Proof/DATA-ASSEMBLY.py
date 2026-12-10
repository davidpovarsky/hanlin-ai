# Source-only data construction; no candidate import, runtime, Mac call or file write.

import ast,datetime,difflib,hashlib,json,os,resource,signal,stat
from pathlib import Path
resource.setrlimit(resource.RLIMIT_AS,(128*1024**2,128*1024**2))
signal.alarm(45)
H=Path("/mnt/development/projects/evidence/hanlin-fullhost-response-native-3be487f3")
F=H/"share-system-fixture-e959-apple-controls-source01/immutable01"
sources={
 "stage":(H/"sdk-b4c-native-poststage-observer-source01/OBSERVE.py","4232dfa570e42935af753fa177835d0697c48631ef753b28bc8861a5376329cd"),
 "generation":(H/"sdk-b4c-post-generation-observer-source01/OBSERVE.py","39c7752605cecd4b3109ee55e4aff10f6c82966897ec2476687a48dcebac08ac"),
 "contract":(F/"Source/controller/qualification_contract.py","f2fd3e1d7a4c47ccbd37055274c6cc5d8e5e17ccffd6f6357890cf4aea9f653f"),
 "controller":(F/"Source/controller/run_native.py","5a043e94ae67ce85a3dbef2b1e8382871ecc1815c19a4f47b432663a3291060e"),
 "activation":(F/"Source/activation-generate/ACTIVATE.py","598799305fa55cbb298de43c69d2b7af6884bd7d46c995ce9fee98940bd26acc"),
 "config":(F/"Source/controller/RUN_CONFIG.json","6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c"),
 "sourceManifest":(F/"Metadata/SOURCE-MANIFEST.json","a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8"),
 "controlManifest":(F/"Metadata/CONTROLLER-MANIFEST.json","48ae20a1b4aec50023cdfe60b38995d313efcd42245dfec1269ce0409c1f314a"),
}
def digest(b):return hashlib.sha256(b).hexdigest()
original={};origins={}
for role,(path,want) in sources.items():
 before=path.lstat();b=path.read_bytes();after=path.lstat()
 assert stat.S_ISREG(before.st_mode)
 assert (before.st_dev,before.st_ino,before.st_size,before.st_mtime_ns)==(after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns)
 if want:assert digest(b)==want or (len(want)==8 and digest(b).startswith(want)),(role,digest(b),want)
 original[role]=b.decode()
 origins[role]={"path":str(path),"bytes":len(b),"sha256":digest(b),"mode":stat.S_IMODE(before.st_mode)}
def fn(text,name):
 ns=[n for n in ast.parse(text).body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and n.name==name]
 assert len(ns)==1,(name,len(ns))
 n=ns[0];return "".join(text.splitlines(keepends=True)[n.lineno-1:n.end_lineno])+"\n"
def definition_region(text,first,last):
 ls=text.splitlines(keepends=True);tree=ast.parse(text)
 def assignment(name):
  rows=[n for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id==name for t in n.targets)]
  assert len(rows)==1,name
  return rows[0]
 a=assignment(first);z=assignment(last);return "".join(ls[a.lineno-1:z.end_lineno])
header=definition_region(original["contract"],"ROOT","PIN")
changes={k:[] for k in ("stage","generation")}
current={k:original[k] for k in changes}
def rep(role,old,new,label,expected=1):
 assert old!=new
 count=current[role].count(old);assert count==expected,(role,label,count,expected)
 current[role]=current[role].replace(old,new)
 changes[role].append({"label":label,"old":old,"new":new,"count":expected})
def assign(role,name,new):
 ls=current[role].splitlines(keepends=True)
 rows=[n for n in ast.parse(current[role]).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id==name for t in n.targets)]
 assert len(rows)==1,(role,name)
 n=rows[0];old="".join(ls[n.lineno-1:n.end_lineno])
 rep(role,old,name+" = "+new+"\n","literal:"+name)
M="/Users/m1/builds/shortcuts-share-e959-1f1-3be487f3"
U="/Users/m1/sentinelx/uploads/shortcuts-share-e959-1f1-3be487f3/stage01"
manifest_row='{"path":"SOURCE-MANIFEST.json","bytes":599897,"sha256":"a1ba4a041fe800acf4c52333139c652ad04d70529eaf78837b737890b38946b8","mode":0o644}'
control_row='{"path":"CONTROLLER-MANIFEST.json","bytes":2106,"sha256":"959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e","mode":0o644}'
qualification_sha="6617fc666500920327283438ae1f2c4c59bf5f905abf58403ac41d118ceab46e"
qualification_root="cf9e7c4f2cd5588ffb20726763079636b7faed2b96e82ed654bd7ca95e9b5371"
qrow='{"path":"admission/INSTALLED-QUALIFICATION.json","bytes":5523,"sha256":'+repr(qualification_sha)+',"mode":0o644}'
archive_rows='''[
 {"path":"SHARE-HOST-SOURCES.tar.gz","bytes":85267,"sha256":"f519063af10d0e98fec6181fd4d270176ea06bbd8fbd0eb816ef3e9b6ede54ff","mode":0o644},
 {"path":"HANLIN-SELECTED-PROFILE.tar.gz","bytes":17536936,"sha256":"9b79d7e17d066fa132dbef83723d2e727c59b59fcd6c5ae19fed588958c0a8d5","mode":0o644},
 {"path":"CONTROLLER-PACKET.tar.gz","bytes":None,"sha256":None,"mode":0o644},
]'''
output_paths=json.loads(original["config"])["newGeneratedOutputRoots"]
output_list=repr(output_paths)
for role in current:
 rep(role,definition_region(current[role],"ROOT","PIN"),header,"qualified-current-header")
 assign(role,"OUTPUT_LIMIT","1024 * 1024")
 assign(role,"HOSTNAME",repr("b9c3396a-d75c-4700-870e-9cb7387c97ae"))
 assign(role,"SOURCE_MANIFEST_ROW",manifest_row)
 assign(role,"CONTROL_MANIFEST_ROW",control_row)
 assign(role,"QUALIFICATION_ROW",qrow)
 assign(role,"QUALIFICATION_ROOT_SHA",repr(qualification_root))
for name in ("STAGE_SOURCE_SHA","UPLOAD_SOURCE_SHA","AUTHORITY_SHA","AUTHORITY_BYTES","LEDGER_SHA","LEDGER_REFERENCE"):
 assign("stage",name,"None")
assign("stage","QUALIFICATION_SHA",repr(qualification_sha))
assign("stage","QUALIFIER_KNOWN_CLOSURE_SHA",repr("a81e48b7d48d4da7212c70228ff265014e3f2ce7733bed258f43ebd596768b0d"))
assign("stage","CONFIG_SHA",repr("6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c"))
assign("stage","PIN_SHA",repr("df2c409a16c6ed7eb623203aaed55b170ff9bb7111e137681c874928b367975e"))
assign("stage","ARCHIVE_ROWS","tuple("+archive_rows+")")
# Preserve original helper and observer bodies; these are exact namespace/count/role joins.
sreps=[
 ("SDK_ORIGINAL44_SOURCE_AND_INERT_GENERATION_CONTROL_MATERIALIZATION_ONLY","SDK_SELECTED_SHARE_SOURCE_AND_INERT_GENERATION_CONTROL_MATERIALIZATION_ONLY",1),
 ("SDK_FIXED_TWO_ARCHIVE_UPLOAD_ONLY","SDK_FIXED_THREE_ARCHIVE_UPLOAD_ONLY",1),
 ('{"files":44, "sourceBytes":268818, "immutableFiles":44}','{"files":1257, "sourceBytes":38073635, "immutableFiles":1257}',1),
 ('["Examples/ActionsLab/Generated", "Examples/ActionsLab/iTorahActionsLab.xcodeproj"]',output_list,2),
 ('len(source["files"]) == 44','len(source["files"]) == 1257',1),
 ('len(control["files"]) == 6 and control["totalBytes"] == 46062','len(control["files"]) == 7 and control["totalBytes"] == 650752',1),
 ('rows = [{**row, "path":"source/" + row["path"]} for row in source["files"]] + control["files"]','rows = [dict(row) for row in source["files"]] + control["files"]',1),
 ('rows += [SOURCE_MANIFEST_ROW, CONTROL_MANIFEST_ROW, QUALIFICATION_ROW, AUTHORITY_ROW]','rows += [CONTROL_MANIFEST_ROW, QUALIFICATION_ROW, AUTHORITY_ROW]',1),
 ('len(rows) == 54 and len({x["path"] for x in rows}) == 54','len(rows) == 1267 and len({x["path"] for x in rows}) == 1267',1),
 ('len({x["path"].casefold() for x in rows}) == 54','len({x["path"].casefold() for x in rows}) == 1267',1),
 ('sum(x["bytes"] for x in source["files"]) == 268818 and sum(x["bytes"] for x in control["files"]) == 46062','sum(x["bytes"] for x in source["files"]) == 38073635 and sum(x["bytes"] for x in control["files"]) == 650752',1),
 ('row["bytes"] == 3244','row["bytes"] == 3913',1),
 ('assert cfg["phases"] == {"generate":{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}}',
  'assert cfg["phases"] == {"generate":{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None},"overlay":{"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}}',1),
 ('len(PIN) == 299','len(PIN) == 291',1),
 ('absent = [ROOT / "execution-generate01", ROOT / "admission/MANUAL-CONTEXT.json"]','absent = [ROOT / "execution-generate01", ROOT / "execution-overlay01", ROOT / "admission/MANUAL-CONTEXT.json"]',1),
 ('absent += [SOURCE / name for name in cfg["newGeneratedOutputRoots"]]','absent += [ROOT / name for name in cfg["newGeneratedOutputRoots"]]',1),
 ('TWO_EXACT_SDK_ARCHIVES_UPLOADED_STAGE_NOT_STARTED','THREE_EXACT_SHARE_ARCHIVES_UPLOADED_STAGE_NOT_STARTED',1),
 ('len(written) == 2','len(written) == 3',1),
 ('bothOriginalUploadIdentitiesPreservedAfterRename','allThreeOriginalUploadIdentitiesPreservedAfterRename',1),
 ('len(expected) == 57','len(expected) == 1271',1),
 ('allocated <= 16 * 1024**2','allocated <= 64 * 1024**2',1),
 ('"fileCount": 57, "payloadCount": 54, "retainedArchiveCount": 2','"fileCount": 1271, "payloadCount": 1267, "retainedArchiveCount": 3',1),
 ('"ownStageCapBytes": 16 * 1024**2','"ownStageCapBytes": 64 * 1024**2',1),
 ('materialization["controlPacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]','materialization["controlPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"]',1),
 ('materialization["stageCapBytes"] == 16 * 1024**2','materialization["stageCapBytes"] == 64 * 1024**2',1),
 ('materialization["verifiedWrittenFiles"] == 54','materialization["verifiedWrittenFiles"] == 1267',1),
 ('("all44OriginalInputRowsExact", "allFiveControllerAndOnePinRowsExact", "frozenPhaseFlagsRemainFalse", "generatedOutputRootsRemainAbsent", "targetCreated", "archiveMovedIntoOwnedRoot", "sourceDirectoryMaterialized")',
  '("all1257SelectedInputRowsExact", "allFiveControlsPinAndSourceManifestRowsExact", "frozenPhaseFlagsRemainFalse", "generatedOutputRootsRemainAbsent", "targetCreated", "archiveMovedIntoOwnedRoot", "profileArchiveMovedIntoOwnedRoot", "sourceDirectoryMaterialized")',1),
 ('materialization["observedPeakAllocatedBytes"] <= 16 * 1024**2','materialization["observedPeakAllocatedBytes"] <= 64 * 1024**2',1),
 ('materialization["allocatedBytesBeforeReceipt"] <= 16 * 1024**2','materialization["allocatedBytesBeforeReceipt"] <= 64 * 1024**2',1),
 ('for receipt, first_name, second_name, post_name in ((materialization, "first", "second", "postflight"), (uploaded["preflight"], "first", "second", None)):',
  'for receipt, first_name, second_name, post_name, own_cap in ((materialization, "first", "second", "postflight", 64 * 1024**2), (uploaded["preflight"], "first", "second", None, 32 * 1024**2)):',1),
 ('materialization["peerReserveBytes"] + 4 * 1024**3 + 16 * 1024**2','materialization["peerReserveBytes"] + 4 * 1024**3 + own_cap',1),
 ('uploaded["ownAllocatedBytes"] <= 16 * 1024**2','uploaded["ownAllocatedBytes"] <= 32 * 1024**2',1),
 ('"verifiedWrittenFiles": 54','"verifiedWrittenFiles": 1267',1),
 ('"SDK_ORIGINAL44_STAGE_ONLY"','"SDK_SELECTED_SHARE_STAGE_ONLY"',1),
 ('authority["controllerPacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]','authority["controllerPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"]',1),
 ('"54 source/controller/admission identities changed during observation"','"1267 source/controller/admission identities changed during observation"',1),
 ('all54RowsStableBeforeAfter','all1267RowsStableBeforeAfter',2),
 ('len(record.get("payloadRows", [])) == 54','len(record.get("payloadRows", [])) == 1267',1),
 ('SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_54_INPUTS_VERIFIED','SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_1267_INPUTS_VERIFIED',2),
 ('All 54 immutable payloads, two retained archives','All 1267 immutable payloads, three retained archives',1),
]
for i,(old,new,count) in enumerate(sreps):rep("stage",old,new,"stage-data-%02d"%i,count)
# Bind the third archive to the same materialization/Root authority alongside original first/control joins.
rep("stage",'    assert materialization["controlPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and materialization["controlManifestSHA256"] == CONTROL_MANIFEST_ROW["sha256"]\n',
 '    assert materialization["controlPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and materialization["controlManifestSHA256"] == CONTROL_MANIFEST_ROW["sha256"]\n    assert materialization["profilePacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]\n',"stage-profile-receipt")
rep("stage",'                assert authority["controllerPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and authority["controllerConfigSHA256"] == CONFIG_SHA\n',
 '                assert authority["controllerPacketSHA256"] == ARCHIVE_ROWS[2]["sha256"] and authority["controllerConfigSHA256"] == CONFIG_SHA\n                assert authority["profilePacketSHA256"] == ARCHIVE_ROWS[1]["sha256"]\n',"stage-profile-authority")
# First-generation observer; exact current activation order and current original verifier bodies.
assign("generation","OLD_CONFIG_SHA",repr("6194c327fa3778789c2159ba0a06cac88f4dba4e43c1e410853911f9cae2969c"))
assign("generation","OLD_CONFIG_BYTES","3913")
assign("generation","STAGE_ROW",'{"path":"MATERIALIZATION.json","bytes":None,"sha256":None,"mode":0o644}')
assign("generation","STAGE_AUTHORITY_ROW",'{"path":"admission/STAGE-AUTHORITY.json","bytes":None,"sha256":None,"mode":0o644}')
assign("generation","ARCHIVES",archive_rows)
for name in ("STAGE_CLOSURE_SHA","STAGE_ROOT_SHA","MANUAL_RECEIPT_SHA","CAS_SOURCE_SHA","ACTIVE_CONFIG_SHA","LAUNCH_SOURCE_SHA","PRIOR_OBSERVATION_SHA","PRIOR_ACCEPTANCE_SHA"):
 assign("generation",name,"None")
assign("generation","RUNNER_SHA",repr("5a043e94ae67ce85a3dbef2b1e8382871ecc1815c19a4f47b432663a3291060e"))
rep("generation",fn(current["generation"],"verify_manual_context"),fn(original["contract"],"verify_manual_context"),"reuse-current-manual-contract")
rep("generation",fn(current["generation"],"protected_rows"),fn(original["activation"],"protected_rows"),"reuse-current-ordered-protected-rows")
# Only the authenticated full generation RESULT and prior-CAS observation use 1 MiB.
rep("generation",'def read_receipt(path, expected_sha):','def read_receipt(path, expected_sha, limit=65536):',"generation-read-limit-parameter")
rep("generation",'assert 0 < info.st_size <= 65536, "bounded actual receipt"','assert 0 < info.st_size <= limit, "bounded actual receipt"',"generation-read-limit-use")
rep("generation",'def supplied_receipt(encoded, expected_sha):','def supplied_receipt(encoded, expected_sha, limit=65536):',"prior-read-limit-parameter")
rep("generation",'4 * ((65536 + 2) // 3)','4 * ((limit + 2) // 3)',"prior-base64-limit")
rep("generation",'0 < len(raw) <= 65536 and sha(raw) == expected_sha','0 < len(raw) <= limit and sha(raw) == expected_sha',"prior-raw-limit")
rep("generation",'read_receipt(GENERATION_RESULT, args.generation_result_sha256)','read_receipt(GENERATION_RESULT, args.generation_result_sha256, 1024 * 1024)',"result-only-1mib")
rep("generation",'supplied_receipt(args.prior_observation_base64, PRIOR_OBSERVATION_SHA)','supplied_receipt(args.prior_observation_base64, PRIOR_OBSERVATION_SHA, 1024 * 1024)',"prior-observation-only-1mib")
rep("generation",'    output_paths = ("Examples/ActionsLab/Generated", "Examples/ActionsLab/iTorahActionsLab.xcodeproj")\n','    output_paths = '+repr(tuple(output_paths))+'\n',"current-five-output-roots")
for name in ("source_exact","output_records"):
 oldouter=fn(current["generation"],"original_output_custody")
 tree=ast.parse(oldouter);outer=tree.body[0]
 ns=[n for n in outer.body if isinstance(n,ast.FunctionDef) and n.name==name]
 assert len(ns)==1
 n=ns[0];ls=oldouter.splitlines(keepends=True)
 old="".join(ls[n.lineno-1:n.end_lineno])
 new="".join("    "+line if line.strip() else line for line in fn(original["controller"],name).splitlines(keepends=True))
 rep("generation",old,new,"reuse-current-controller-"+name)
greps=[
 ('"original44 source fence"','"original1257 source fence"',1),
 ('old["protectedSDKRows"] == 57 and old["externalEmptyLockRows"] == 1 and len(old["protectedRows"]) == 58','old["protectedSDKRows"] == 1271 and old["externalEmptyLockRows"] == 1 and len(old["protectedRows"]) == 1272',1),
 ('"declared57 SDK rows and empty lock preserved from accepted CAS"','"declared1271 SDK rows and empty lock preserved from accepted CAS"',1),
 ('0 <= row["bytes"] <= 65536 and row["mode"] == 0o644','0 <= row["bytes"] <= (1024 * 1024 if item["name"] == "RESULT.json" else 65536) and row["mode"] == 0o644',1),
 ('len(result["sourceFiles"]) == 44','len(result["sourceFiles"]) == 1257',1),
 ('receipt["sourceFiles"] == 44','receipt["sourceFiles"] == 1257',1),
 ('_resume_regular(SOURCE / row["path"], row, 501)','_resume_regular(ROOT / row["path"], row, 501)',2),
 ('_directory(SOURCE / path, 501)','_directory(ROOT / path, 501)',2),
 ('"protectedSDKRows": 57','"protectedSDKRows": 1271',1),
 ('"originalSource44Exact"','"originalSource1257Exact"',1),
 ('accepted57 non-config SDK rows','accepted1271 non-config SDK rows',1),
 ('the original two output roots only','the four original generated module roots and project root only',1),
]
for i,(old,new,count) in enumerate(greps):rep("generation",old,new,"generation-data-%02d"%i,count)
# Explicit inert second phase: first generation may not authorize or accept the later overlay.
rep("generation",'    assert all(value is None for value in cfg["acceptedGeneration"].values())\n',
 '    assert all(value is None for value in cfg["acceptedGeneration"].values())\n    assert cfg["phases"]["overlay"] == {"authorized":False,"rootAdmissionSHA256":None,"peerLedgerReference":None,"minimumPeerReserveBytes":None,"currentPeerLedgerSHA256":None}\n',"overlay-stays-inert")
# Prove whole reversals and every unchanged top-level function, without importing candidates.
def blob(b):return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
checks={}
for role in ("stage","generation"):
 ast.parse(current[role])
 backward=current[role]
 for op in reversed(changes[role]):
  assert backward.count(op["new"])==op["count"],(role,op["label"],"inverse-ambiguity")
  backward=backward.replace(op["new"],op["old"])
 assert backward==original[role],role
 olddefs={n.name:fn(original[role],n.name) for n in ast.parse(original[role]).body if isinstance(n,ast.FunctionDef)}
 newdefs={n.name:fn(current[role],n.name) for n in ast.parse(current[role]).body if isinstance(n,ast.FunctionDef)}
 assert set(olddefs)==set(newdefs)
 checks[role]={"bytes":len(current[role].encode()),"sha256":digest(current[role].encode()),"gitBlob":blob(current[role].encode()),"inverseGroups":len(changes[role]),"functions":[{"name":n,"unchanged":olddefs[n]==newdefs[n],"originalSHA256":digest(olddefs[n].encode()),"candidateSHA256":digest(newdefs[n].encode())} for n in olddefs]}
for role in ("stage","generation"):
 for name in ("_resume_regular","_raw_exact","_directory","root_authority","verify_qualification","observation","expired"):
  assert fn(current[role],name)==fn(original[role],name),(role,name)
assert fn(current["generation"],"protected_rows")==fn(original["activation"],"protected_rows")
assert fn(current["generation"],"verify_manual_context")==fn(original["contract"],"verify_manual_context")
assert fn(current["generation"],"bind_generation_terminal")==fn(original["generation"],"bind_generation_terminal")
def nested_body(text,name):
 outer=fn(text,"original_output_custody");node=next(n for n in ast.parse(outer).body[0].body if isinstance(n,ast.FunctionDef) and n.name==name)
 return "".join(line[4:] for line in outer.splitlines(keepends=True)[node.lineno-1:node.end_lineno])+"\n"
for name in ("source_exact","output_records"):assert nested_body(current["generation"],name)==fn(original["controller"],name)
assert 'time.sleep(0.3)' in current["stage"] and 'time.sleep(0.3)' in current["generation"]
assert fn(current["stage"],"read_receipt")==fn(original["stage"],"read_receipt")
assert fn(current["stage"],"upload_receipt")==fn(original["stage"],"upload_receipt")
result={"status":"SOURCE_ONLY_DATA_BINDING_NO_CANDIDATE_IMPORTED_OR_EXECUTED","origins":origins,"sources":checks,
 "selectedSourceFiles":1257,"stagedPayloadRows":1267,"stagedNamespaceLeaves":1271,"protectedSDKRows":1271,"externalEmptyLockRows":1,"fullProtectedRows":1272,
 "smallReceiptLimit":65536,"fullVectorLimit":1048576,"bodySeconds":30,"psSeconds":3,"psObservationCount":2,"spacingSeconds":0.3,"outerSeconds":45,
 "futureRuntimeBindingsRemainNull":True,"actualPIDOrReceiptInvented":False,"MacActions":0,"GCPFilesWritten":0,
 "qualifiedMac2ReceiptSHA256":qualification_sha,"qualifiedMac2RootAcceptanceSHA256":qualification_root,
 "controlOverlayGitBlob":"0426e74fff3fda95feffa8c506879902a7665cc6"}

def jb(value):return (json.dumps(value,indent=2)+"\n").encode()
# Reuse the accepted hash/length-authenticated in-stdin proof prefix, changing only its one role.
prefix_path=F/"Source/activation-generate/PROOF-STDIN-PREFIX.TEMPLATE.py"
prefix_original=prefix_path.read_text()
assert digest(prefix_original.encode())=="fd6556e8f80a66bb4a2cc5a9f5905faa2d7a415b2efa0e29b17d12c420a6d062"
prefix_operations=[
 {"old":"_bound_proof_limit = 2097152\n","new":"_bound_proof_limit = 1048576\n","count":1,"label":"one-full-prior-observation-only"},
 {"old":"assert '--proofs-base64' not in _bound_sys.argv\n_bound_sys.argv.extend(['--proofs-base64', _bound_proof_base64])\n",
  "new":"del _bound_sys.argv[_bound_proof_index:_bound_proof_index + 2]\nassert '--prior-observation-base64' not in _bound_sys.argv\n_bound_sys.argv.extend(['--prior-observation-base64', _bound_proof_base64])\n",
  "count":1,"label":"remove-transport-hash-pair-and-inject-original-observer-flag"},
]
prefix=prefix_original
for op in prefix_operations:
 assert prefix.count(op["old"])==op["count"]
 prefix=prefix.replace(op["old"],op["new"])
ast.parse(prefix)
back=prefix
for op in reversed(prefix_operations):
 assert back.count(op["new"])==op["count"];back=back.replace(op["new"],op["old"])
assert back==prefix_original
dispatch_origins={}
dispatch={}
dispatch_inverse={}
for role,subdir,want in (
 ("stage","sdk-b4c-native-poststage-observer-source01","d6049c647575db73b203e8dd8f1badf78c972e5b9bc3253db4adeeabd3f6ef59"),
 ("generation","sdk-b4c-post-generation-observer-source01","5b728406d75014dbad2e507eb2818cbbb3d65992ab2b206062e2a9a0254a23a4")):
 path=H/subdir/"DISPATCH-TEMPLATE.sh";b=path.read_bytes();assert digest(b)==want
 text=b.decode();assert text.count(original[role])==1
 replacement=(prefix if role=="generation" else "")+current[role]
 updated=text.replace(original[role],replacement)
 ops=[{"label":"embed-exact-reviewed-source-and-role-prefix","old":original[role],"new":replacement,"count":1}]
 if role=="generation":
  old="--prior-observation-base64 '__UNBOUND_PRIOR_OBSERVATION_BASE64__'"
  new="--proofs-sha256 '__UNBOUND_PRIOR_OBSERVATION_SHA256__'"
  assert updated.count(old)==1;updated=updated.replace(old,new)
  ops.append({"label":"move-full-prior-vector-from-kernel-argv-to-stdin-prefix","old":old,"new":new,"count":1})
 back=updated
 for op in reversed(ops):assert back.count(op["new"])==1;back=back.replace(op["new"],op["old"])
 assert back==text
 dispatch[role]=updated;dispatch_inverse[role]=ops
 dispatch_origins[role]={"path":str(path),"bytes":len(b),"sha256":want}
# Static data-only row join: no physical Mac identities are fabricated.
source_doc=json.loads(original["sourceManifest"])
control_raw=original["controlManifest"].replace('  "generationAuthorized": false,\n','  "generationAuthorized": false,\n  "globalMaintenanceAuthorized": false,\n')
assert len(control_raw.encode())==2106 and digest(control_raw.encode())=="959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e"
control_doc=json.loads(control_raw)
root_path=Path(M)
source_row=json.loads(manifest_row.replace("0o644","420"))
control_mrow=json.loads(control_row.replace("0o644","420"))
qualification_mrow={"path":"admission/INSTALLED-QUALIFICATION.json","bytes":5523,"sha256":qualification_sha,"mode":420}
stage_authority={"path":"admission/STAGE-AUTHORITY.json","bytes":None,"sha256":None,"mode":420}
materialization={"path":"MATERIALIZATION.json","bytes":None,"sha256":None,"mode":420}
archives=ast.literal_eval(archive_rows)
stage_rows=[dict(r) for r in source_doc["files"]]+control_doc["files"]+[control_mrow,qualification_mrow,stage_authority]
protected=[dict(r) for r in source_doc["files"]]+[r for r in control_doc["files"] if r["path"] not in ("controller/RUN_CONFIG.json","SOURCE-MANIFEST.json")]
protected += [source_row,control_mrow,stage_authority,qualification_mrow,*archives,materialization]
protected += [{"path":"admission/MANUAL-CONTEXT.json","bytes":None,"sha256":None,"mode":420}]
assert len(stage_rows)==1267 and len(protected)==1271
for rows in (stage_rows,protected):
 assert len({r["path"] for r in rows})==len(rows)==len({r["path"].casefold() for r in rows})
 assert sum(r["path"]=="SOURCE-MANIFEST.json" for r in rows)==1
 assert all(not Path(r["path"]).is_absolute() and ".." not in Path(r["path"]).parts for r in rows)
stage_names={r["path"] for r in stage_rows}|{r["path"] for r in archives}|{"MATERIALIZATION.json"}
directories={""}
for name in stage_names:directories.update(p.as_posix() if p.as_posix()!="." else "" for p in Path(name).parents)
assert len(stage_names)==1271 and len(directories)==237
assert len(source_doc["files"])==1257 and sum(r["bytes"] for r in source_doc["files"])==38073635
assert len(control_doc["files"])==7 and sum(r["bytes"] for r in control_doc["files"])==650752
# Preserve original CLI and control-flow protocol spans exactly.
cli_checks={}
protocol_checks={}
for role in ("stage","generation"):
 oldmain=fn(original[role],"main");newmain=fn(current[role],"main")
 start=oldmain.index("    parser = argparse.ArgumentParser()")
 end=oldmain.index("    args = parser.parse_args()")+len("    args = parser.parse_args()\n")
 span=oldmain[start:end];assert span in newmain
 cli_checks[role]={"bytes":len(span.encode()),"sha256":digest(span.encode()),"exactOriginal":True}
 # The public-ps function is exact and its fixed count/spacing is retained.
 ps=fn(current[role],"observation")
 assert ps==fn(original[role],"observation")
 assert 'for number in range(2):' in newmain and 'time.sleep(0.3)' in newmain
 protocol_checks[role]={"publicPSFunctionBytes":len(ps.encode()),"publicPSFunctionSHA256":digest(ps.encode()),"observations":2,"spacingSeconds":0.3,"psTimeoutSeconds":3,"bodySeconds":30,"outerSeconds":45,"signalsSentByObserver":0}
raw_vector=(json.dumps({"sourceFiles":source_doc["files"]},indent=2)+"\n").encode()
row_join={
 "schemaVersion":1,"status":"STATIC_COMPLETE_ROW_AND_ORDER_JOIN_NOT_PHYSICAL_OBSERVATION",
 "sourceManifest":origins["sourceManifest"],"controlManifestSuccessor":{"bytes":2106,"sha256":digest(control_raw.encode()),"gitBlob":"b5a05c3fa0545481092b91cae2505bddc64ca6ad"},
 "selected":{"count":1257,"bytes":38073635,"allImmutable":all(r["mutableByOriginalGenerator"] is False for r in source_doc["files"]),"orderedRowsSHA256":digest(jb(source_doc["files"]))},
 "stage":{"sourceRows":1257,"controlRowsIncludingSourceManifest":7,"additionalRows":3,"payloadRows":1267,"distinctCasefoldPaths":1267,"sourceManifestOccurrences":1,"orderedRowsTemplateSHA256":digest(jb(stage_rows)),"namespaceLeavesIncludingThreeArchivesAndReceipt":1271,"directoryCount":237},
 "generation":{"sourceRows":1257,"nonConfigControlRowsExcludingSourceManifest":5,"laterFixedRows":8,"manualRow":1,"protectedSDKRows":1271,"externalEmptyLockRows":1,"fullProtectedRows":1272,"sourceManifestOccurrences":1,"orderedRowsTemplateSHA256":digest(jb(protected)),"functionIdenticalToCurrentActivation":True},
 "pathBasis":{"ROOT":M,"SOURCE":M+"/sdk","allManifestAndGeneratedPaths":"ROOT-relative","privateLockBasis":"SHA256(str(SOURCE))[:24] original"},
 "outputRoots":output_paths,"protectedPreparedSubtree":"sdk/Examples/ActionsLab/Generated/HanlinShareSystemLab",
 "templateCopies":14,"phaseLeaves":7,"actualDirectoryInodesAndPIDs":None,"fullRowsInRuntimeOutput":True,"rowsCompacted":False,
 "sourceFilesObjectAlone":{"bytes":len(raw_vector),"sha256":digest(raw_vector),"actualFullResult":False},
 "dataLimits":{"stageMaterializationReceipt":65536,"uploadReceipt":65536,"generationResult":1048576,"generationResultPhaseLeaf":1048576,"otherSixPhaseLeaves":65536,"priorCASObservation":1048576,"otherSuppliedRoles":65536,"stageObserverOutput":1048576,"generationObserverOutput":1048576},
 "retainedFullSchemaModels":{"origin":str(F/"PROOF-FOOTPRINT.json"),"sha256":"aa6b23cdfb0a0cc4ac4a3272da46b7a7c52d96d544f9341bdfa2b76eef0703a0","stage":751103,"generation":721514,"additionalAllowanceEach":131072,"maximumEach":1048576},
 "smallRolesNotBroadened":["Root authorities","generation terminal","generation stdout launch/envelope","phase physical intake","Root prior acceptance","qualification","manual context","stage materialization","upload stdout"],
 "limitsAreNotRuntimeAdmission":True,"noFuturePhysicalIdentityInvented":True,"generationOutputSizeAndElapsedTimeNotQualified":True
}
def args_for(text):
 tree=ast.parse(text);m=next(n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name=="main")
 return [n.value.args[0].value for n in m.body if isinstance(n,ast.Expr) and isinstance(n.value,ast.Call) and isinstance(n.value.func,ast.Attribute) and n.value.func.attr=="add_argument"]
assert len(args_for(current["stage"]))==7 and len(args_for(current["generation"]))==12
binding={
 "schemaVersion":1,"status":"SOURCE_ONLY_ORIGINAL_OBSERVER_DERIVATIVES_FUTURE_EXECUTION_UNBOUND",
 "owner":"/root/presentation_sdk","dispatcher":"/root","currentSourceScope":"msg-993bf0cee4fc4f3eae70184dc1695f76",
 "GCPSourceWrites":0,"MacCalls":0,"observerInvocations":0,"GitRefsOrCommitsWritten":0,
 "controlOverlay":{"gitBlob":"0426e74fff3fda95feffa8c506879902a7665cc6","sha256":"4869fa1a31dcad478e2804cb9c22897282e9ba8b6ff3cd119df09278b33912f1","anchoredRootCommit":"a489dc466cc09099a05deed35637d516abf712e6"},
 "qualification":{"rawSHA256":qualification_sha,"rootOriginalSchemaSHA256":qualification_root,"historicalKnownScopeClosureSHA256":"a81e48b7d48d4da7212c70228ff265014e3f2ce7733bed258f43ebd596768b0d","receiptAndAcceptanceAlreadyActual":True,"currentNamespaceOrCapacityClaim":False},
 "stage":{"source":checks["stage"],"actualArguments":{k:None for k in args_for(current["stage"])},"futureLiteralBindings":{"STAGE_SOURCE_SHA":None,"UPLOAD_SOURCE_SHA":None,"AUTHORITY_SHA":None,"AUTHORITY_BYTES":None,"LEDGER_SHA":None,"LEDGER_REFERENCE":None,"ARCHIVE_ROWS[2].bytes":None,"ARCHIVE_ROWS[2].sha256":None},"producerTemplateOnly":{"stageSHA256":"55ab0ded8a5b6a8f2f8b26325beae0c2be5c6753bcd79b3a6f96695a9311c207","uploadSHA256":"af66bdade912210e1fcfe885b84187a35d0b73a5c28e27a2bf82404499b21019"},"successStatus":"SDK_STAGE_KNOWN_SCOPE_CLOSED_AND_1267_INPUTS_VERIFIED"},
 "firstGeneration":{"source":checks["generation"],"actualArguments":{k:None for k in args_for(current["generation"])},"futureLiteralBindings":{"STAGE_ROW.bytes":None,"STAGE_ROW.sha256":None,"STAGE_AUTHORITY_ROW.bytes":None,"STAGE_AUTHORITY_ROW.sha256":None,"ARCHIVES[2].bytes":None,"ARCHIVES[2].sha256":None,"STAGE_CLOSURE_SHA":None,"STAGE_ROOT_SHA":None,"MANUAL_RECEIPT_SHA":None,"CAS_SOURCE_SHA":None,"ACTIVE_CONFIG_SHA":None,"LAUNCH_SOURCE_SHA":None,"PRIOR_OBSERVATION_SHA":None,"PRIOR_ACCEPTANCE_SHA":None},"successStatus":"SDK_GENERATOR_KNOWN_SCOPE_CLOSED_AND_OUTPUT_CUSTODY_VERIFIED","originalGeneratorTemplateSHA256":"5a043e94ae67ce85a3dbef2b1e8382871ecc1815c19a4f47b432663a3291060e","secondOverlayPhaseRemainsInert":True},
 "futureBindingRules":["Bind only named literal fields to authentic separately accepted same-host actual bytes. Record the whole one-purpose inverse and exact bound source hash before Root dispatch.","Retain the exact original7/12 observer CLI arguments; known IDs come only from authentic producer receipts, never a forecast.","All null proof/source/hash/size fields are inert prerequisites, not wildcard checks. No original b4c physical receipt is relabeled.","Do not execute generation observer until the original post-CAS observer is separately namespace/count/cap-bound, executed, independently closed and Root accepted."],
 "inputTransport":{"origin":str(prefix_path),"originSHA256":digest(prefix_original.encode()),"currentPrefixBytes":len(prefix.encode()),"currentPrefixSHA256":digest(prefix.encode()),"fullPriorObservationInStdin":True,"rawLimitBytes":1048576,"kernelArgvMaximumBytes":131072,"originalObserverParserUnchanged":True,"oneTransportHashPairRemovedBeforeParser":True,"allOtherArgvPairsUnchanged":True,"boundStdinMaximumBytes":2097152,"actualPrefixValues":None},
 "outputTransport":{"originalContract":"Exact raw stdout/stderr retained with original natural provider terminal; no Mac output file.","currentPrerequisite":"Root's separately reviewed exclusive owned /dev/shm raw relay and bounded chunk readback; not implemented or authorized by this observer packet.","actualRawRelayPath":None,"relaySourceSHA256":None,"relayAuthority":None,"losslessRawRetentionRequiredBeforeReturn":True,"compressedFitIsNotAdmission":True},
 "originalCLI":cli_checks,"originalProcessProtocol":protocol_checks,
 "runtimeAuthorization":False,"sourceReviewAcceptance":None,"futurePIDPGIDIdentities":None,
 "historicalProtocolLabel":"The unchanged bind_generation_terminal diagnostic string Original2401 is original provenance; current RUNNER_SHA binds the actual5a043 controller."
}

archive_raw="{\n  \"GCPProjectFilesWritten\": 0,\n  \"MacCalls\": 0,\n  \"MemAvailableBefore\": 7657189376,\n  \"atUTC\": \"2026-12-10T06:47:24.916476+00:00\",\n  \"bytes\": 109476,\n  \"controlMemberMapSHA256\": \"9ff4297c41129ed930fbec2d15738a91dc5a93a83d07bb74f381734a3bd1e5ce\",\n  \"controllerManifestSHA256\": \"959eecc9abcf90a31942ccae188c3aee016d3b24929065d74cac6ad71253a85e\",\n  \"expandedBytes\": 652858,\n  \"gitBlob\": \"a6d3c99e7f13f7ad0e1c8589c438f84059e1c995\",\n  \"memberCount\": 8,\n  \"memberOrder\": [\n    \".storage-pin\",\n    \"CONTROLLER-MANIFEST.json\",\n    \"SOURCE-MANIFEST.json\",\n    \"controller/RUN_CONFIG.json\",\n    \"controller/phase_guard.py\",\n    \"controller/qualification_contract.py\",\n    \"controller/resource_probe.py\",\n    \"controller/run_native.py\"\n  ],\n  \"originalFunction\": \"archive_packet\",\n  \"originalProducerSHA256\": \"97bc39c80da07d0766d448d11dc5ea3b3a184be5bbc0eb5e1f0415e70176b326\",\n  \"peakProcessRSSKiB\": 21000,\n  \"priorOversizedReturn\": \"source-only prior in-memory assembly output truncated before JSON intake; no Mac or remote Git mutation; no prior file or archive was written\",\n  \"relayArchive\": {\n    \"bytes\": 109476,\n    \"device\": 26,\n    \"inode\": 41269,\n    \"mode\": 384,\n    \"mtimeNS\": 1796885244917407220,\n    \"nlink\": 1,\n    \"path\": \"/dev/shm/shortcuts-share-e959-1f1-3be487f3-relay01/CONTROLLER-PACKET.tar.gz\",\n    \"sha256\": \"6526fd70c1bdd603f29925c40ccf0dcfe4ff9bb8595e9f185871263fe62c7a2b\",\n    \"uid\": 0\n  },\n  \"rootFiniteScope\": \"msg-8a2605a89f7049f5a632c0deab1336fa\",\n  \"sha256\": \"6526fd70c1bdd603f29925c40ccf0dcfe4ff9bb8595e9f185871263fe62c7a2b\",\n  \"status\": \"ORIGINAL_CONTROL_ARCHIVE_ASSEMBLED_AND_READ_BACK_IN_MEMORY\",\n  \"tmpfsDevice\": 26,\n  \"tmpfsFreeBefore\": 4605313024\n}\n"
assert blob(archive_raw.encode())=="8ad77ba8909fddae0fee35fdba0d42781000ec20"
archive_value=json.loads(archive_raw)
assert archive_value["bytes"]==109476 and archive_value["sha256"]=="6526fd70c1bdd603f29925c40ccf0dcfe4ff9bb8595e9f185871263fe62c7a2b"
assert archive_value["expandedBytes"]==652858 and archive_value["memberCount"]==8
binding["availableControlArchiveForExplicitLateBinding"]={"repository":"davidpovarsky/hanlin-ai","receiptGitBlob":"8ad77ba8909fddae0fee35fdba0d42781000ec20","receiptSHA256":digest(archive_raw.encode()),"receiptBytes":len(archive_raw.encode()),"archiveGitBlob":archive_value["gitBlob"],"archiveSHA256":archive_value["sha256"],"archiveBytes":archive_value["bytes"],"rootEvidenceCommit":"a186ccfe4c75a72551e3e900f81cbaecab10fe4d","observerTemplatesStillUnbound":True,"requiredSeparateInverseLeaves":["ARCHIVE_ROWS[2].bytes","ARCHIVE_ROWS[2].sha256","ARCHIVES[2].bytes","ARCHIVES[2].sha256"],"runtimeAuthorityGranted":False}

readme="""# Share fixture original observer bindings

This source-only packet adapts the existing poststage4232 and first-generation39c775 observers to the accepted SDK1f1 / Hanlin e959 / Mac2 controls overlay. It does not run an observer or authorize upload, staging, configuration activation, generation, native build or tests.

The complete 1,257 selected source rows remain in the authenticated source manifest. The stage observer returns all 1,267 payload identities and checks the three retained archives plus materialization receipt. The generation observer reuses the activation's exact ordered 1,271 protected SDK rows and the original empty lock last, for 1,272 rows. SOURCE-MANIFEST occurs once. SOURCE remains ROOT/sdk; manifest and generated paths are relative to ROOT.

Stable file readers, public ps functions, original7/12 CLI parsers, two observations with0.3-second spacing,3-second ps timeout,30-second body and45-second outer bound remain intact. Generation reuses the current controller's complete source_exact/output_records bodies, including14 template/plist comparisons and only the original read-only localization prefix. Its authentic controller/guardian/child terminal binding remains byte-exact. Private spec contents remain unread.

Only full-vector records use1MiB: observer outputs, the generation RESULT read and its separate phase-leaf check, and the supplied prior-CAS observation. Other supplied receipts and the other six phase leaves retain64KiB limits. The retained complete schema models and the sourceFiles-only lower bound support these data envelopes; they do not establish future elapsed time, RSS or successful output size.

Future source hashes, archive/authority/receipt identities, known PIDs and grants remain null. The fixed Mac2 qualification6617 and original-schema Root acceptancecf9e are prior actual inputs only. A separately accepted current post-CAS observation is a prerequisite; no historical b4c row or success is relabeled.

The full prior-CAS vector travels through the existing authenticated stdin-prefix protocol; the prefix removes its one short transport hash pair and restores the original observer argument in memory. Root's separately reviewed /dev/shm raw stdout/stderr relay is still required. No compression-fit assumption, truncated tool response, repeat observer or Mac output file can replace lossless capture.

All construction, AST inspection and whole-file reversal were data-only. No candidate was imported or invoked, no GCP file was written and no Git ref or commit was created. Unreferenced GitHub blobs are the only new durable artifacts. The original GCP source-write floor remains in force.
"""
payload={
 "Source/poststage/OBSERVE.py":current["stage"].encode(),
 "Source/post-generation/OBSERVE.py":current["generation"].encode(),
 "Source/post-generation/PRIOR-OBSERVATION-STDIN-PREFIX.TEMPLATE.py":prefix.encode(),
 "Dispatch/poststage.DISPATCH-TEMPLATE.sh":dispatch["stage"].encode(),
 "Dispatch/post-generation.DISPATCH-TEMPLATE.sh":dispatch["generation"].encode(),
 "Patches/poststage.patch":"".join(difflib.unified_diff(original["stage"].splitlines(keepends=True),current["stage"].splitlines(keepends=True),fromfile="Original/poststage/OBSERVE.py",tofile="Source/poststage/OBSERVE.py")).encode(),
 "Patches/post-generation.patch":"".join(difflib.unified_diff(original["generation"].splitlines(keepends=True),current["generation"].splitlines(keepends=True),fromfile="Original/post-generation/OBSERVE.py",tofile="Source/post-generation/OBSERVE.py")).encode(),
 "Proof/REVERSE-OPERATIONS.json":jb({"schemaVersion":1,"status":"FULL_EXACT_LITERAL_INVERSES_TO_AUTHENTICATED_ORIGINALS","sources":changes,"stdinPrefix":prefix_operations,"dispatches":dispatch_inverse,"allWholeFilesReconstructed":True}),
 "Proof/SOURCE-CHECKS.json":jb(result),
 "Proof/ROW-AND-LIMIT-JOIN.json":jb(row_join),
 "BINDING-CONTRACT.json":jb(binding),
 "README.md":readme.encode(),
}
for role in ("stage","generation"):
 assert payload["Source/"+("poststage" if role=="stage" else "post-generation")+"/OBSERVE.py"].decode()==current[role]
assert len(prefix.encode())+4*((1048576+2)//3)+len(current["generation"].encode())+16384<2*1024**2
package_rows=[{"path":n,"bytes":len(b),"sha256":digest(b),"gitMode":"100644","gitBlob":blob(b)} for n,b in sorted(payload.items())]
