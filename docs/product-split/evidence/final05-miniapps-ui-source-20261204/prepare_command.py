import sys,json,pathlib,subprocess,platform,os
root=pathlib.Path(__file__).resolve().parents[1]
source=root/'Source'
sys.path.insert(0,str(source/'Scripts/ProductSplit'))
sys.path.insert(0,str(source/'Scripts/CI/IntegrationValidation'))
import verify_targets
sources=verify_targets.validate_native_test_membership()
sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],text=True).strip()
plat=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-platform-path'],text=True).strip()
command=verify_targets.native_ui_typecheck_command(platform.machine(),sdk,plat,sources)
parses=[['/usr/bin/xcrun','swiftc','-frontend','-parse',x] for x in [
'HanlinMiniAppsApp/MiniAppsDeveloperStudio.swift',
'AI_HLY/Downstream/ProductSplitIntegration/HanlinMiniAppsCatalogView.swift',
'AI_HLY/Downstream/SystemIntegrations/ChavrusaShareInbox.swift',
'AI_HLY/Downstream/SystemIntegrations/ChavrusaShareInboxView.swift',
'AI_HLYUITests/HanlinEntrypointSystemSurfaceUITests.swift']]
localizations=[]
for name,languages in [('Localizable',['he','en','zh-Hans']),('MiniAppsStudio',['he','en'])]:
 output=root/'LocalizationCompiled'/name;output.mkdir(parents=True,exist_ok=True)
 path='Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/'+name+'.xcstrings'
 args=['/usr/bin/xcrun','xcstringstool','compile',path,'--output-directory',str(output)]
 for language in languages:args+=['--language',language]
 localizations.append(args)
plan={'source_commit':'26027257b60430f86e806ef3f66f61688a616993','cwd':str(source),'actual_target_sources':sources,'source_count':len(sources),'ui_typecheck':command,'swift_syntax':parses,'localization_compile':localizations,'environment':{'CLANG_MODULE_CACHE_PATH':str(root/'ModuleCache'),'SWIFT_MODULECACHE_PATH':str(root/'ModuleCache')},'scope':'Actual XCTest-only target typecheck; no App compilation or UI execution'}
(root/'evidence/COMMAND-MANIFEST.json').write_text(json.dumps(plan,indent=2)+'\n')
print(json.dumps(plan))
