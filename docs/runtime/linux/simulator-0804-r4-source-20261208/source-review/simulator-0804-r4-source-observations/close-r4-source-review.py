from pathlib import Path
import json,hashlib,datetime,os
BASE=Path('/workspace/scratch/0eb5500e7ead/review-compatibility-0804')
OBS=BASE/'simulator-0804-r4-source-observations'
CLOSED=BASE/'closed'
def sha(data):return hashlib.sha256(data).hexdigest()
def raw(path):
    data=path.read_bytes()
    return {'path':str(path),'bytes':len(data),'sha256':sha(data)}
def local_binding(path):
    data=path.read_bytes()
    return {'path':os.path.relpath(path,CLOSED),'bytes':len(data),'sha256':sha(data)}
def saved(name):
    return json.loads(json.loads((OBS/name).read_text())['toolResult']['output'])
a=saved('frozen-source-inventory-spec-and-docs.json')
b=saved('frozen-controller-and-unchanged-identities.json')
c=saved('full-commit-scope-and-preparation-identity.json')
d=json.loads((OBS/'derived-r4-source-bindings.json').read_text())
srow=next(row for row in a['textsExceptController'] if row['path'].endswith('dispatch-specification-r4.json'))
spec=json.loads(srow['text'])
derivation_result=json.loads((OBS/'derived-reader-result.json').read_text())
assert derivation_result['exit_code']==0
assert d['status']=='FROZEN_R4_READINESS_ONLY_SOURCE_BINDINGS_CONSISTENT'
assert a['head']==a['commit']==d['commit']=='a47de6b69c79f71b592ea8a8fe9b34d2ad4aa14a'
assert d['sourceSHA256']=='caef5811bfe5e53701f5f2f246b80d6e038d5d0ebff16446d48e52d7634a9db8'
assert d['specSHA256']=='9db808f2270e692b4548545a8ce78fd0eb10203f10756075c85e47d25190e3f9'
assert len(c['changed'])==7 and c['totalChangedBytes']==74483
assert spec['nativeExecutionStatus']=='NOT_RUN'
assert spec['sourcePreparationAloneAuthorizesExecution'] is False
prior_source=raw(CLOSED/'simulator-0804-r3-source-review.json')
prior_result=raw(CLOSED/'simulator-0804-r3-result-review.json')
assert prior_source['sha256']=='416f1be42b50d79c169b9be7a83ff598f4d84e19508a06cdf3e67c0643d0db28'
assert prior_result['sha256']=='140108a5cce1a83fcce2b427821bdc5728f2bb8b6f0ad3f652423242d86a45f9'
report={
 'schema':1,
 'reviewID':'hanlin-linux-simulator-0804-r4-focused-source-review',
 'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da',
 'reviewer':'/root/quality_upstream',
 'sourceOwner':'/root/upstream_gate',
 'rootDispatcher':'/root',
 'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'disposition':'NO_BLOCKING_FINDINGS_IN_FROZEN_R4_READINESS_ONLY_SOURCE_DELTA; ACTUAL_R4_NOT_RUN',
 'attribution':'Independent attributed source review, not a cryptographic signature, runtime receipt, or permission to dispatch.',
 'scope':{
  'requested':'Review frozen R4 after the separately closed R3 actual-result review. The only new operational change is the Simulator readiness timeout, with fresh attempt identities.',
  'included':['Exact frozen full seven-path commit and specification','Exact delta from the previously reviewed R3 controller','Saved-source text/AST comparisons and original inherited control preservation','Correct remaining-deadline semantics and scoped prior-result binding'],
  'excluded':['Repeated R1/R2/R3 source or runtime analysis','Live source imports or behavioral controls','R4 resource/preflight/device/workspace probing','Resolver, build, native, Simulator, XCTest or package execution','Provider requests, help calls, job queries, archive processing or binary rehash','UNIT7 source review, which root owns'],
  'reviewerOperations':d['reviewerOperations'],
  'method':'Read bounded frozen Git/text observations, compare saved AST/text/spec identities locally, and inspect the already closed R3 result reference. No collector or controller code was imported or executed.'
 },
 'frozenIdentity':{
  'worktree':'/Users/m1/builds/hanlin-linux-compatibility-source-ff770f81',
  'commit':a['commit'],
  'observedHEAD':a['head'],
  'observedFullStatus':a['status'],
  'trackedClean':True,
  'onlyAllowedUntrackedMarker':'.storage-pin',
  'observedAtUTC':[a['atUTC'],b['atUTC'],c['atUTC']],
  'changedPaths':c['changed'],
  'changedPathCount':7,
  'changedBytes':74483,
  'controller':next(row for row in a['files'] if row['path'].endswith('/dispatch.py')),
  'specification':{k:v for k,v in srow.items() if k!='text'},
  'docsManifest':next(row for row in a['files'] if row['path'].endswith('/manifest.json')),
  'docsManifestScope':'The owner docs manifest binds its three docs payloads. This review additionally checks the full seven-path commit, including DISPATCH-R4.md, controller and specification.',
  'allReviewedWorkingFilesMatchTheirFrozenGitBlobs':True,
  'originalPreparationSpecification':c['originalPreparationSpecification'],
  'freshWorkspace':spec['workspace'],
  'freshWorkspaceAbsenceNotReprobedByReviewer':True
 },
 'inheritedReferences':{
  'priorR3SourceReview':prior_source,
  'priorR3ResultReview':prior_result,
  'priorR3ControllerRevision':'ea6c895fca54ada0509859e9acfc695f1d0dde79',
  'priorR3ControllerSHA256':'7ff3983fc51390488b47846e11f32d4ab5b3cae2ff992328067f8ff77b3d1128',
  'actualR3OutcomeCommit':'1cedbe7cebc5ad95303f53b5c95ce3073c6a81d0',
  'actualR3OutcomeSHA256':'ea257ed33edb667b184919607cdceee1a4947c27d3c3a80f1ae099e4a1cc27a0',
  'actualR3Scope':'Original local Git admissions and resolver/generated lock/state/artifact checks passed in R3; readiness timed out at 120 seconds before any test-target build or XCTest. These are historical R3 observations only.',
  'separateDiagnosisReference':{
   'commit':spec['r3OutcomeAndReadiness']['diagnosisCommit'],
   'sha256':spec['r3OutcomeAndReadiness']['diagnosisSHA256'],
   'scope':'The R4 specification references the separate additive diagnosis. This reviewer did not re-execute or independently expand that diagnosis; the accepted R3 outcome directly supports the observed deadline and last nonterminal status.',
   'causalConclusion':'NOT_ESTABLISHED'
  },
  'priorReviewCopies':'Existing canonical prior reviews are referenced by hash, not duplicated into this new bundle.'
 },
 'findings':[
  {
   'id':'R4-DELTA',
   'status':'NO_BLOCKER',
   'finding':'Only the readiness ceiling changes operationally, from 120 to 240 seconds. Other controller substitutions bind schema, purpose, attempt and the fresh R4 workspace.',
   'evidence':{
    'exactDeclaredNineTextSubstitutionsOnly':d['exactDeclaredNineTextSubstitutionsOnly'],
    'rawDiffMatchesExactly':d['rawDiffMatchesExactly'],
    'changedFunctionASTs':d['changedFunctionASTs'],
    'unchangedFunctionCount':d['unchangedFunctionCount'],
    'onlyBootOperationalASTDifference':d['onlyBootOperationalASTDifference']
   },
   'meaning':'This is a bounded readiness-only successor, not a repeated resolver repair, test modification or changed engine.'
  },
  {
   'id':'R4-DEADLINES',
   'status':'NO_BLOCKER_WITH_EXPLICIT_LIMIT',
   'finding':'The existing remaining-active-time cap remains unchanged. Stage ceilings do not reserve their full times after earlier work.',
   'evidence':{
    'limits':spec['limits'],
    'guardedTimeoutExpression':'min(seconds, max(0.1, self.deadline - time.monotonic()))',
    'checkTimeRunsBeforeGuard':True,
    'governingActiveSeconds':600,
    'campaignSeconds':650,
    'cleanupSeconds':45,
    'resolverReadinessTestCeilingSumSeconds':660
   },
   'meaning':'A long resolver/readiness stage can shorten or prevent later test work under the 600-second active deadline. R4 does not promise 120+240+300 seconds of uninterrupted active work.'
  },
  {
   'id':'R4-INPUTS',
   'status':'NO_BLOCKER',
   'finding':'Seven other consumed source files, three historical dispatch specifications, the baseline package and lock, and original preparation specification retain exact old/new/working identities.',
   'evidence':{
    'sevenOtherConsumedSourcesUnchanged':d['sevenOtherConsumedSourcesUnchanged'],
    'historicalSpecificationsAndBaselineUnchanged':d['threeHistoricalDispatchSpecsAndBaselinePackageLockUnchanged'],
    'originalPreparationUnchanged':d['originalPreparationSpecUnchanged'],
    'unchangedIdentities':d['unchangedIdentities']
   },
   'meaning':'The original 11-row XCTest, original published package pin and two artifact declarations, rootfs input, identity validators and shared guard remain the accepted source inputs. No previous failed workspace or generated lock is substituted as an R4 output.'
  },
  {
   'id':'R4-RESOLVER-NETWORK',
   'status':'NO_BLOCKER_WITH_SCOPED_PRIVACY',
   'finding':'Resolver/test arguments differ only through the fresh R4 workspace substitution; network scope and pins are unchanged.',
   'evidence':{
    'resolverAndTestOnlyFreshWorkspaceRebound':d['resolverAndTestOnlyFreshWorkspaceRebound'],
    'networkScopeAndAllPinsUnchanged':d['networkScopeAndAllPinsUnchanged'],
    'networkScope':spec['networkScope'],
    'packageRevision':spec['packageRevision'],
    'preparationSpecificationSHA256':spec['preparationSpecificationSHA256']
   },
   'meaning':'Original SwiftPM sandbox use is preserved. This is not an offline or OS-enforced endpoint-isolation claim, and private explicit caches do not prove every incidental Apple/XPC diagnostic path is private.'
  },
  {
   'id':'R4-OWNERSHIP-CLEANUP',
   'status':'NO_BLOCKER',
   'finding':'Original cancellation, source binding, owned-process cleanup, unique-device selection, staged input admissions and result validation functions are unchanged.',
   'evidence':{
    'unchangedFunctionASTs':d['unchangedFunctionASTs'],
    'unchangedASTSHA256':d['unchangedASTSHA256'],
    'freshWorkspace':spec['workspace']
   },
   'meaning':'No fallback, automatic replay, reused prior Simulator or broadened cleanup is introduced. Root still owns a separate fresh preflight and one explicitly authorized operation. This source review does not make new observations about host capacity or device state.'
  },
  {
   'id':'R4-TRUTHFUL-HISTORY',
   'status':'NO_BLOCKER',
   'finding':'The new specification distinguishes actual R3 setup success and readiness failure from R4 NOT_RUN, without replacing historical preparation objects.',
   'evidence':spec['r3OutcomeAndReadiness'],
   'meaning':'The retained r2FailureAndDiagnosis NOT_RUN preparation wording is explicitly scoped as historical; the added R3 object states its actual follow-through. Last reported Data Migration/AddressBook status is not a proven root cause or a prediction that 240 seconds will suffice.'
  }
 ],
 'mechanicalBindingReceipt':local_binding(OBS/'derived-r4-source-bindings.json'),
 'reviewEvidence':[
  local_binding(OBS/name) for name in [
   'frozen-source-inventory-spec-and-docs.json',
   'frozen-controller-and-unchanged-identities.json',
   'full-commit-scope-and-preparation-identity.json',
   'derive-r4-source-bindings.py',
   'derived-reader-result.json',
   'derived-r4-source-bindings.json',
   'supplemental-display-reader-error.json',
   'corrected-supplemental-display-reader-result.json'
  ]
 ],
 'reviewerReaderHistory':{
  'completedDerivation':'The static derivation had already completed successfully and written the saved output before a context/UI truncation. Recovery checked the existing result and output; it did not rerun the derivation.',
  'supplementalDisplayError':'A later optional local metadata-display reader incorrectly treated a list as a mapping and exited 1 before writing files. The attributed error note is retained. A corrected list selection displayed saved spec metadata only; no original source/provider/runtime operation was repeated.',
  'staticDerivationExitCode':derivation_result['exit_code'],
  'targetedControlsRunByReviewer':0
 },
 'executionAndAcceptance':{
  'reviewedPreparationStatus':spec['nativeExecutionStatus'],
  'R4Preflight':'NOT_RUN_BY_REVIEWER',
  'R4Resolver':'NOT_RUN',
  'R4TargetBuild':'NOT_RUN',
  'R4SimulatorReadiness':'NOT_RUN',
  'R4XCTest':'NOT_RUN',
  'sourcePreparationAloneAuthorizesExecution':False,
  'nativeDispatcher':spec['nativeDispatcher'],
  'noBlockingSourceFindingIsExecutionEvidence':False,
  'current0804SimulatorAcceptanceEstablished':False,
  'productIntegrationAccepted':False,
  'physicalDeviceAccepted':False,
  'securityAccepted':False,
  'licenseDistributionAccepted':False,
  'performanceAccepted':False,
  'correspondingSourceCompletenessAccepted':False
 },
 'handoff':{
  'recommendedNextStep':'Root may make its separate one-attempt decision after exact review retention and fresh source/spec/input/workspace/resource checks. Preserve the first actual outcome without automatic retry.',
  'retentionOwner':'/root/upstream_gate, as assigned by root',
  'preserveRelativeLayout':'The manifest uses files. Keep the closed report and sibling simulator-0804-r4-source-observations directory at their recorded relative paths.',
  'doNotRewrite':'Frozen R1/R2/R3 source, outcomes, specifications and prior reviews remain immutable. No new source or runtime correction is requested by this review.'
 }
}
out=CLOSED/'simulator-0804-r4-source-review.json'
encoded=(json.dumps(report,indent=2,ensure_ascii=False,sort_keys=True)+'\n').encode()
with out.open('xb') as f:f.write(encoded)
entries=[local_binding(f) for f in sorted(OBS.iterdir()) if f.is_file()]
entries.append(local_binding(out))
manifest={
 'schema':1,
 'kind':'Independent R4 focused source review bundle',
 'reviewer':'/root/quality_upstream',
 'conversationID':report['conversationID'],
 'sourceCommit':a['commit'],
 'reviewFile':out.name,
 'files':entries,
 'fileCountExcludingManifest':len(entries),
 'bytesExcludingManifest':sum(x['bytes'] for x in entries),
 'scope':'Saved source observations and attributed source-only review. No runtime or preflight receipt.',
 'preserveRelativeLayout':True
}
mf=CLOSED/'simulator-0804-r4-source-review-manifest.json'
with mf.open('xb') as f:f.write((json.dumps(manifest,indent=2,sort_keys=True)+'\n').encode())
# Check only bytes just written and listed, not source/runtime behavior.
for row in entries:
 data=(CLOSED/row['path']).read_bytes()
 assert len(data)==row['bytes'] and sha(data)==row['sha256']
print(json.dumps({'report':raw(out),'manifest':raw(mf),'bundleFileCount':len(entries)+1,'bundleBytes':sum(x['bytes'] for x in entries)+mf.stat().st_size,'disposition':report['disposition']},indent=2))

