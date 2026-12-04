import sys,json,pathlib,subprocess,platform
root=pathlib.Path(__file__).resolve().parents[1];source=root/'Source'
sys.path.insert(0,str(source/'Scripts/ProductSplit'));sys.path.insert(0,str(source/'Scripts/CI/IntegrationValidation'))
import verify_targets
sources=verify_targets.validate_native_test_membership()
sdk=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-path'],text=True).strip()
plat=subprocess.check_output(['/usr/bin/xcrun','--sdk','iphonesimulator','--show-sdk-platform-path'],text=True).strip()
command=verify_targets.native_ui_typecheck_command(platform.machine(),sdk,plat,sources)
parses=[['/usr/bin/xcrun','swiftc','-frontend','-parse',x] for x in ['HanlinMiniAppsApp/MiniAppsDeveloperStudio.swift','AI_HLY/Downstream/ProductSplitIntegration/MiniAppAuthoringDelivery.swift','AI_HLY/Downstream/SDK/MiniAppRepairCoordinator.swift','AI_HLY/Downstream/RuntimeCore/Tools/MiniAppAuthoringTool.swift','AI_HLYTests/MiniAppAuthoringToolTests.swift']]
output=root/'LocalizationCompiled/MiniAppsStudio';output.mkdir(parents=True,exist_ok=True)
localizations=[['/usr/bin/xcrun','xcstringstool','compile','Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/MiniAppsStudio.xcstrings','--output-directory',str(output),'--language','he','--language','en']]
plan={'source_commit':'14b3b3931c09f25d43c7c9a030201526b308cd40','cwd':str(source),'actual_target_sources':sources,'source_count':len(sources),'ui_typecheck':command,'swift_syntax':parses,'localization_compile':localizations,'environment':{'CLANG_MODULE_CACHE_PATH':'/Users/m1/builds/hanlin-final05-ui-26027257-20261204/ModuleCache','SWIFT_MODULECACHE_PATH':'/Users/m1/builds/hanlin-final05-ui-26027257-20261204/ModuleCache'},'scope':'Affected creation Swift syntax and Studio strings; actual complete XCTest-only UI target typecheck. No App compilation or UI execution'}
(root/'evidence/COMMAND-MANIFEST.json').write_text(json.dumps(plan,indent=2)+'\n')
print(json.dumps({'sources':len(sources),'syntax_commands':len(parses),'localization_commands':len(localizations)}))
