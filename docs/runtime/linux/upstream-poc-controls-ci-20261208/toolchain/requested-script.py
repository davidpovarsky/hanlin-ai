import datetime,json,plistlib,subprocess
from pathlib import Path
base=Path('/Applications')
def plist(path):
 try:
  if not path.is_file() or path.stat().st_size>2097152:return None
  d=plistlib.loads(path.read_bytes())
  return {k:v for k,v in d.items() if k in ['CFBundleName','CFBundleShortVersionString','CFBundleVersion','DTXcode','DTXcodeBuild','DTSDKName','DTSDKBuild','ProductBuildVersion','ProductVersion','Identifier','DisplayName','CanonicalName','Version','MinimalDisplayName','MaximumDeploymentTarget','DefaultDeploymentTarget','CompatibilityVersion']}
 except Exception as e:return {'readError':type(e).__name__+': '+str(e)}
rows=[]
for app in sorted(p for p in base.iterdir() if p.name.lower().startswith('xcode') and p.suffix=='.app'):
 if not app.resolve().is_relative_to(base):
  rows.append({'path':str(app),'scope':'symlink outside /Applications; not followed'});continue
 dev=app/'Contents/Developer'; row={'path':str(app),'resolved':str(app.resolve()),'info':plist(app/'Contents/Info.plist'),'version':plist(app/'Contents/version.plist'),'toolchains':[],'sdks':[]}
 for tc in sorted((dev/'Toolchains').glob('*.xctoolchain')):
  item={'path':str(tc),'info':plist(tc/'Info.plist')};clang=tc/'usr/bin/clang'
  if clang.is_file() and clang.resolve().is_relative_to(base):
   p=subprocess.run([str(clang),'--version'],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=5)
   item['clangVersion']={'exit':p.returncode,'stdout':p.stdout.decode(errors='replace'),'stderr':p.stderr.decode(errors='replace')}
  row['toolchains'].append(item)
 for plat in sorted((dev/'Platforms').glob('*.platform')):
  for sdk in sorted((plat/'Developer/SDKs').glob('*.sdk')):
   item={'path':str(sdk),'symlink':sdk.is_symlink(),'resolved':str(sdk.resolve())}
   if sdk.resolve().is_relative_to(base):
    item['settings']=plist(sdk/'SDKSettings.plist');item['systemVersion']=plist(sdk/'System/Library/CoreServices/SystemVersion.plist')
   row['sdks'].append(item)
 rows.append(row)
print(json.dumps({'schema':1,'observedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'Only /Applications/Xcode*.app bundle metadata, their Toolchains/*.xctoolchain and Platforms/*.platform/Developer/SDKs/*.sdk; clang --version only, no build/download/selection changes','bundles':rows},sort_keys=True))