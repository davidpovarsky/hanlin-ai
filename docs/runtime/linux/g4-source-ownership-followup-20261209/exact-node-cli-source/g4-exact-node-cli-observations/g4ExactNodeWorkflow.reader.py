import subprocess,json,hashlib
refs=["7b71827eaf285d8550cf5459d013105256fe314c","4ddb6e7da458f265681043c8bdaeb6c837de94fd","a1fd228fa409348940cc2ce3d6c700127e7c2f4a"]
out={"workflowMatches":{}}
for ref in refs:
 p=subprocess.run(["git","grep","-n","-I","-F","-e","24.5.0","-e","node-version:",ref,"--",".github/workflows"],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=15)
 if len(p.stdout)>100000:raise RuntimeError("bounded grep")
 out["workflowMatches"][ref]={"exit":p.returncode,"lines":p.stdout.decode().splitlines()}
ref=refs[0];path="RuntimeDependencies.lock.json"
p=subprocess.run(["git","show",ref+":"+path],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=12,check=True)
v=json.loads(p.stdout)
out["nativeLock"]={"revision":ref,"path":path,"bytes":len(p.stdout),"sha256":hashlib.sha256(p.stdout).hexdigest(),"node":v.get("node")}
print(json.dumps(out))
