import os,sys,json,socket,subprocess,datetime
assert os.getuid()==999 and socket.gethostname()=="development-server"
EXPECTED=json.loads("{\"baseline\":{\"arm\":\"baseline\",\"branch\":\"qa/bridge-locale-baseline-20261212-3be487f3\",\"sha\":\"9ffa1ff7f8378c897d0d243e91a9004ec4121148\"},\"candidate\":{\"arm\":\"candidate\",\"branch\":\"qa/bridge-locale-candidate-20261212-3be487f3\",\"sha\":\"454832f1b8bab96d47abae82519f784a397955c2\"}}")
items=json.loads(sys.argv[1])
for item in items:
 assert item==EXPECTED[item["arm"]]
 request={"ref":item["branch"],"inputs":{"validation_scope":"bridge-package","package_test_filter":"MiniAppCatalogLocaleIdentifierTests","simulator_suite":"all","simulator_tests":""}}
 start=datetime.datetime.now(datetime.timezone.utc).isoformat()
 p=subprocess.run(["/usr/bin/gh","api","--method","POST","repos/davidpovarsky/hanlin-ai/actions/workflows/360824688/dispatches","--input","-"],input=json.dumps(request),text=True,capture_output=True,timeout=15)
 print(json.dumps({"arm":item["arm"],"branch":item["branch"],"exactHeadReadBefore":item["sha"],"workflow":360824688,"inputs":request["inputs"],"startedUTC":start,"finishedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"returncode":p.returncode,"stdout":p.stdout[:2000],"stderr":p.stderr[:2000],"dispatchAccepted":p.returncode==0,"resultPassed":False}),flush=True)
 if p.returncode:sys.exit(p.returncode)
