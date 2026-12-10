import sys,pathlib,json,hashlib
E=pathlib.Path(sys.argv[1]);p='Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinInvocationSnippet.swift'
old=(E/'Original'/p).read_bytes();new=(E/'Source'/p).read_bytes()
start=b'        guard let command = try store.command(for: id) else {';end=b'\n    }\n}\n\nprivate enum HanlinInvocationResultError'
o=old[old.index(start):old.index(end)];n=new[new.index(start):new.index(end)]
n=n.replace(b'            case .cancelled:\n                throw CancellationError()\n',b'',1).replace(b'                return result',b'                return .result(value: result, snippetIntent: HanlinInvocationSnippetIntent(invocationID: id))',1)
def ident(b):return {'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
print(json.dumps({'wholeSelectedBytesEqual':o==n,'oldSelection':ident(o),'candidateNormalizedSelection':ident(n),'oldFinalBytes':repr(o[-80:]),'authorProof':json.loads((E/'EXTRACTION-PROOF.json').read_bytes()),'withSuffixVariants':[{**ident(o+x),'appended':repr(x)} for x in [b'\n',b'\n    }',b'\n    }\n',b'\n    }\n}']]}))
