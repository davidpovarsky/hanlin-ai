import json,pathlib
r=json.loads(pathlib.Path("/Users/m1/builds/hanlin-linux-npm-pip-result-review-ff770f81/observations/02-frozen-payload-record-map.json").read_text())["records"]
print(json.dumps({p:r[p+"/capture/one-campaign-marker.json"]["record"] for p in ["npm","py3-pip"]},sort_keys=True))
