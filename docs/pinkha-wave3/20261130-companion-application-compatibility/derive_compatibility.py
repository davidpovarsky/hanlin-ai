"""Finite source-only compatibility proof. No Swift evaluation, network or runtime."""
import ast, hashlib, json, re
from pathlib import Path

B = Path(__file__).resolve().parent
S = B / 'source'
OUT = B / 'packet'
OUT.mkdir(exist_ok=True)

def git_bytes(raw, kind='blob'):
    return hashlib.sha1(kind.encode() + b' ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()

def ref(path):
    raw = path.read_bytes()
    return {'path': str(path.relative_to(B)), 'bytes': len(raw),
            'sha256': hashlib.sha256(raw).hexdigest(), 'gitBlob': git_bytes(raw)}

def dump(name, value):
    p = OUT / name
    p.write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')
    return ref(p)

def source_functions(path, names, scope):
    tree = ast.parse(path.read_bytes())
    nodes = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in names]
    assert {n.name for n in nodes} == set(names)
    exec(compile(ast.Module(nodes, []), str(path), 'exec'), scope)

scope = {'re': re, 'json': json}
source_functions(B/'inspect_closure.py', ['split_top','balanced','call','array','literal','manifest'], scope)
source_functions(S/'IntegrationValidation__project_graph.py', ['parse_project'], scope)
parse, manifest = scope['parse_project'], scope['manifest']
array, literal = scope['array'], scope['literal']
original_project = parse((S/'project-before.pbxproj').read_text())
current_project = parse((S/'project-current.pbxproj').read_text())
objects = original_project['objects']
assert set(objects) == set(current_project['objects'])
changed_objects = [k for k in objects if objects[k] != current_project['objects'][k]]
assert changed_objects == ['C60000000000000000000003']
assert objects[changed_objects[0]]['repositoryURL'] == 'https://github.com/davidpovarsky/hanlin-streaming-markdown'

closure = json.loads((B/'declared-closure.json').read_text())
assert closure['closureTargetSetUnchanged'] and closure['closureDeclarationChanges'] == []
targets = closure['closures']['before']['targets']
assert len(targets) == 69 and len(closure['closures']['before']['products']) == 38
assert 'HanlinChatCore' in targets and 'HanlinAgentCore' not in targets and 'AI_Hanlin' not in targets
assert closure['changedRootTargetDeclarations'] == ['AI_Hanlin']

map_path = B.parent.parent/'apple_release/h6-generator-hosted-prepared1/after/source-input-map.json'
map_raw = map_path.read_bytes()
assert git_bytes(map_raw) == 'b023b75f75f5be8761147deacb5b0417e0939001'
source_map = json.loads(map_raw)
assert len(source_map['rows']) == 3589
mapped = {r['path']: dict(r) for r in source_map['rows']}
assert len(mapped) == 3589
spec_path = B.parent/'companion_continuation1/before/spec.json'
spec = json.loads(spec_path.read_bytes())
baseline = {r['path']: r for r in spec['sharedSourceRows'] + spec['outsideSourceRows']}
compare = json.loads((B/'compare.original.json').read_text())
assert compare['base'] == '4f1be30b4ee52e1d7836eea87464cf082382a4bf'
assert compare['head'] == 'd07c467bd4f7fc18c81ab1a6ac543f3fc1e36830'
assert compare['merge_base_commit']['sha'] == compare['base']
assert (compare['ahead_by'], compare['behind_by'], compare['too_large']) == (5, 0, None)
assert len(compare['files']) == 48 and all(r['status'] in ['added','modified'] for r in compare['files'])
changed = {r['filename']: r for r in compare['files']}

adapters = json.loads((B.parent/'local_agent_adapters1/packet/source-index.json').read_text())
for item in adapters['files']:
    if item['repository'] != 'davidpovarsky/hanlin-ai': continue
    p = B.parent/'local_agent_adapters1'/item['localAfter']
    r = ref(p) if p.is_relative_to(B) else None
    raw = p.read_bytes()
    assert git_bytes(raw) == item['after']['gitBlob']
    assert len(raw) == item['after']['bytes'] and hashlib.sha256(raw).hexdigest() == item['after']['sha256']
    mapped[item['path']] = {'path': item['path'], 'mode': item['mode'], **item['after']}

for path, local in [('Package.swift','root-current.swift'),
                    ('docs/native-artifacts.json','current-native-catalog.json')]:
    r = ref(S/local)
    mapped[path] = {'path':path,'mode':'100644', **{k:r[k] for k in ['bytes','sha256','gitBlob']}}

# All original source under a declared source/resource folder is retained conservatively.
# Explicit excludes and the six-file ExpoWidgetsHost source list remain exact.
# This is a static declared-input census, not a claim about actual swiftc FileLists.
target_rows = []
selected = {}
for name, target in sorted(targets.items()):
    if target['kind'] == 'binaryTarget':
        target_rows.append({'name':name,'kind':'binaryTarget','declaration':target,'sourceFiles':[]})
        continue
    path = literal(target['path'])
    excludes = [literal(x) for x in array(target.get('exclude','[]'))]
    sources = [literal(x) for x in array(target['sources'])] if 'sources' in target else None
    found = []
    for p,r in sorted(mapped.items()):
        if not p.startswith(path+'/'): continue
        relative = p[len(path)+1:]
        if any(relative == x or relative.startswith(x+'/') for x in excludes): continue
        if sources is not None and not any(relative == x or relative.startswith(x+'/') for x in sources): continue
        found.append(p); selected[p] = r
    assert found, name
    target_rows.append({'name':name,'kind':target['kind'],'declaration':target,'sourceFiles':found})

root_entries = {r['path']:r for r in json.loads((B/'root-entries.original.json').read_text())}
mini_files = json.loads((B/'miniapp-files.original.json').read_text())
ext_files = json.loads((B/'extension-files.original.json').read_text())
ext_dirs = json.loads((B/'extension-directories.original.json').read_text())

def verified_file_tree(rows, expected):
    assert rows and all(r['type']=='file' for r in rows)
    raw = b''.join(b'100644 '+Path(r['path']).name.encode()+b'\0'+bytes.fromhex(r['sha'])
                   for r in sorted(rows,key=lambda x:Path(x['path']).name.encode()))
    assert git_bytes(raw,'tree') == expected
    return [{'path':r['path'],'mode':'100644','gitBlob':r['sha'],'bytes':r['size']} for r in rows]

mini_rows = verified_file_tree(mini_files,root_entries['HanlinMiniAppsApp']['sha'])
extension_rows=[]
for directory in ext_dirs:
    rows=[r for r in ext_files if str(Path(r['path']).parent)==directory['path']]
    extension_rows += verified_file_tree(rows,directory['sha'])
raw=b''.join(b'40000 '+r['name'].encode()+b'\0'+bytes.fromhex(r['sha']) for r in sorted(ext_dirs,key=lambda x:x['name'].encode()))
assert git_bytes(raw,'tree') == root_entries['HanlinMiniAppsExtensions']['sha']
assert len(mini_rows)==11 and len(extension_rows)==21
project_source_rows=[];resource_entries=[];build_control_rows=[];generated_resource_entries=[]
for row in closure['projectTargets']:
    target=objects[row['id']]
    for phase in row['phases']:
        kind=phase['phase']['isa']
        if kind not in ['PBXSourcesBuildPhase','PBXResourcesBuildPhase']:continue
        for item in phase['resolvedFiles']:
            reference=item['reference'];p=reference['path']
            matches=[q for q in mapped if q==p or q.startswith(p+'/')]
            if not matches and p=='AI_HLY/RuntimeHostResources.zip':
                assert kind=='PBXResourcesBuildPhase'
                generated_resource_entries.append({'target':row['name'],'path':p,
                    'origin':'Genuine original Host support artifact, restored by the existing strict preparation helper; not a tracked Swift source.',
                    'catalogTarget':'HanlinNodeHostSupport'})
                continue
            assert matches, (row['name'],kind,p)
            for q in matches:selected[q]=mapped[q]
            if kind=='PBXSourcesBuildPhase':project_source_rows.append({'target':row['name'],'path':p,'source':mapped[p]})
            else:resource_entries.append({'target':row['name'],'path':p,'expandedFiles':matches})
    for group_id in target.get('fileSystemSynchronizedGroups',[]):
        group=objects[group_id]
        excluded={p for eid in group.get('exceptions',[]) for p in objects[eid].get('membershipExceptions',[])}
        pool=mini_rows if group['path']=='HanlinMiniAppsApp' else extension_rows
        for r in pool:
            if not r['path'].startswith(group['path']+'/'):continue
            # Plist/entitlements are retained as actual named build inputs as well.
            selected[r['path']]=r
            project_source_rows.append({'target':row['name'],'path':r['path'],'source':r,
                'synchronizedMembership':Path(r['path']).name not in excluded})
    for config_id in objects[target['buildConfigurationList']]['buildConfigurations']:
        build_control_rows.append({'target':row['name'],'configuration':objects[config_id]})
    for phase in row['phases']:
        if phase['phase']['isa']=='PBXShellScriptBuildPhase':
            build_control_rows.append({'target':row['name'],'shellPhase':phase['phase']})

for p in selected:
    if p not in changed:
        # Complete primary compare establishes both Git and mode preservation.
        selected[p]['comparison']='UNCHANGED_COMPLETE_PRIMARY_COMPARE'
consumed_changes=sorted(set(selected)&set(changed))
chat_paths=sorted(p for p in changed if p.startswith('Packages/HanlinPlatform/Sources/HanlinChatCore/'))
locale='Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings'
assert len(chat_paths)==4 and consumed_changes==sorted(chat_paths+[locale]),consumed_changes
diff_rows=[]
for p in consumed_changes:
    assert p in baseline
    before={k:baseline[p][k] for k in ['path','mode','gitBlob','bytes']}
    after={k:selected[p][k] for k in ['path','mode','gitBlob','bytes']}
    assert before['mode']==after['mode'] and before['gitBlob']!=after['gitBlob']
    diff_rows.append({'path':p,'before':before,'after':after})

before_locale=json.loads((S/'localization-before.xcstrings').read_text())
after_locale=json.loads((S/'localization-current.xcstrings').read_text())
assert len(before_locale['strings'])==1306 and len(after_locale['strings'])==1309
assert all(v==after_locale['strings'][k] for k,v in before_locale['strings'].items())
assert {k:v for k,v in before_locale.items() if k!='strings'} == {k:v for k,v in after_locale.items() if k!='strings'}
added_locale={k:v for k,v in after_locale['strings'].items() if k not in before_locale['strings']}

wire_paths = {
 'MiniAppContracts.swift':'Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppContracts.swift',
 'MiniAppBridgeStore.swift':'Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppBridgeStore.swift',
 'MiniAppPreferences.swift':'Packages/HanlinMiniAppsBridge/Sources/HanlinMiniAppsBridge/MiniAppPreferences.swift',
 'MiniAppAuthoringTransfer.swift':'Packages/HanlinProductSplit/Sources/HanlinProductSplit/MiniAppAuthoringTransfer.swift',
 'HanlinCompactAgentContracts.swift':'Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinCompactAgentContracts.swift',
 'HanlinExternalMiniAppSession.swift':'AI_HLY/Downstream/ProductSplitIntegration/HanlinExternalMiniAppSession.swift',
 'HanlinScriptRuntimeContracts.swift':'Packages/HanlinPlatform/Sources/HanlinScriptContracts/HanlinScriptRuntimeContracts.swift',
 'HanlinExtensionHostConfiguration.swift':'Packages/HanlinPlatform/Sources/HanlinExtensionContracts/HanlinExtensionHostConfiguration.swift',
 'scripting-ai-integration.swift':'AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatformAIIntegration.swift',
 'application-lifecycle.swift':'AI_HLY/Downstream/SDK/HanlinApplicationLifecycle.swift',
 'scripting-platform.swift':'AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatform.swift',
 'APIKeys.swift':'AI_HLY/Model/APIKeys.swift',
 'HanlinChatEngine.swift':'Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatEngine.swift',
}
whole_reads=[]
for local,p in wire_paths.items():
    identity=ref(S/local)
    assert identity['gitBlob']==mapped[p]['gitBlob'] and identity['bytes']==mapped[p]['bytes']
    assert p not in changed
    whole_reads.append({'repositoryPath':p,'primaryIdentity':mapped[p],'retainedWhole':identity,'sameAtBothCommits':True})
publisher=(S/'scripting-ai-integration.swift').read_text()
assert 'company.uppercased() != "LOCAL"' in publisher
assert 'company = key.company, !company.isEmpty, company.uppercased() != "LOCAL"' in publisher
assert 'apiType: selectedKey.apiType.rawValue' in publisher and 'supportsToolUse: false' in publisher
assert 'try store.clear()' in publisher
api=(S/'APIKeys.swift').read_text()
api_cases=re.findall(r'^    case (\w+) = "([^"]+)"', api[api.index('enum APIType'):api.index('enum APIFrom')],re.M)
assert api_cases==[('openAI','OpenAI'),('openAIResponse','OpenAI-Response'),('gemini','Gemini'),('anthropic','Anthropic')]

remote=spec['expectedResolvedPins']
app_seed=json.loads((S/'application-authored78-seed.json').read_text())
assert len(remote)==41 and len(app_seed['pins'])==78
rmap={r['identity']:r for r in remote};amap={r['identity']:r for r in app_seed['pins']}
assert set(rmap)<=set(amap)
remote_changes=[{'identity':n,'companion':rmap[n],'applicationAuthoredInput':amap[n]} for n in sorted(rmap) if rmap[n]!=amap[n]]
assert [r['identity'] for r in remote_changes]==['hanlin-streaming-markdown','swift-cmark','swift-log','swift-syntax']
direct=['a2ui','ios-spm','opentelemetry-swift-core','swift-ai-sdk','swcompression','swiftsoup','swiftyjson','zipfoundation']
assert all(rmap[n]==amap[n] for n in direct)
binary=[r for r in target_rows if r['kind']=='binaryTarget']
catalog=json.loads((S/'current-native-catalog.json').read_text())
assert ref(S/'current-native-catalog.json')['gitBlob']=='4e35a7eed958b03bbd817208263dbc9f1161eb2d'
assert catalog['inputSHA256']==spec['nativeInputs']
assert len(catalog['inputSHA256'])==16
assert not set(spec['nativeInputs'])&set(changed)

classification=[]
for p in sorted(changed):
    if p in chat_paths:decision='CONSUMED_CHATCORE_SCOPED_REMOTE_BEHAVIOR_REVIEW'
    elif p==locale:decision='CONSUMED_RESOURCE_ADDITIVE_THREE_KEYS_ONLY'
    elif p=='AI_HLY.xcodeproj/project.pbxproj':decision='ONLY_UNCONSUMED_RENDERER_REFERENCE_CHANGED'
    elif p=='Package.swift':decision='ONLY_UNCONSUMED_AI_HANLIN_TARGET_CHANGED'
    elif p=='Packages/HanlinPresentationSDK/Package.swift':decision='ONLY_UNCONSUMED_CHATUI_RENDERER_PIN_CHANGED'
    elif p=='docs/native-artifacts.json':decision='SAME_GENUINE_PREPARED_CATALOG_ADOPTED_BY_D07'
    elif p=='docs/agent-sdk/unified-package-manifest.json':decision='FULL_APPLICATION_GENERATION_METADATA_OUTSIDE_COMPANION_RUNTIME'
    elif p.startswith('Packages/HanlinAgentSDK/'):decision='AGENTCORE_OR_TEST_OUTSIDE_COMPANION_69_TARGET_CLOSURE'
    else:decision='APP_ONLY_OR_TEST_NOT_IN_ORIGINAL_MINIAPPS_PRODUCT_MEMBERSHIP'
    classification.append({'path':p,'primaryChange':changed[p],'disposition':decision})

source_closure={'schema':'hanlin-miniapps-complete-declared-input-closure-v1',
 'sourceBases':{'companion':compare['base'],'application':compare['head']},
 'scope':'Conservative complete tracked files under all 69 declared target source/resource roots, exact explicit-source/exclude lists, all original PBX explicit source/resource entries, and all app/extension synchronized-group files. Not actual compiler FileLists.',
 'targetCount':len(targets),'rootProductCount':38,'projectTargetCount':len(closure['projectTargets']),
 'targetRows':target_rows,'projectSourceRows':project_source_rows,'projectResourceRows':resource_entries,
 'generatedProjectResourceEntries':generated_resource_entries,
 'projectBuildControls':build_control_rows,
 'appTree':root_entries['HanlinMiniAppsApp']['sha'],'extensionsTree':root_entries['HanlinMiniAppsExtensions']['sha'],
 'appFiles':mini_rows,'extensionFiles':extension_rows,
 'allTrackedSourceAndResourceRows':[selected[p] for p in sorted(selected)],
 'trackedSourceAndResourceCount':len(selected),'consumedDifferences':diff_rows,
 'wholePrimaryCompare':ref(B/'compare.original.json'),
 'sourceAuthority':{'gitBlob':git_bytes(map_raw),'bytes':len(map_raw),'sha256':hashlib.sha256(map_raw).hexdigest()},
 'wholeReadBoundarySources':whole_reads,
 'unchangedSourceInterpretation':'The complete 48-path primary compare establishes no other repository changes; source-map mode/byte/Git identities are retained, not invented SHA256 values for unread bodies.',
 'runtimeAcceptance':'NOT_RUN'}
generated_resource_entries[0]['originalCurrentPreparationMember'] = spec['preparationEvidenceReuse']['originalMemberPins']['runtime-host/RuntimeHostResources.zip']
generated_resource_entries[0]['catalogSupport'] = next(r for r in catalog['supportArtifacts'] if r['target']=='HanlinNodeHostSupport')
closure_ref=dump('source-closure.json',source_closure)
pins_ref=dump('dependency-closure.json',{'schema':'hanlin-cross-app-original-dependency-comparison-v1',
 'companionOriginalFull41':remote,'applicationAuthoredFull78':app_seed,'applicationGraphStatus':'AUTHORED_INPUT_NOT_GENUINE_RESOLUTION',
 'directConsumedRemoteIdentities':direct,'allEightDirectRowsExact':True,
 'fullSupersetDifferences':remote_changes,'remoteClosureBoundary':'All 41 original remote rows are bound as a conservative full-resolution superset. No claim that the authored Application78 is executed or its entire build graph is identical.',
 'binaryTargetDeclarations':binary,'nativeCatalog':ref(S/'current-native-catalog.json'),
 'nativeInputSHA256':catalog['inputSHA256'],'all16NativeInputsExact':True,
 'nativeCatalogOrigin':{'sourceCommit':catalog['sourceCommit'],'releaseTag':catalog['releaseTag'],'contentSHA256':catalog['contentSHA256']},
 'nativeRuntimeAcceptance':'Original native/preparation evidence remains separately authenticated; this comparison invokes no binary, installer or compiler.'})

report={'schema':'hanlin-cross-app-source-compatibility-v1',
 'status':'PASS_SOURCE_SCOPED_CROSS_APP_COMPATIBILITY','ready':False,
 'sourceBases':{'companionProductSource':compare['base'],'companionControlHandoff':'d70eadf1bc3241ba5c28b19cc508d70627b140bf',
                'applicationSDK':compare['head'],'historicalPackagesV1Import':'2aeabcff4035ae1c2b2171a884e977faea7005c5'},
 'sourceClosure':closure_ref,'dependencyClosure':pins_ref,
 'allowedScopes':['MINIAPPS_BRIDGE_SCHEMA_V1','MINIAPP_AUTHORING_TRANSFER_ORIGINAL',
  'UNCHANGED_NATIVESCRIPT_AND_SCRIPTWIDGET_INTERFACES','ORIGINAL_REMOTE_COMPACT_AGENT_CONFIGURATION'],
 'disallowedClaims':['FULL_1025_SOURCE_EQUALITY','IDENTICAL_COMPILED_SDK_OR_ABI','APPLICATION_LOCAL_LLM_EXECUTION',
  'APPLICATION_AGENT_PRESET_OR_AGENTSESSION_BEHAVIOR','GENUINE_APPLICATION_DEPENDENCY_RESOLUTION',
  'COMPANION_BUILD_OR_CROSS_APP_RUNTIME_ACCEPTANCE'],
 'wholeSourceChangeClassification':classification,
 'wireAgreement':{'allWholeDefinitionsExact':True,'wholeReadSources':whole_reads,
  'schema':1,'storeRelativeDirectory':'MiniAppsBridge/v1','appGroupIdentifier':'group.com.itorah.shared',
  'urlScheme':'hanlinminiapps','providerDescriptorOrAgentSessionInBridgeDTOs':False,
  'transport':'Codable request/result/catalog/preferences and attachment IDs, not an in-process Swift ABI or shared framework load.'},
 'chatCoreDifferences':{'paths':chat_paths,'insideCompiledTargetClosure':True,
  'remoteConfigurationPublisher':'AI_HLY/Downstream/ScriptingPlatform/HanlinScriptingPlatformAIIntegration.swift',
  'publisherRejectsLocalProvidersAndModels':True,'emittedAPIDialects':[v for _,v in api_cases],
  'publisherToolsFlag':False,'noEligibleRemoteModel':'Original shared configuration is cleared.',
  'consumer':'HanlinCompactAgentClient -> HanlinChatEngine.stream; tools:nil. Responses uses the ordinary configuration-based HanlinAISDKAgentEngine initializer.',
  'descriptorDelta':'localLLM is added to HanlinAISDKProviderKind and selected only by company LOCAL or apiType local-llm.',
  'requestDelta':'A localLLM configuration is now refused by the raw network request builder; the original cross-app publisher cannot emit such a configuration.',
  'engineDelta':'providerDrain is nil in the configuration-based initializer and defaults nil for injected callers; the new native-provider drain and text-only branch are not selected by the original remote compact configuration.',
  'remoteSemanticsConclusion':'Source review supports the existing remote path, not byte-identical compiled code or new local model support in the companion.',
  'scopeRefusal':'A caller that directly constructs LOCAL/local-llm compact configuration or exports the new provider descriptor is outside this proof and requires a separate source/runtime decision.'},
 'localizationDifference':{'originalKeys':1306,'currentKeys':1309,'originalKeysChanged':0,'deletedKeys':0,
  'addedEntries':added_locale,'meaning':'New Application-model errors are additive; all companion catalog keys retain exact original values.'},
 'applicationAndAgentSource':{'AI_HanlinInCompanionTargets':False,'HanlinAgentCoreInCompanionTargets':False,
  'meaning':'The full Application host model, AgentSession, local driver and presets are real Application changes but are not linked into this original companion target closure.'},
 'requiredProductAdmission':{'companion':None,'application':None,'pairedRuntime':None,
  'required':['Authenticate actual companion source at the selected direct-4f controls-only child and all original pre/post completeSDK rows, exact fixture and genuine Platform lock.',
  'Authenticate actual Application selected13 installation and its own genuine full graph; authored78 is not resolved evidence.',
  'Keep original compiler logs, signatures, inventory, architecture, bundle identity, process closure and any later paired UI failure literal.',
  'Use this proof only for the declared cross-app boundary; do not replace either product source receipt or widen productionAndResourceDifferences for the companion itself.']},
 'acceptedEvidenceScope':{'unmodifiedLifetimeFive':'Original 46390710577 at 003c/4f remains applicable to the unchanged companion Platform source; not promoted to all d07 ChatCore/Application behavior.',
  'replayRequiredByThisSourceComparison':False,'companionBuildRequired':True,'applicationBuildRequired':True},
 'sourceSuccessorDecision':'No companion production-source successor is required for the declared cross-app scopes. Preserve the existing 4f companion source and current d07 Application source with separate product receipts.',
 'execution':{'swiftManifestEvaluation':False,'compiler':False,'tests':False,'artifactDownload':False,'refMutation':False}}

# Bind the exact published controls-only child, separately from the unchanged 4f product core.
candidate = json.loads((B/'candidate-compare.original.json').read_text())
candidate_spec_raw=(B/'candidate-spec.original.json').read_bytes()
frozen_spec_raw=(B.parent/'companion_continuation1/after/spec.json').read_bytes()
assert git_bytes(candidate_spec_raw)=='bd26fdc9c3988201287f84cfe6629c3b7e626e49'
assert candidate_spec_raw == frozen_spec_raw.replace(b'"ready": false',b'"ready": true',1)
route_index=json.loads((B.parent/'companion_continuation1/evidence/source-index.json').read_text())
route_rows=route_index['entries']
assert candidate['base']==compare['base'] and candidate['merge_base_commit']['sha']==compare['base']
assert candidate['head']=='39a9301028d07a2fcc5f9d9d496d482501e985c3'
assert (candidate['ahead_by'],candidate['behind_by'],candidate['too_large']) == (1,0,None)
assert {r['filename'] for r in candidate['files']}=={r['path'] for r in route_rows}
assert len(candidate['files'])==7
report['companionControlCandidate']={
 'sourceCommit':candidate['head'],'sourceTree':'afceb1e338de5d6d79254fe3641c034d5a6a36d5',
 'soleParent':compare['base'],'primaryCompare':ref(B/'candidate-compare.original.json'),
 'activeSpecification':ref(B/'candidate-spec.original.json'),
 'activationDelta':'Exactly one readiness Boolean false to true; all other specification bytes unchanged.',
 'sourcePaths':[{'path':r['path'],'mode':r['mode'],'change':r['status'],
    'identity':({k:ref(B/'candidate-spec.original.json')[k] for k in ['bytes','sha256','gitBlob']}
               if r['path']=='Scripts/ProductSplit/sdk_mini_composition_inputs.json' else r['after'])} for r in route_rows],
 'changedProductionPaths':[],'changedTestMethods':[],'runtimeResult':None}

def identity(raw, mode='100644'):
    return {'bytes':len(raw),'sha256':hashlib.sha256(raw).hexdigest(),'gitBlob':git_bytes(raw),'mode':mode}

receiver_rows={}
for local,p in wire_paths.items():
    raw=(S/local).read_bytes();same=identity(raw,mapped[p]['mode'])
    role=('PAIRED_SOURCE_BEFORE_AFTER_ROW' if p in baseline else
          'APPLICATION_ONLY_PUBLISHER_SOURCE' if local=='APIKeys.swift' else
          'PRIMARY_SOURCE_ONLY_NO_PAIRED_PHYSICAL_ROW')
    receiver_rows[p]={'application':same,'companion':same,
       'applicationInstalledRelativePath':'Dependencies/Hanlin/'+p,
       'applicationTrackedSourceKey':p,'companionSourceKey':p,
       'companionEvidence':role,'relation':'WHOLE_IDENTICAL_SOURCE',
       'applicationPhysicalMode':int(same['mode'],8)&0o777,
       'companionCompilerCustodyClaimed':False if role!='PAIRED_SOURCE_BEFORE_AFTER_ROW' else 'REQUIRES_ACTUAL_PAIRED_SNAPSHOT'}
for p in chat_paths:
    old=(B.parent/'local_agent_adapters1/before-sdk'/p).read_bytes()
    new=(B.parent/'local_agent_adapters1/after-sdk'/p).read_bytes()
    assert git_bytes(old)==baseline[p]['gitBlob'] and git_bytes(new)==mapped[p]['gitBlob']
    receiver_rows[p]={'application':identity(new),'companion':identity(old),
       'applicationInstalledRelativePath':'Dependencies/Hanlin/'+p,
       'applicationTrackedSourceKey':p,'companionSourceKey':p,
       'companionEvidence':'PAIRED_SOURCE_BEFORE_AFTER_ROW',
       'relation':'CONSUMED_CHATCORE_SCOPED_REMOTE_COMPATIBILITY','applicationPhysicalMode':0o644,
       'companionCompilerCustodyClaimed':'REQUIRES_ACTUAL_PAIRED_SNAPSHOT'}
receiver_rows[locale]={'application':identity((S/'localization-current.xcstrings').read_bytes()),
   'companion':identity((S/'localization-before.xcstrings').read_bytes()),
   'applicationInstalledRelativePath':'Dependencies/Hanlin/'+locale,
   'applicationTrackedSourceKey':locale,'companionSourceKey':locale,
   'companionEvidence':'PAIRED_SOURCE_BEFORE_AFTER_ROW',
   'relation':'CONSUMED_CATALOG_ALL_1306_ORIGINAL_KEYS_EXACT_THREE_ADDITIONS',
   'applicationPhysicalMode':0o644,'companionCompilerCustodyClaimed':'REQUIRES_ACTUAL_PAIRED_SNAPSHOT'}
report['receiverJoin']={'schema':'hanlin-cross-app-source-rows-v1','rows':receiver_rows,
 'applicationDestination':'Dependencies/Hanlin',
 'applicationPhysicalSource':'original installed physicalSource.trackedSourceJoin plus inventory; repository keys are unchanged below Dependencies/Hanlin',
 'companionPhysicalSource':'literal paired sourceBefore/sourceAfter rows, only for PAIRED_SOURCE_BEFORE_AFTER_ROW',
 'sourceOnlyRoles':['APPLICATION_ONLY_PUBLISHER_SOURCE','PRIMARY_SOURCE_ONLY_NO_PAIRED_PHYSICAL_ROW'],
 'modeJoin':'Git mode strings are exact; Application inventory stores the corresponding permission bits (int(mode,8)&0777).',
 'completeClosureSHA256Policy':'The 2201-row static census binds authentic Git IDs, mode and length. Only the finite whole-read boundary/difference rows above claim SHA256. Actual physical inventory supplies its own whole hashes; unread hashes are not fabricated.',
 'noAbsentPhysicalRowInference':True}
report['chatCoreDifferences']['binaryABINote']='The public provider enum adds a case and the injected engine initializer adds a defaulted argument. Do not mix precompiled HanlinChatCore products or assert binary ABI equivalence. The two apps compile independently and exchange the unchanged Codable bridge/configuration data.'
report_ref=dump('compatibility.json',report)
summary={'status':report['status'],'targetCount':69,'productCount':38,'projectTargets':8,
 'trackedInputFiles':len(selected),'consumedProductionDifferences':4,'consumedResourceDifferences':1,
 'changedPathsClassified':48,'nativeInputs':16,'originalRemotePins':41,'applicationAuthoredRemotePins':78,
 'wholeBoundaryReads':len(whole_reads),'report':report_ref,'closure':closure_ref,'dependencies':pins_ref}
dump('derivation-result.json',summary)
print(json.dumps(summary,indent=2))
