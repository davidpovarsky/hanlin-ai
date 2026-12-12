import os,json,socket,subprocess,datetime
assert os.getuid()==999 and socket.gethostname()=="development-server"
request={"ref":"fix/coherent-widget-runtime-20261211-3be487f3","inputs":{"validation_scope":"widget-package","package_test_filter":"HanlinSharedMiniAppIngressTests","simulator_suite":"all","simulator_tests":""}}
start=datetime.datetime.now(datetime.timezone.utc).isoformat()
p=subprocess.run(["/usr/bin/gh","api","--method","POST","repos/davidpovarsky/hanlin-ai/actions/workflows/360824688/dispatches","--input","-"],input=json.dumps(request),text=True,capture_output=True,timeout=15)
print(json.dumps({"kind":"HANLIN_ORIGINAL_SHARE_PROVIDER_INGRESS_PACKAGE_DISPATCH","repository":"davidpovarsky/hanlin-ai","branch":"fix/coherent-widget-runtime-20261211-3be487f3","exactHeadReadBefore":"85f9733659615f09965b626133e8f71353e2857c","fixedSource":"85f9733659615f09965b626133e8f71353e2857c","workflow":360824688,"inputs":{"validation_scope":"widget-package","package_test_filter":"HanlinSharedMiniAppIngressTests","simulator_suite":"all","simulator_tests":""},"startedUTC":start,"finishedUTC":datetime.datetime.now(datetime.timezone.utc).isoformat(),"returncode":p.returncode,"stdout":p.stdout,"stderr":p.stderr,"dispatchAccepted":p.returncode==0,"resultPassed":False}),flush=True)
raise SystemExit(p.returncode)
