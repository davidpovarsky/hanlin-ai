import concurrent.futures,datetime,hashlib,json,re,subprocess,urllib.parse,urllib.request
from pathlib import Path
root=Path('/Users/m1/builds/hanlin-linux-ci-controls-ff770f81');out=root/'docs/runtime/linux/hosted-toolchain-feasibility-20261208'
assert not out.exists();out.mkdir(parents=True)
sha=lambda b:hashlib.sha256(b).hexdigest()
def fetch(url,name):
 request=urllib.request.Request(url,headers={'User-Agent':'Hanlin-ReadOnly-Toolchain-Evidence','Accept':'application/vnd.github+json' if 'api.github.com' in url else 'text/plain'})
 started=datetime.datetime.now(datetime.timezone.utc).isoformat()
 with urllib.request.urlopen(request,timeout=20) as response:
  final=response.geturl();assert urllib.parse.urlparse(final).scheme=='https' and urllib.parse.urlparse(final).netloc in ['api.github.com','raw.githubusercontent.com']
  data=response.read(524289);assert len(data)<=524288
  receipt={'requestedURL':url,'finalURL':final,'status':response.status,'startedAt':started,'date':response.headers.get('Date'),'etag':response.headers.get('ETag'),'lastModified':response.headers.get('Last-Modified'),'contentType':response.headers.get('Content-Type'),'bytes':len(data),'sha256':sha(data),'file':name}
  assert response.status==200
 (out/name).write_bytes(data)
 return data,receipt
ref,refreceipt=fetch('https://api.github.com/repos/actions/runner-images/git/ref/heads/main','official-main-ref.json')
obj=json.loads(ref);revision=obj['object']['sha'];assert obj['ref']=='refs/heads/main' and obj['object']['type']=='commit' and re.fullmatch('[0-9a-f]{40}',revision)
paths={'official-arm64-readme.md':'images/macos/macos-26-arm64-Readme.md','official-image-labels.md':'README.md','official-toolset-26.json':'images/macos/toolsets/toolset-26.json','official-license.txt':'LICENSE'}
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
 futures={name:pool.submit(fetch,'https://raw.githubusercontent.com/actions/runner-images/'+revision+'/'+path,name) for name,path in paths.items()}
 fetched={name:future.result() for name,future in futures.items()}
workflow=subprocess.check_output(['git','show','fab64b47b19d7e1495eb3e3e02824f31a4dcd064:.github/workflows/check-runtime-dependency-updates.yml'],cwd=root,timeout=15)
body=workflow.decode().split('  linux-source-native:\n',1)[1]
(out/'existing-native-job.yml').write_text('  linux-source-native:\n'+body)
readme=fetched['official-arm64-readme.md'][0].decode();labels=fetched['official-image-labels.md'][0].decode();toolset=json.loads(fetched['official-toolset-26.json'][0])
rows=[x for x in toolset['xcode']['arm64']['versions'] if x['link']=='26.6'];assert len(rows)==1
summary={'schema':1,'status':'DOCUMENTED_HOSTED_ROUTE_FEASIBLE_NOT_EXECUTED','observedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'officialRepository':'actions/runner-images','officialRevision':revision,'sourceCommit':'fab64b47b19d7e1495eb3e3e02824f31a4dcd064','existingWorkflowSHA256':sha(workflow),'existingNativeJobSHA256':sha(('  linux-source-native:\n'+body).encode()),'existingRunner':re.search(r'^    runs-on: (.+)$',body,re.M).group(1),'existingExplicitDeveloperDir':'DEVELOPER_DIR' in body,'runnerLabelRows':[x for x in labels.splitlines() if 'macos-26' in x or 'macOS 26 Arm64' in x],'imageMetadata':[x for x in readme.splitlines() if any(k in x for k in ['OS Version:','Image Version:','Kernel Version:'])],'xcodeRows':[x for x in readme.splitlines() if ('26.6' in x and ('17F113' in x or 'macOS 26.5' in x))],'clangRows':[x for x in readme.splitlines() if 'Clang/LLVM' in x],'fullClangBuildStringPresent':'2100.1.1.101' in readme,'toolsetDefault':toolset['xcode']['default'],'arm64Xcode26_6':rows[0],'actualRunnerClaimed':False,'buildExecuted':False,'workflowChanged':False,'distributionAllowed':False,'artifactCustodyReviewRequiredBeforeAnyFutureProducer':True,'notes':['The official image lists Xcode26.6/17F113 and macOS26.5 SDK; full Apple clang build is not documented in this README and remains unobserved on a current assigned runner.','The current original native job already selects macos-26; this is not authorization to dispatch or retry the producer.','The repository is public according to parent retained metadata; no rebuilt third-party/native binary upload is proposed while distribution remains unresolved.']}
(out/'http-receipts.json').write_text(json.dumps({'schema':1,'officialRevision':revision,'requests':[refreceipt]+[v[1] for v in fetched.values()]},indent=2,sort_keys=True)+'\n')
(out/'assessment.json').write_text(json.dumps(summary,indent=2,sort_keys=True)+'\n')
print(json.dumps({'summary':summary,'path':str(out),'files':{p.name:{'bytes':p.stat().st_size,'sha256':sha(p.read_bytes())} for p in sorted(out.iterdir())}}))