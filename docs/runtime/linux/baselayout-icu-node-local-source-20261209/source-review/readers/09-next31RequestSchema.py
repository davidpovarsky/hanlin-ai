import json,pathlib
r=json.loads(pathlib.Path("/Users/m1/builds/hanlin-linux-baselayout-icu-node-source-review-ff770f81/observations/03-exact-recipe-and-ledger-reference-binding.json").read_text())["references"]
print(json.dumps({k:v["record"] for k,v in r.items() if k.endswith("/request.json")},sort_keys=True))
