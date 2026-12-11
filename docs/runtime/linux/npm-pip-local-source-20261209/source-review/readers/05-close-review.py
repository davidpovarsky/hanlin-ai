import pathlib,json,hashlib,datetime
R=pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-local-source-review-ff770f81")
load=lambda p:json.loads(pathlib.Path(p).read_bytes())
sha=lambda b:hashlib.sha256(b).hexdigest()
intake=load(R/"observations/00-frozen-source-intake.json")
audit=load(R/"observations/03-source-and-full-ledger-audit.json")
refs=load(R/"observations/02-original-reference-bindings.json")["records"]
assert audit["status"]=="NO_SOURCE_BINDING_DISCREPANCY" and not audit["failedChecks"]
texts=intake["texts"];batch=json.loads(texts["batch-plan.json"]);cum=json.loads(texts["cumulative-custody-binding.json"])
report={
 "schema":1,"reviewer":"/root/upstream_gate","closedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),
 "disposition":"NO_BLOCKING_SOURCE_FINDINGS_FOR_FROZEN_NPM_PIP_LOCAL_INPUT_PROFILES",
 "blockingFindings":[],
 "scope":"Independent immutable-source/AST/retained-metadata review only. No original collector imported or called, no request, job query, source archive, package manager, signature, native program, test or security reproducer executed.",
 "source":{
  "worktree":"/Users/m1/builds/hanlin-linux-ci-controls-ff770f81",
  "revision":"a69f2a2c34c51d64daaf2e19266d7e105434c39c",
  "parent":"964d79ac701676fb11605236c7fb8b24806e3b09",
  "prefix":"docs/runtime/linux/npm-pip-local-source-20261209",
  "frozenFiles":21,"frozenBytes":174695,
  "manifestSHA256":"cfcc17793b632c1dfdeb509d2ad13b5f02fe12996824806f05a2b6b08ead2574",
  "batchPlanSHA256":"20045109fca21f5f5f15c6a7afc10307e0d4d697c5cb6abe48538e00cb9035a4",
  "cumulativeBindingSHA256":"7cb3f76b320be72ccfa10f5f50149216215e1af99006d5796117f976f4290e1c",
  "allExactGitBlobSHA256SizeAndSelectedWorktreeBytesMatch":True,
  "allManifestPayloadsMatch":True,
  "reviewChangedOwnerFiles":False,
  "sourceHeadObservation":"Exact a69f2a2c at initial frozen intake; no live dispatch/preflight inference"
 },
 "originalReuse":{
  "baseline":batch["collectorBaseline"],
  "outerBaseline":batch["originalOuterBaseline"],
  "unchangedDefinitions":audit["profiles"][0]["unchangedDefinitions"],
  "unchangedDefinitionCountPerProfile":18,
  "allDefinitionNamesUnchanged":True,
  "sourceBytesAndASTCompared":True,
  "importsUnchanged":True,
  "executableModuleStructureUnchanged":True,
  "changedDefinitionsOnly":["validate_spec","run"],
  "runControlStructure":"Byte/AST comparison confirms only four string-literal changes per profile: origin label, completion text, success label and its final comparison. Numeric/timer/control-flow behavior is unchanged.",
  "validateSpecControlStructure":"AST structure is unchanged after type-preserving string/integer literal normalization. The only changed integer values are original checksum-count15 to3/2 and request-count14 to2/1. All remaining changes are exact package/ref/path/source-declaration/archive-name/label strings.",
  "globalChanges":"Only fixed identity/path/reference values, MAX_REQUESTS and ALLOWED_FILES change. Origin, API prefix, safe headers, transport controls and numeric limits are unchanged.",
  "newDownloaderOrParserOrBatchRunnerOrManager":False
 },
 "profiles":[{
  "profile":p["profile"],"collectorSHA256":p["collectorSHA256"],"specSHA256":p["specSHA256"],
  "recipeReference":p["recipeReference"],"recipeAuthenticationReference":p["recipeAuthenticationReference"],
  "originalRequestReference":p["requestReference"],"qualifiedFutureInputs":p["qualifiedInputs"],
  "inputCount":len(p["qualifiedInputs"]),"limits":p["limits"],"excludedArchive":p["excludedArchive"],
  "actualOperation":"NOT_RUN","newInputBytesOrSHA256":"NOT_CAPTURED","sourceCorrespondenceOrLegalAcceptance":False
 } for p in audit["profiles"]],
 "fixedRequestQualification":{
  "apiOrigin":"https://gitlab.alpinelinux.org",
  "apiPrefix":"/api/v4/projects/alpine%2Faports/repository/files/",
  "npmPath":"community/npm",
  "npmRevision":"1f81e150c97ef27dfe07a8739fc128dc3bdab4c9",
  "pipPath":"main/py3-pip",
  "pipRevision":"f9fb1b13f5dc2c04ee1f4659ca2600393581a6f0",
  "pathEvidence":"Retained recipe API authentication and original request records independently bind npm to community/npm/APKBUILD and pip to main/py3-pip/APKBUILD, with exact commit/ref, decoded content SHA256, size and computed Git blob.",
  "literalSourceEvidence":"Each proposed filename appears literally in the single complete initial source block. Ordered source names, raw recipe checksum rows and retained lexical declarations agree; no shell expansion or recipe execution is used.",
  "digestMeaning":"The three expected SHA512 values are literal original recipe declarations. Expected response bytes and SHA256 remain null until an actual request authenticates them; no archive SHA is substituted.",
  "noRouteDiscoveryOrFallback":True,"requestMethod":"Original GET","maximumSequentialRequests":3,
  "noProxyCredentialsOrRedirectChange":"The exact original opener, empty proxy handler, default TLS, safe headers and NoRedirect implementation remain unchanged.",
  "inheritanceLimit":"Unchanged authentication and request code is inherited from the exact UNIT6 source, not newly executed by this review. Future original API response/base64/content/Git-blob/ref/path/SHA512 checks must still pass."
 },
 "cumulativeLedger":{
  "originalReference":cum["originalLedger"],
  "originalOriginGroups":40,"originalLiteralRows":266,"initialReferencedRows":76,
  "derivedSequence":[76]+[x["after"] for x in audit["ledger"]["chain"]],
  "savedAdditiveDeltas":7,"additionalDistinctPreviouslyReferencedRows":38,
  "currentReferencedRows":114,"currentMissingRows":152,
  "all114IdentitiesIndependentlyReconstructed":True,
  "normalization":"Identity is (originPackage, declaredFilename/filename, declaredSHA512). Per-row origin is used where present; UNIT6's top-level origin is applied only to its own rows; singleton deltas are treated as one row.",
  "allDeltaIdentitiesInOriginalLedgerAndPreviouslyUnresolved":True,
  "noDuplicateIdentityWithinOrAcrossDeltas":True,
  "sevenSavedReferenceRowsAndAccountingMatch":True,
  "selected":audit["ledger"]["selectedDistinctNewIdentities"],
  "selectedCount":3,"selectedAllOriginalUnresolvedAndAbsentFrom114":True,
  "rowsAddedByPreparationOrReview":0,
  "hypotheticalIfAllThreeLaterAuthenticate":{"referenced":117,"missing":149},
  "scopeLimit":"These are distinct literal recipe-declaration identities with cited custody, not a count of binary/archive objects or proof of target-selected build completeness, corresponding-source completeness, notices or legal compliance.",
  "priorLedgerAndArchivePayloadsUnmodifiedAndNotReopened":True
 },
 "boundsAndStopBehavior":{
  "perProfileRequests":[2,1],"sequentialProfilesOnly":True,
  "requestSeconds":20,"workSeconds":570,"closureReserveSeconds":30,"campaignSeconds":600,
  "maximumResponseBytes":2097152,"maximumDecodedBytes":1048576,
  "aggregateResponseBytesPerProfile":16777216,"aggregateDecodedBytesPerProfile":8388608,
  "maximumOwnedBytesPerProfile":67108864,"minimumFreeBytesPerProfile":134217728,
  "prospectiveOwnStorageAcrossProfiles":134217728,"proposedBatchFreeSpaceEnvelopeBytes":201326592,
  "currentCapacityObservedByReviewer":False,
  "timeScope":"Original signal timer arms a true request/work deadline. Original outer600s limit and10s+5s cleanup grace are referenced for later root binding; no outer operation was run.",
  "firstFailureStops":"Original run catches a first failure and closes retained evidence without retry or alternate request. Batch plan directs root to stop subsequent profile decisions on any nonaccepting or unknown outcome.",
  "freshOwnedOutputRequiredAtExecution":True,
  "existingOutputOrOuterPathsProbedByReviewer":False
 },
 "executionBoundary":{
  "actual":"NOT_RUN",
  "rootOwnsDispatch":True,
  "newOuterExecutionHEADAndPeerSlotsWerePendingInFrozenPlan":True,
  "oldApprovalWasNotRelabeled":True,
  "originalOuterControlSourceIdentity":"bc5487757e3d80cdab85af86409acbdcda890513d362f2d711dc18505e3df87e",
  "newConcreteOuterCopiesReviewedHere":False,
  "separateRootAuthorizationAndExactBindingStillRequired":True
 },
 "exclusions":{
  "npmArchive":"npm-12.2.3.tgz","pipArchive":"pip-26.2.1.tar.gz",
  "archiveRequestsPrepared":False,"sourceShellEvaluated":False,"patchesApplied":False,
  "npmOrPipInstalledOrExecuted":False,"certificateOrTrustSettingsChanged":False,
  "newSecurityBehaviorAnalysis":False,"vulnerabilityReproduction":False,
  "stoppedAWKLaneExcluded":True
 },
 "reviewEvidence":{
  "immutableRetainedReferenceIdentitiesMatched":18,
  "mechanicalSourceAndLedgerChecks":381,
  "failedMechanicalChecks":0,
  "theseAreReadOnlyComparisonsNotRuntimeTests":True,
  "reviewerReaderFailures":[],
  "originalArtifactsAndBinaryInputsRehashed":False,
  "retainedReferenceTextBytesRehashed":True,
  "textReferenceCopies":"Exact already-present Git text copies are retained privately in references/ and bound by this peer manifest; no remote source, archive, binary or package payload was retrieved."
 },
 "acceptance":{
  "sourceOnlyFixedProfilesQualified":True,
  "actualSourceContentCustodyForProposedThree":False,
  "completeCorrespondingSource":False,"buildInputCompleteness":False,"completeNoticeInventory":False,
  "G0Approved":False,"securityClearance":False,"productAcceptance":False,"distributionAllowed":False
 }
}
closed=R/"closed";closed.mkdir(exist_ok=True)
rp=closed/"npm-pip-local-source-review.json"
with rp.open("x") as f:json.dump(report,f,ensure_ascii=False,indent=2,sort_keys=True);f.write("\n")
files=[]
for folder in ["observations","readers","references"]:
 for path in sorted((R/folder).rglob("*")):
  if path.is_file():
   data=path.read_bytes();data.decode("utf-8")
   files.append({"path":"../"+path.relative_to(R).as_posix(),"bytes":len(data),"sha256":sha(data)})
files.append({"path":rp.name,"bytes":rp.stat().st_size,"sha256":sha(rp.read_bytes())})
manifest={"schema":1,"scope":"Single independent frozen source review; all files are retained text, no original collector/runtime/request executed","files":files,"fileCount":len(files),"totalBytes":sum(x["bytes"] for x in files),"actualExecutionAcceptance":False}
mp=closed/"npm-pip-local-source-review-manifest.json"
with mp.open("x") as f:json.dump(manifest,f,indent=2,sort_keys=True);f.write("\n")
print(json.dumps({"report":{"path":str(rp),"bytes":rp.stat().st_size,"sha256":sha(rp.read_bytes())},"manifest":{"path":str(mp),"bytes":mp.stat().st_size,"sha256":sha(mp.read_bytes())},"filesIncludingManifest":len(files)+1,"totalBytesIncludingManifest":manifest["totalBytes"]+mp.stat().st_size,"disposition":report["disposition"]}))
