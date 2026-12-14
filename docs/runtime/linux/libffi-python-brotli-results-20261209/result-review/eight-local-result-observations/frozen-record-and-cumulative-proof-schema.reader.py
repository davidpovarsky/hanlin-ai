import subprocess,json,hashlib
REF="964d79ac701676fb11605236c7fb8b24806e3b09";P="docs/runtime/linux/libffi-python-brotli-results-20261209";S="a70850fdfa4d77ee3cad01a12575507ffcd1d0f8"
def read(ref,path):
 p=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
 if len(p.stdout)>1000000:raise ValueError("bounded text")
 return p.stdout
def r(path):return read(REF,P+"/"+path)
out={"revision":REF,"records":{}}
paths=("libffi/capture/summary.json","libffi/capture/one-campaign-marker.json","libffi/dispatch/dispatch-start.json","libffi/dispatch/dispatch-result.json","libffi/dispatch/root-closeout.json","libffi/capture/requests/01-fix-tests-fortify.patch/request.json","libffi/capture/requests/01-fix-tests-fortify.patch/response-receipt.json","libffi/capture/requests/01-fix-tests-fortify.patch/authenticated-source.json","analysis/reader-correction.json","analysis/schema-reading-observation.json","analysis/reader-attempt-r1-result.json")
for path in paths:
 b=r(path);out["records"][path]={"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"record":json.loads(b)}
for name in ("cumulative-custody-binding.json","libffi/specification.json"):
 b=read(S,"docs/runtime/linux/libffi-python-brotli-source-20261209/"+name);o=json.loads(b)
 out["records"][name]={"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest(),"record":o}
print(json.dumps(out,sort_keys=True))
