import pathlib,json,hashlib,base64,importlib.util,datetime
controller=pathlib.Path('/Users/m1/builds/hanlin-linux-source-0804-ff770f81')
work=pathlib.Path('/Users/m1/builds/hanlin-linux-inspector-0804-ff770f81/run-r2')
native=pathlib.Path('/Users/m1/builds/hanlin-linux-native-ci3-ff770f81')
src=native/'modules/cache/download/golang.org/x/sys/@v/v0.1.0.mod'
dest=work/'modules/cache/download/golang.org/x/sys/@v/v0.1.0.mod'
data=src.read_bytes()
actual='h1:'+base64.b64encode(hashlib.sha256((hashlib.sha256(data).hexdigest()+'  go.mod\n').encode()).digest()).decode()
expected='h1:oPkhp1MJrh7nUepCBck5+mAzfO9JrbApNNgaTdGDITg='
assert actual==expected and 'golang.org/x/sys v0.1.0/go.mod '+expected in (work/'fixture/go.sum').read_text().splitlines()
assert not dest.exists();dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data);assert dest.read_bytes()==data
receipt={'schema':1,'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'scope':'One offline metadata-verification correction only; no compile or behavioral test replay','originalSummarySHA256':hashlib.sha256((work/'receipts/summary.json').read_bytes()).hexdigest(),'originalSummaryStatus':json.loads((work/'receipts/summary.json').read_text())['status'],'authenticatedMetadata':{'source':str(src),'target':str(dest),'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'goSumH1':expected,'computedH1':actual,'hashAlgorithmSource':'Go1.26.8/src/cmd/vendor/golang.org/x/mod/sumdb/dirhash/hash.go','hashAlgorithmSourceSHA256':'24de6a735c1605e39b6381e6962787faa5c59adab896fb66dbc1ac8b6afcb297'},'networkFetchEnabled':False,'testReplays':0,'compilerReplays':0}
p=controller/'Scripts/Runtime/linux-poc/inspector/run_inspector.py';assert hashlib.sha256(p.read_bytes()).hexdigest()=='39790a6a239e8c50421ba34ab8c62176b1264e33159974c55b44f3e78b585906'
spec=importlib.util.spec_from_file_location('frozen_inspector_runner',p);runner=importlib.util.module_from_spec(spec);spec.loader.exec_module(runner)
env=json.loads((work/'receipts/environment.json').read_text())['allowlistedChildEnvironment']
assert env['GOPROXY']=='off' and env['GOSUMDB']=='off' and env['GOMAXPROCS']=='1'
toolchain=json.loads((work/'receipts/toolchain.json').read_text())
assert runner.sha(native/'toolchain/go/bin/go')==toolchain['tools']['go/bin/go']['sha256']
watchdog=runner.load_watchdog(controller,work)
try:
 receipt['verification']=runner.execute('module-verify-r3',['go','mod','verify'],work/'fixture',env,work,watchdog,30)
 receipt['status']='OFFLINE_MODULE_VERIFICATION_PASS'
except BaseException as error:
 receipt['status']='FAILED';receipt['error']=str(error)
finally:
 receipt['finishedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 assert hashlib.sha256((work/'receipts/summary.json').read_bytes()).hexdigest()==receipt['originalSummarySHA256']
 runner.write(work/'receipts/metadata-closeout-r3.json',receipt)
print(json.dumps({'status':receipt['status'],'error':receipt.get('error'),'metadataBytes':len(data),'originalSummaryUnchanged':True}))
