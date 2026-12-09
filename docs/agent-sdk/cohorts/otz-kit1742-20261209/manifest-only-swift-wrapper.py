#!/usr/bin/python3
import sys,os,json,pathlib,hashlib
REAL = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
CACHE = pathlib.Path("/Users/m1/builds/otz-hanlin-kit-cohort-05536079/manifest-cache-attempt01")
args = sys.argv[1:]
if args[:1] != ['package'] or args[-1:] != ['dump-package'] or '--package-path' not in args:
    raise SystemExit('This private manifest-only wrapper refuses non-dump-package commands')
package = pathlib.Path(args[args.index('--package-path')+1]).resolve()
scratch = CACHE/'scratch'/hashlib.sha256(str(package).encode()).hexdigest()[:20]
command = [REAL,'package','--cache-path',str(CACHE/'shared'),'--config-path',str(CACHE/'config'),'--security-path',str(CACHE/'security'),'--scratch-path',str(scratch),'--manifest-cache','local',*args[1:]]
with open(CACHE/'COMMANDS.jsonl','a') as f:
    f.write(json.dumps({'package':str(package),'command':command})+'\n')
os.execv(REAL,command)
