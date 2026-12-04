from pathlib import Path
import os,subprocess,json,hashlib,time,datetime
root=Path("/mnt/development/projects/worktrees/hanlin-final05-runtime-20261204")
evidence=Path("/mnt/development/projects/evidence/hanlin-pro-coordination-20261201/FINAL-05/runtime/visual")
node="/mnt/development/tooling/hanlin-node-24.5.0/node_modules/node/bin/node"
compiler="/mnt/development/projects/worktrees/hanlin-pro03-host-fd154-20261204/Scripts/Expo/node_modules/typescript"
files=["AI_HLY/Downstream/RuntimeCore/Node/Host/miniapp-authoring.mjs","AI_HLY/Downstream/RuntimeCore/Node/Host/Tests/miniapp-editor.test.mjs","AI_HLY/Downstream/RuntimeCore/Node/NodeRuntimeService.swift"]
hashes=lambda:{f:hashlib.sha256((root/f).read_bytes()).hexdigest() for f in files}
env=os.environ.copy();env["HANLIN_AUTHORING_TYPESCRIPT"]=compiler
command=[node,"--jitless","--test","--test-reporter=tap","--test-name-pattern=visual provenance rejects both missing|visual provenance rejects inherited manifest entry",files[1]]
receipt={"command":command,"sourceBefore":hashes(),"compilerPath":compiler,"compilerSHA256":hashlib.sha256((Path(compiler)/"lib/typescript.js").read_bytes()).hexdigest(),"nodeSHA256":hashlib.sha256(Path(node).read_bytes()).hexdigest(),"compiler":subprocess.check_output([node,"-p","require(process.argv[1]).version",compiler],text=True).strip(),"node":subprocess.check_output([node,"--version"],text=True).strip(),"startedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"jitless":True,"gate":"Original TypeScript LanguageService with type-only fixtures; not native SDK/application acceptance"}
start=time.monotonic()
with (evidence/"versions-baseline.tap").open("w") as out,(evidence/"versions-baseline.stderr").open("w") as err:
 try:receipt["exit"]=subprocess.run(command,cwd=root,env=env,stdout=out,stderr=err,timeout=720).returncode
 except subprocess.TimeoutExpired:receipt["exit"]="TIMEOUT"
receipt.update({"seconds":time.monotonic()-start,"finishedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),"sourceAfter":hashes()})
(evidence/"versions-baseline.receipt.json").write_text(json.dumps(receipt,indent=2)+"\n")
