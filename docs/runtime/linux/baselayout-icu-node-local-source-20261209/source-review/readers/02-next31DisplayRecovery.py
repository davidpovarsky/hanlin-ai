import json,pathlib,hashlib
root=pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81")
failure=json.loads("{\"type\":\"SyntaxError\",\"message\":\"Bad control character in string literal in JSON at position 71265 (line 1 column 71266)\",\"underlyingReturncode\":0,\"underlyingOk\":true,\"outputLength\":118814,\"noReaderReplay\":true,\"causeObserved\":\"The successful tool's display inserted a Sentinel truncation marker inside JSON; the complete source observation had already been saved on Mac1.\",\"recovery\":\"Read a compact projection from the saved review observation only; do not rerun original Git reads.\"}")
fb=(json.dumps(failure,indent=2,sort_keys=True)+"\n").encode()
with (root/"observations/00-display-transport-history.json").open("xb") as f:f.write(fb)
path=root/"observations/01-frozen-source-payload-map.json";b=path.read_bytes();doc=json.loads(b)
records={k:{"bytes":v["bytes"],"sha256":v["sha256"],"keys":list(v["record"]) if "record" in v else None} for k,v in doc["records"].items()}
out={"observation":{"path":str(path),"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()},"sourceFileCount":doc["sourceFileCount"],"sourceBytes":doc["sourceBytes"],"records":records,"history":{"path":str(root/"observations/00-display-transport-history.json"),"bytes":len(fb),"sha256":hashlib.sha256(fb).hexdigest()}}
print(json.dumps(out,sort_keys=True))
