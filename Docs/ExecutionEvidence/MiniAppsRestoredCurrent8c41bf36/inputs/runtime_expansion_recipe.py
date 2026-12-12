"""Pure preparation of the reviewed UI13 successor after actual Products closure.

Returns candidate bytes only. Root reviews and exclusively installs the exact
four-token expansion after new resource coordination. No process or file writes.
"""
import ast
import hashlib
import json
import re
from closed_build_receipts import validate_closed_values

SOURCE='22e44627f0cd6b8ea0bd72e5c59f3daf0bfed3e3'
TREE='b9f96d9a621b12306c191abe453993d93960984c'
SOURCE_PLAN_SHA256='798a5020203346d90f3bba88b66d49f2b45338d5a08af54674fb4ab2567e77fc'
M_SHA256='5e9404c26f968cdb956adeb439a8d58dbd3029e26abe47ab5326476af91a4450'
RESOURCE_SHA256='c2af6d486a285acc2f76c2e331d3ee27e33e8838f30fee87c6b7b60f3224590f'
PRODUCTS_M_SHA256='0e27650764724d4affa425e0b48c1b1b5e692086c99117e1cf1c7d5ae612f231'
PRODUCTS_PEER_SHA256='22be3fd3fe1e012dd9d327a908773b188d1504a81a58328b711754b8a09d86dc'
B='/Users/m1/builds/hanlin-miniapps-release-8c41bf36'
TOKENS={'__BUILD_RECEIPT_SHA256__':'buildReceiptSHA256','__PRODUCTS_CUSTODY_SHA256__':'productsCustodySHA256','__RUNTIME_PLAN_SHA256__':'runtimePlanSHA256','__RUNTIME_PHASE_BINDING_SHA256__':'selfSHA256'}

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def require_digest(value):
    assert isinstance(value,str)and re.fullmatch('[0-9a-f]{64}',value)
    return value

def consumer_values(ui_raw,ui_peer_raw,products_raw,products_peer_raw):
    ui=json.loads(ui_raw);peer=json.loads(ui_peer_raw)
    products=json.loads(products_raw);products_peer=json.loads(products_peer_raw)
    assert ui['schema']=='HANLIN_MINI_UI17_FRESH_CUSTODY_SOURCE_V1'
    assert ui['source']==peer['source']==SOURCE and ui['tree']==TREE
    assert ui['originalBFTManifestSHA256']==M_SHA256 and ui['runtimeBindingFields']==TOKENS
    assert peer['status']=='SOURCE_PROCEDURE_PEER_PASS'and peer['sourceManifestSHA256']==digest(ui_raw)
    for key in ['runtimeTemplateSHA256','runtimeAdmissionSHA256','runtimeRecipeSHA256','productsManifestSHA256','productsPeerSHA256','closedBuildGuardSHA256','runtimeFixtureSHA256','productsGateGuardSHA256','productsVerificationManifestSHA256','productsVerificationPeerSHA256','currentCacheAuthoritySHA256','freshCustodyAuthoritySHA256']:
        assert require_digest(ui[key])==peer[key]
    assert digest(products_raw)==ui['productsManifestSHA256']==PRODUCTS_M_SHA256
    assert digest(products_peer_raw)==ui['productsPeerSHA256']==PRODUCTS_PEER_SHA256
    assert products['schema']=='HANLIN_MINI_PRODUCTS13_FRESH_CUSTODY_SOURCE_V1'and products['originalBFTManifestSHA256']==M_SHA256
    assert products['source']==products_peer['source']==SOURCE and products['tree']==TREE
    assert products_peer['status']=='SOURCE_PROCEDURE_PEER_PASS'and products_peer['sourceManifestSHA256']==PRODUCTS_M_SHA256
    for key in ['productsProducerSHA256','closedBuildGuardSHA256','productsAdmissionSHA256','darwinXattrsSHA256','currentCacheHelperSHA256','freshCustodyContractSHA256','planSHA256']:assert products_peer[key]==products[key]
    assert products['closedBuildGuardSHA256']==ui['closedBuildGuardSHA256']
    return ui,products

def make_plan(source_plan_raw,manifest_raw,current_resources_raw,build_raw,custody_raw,ui_raw,ui_peer_raw,products_raw,products_peer_raw,closed_authority_raw,closed_build_raw,closed_products_raw):
    """Build a plan only from the genuine successful BFT and Products closure."""
    assert digest(source_plan_raw)==SOURCE_PLAN_SHA256 and digest(manifest_raw)==M_SHA256
    original=json.loads(source_plan_raw);manifest=json.loads(manifest_raw);current=json.loads(current_resources_raw)
    ui,products=consumer_values(ui_raw,ui_peer_raw,products_raw,products_peer_raw)
    assert digest(closed_authority_raw)==products['closedBuildAuthority']['sha256']=='7a5afff59824a60273520ef58ec3607df394f04b473330f89372a7cfa426381a'
    assert digest(closed_build_raw)==products['closedBuildClosure']['sha256']=='d97ce5c02158c1193f652dddfbc9ac16b929cbe9453e9beca13307a4a8eacb97'
    authority=json.loads(closed_authority_raw);closed_build=json.loads(closed_build_raw)
    assert digest(current_resources_raw)==manifest['currentResources']['sha256']
    assert current['status']=='ACTUAL_CLOSED_CREATOR06_RESOURCE_AUTHORITY'
    assert current['source']==SOURCE and current['tree']==TREE and current['creator']['qualification']['sha256']==RESOURCE_SHA256
    build=json.loads(build_raw);custody=json.loads(custody_raw)
    validate_closed_values(build,digest(build_raw),closed_build,authority)
    assert build['status']=='BUILD_SUCCEEDED'and build['source']==SOURCE and build['tree']==TREE
    assert build['procedureManifestSHA256']==M_SHA256 and build['exit']==0 and build['timedOut']is False
    assert build['allCommandGroupsClosed']is True and build['termination']['owned_process_group_empty']is True
    assert build['sourceBefore']==build['sourceImmediatelyBeforeBuild']==build['sourceAfter']
    assert build['simulatorCleanup']['status']=='SHUTDOWN_CONFIRMED'
    assert build['currentResourcesQualification']==current['creator']['qualification']and build['device']==current['currentDevice']
    assert build['newTestsInvoked']==build['newResolveInvocations']==build['directManualA2UIGeneratorInvocations']==0
    assert custody['status']=='ORIGINAL_PRODUCTS_APFS_CUSTODY_VERIFIED'and custody['source']==SOURCE
    assert custody['nativeReceiptSHA256']==digest(build_raw)and custody['sourceBindingSHA256']==build['sourceBindingSHA256']
    assert custody['actualUITestBundle']['executableRelativePath']in custody['files']and custody['allOwnGroupsClosed']is True
    expected_products={'manifestSHA256':PRODUCTS_M_SHA256,'peerSHA256':PRODUCTS_PEER_SHA256,'productsProducerSHA256':products['productsProducerSHA256'],'closedBuildGuardSHA256':products['closedBuildGuardSHA256'],'productsAdmissionSHA256':products['productsAdmissionSHA256'],'darwinXattrsSHA256':products['darwinXattrsSHA256']}
    assert custody['postBuildConsumer']==expected_products
    proof=custody['closedBuildReceiptAuthentication']
    assert proof['status']=='ACTUAL_BFT13_CLOSED_RECEIPTS_AUTHENTICATED_NO_HISTORICAL_PID_PROBE'
    assert proof['buildStateSHA256']==digest(build_raw)and proof['closure']==products['closedBuildClosure']and proof['authority']==products['closedBuildAuthority']
    assert proof['originalGroups']==137 and proof['originalStreams']==274 and proof['historicalPIDProbes']==proof['signals']==proof['newNativeInvocations']==0
    closed_products=json.loads(closed_products_raw)
    assert closed_products['schema']=='HANLIN_MINI_PRODUCTS13_ACTUAL_CLOSURE_V1'and closed_products['status']=='ACTUAL_PRODUCTS13_CUSTODY_CLOSED'
    assert closed_products['source']==SOURCE and closed_products['ProductsCustodyAccepted']is True and closed_products['allOriginalCapturedGroupsClosed']is True
    assert closed_products['manifest']['sha256']==PRODUCTS_M_SHA256 and closed_products['peer']['sha256']==PRODUCTS_PEER_SHA256
    assert closed_products['custody']['path']==B+'/evidence/mini8403-original-bft-runtime13/PRODUCTS-CUSTODY.json'and closed_products['custody']['sha256']==digest(custody_raw)
    assert closed_products['rootExitCode']==0 and closed_products['nativeCloneInvoked']is True and closed_products['capturedGroups']>0
    assert closed_products['rawStreams']==2*closed_products['capturedGroups']and len(closed_products['savedFullManifests'])==3
    assert closed_products['ownReader']['raw']['exit_code']==0 and closed_products['ownReader']['raw']['timed_out']is False
    assert closed_products['ownReader']['raw']['termination']['owned_process_group_empty']is True
    products_closure={'path':B+'/evidence/mini8403-products13-actual-closure02/CLOSURE.json','sha256':digest(closed_products_raw),'bytes':len(closed_products_raw)}
    device={**current['currentDevice'],'createdByThisProcedure':True,'creationOccurredInAttempt':'fresh-owned-resources-source06','creationOccurredInThisAttempt':False,'resourcesQualificationSHA256':RESOURCE_SHA256,'ownershipReceiptSHA256':current['creator']['device']['sha256']}
    plan={'source':SOURCE,'tree':TREE,'sourcePlanSHA256':SOURCE_PLAN_SHA256,'sourceProcedureManifestSHA256':M_SHA256,'selection':original['selection'],'inputs':{k:v['sha256']for k,v in original['sourceInputs'].items()},'buildReceiptSHA256':digest(build_raw),'productsCustodySHA256':digest(custody_raw),'resolveQualificationSHA256':'d26334a421d0c1d4fc62a3bb165310f4630dc00a725aca7ad40d9b15a6c21852','dependencyQualificationSHA256':'349cff28b897a52b8037d745f55383333838cfe1ce4786ab2e628b1dceb8bac8','device':device,'postBuildConsumerManifestSHA256':PRODUCTS_M_SHA256,'postBuildConsumerPeerSHA256':PRODUCTS_PEER_SHA256,'uiConsumerManifestSHA256':digest(ui_raw),'uiConsumerPeerSHA256':digest(ui_peer_raw),'closedBuildAuthority':products['closedBuildAuthority'],'closedBuildClosure':products['closedBuildClosure'],'productsClosure':products_closure}
    assert len(plan['selection']['selectors'])==12
    return (json.dumps(plan,indent=2,sort_keys=True)+'\n').encode()

def render_exact_template(template_raw,manifest_raw,ui_raw,ui_peer_raw,products_raw,products_peer_raw,plan_raw,phase_binding_raw):
    """Four-token expansion of the separately reviewed template, not the old template."""
    assert digest(manifest_raw)==M_SHA256
    manifest=json.loads(manifest_raw);rows=[r for r in manifest['procedureFiles']if r['runtimeExpansionRequired']]
    assert len(rows)==1 and rows[0]['installName']=='run-original-mini8403-ui1213.py'
    ui,products=consumer_values(ui_raw,ui_peer_raw,products_raw,products_peer_raw)
    assert ui['originalRuntimeTemplateSHA256']==rows[0]['sha256']
    assert digest(template_raw)==ui['runtimeTemplateSHA256']==ui['runtimeTemplate']['sha256']and len(template_raw)==ui['runtimeTemplate']['bytes']
    assert manifest['runtimeBindingFields']==ui['runtimeBindingFields']==TOKENS
    assert ui['runtimeInstallName']=='run-original-mini8403-ui17.py'
    plan=json.loads(plan_raw);phase=json.loads(phase_binding_raw)
    assert plan['source']==phase['source']==SOURCE and plan['tree']==phase['tree']==TREE
    assert plan['sourcePlanSHA256']==phase['sourcePlanSHA256']==SOURCE_PLAN_SHA256
    assert plan['sourceProcedureManifestSHA256']==phase['procedureManifestSHA256']==M_SHA256
    assert phase['runtimePlanSHA256']==digest(plan_raw)
    assert phase['resourcesQualificationSHA256']==plan['device']['resourcesQualificationSHA256']==RESOURCE_SHA256
    for key,value in [('postBuildConsumerManifestSHA256',PRODUCTS_M_SHA256),('postBuildConsumerPeerSHA256',PRODUCTS_PEER_SHA256),('uiConsumerManifestSHA256',digest(ui_raw)),('uiConsumerPeerSHA256',digest(ui_peer_raw))]:
        assert plan[key]==phase[key]==value
    assert phase['productsClosure']==plan['productsClosure']and phase['productsClosure']['path']==B+'/evidence/mini8403-products13-fresh-custody01-actual-closure01/CLOSURE.json'
    require_digest(phase['productsClosure']['sha256'])
    for key in ['buildReceiptSHA256','productsCustodySHA256','resolveQualificationSHA256','dependencyQualificationSHA256']:
        assert phase[key]==plan[key];require_digest(phase[key])
    assert phase['productsVerification']==ui['productsVerification']
    fresh=ui['freshCustodyAuthority'];assert fresh==phase['freshCustodyAuthority']==plan['freshCustodyAuthority']==phase['productsVerification']['authority']
    assert fresh=={'path':B+'/evidence/mini8403-products13-fresh-custody01-actual-closure01/FRESH-PRODUCTS-CUSTODY-AUTHORITY.json','sha256':'852eb174595594735ed6a6718d8e3dd8a38c4dcac0b110f79879e7cd2ae76863','bytes':8853}
    assert ui['freshCustodyAuthoritySHA256']==fresh['sha256']
    cache=ui['currentPackageCacheAuthority'];assert cache==phase['currentPackageCacheAuthority']==plan['currentPackageCacheAuthority']==phase['productsVerification']['currentPackageCacheAuthority']
    assert set(cache)=={'path','sha256','bytes'} and cache['path']==B+'/evidence/mini8403-package-cache-reconstruction01-actual-closure01/CURRENT-PACKAGE-CACHE-AUTHORITY.json'
    require_digest(cache['sha256']);assert type(cache['bytes'])is int and cache['bytes']>0
    assert ui['currentCacheAuthoritySHA256']=='a514986ebe6196bc9ee1fd7ad3e5490cfc5ec0c88e5c9b04ec6f7a20c7073913'
    assert ui['productsVerificationManifestSHA256']==phase['productsVerification']['sourceManifest']['sha256']
    assert ui['productsVerificationPeerSHA256']==phase['productsVerification']['sourcePeer']['sha256']
    assert phase['productsVerificationCoordination']['path']==B+'/evidence/mini8403-products13-fresh-custody-verifier-source08/COORDINATION.json'
    require_digest(phase['productsVerificationCoordination']['sha256'])
    assert type(phase['productsVerificationCoordination']['bytes'])is int and phase['productsVerificationCoordination']['bytes']>0
    require_digest(phase['coordinationSHA256'])
    values={**phase,'selfSHA256':digest(phase_binding_raw)}
    text=template_raw.decode('utf-8');counts={}
    for token,key in TOKENS.items():
        counts[token]=text.count(token);assert counts[token]>0
        text=text.replace(token,require_digest(values[key]))
    assert all(token not in text for token in TOKENS)
    ast.parse(text)
    return text.encode('utf-8'),{'status':'SOURCE_CANDIDATE_ONLY_REVIEWED_GUARD_SUCCESSOR_FOUR_TOKEN_EXPANSION','originalTemplateSHA256':rows[0]['sha256'],'reviewedSuccessorTemplateSHA256':digest(template_raw),'candidateSHA256':digest(text.encode('utf-8')),'planSHA256':digest(plan_raw),'phaseBindingSHA256':digest(phase_binding_raw),'uiConsumerManifestSHA256':digest(ui_raw),'uiConsumerPeerSHA256':digest(ui_peer_raw),'productsManifestSHA256':PRODUCTS_M_SHA256,'productsPeerSHA256':PRODUCTS_PEER_SHA256,'replacementCounts':counts,'exclusiveInstallPath':B+'/'+ui['runtimeInstallName'],'installationOrRuntimePerformed':False}
