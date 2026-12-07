
from pathlib import Path
import json,hashlib,subprocess,os,signal,time,datetime,shutil
root=Path('/Users/m1/builds/shortcuts-manifest-appextensions-3be487f3')
assert not root.exists()
pkg=root/'source/Packages/HanlinAppExtensionsSDK';pkg.mkdir(parents=True)
text="// swift-tools-version: 6.2\nimport PackageDescription\n\nlet package = Package(\n    name: \"HanlinAppExtensionsSDK\",\n    platforms: [.iOS(\"27.0\"), .macOS(.v26)],\n    products: [\n        .library(name: \"HanlinShareExtensionUI\", targets: [\"HanlinShareExtensionUI\"]),\n        .library(name: \"HanlinMiniAppShareUI\", targets: [\"HanlinMiniAppShareUI\"]),\n        .library(name: \"HanlinNotificationExtension\", targets: [\"HanlinNotificationExtension\"]),\n        .library(name: \"HanlinTranslationUI\", targets: [\"HanlinTranslationUI\"]),\n        .library(name: \"HanlinKeyboardUI\", targets: [\"HanlinKeyboardUI\"]),\n        .library(name: \"HanlinNotificationContentUI\", targets: [\"HanlinNotificationContentUI\"]),\n        .library(name: \"HanlinCameraCaptureUI\", targets: [\"HanlinCameraCaptureUI\"])\n    ],\n    dependencies: [\n        .package(path: \"../HanlinPlatform\"),\n        .package(path: \"../HanlinPresentationSDK\"),\n        .package(path: \"../HanlinExpoRuntime\")\n    ],\n    targets: [\n        .testTarget(name: \"HanlinNotificationExtensionTests\", dependencies: [\"HanlinNotificationExtension\"]),\n        .testTarget(name: \"HanlinMiniAppShareUITests\", dependencies: [\n            \"HanlinMiniAppShareUI\",\n            \"HanlinShareExtensionUI\",\n            .product(name: \"HanlinScriptStore\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinPlatformContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinRichUI\", package: \"HanlinPresentationSDK\"),\n            .product(name: \"HanlinPresentationKit\", package: \"HanlinPresentationSDK\")\n        ]),\n        .target(name: \"HanlinCameraCaptureUI\"),\n        .target(name: \"HanlinShareExtensionUI\", dependencies: [\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptStore\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinLocalization\", package: \"HanlinPresentationSDK\")\n        ]),\n        .target(name: \"HanlinMiniAppShareUI\", dependencies: [\n            \"HanlinShareExtensionUI\",\n            \"HanlinTranslationUI\",\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptStore\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinPlatformContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinLocalization\", package: \"HanlinPresentationSDK\"),\n            .product(name: \"HanlinRichUI\", package: \"HanlinPresentationSDK\"),\n            .product(name: \"HanlinPresentationKit\", package: \"HanlinPresentationSDK\")\n        ]),\n        .target(name: \"HanlinNotificationExtension\", dependencies: [\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\")\n        ]),\n        .target(name: \"HanlinKeyboardUI\", dependencies: [\n            \"HanlinTranslationUI\",\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinPlatformContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\")\n        ]),\n        .target(name: \"HanlinNotificationContentUI\", dependencies: [\n            \"HanlinTranslationUI\",\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinPlatformContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\")\n        ]),\n        .target(name: \"HanlinTranslationUI\", dependencies: [\n            .product(name: \"HanlinExpoWidgetNative\", package: \"HanlinExpoRuntime\"),\n            .product(name: \"HanlinScriptContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinExtensionContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinPlatformContracts\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptExtensions\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinScriptUI\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinChatCore\", package: \"HanlinPlatform\"),\n            .product(name: \"HanlinChatUI\", package: \"HanlinPresentationSDK\"),\n            .product(name: \"HanlinPresentationKit\", package: \"HanlinPresentationSDK\"),\n            .product(name: \"HanlinLocalization\", package: \"HanlinPresentationSDK\")\n        ])\n    ],\n    swiftLanguageModes: [.v6]\n)\n"
sourcePath=pkg/'Package.swift';sourcePath.write_text(text)
assert hashlib.sha256(sourcePath.read_bytes()).hexdigest()=='fbf0df7814f21c111ee10c2d92da83458dd40a120ff3abb332dce48c9b006ae8'
for name in ['HanlinPlatform','HanlinPresentationSDK','HanlinExpoRuntime']:(root/'source/Packages'/name).mkdir()
cache=root/'cache';cache.mkdir();scratch=root/'scratch';scratch.mkdir()
argv=['xcrun','swift','package','--package-path',str(pkg),'--scratch-path',str(scratch),'--cache-path',str(cache),'dump-package']
before={'freeBytes':shutil.disk_usage(root).free,'memory':subprocess.run(['memory_pressure','-Q'],capture_output=True,text=True,timeout=5,check=True).stdout}
assert before['freeBytes']>=8*1024**3
report={'atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'owner':'/root/shortcuts_source','uid':os.getuid(),'sourceRepo':'davidpovarsky/hanlin-ai','observedSourceHead':"5b96aed3b6fdd811d3c83c0ba4a1aba3806a93b9",'sourcePath':'Packages/HanlinAppExtensionsSDK/Package.swift','sourceSHA256':hashlib.sha256(sourcePath.read_bytes()).hexdigest(),'sourceBytes':sourcePath.stat().st_size,'nativeSourceRoot':str(root/'source'),'nativePackagePath':str(pkg),'argv':argv,'deadlineSeconds':30,'resolve':False,'build':False,'simulator':False,'before':before}
start=time.monotonic();p=None
def alive(g):
 try:os.killpg(g,0);return True
 except ProcessLookupError:return False
try:
 with (root/'dump-package.json').open('wb') as out,(root/'dump-package.stderr.log').open('wb') as err:
  p=subprocess.Popen(argv,stdout=out,stderr=err,start_new_session=True);report['pid']=p.pid;report['pgid']=os.getpgid(p.pid);assert report['pgid']==p.pid
  p.wait(timeout=30);report['exitCode']=p.returncode
except BaseException as exc:report['error']=type(exc).__name__+': '+str(exc)
finally:
 actions=[]
 if p is not None:
  if p.poll() is None:assert os.getpgid(p.pid)==report['pgid']
  if alive(report['pgid']):
   os.killpg(report['pgid'],signal.SIGTERM);actions.append('SIGTERM_OWN_GROUP')
   try:p.wait(timeout=3)
   except subprocess.TimeoutExpired:
    if alive(report['pgid']):os.killpg(report['pgid'],signal.SIGKILL);actions.append('SIGKILL_OWN_GROUP_AFTER_TERM_DEADLINE')
    p.wait(timeout=3)
  report['exitCode']=p.returncode;report['ownGroupClosed']=not alive(report['pgid'])
 report['cleanupActions']=actions;report['elapsedSeconds']=time.monotonic()-start;report['finishedAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
raw=(root/'dump-package.json').read_bytes();err=(root/'dump-package.stderr.log').read_bytes()
report['dumpSHA256']=hashlib.sha256(raw).hexdigest();report['dumpBytes']=len(raw);report['stderrSHA256']=hashlib.sha256(err).hexdigest()
report['sourceStillExact']=hashlib.sha256(sourcePath.read_bytes()).hexdigest()==report['sourceSHA256']
if report.get('exitCode')==0:
 value=json.loads(raw)
 report['name']=value.get('name');report['products']=len(value.get('products',[]));report['targets']=len(value.get('targets',[]));report['dependencies']=value.get('dependencies');report['status']='PASS'
else:report['status']='FAILED_DUMP'
files=[q for q in root.rglob('*') if q.is_file()]
report['allocatedBytesAfter']=sum(q.stat().st_blocks*512 for q in files);report['logicalBytesAfter']=sum(q.stat().st_size for q in files);report['freeBytesAfter']=shutil.disk_usage(root).free
report['toolchain']=subprocess.check_output(['xcrun','swift','--version'],text=True,timeout=5).strip()
(root/'EXECUTION.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report))
