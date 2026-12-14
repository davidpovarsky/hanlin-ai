import subprocess,json,re
ref="21846dae41dfb38916139ce8aeeed220af8f8cfa"
paths=["Scripts/Runtime","Scripts/SDK",".github/workflows","docs/runtime/linux","docs/runtime","docs/ci"]
p=subprocess.run(["git","ls-tree","-r","--name-only",ref,"--",*paths],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15,check=True)
ls=p.stdout.decode().splitlines()
out={"root":ref,"candidatePaths":[x for x in ls if re.search(r'(?:node|tooling.install|tooling-install|toolchain|host-account|runtime-host)',x,re.I) and not re.search(r'/requests/|/node_modules/|/go-modules/|/resources/',x)][:260],"matchingCount":sum(bool(re.search(r'(?:node|tooling.install|tooling-install|toolchain|host-account|runtime-host)',x,re.I)) for x in ls)}
host="AI_HLY/Downstream/RuntimeCore/Node/Host/"
p=subprocess.run(["git","ls-tree","-r","--name-only","7b71827eaf285d8550cf5459d013105256fe314c","--",host+"Tests"],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
out["maintainedHostTests"]=[x[len(host):] for x in p.stdout.decode().splitlines()]
print(json.dumps(out))
