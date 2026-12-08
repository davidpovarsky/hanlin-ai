import pathlib,json,sys,hashlib,shutil
root=pathlib.Path(__file__).resolve().parent
target=pathlib.Path(sys.argv[1])
allowed=pathlib.Path("/Users/m1/builds/hanlin-request-file-af437518-3be487f3/native-reuse-attempt01/consumer-framework02/xcode-derived")
assert allowed in target.parents
for source,files in json.loads((root/"OriginalResources.json").read_text()).items():
 p=pathlib.Path(source)
 for rel,expected in files.items():
  assert hashlib.sha256((p/rel).read_bytes()).hexdigest()==expected,(source,rel)
 destination=target/p.name
 if destination.exists():shutil.rmtree(destination)
 shutil.copytree(p,destination)
print("Copied "+str(len(json.loads((root/"OriginalResources.json").read_text())))+" hash-verified original cached resource bundles")
