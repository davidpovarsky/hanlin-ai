#!/usr/bin/env python3
"""Freeze the independent source-review result from already saved observations."""
import datetime
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
closed = root / 'closed'
closed.mkdir(exist_ok=False)
def digest(b):
    return hashlib.sha256(b).hexdigest()
def read_json(p):
    return json.loads((root/p).read_bytes())
def identity(p):
    b=(root/p).read_bytes()
    return {'path': p, 'bytes': len(b), 'sha256': digest(b)}
def write_new(p, obj):
    b=(json.dumps(obj, indent=2, sort_keys=True)+'\n').encode()
    with p.open('xb') as f:
        f.write(b)
    return {'bytes': len(b), 'sha256': digest(b)}

static=read_json('observations/static-bindings.json')
addendum=read_json('observations/relative-path-disposition.json')
assert addendum['originalObservationSHA256']==identity('observations/static-bindings.json')['sha256']
assert addendum['status']=='REVIEWER_RELATIVE_PATH_ASSERTION_RESOLVED'
assert addendum['unaffectedOriginalChecks']==177 and addendum['resolvedSourceChecks']==28
batch=read_json('source/batch-plan.json')
outer=read_json('source/outer-preparation.json')
history={
    'schema':1,
    'scope':'Reviewer-only saved text/AST custody and display history; not collector, network-source, archive, signature, test or native execution.',
    'initialRemoteReader': read_json('observations/reader-history.json'),
    'sourceCapture': {'bytes':59049,'sha256':'8a5ff0353cd47dd7e2aa7abe6a439bd6f92bba28594009cf43966f87b5171e6a','files':28,'textBytes':230338},
    'referenceCapture': {'bytes':27007,'sha256':'4068700d0ef2f468a5b8a65b93f4d1cc81e17eefa559c0ae69633391e0f9e709','files':21,'textBytes':114924},
    'referenceResponseContextTruncation':'The reference-reader response had already been stored. Its small structured completion was recovered from that stored tool response; the saved references were not reread remotely. Compressed saved-text bytes were then transferred in three bounded chunks.',
    'optionalDisplayTruncation':'One local display of lexical declarations/plans was truncated. It is not the authoritative raw source record; exact saved source/reference snapshots and the mechanical bindings are authoritative. No collector or original request was repeated.',
    'staticBindingPathError': {'original':identity('observations/static-bindings.json'),'correction':identity('observations/relative-path-disposition.json'),'description':'Initial static reader combined a full-path prefix assertion with already relative per-file paths. All 28 affected checks were conservatively false; 177 other comparisons passed. The additive correction verifies those 28 source byte/SHA/Git-blob and safe relative-path identities only. The initial result and reader remain unchanged.'},
    'operationalCounts': {'collectorImports':0,'collectorExecutions':0,'testsExecuted':0,'sourceHTTPRequests':0,'archivePayloadReads':0,'signatureOperations':0,'runtimeOrNativeOperations':0,'actualOutputDirectoryProbes':0,'dispatcherExecutions':0},
}
write_new(root/'observations/review-scope-and-read-history.json',history)

profiles=[]
for p in static['profiles']:
    name=p['profile']
    profiles.append({
        'profile':name,
        'originalAportsRevision':p['originalAportsRevision'],
        'originalRecipe':p['recipe'],
        'collector':identity('source/'+name+'/collect_support.py'),
        'specification':identity('source/'+name+'/specification.json'),
        'plan':identity('source/'+name+'/plan.json'),
        'maximumRequests':p['maximumRequests'],
        'inputs':p['inputs'],
        'helperByteAndASTParity': {'count':18,'names':p['unchangedDefinitions']},
        'changedDefinitions':p['changedDefinitions'],
        'changedGlobalAssignmentNames':[x['name'] for x in p['assignmentChanges']],
        'runControlAST':'Equal to the original UNIT6 run after normalizing string constants only; numeric/control AST remains equal.',
        'newOuterSlot':p['outerIdentitySlot'],
        'actualCollectionStatus':'NOT_RUN',
        'downloadedByteSize':'UNKNOWN_NOT_REQUESTED',
        'downloadedSHA256':'UNKNOWN_NOT_REQUESTED',
    })

report={
    'schema':1,
    'reviewID':'hanlin-nine-ordinary-local-inputs-source-review-20261209',
    'reviewer':'/root/upstream_gate',
    'sourceOwner':'/root/mac2_inventory',
    'parent':'/root',
    'conversationID':'conv-ff770f81be75451e8b0afb40f1d7e7da',
    'closedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'disposition':'NO_BLOCKING_FINDINGS_FOR_FROZEN_NINE_LOCAL_INPUT_SOURCE_PROFILES',
    'reviewedRevision':'1b41c57d91f5c14eaff36560eb115fe2b5c9c894',
    'reviewedSourceRoot':'/Users/m1/builds/hanlin-linux-ci-controls-ff770f81',
    'reviewedPrefix':'docs/runtime/linux/ordinary-local-source-batch-20261209',
    'frozenManifest':identity('source/manifest.json'),
    'frozenBatchPlan':identity('source/batch-plan.json'),
    'scope':'Independent source/spec/text review of exactly nine future original GitLab file-API custody requests: bzip2 six, ncurses one, readline two. This is not an execution review, source-completeness decision, legal approval, security clearance or authorization to dispatch.',
    'qualificationIsNewAndProfileSpecific':True,
    'inheritedUNIT6ExecutionAcceptanceTransferred':False,
    'originalCollectorBaseline':batch['collectorBaseline'],
    'originalOuterBaseline':batch['originalOuterBaseline'],
    'sourceAndReferenceBinding':{
        'sourceFiles':28,'sourceTextBytes':230338,'manifestPayloads':27,
        'retainedTextReferences':21,'referenceTextBytes':114924,
        'method':'Read exact frozen Git blob text, independently recompute saved-text byte length/SHA256/Git blob, compare complete frozen manifest, then parse AST and JSON as data. No reviewed module was imported or executed.',
        'sourceSnapshot':identity('source-read.json.gz'),
        'referenceSnapshot':identity('references-read.json.gz'),
        'originalStaticObservation':identity('observations/static-bindings.json'),
        'relativePathCorrection':identity('observations/relative-path-disposition.json'),
        'sourceBindingsAcceptedAfterAddendum':28,
        'otherCompletedStaticComparisons':177,
        'notATestSuite':True,
    },
    'profiles':profiles,
    'reviewedDecisions':[
        {'area':'New exact source identities','conclusion':'The three fixed original aports commits, recipe SHA256/Git-blob identities, retained API ref/commit/path/size, and literal pkgname/version/release agree. The collector rechecks the recipe, lexical declaration and original authentication blobs at their fixed local Git reference before any request.'},
        {'area':'Exact nine request scope','conclusion':'Only the initial literal local-source lines are admitted, in original recipe order. Every selected filename, encoded API path, immutable ref and recipe SHA512 equals its full specification row. Archive URLs remain unrequested; source expressions and append loops are not evaluated.'},
        {'area':'Readline exclusions','conclusion':'readline83-001.patch, readline83-002.patch and readline83-003.patch remain recorded checksum declarations but are outside the initial two-name local block. The collectors and specs contain no request for these three upstream patches. The original append loop is not executed.'},
        {'area':'Original helpers and narrow delta','conclusion':'All 18 original helper/class definitions match the UNIT6 baseline in exact source segment bytes and AST. Only validate_spec and run differ. The latter has string-only AST changes. Imports, top-level node shape and main entrypoint are unchanged; 12 global assignments change only recipe/path/hash/allowlist/count/output identities.'},
        {'area':'Pre-request identity and ownership','conclusion':'Original validate_spec requires an exact clean controller HEAD, correct own path, exact Git-byte collector/spec equality, caller-bound spec SHA and collector SHA. The single new output must be absent and nonsymlink with an exact resolved parent. Output/storage prerequisites are checked during a future actual attempt; this review made no live preflight.'},
        {'area':'API authentication and ambiguity','conclusion':'The unchanged decoder rejects duplicate JSON keys and nonfinite values, requires exact filename/path/ref/commit and typed size, bounds remaining decoded bytes before strict base64 decoding, compares actual decoded size/SHA256/Git blob and original recipe SHA512, and preserves last_commit_id without falsely requiring it equal ref. Present safe identity headers must agree. Invalid UTF-8/NUL support text is rejected.'},
        {'area':'Transport and first failure','conclusion':'The unchanged original transport uses default TLS, no redirects, an empty proxy handler, no credential headers, and sequential exact file URLs. HTTP errors, including 404, are terminal; no alternate, retry, remaining-row continuation or next-profile execution occurs inside a collector after failure. Root must separately stop the serial batch after any non-accepting or unknown outcome.'},
        {'area':'Finite bounds and evidence retention','conclusion':'The original 20-second signal deadline covers the request/read loop, with 570 seconds work and 30 seconds evidence closure within the 600-second collector campaign. Raw response/selected headers/timing, decoded support bytes and identity receipts are retained under explicit response/decoded/aggregate/owned caps. The same original outer remains required, including its 600-second child bound and owned-group 10/5-second termination grace.'},
        {'area':'Honest unknowns and outcomes','conclusion':'Unknown support-file sizes and whole-content SHA256 values remain null/NOT_REQUESTED before actual retrieval. Original recipe SHA512 is a prospective equality requirement, not evidence of a completed download. No archived source payload was opened or rehashed for this review.'},
        {'area':'Future dispatch slots','conclusion':'The three outer slots bind new collector/spec/output/outer paths, but execution HEAD and new peer fields intentionally remain null. They must be concretely bound to this newly retained review and a clean execution HEAD by root before dispatch. No old UNIT6 review may be relabeled, and no executable new outer exists in this source freeze.'},
    ],
    'boundsPerProfile':batch['limitsPerProfile'],
    'rootBatchSemantics':{
        'order':['bzip2','ncurses','readline'],'requestCaps':[6,1,2],
        'maximumRequestsIfAllPriorProfilesAccept':9,
        'serialOnly':True,'rootAloneDispatches':True,'stopAfterFirstNonAcceptingOrUnknownOutcome':True,
        'maximumOwnRetainedStorageBytesAcrossProfiles':batch['maximumOwnRetainedStorageBytesAcrossProfiles'],
        'proposedBatchFreeSpaceEnvelopeBytes':batch['proposedBatchFreeSpaceEnvelopeBytes'],
        'envelopeIsNotActualResourceMeasurement':True,
        'maximumCollectorTimeIfAllThreeCompleteSeconds':1800,
        'additionalOuterTerminationGraceOnFailureSeconds':[10,5],
    },
    'coverage':{'historicalWithReferencedCustody':97,'historicalTotalLedgerRows':266,'newRowsFromPreparationOrReview':0,'maximumPotentialAdditionalRowsOnlyAfterActualVerifiedCustody':9,'completeCorrespondingSource':False},
    'limitsAndUnprovedFacts':[
        'The nine support contents have not been requested, authenticated or applied by this reviewed profile; network accessibility, future responses, exact payload sizes and runtime closeout remain unproved.',
        'The retained prior archive receipt JSON files are context only. Neither their archive payloads nor any original signatures/binaries were reopened or rehashed.',
        'Only the initial local-support declarations are covered. Computed upstream source selection, appended readline patches, patch application, complete source/notice/build-toolchain obligations and redistribution are not established.',
        'The profiles do not implement a new resolver, source manager, batch scheduler, engine, workflow or policy. Root still owns each concrete dispatcher and any later custody/ledger update.',
        'Frozen source/profile labels such as NOT_RUN and pending peer/dispatch are historical source-preparation statements; this review does not rewrite them.',
    ],
    'reviewerReadCorrections':{
        'history':identity('observations/review-scope-and-read-history.json'),
        'remoteInitialCountErrorPreserved':True,
        'localRelativePathCheckErrorPreserved':True,
        'correctionsAffectedOnlySavedTextReaders':True,
        'noCollectorOrRequestReplay':True,
    },
    'reviewerOperations':history['operationalCounts'],
    'blockingFindings':[],
    'executionStatus':'NOT_RUN',
    'dispatchAuthorizedByThisReview':False,
    'rootSeparateDispatchDecisionRequired':True,
    'G0Approved':False,'legalClearance':False,'securityClearance':False,'productAcceptance':False,'distributionAllowed':False,
}
report_name='nine-local-inputs-source-review.json'
report_identity=write_new(closed/report_name,report)
paths=[
    'closed/'+report_name,
    'source-read.json.gz','references-read.json.gz',
    'observations/source-read-identity.json','observations/reader-history.json',
    'observations/review_static_bindings.py','observations/static-bindings.json',
    'observations/dispose_relative_path_check.py','observations/relative-path-disposition.json',
    'observations/review-scope-and-read-history.json','observations/close_source_review.py',
]
files=[]
for p in paths:
    item=identity(p)
    item['path']=report_name if p=='closed/'+report_name else '../'+p
    files.append(item)
manifest={'schema':1,'reviewedRevision':report['reviewedRevision'],'scope':'Independent source-only review evidence; relative layout required. Original source text is compressed as saved JSON snapshots, not source-archive payloads.','files':files,'payloadCount':len(files),'payloadBytes':sum(x['bytes'] for x in files)}
manifest_identity=write_new(closed/'nine-local-inputs-source-review-manifest.json',manifest)
for p in paths:
    (root/p).chmod(0o444)
(closed/'nine-local-inputs-source-review-manifest.json').chmod(0o444)
print(json.dumps({'report':report_identity,'manifest':manifest_identity,'bundleFilesIncludingManifest':len(files)+1,'bundleBytesIncludingManifest':manifest['payloadBytes']+manifest_identity['bytes'],'disposition':report['disposition'],'reportPath':str(closed/report_name)}))
