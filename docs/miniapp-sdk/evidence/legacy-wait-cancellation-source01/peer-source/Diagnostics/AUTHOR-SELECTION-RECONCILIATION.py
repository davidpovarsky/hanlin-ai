import sys,pathlib,json,hashlib
E=pathlib.Path(sys.argv[1]);rel='Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinInvocationSnippet.swift'
old=(E/'Original'/rel).read_bytes();new=(E/'Source'/rel).read_bytes()
start=b'        guard let command = try store.command(for: id) else {';end=b'private enum HanlinInvocationResultError: LocalizedError {'
o=old[old.index(start):old.index(end)];n=new[new.index(start):new.index(end)]
n=n.replace(b'            case .cancelled:\n                throw CancellationError()\n',b'',1).replace(b'                return result',b'                return .result(value: result, snippetIntent: HanlinInvocationSnippetIntent(invocationID: id))',1)
sha=lambda b:hashlib.sha256(b).hexdigest()
assert o==n and sha(o)=='bc17fae6d063bcb7e73ab4ae5aa03a9d7c96399fc35591f5a5d692cd14f62315'
short=o[:-10]; assert sha(short)=='e672ef328c19fd1f5b0a5f0504f488483f9bd2e06f85156ecb364c60ff4fd6bb'
print(json.dumps({'status':'SOURCE_SELECTION_BOUNDARIES_INDEPENDENTLY_RECONCILED','authorSelection':{'bytes':len(o),'sha256':sha(o),'start':start.decode(),'stopExclusive':end.decode()},'reviewerSelection':{'bytes':len(short),'sha256':sha(short)},'difference':{'bytes':10,'text':o[-10:].decode()},'wholeBytesEqual':o==n,'productChanges':0,'testExecutions':0},ensure_ascii=False,indent=2))
