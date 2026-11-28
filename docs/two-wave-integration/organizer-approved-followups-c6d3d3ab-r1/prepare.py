from pathlib import Path
import difflib
import hashlib
import json
import re

ROOT = Path(__file__).parent
TEST = 'AI_HLYTests/HanlinOrganizerDockParityTests.swift'
DOCROOT = 'docs/hanlin-dock-v33-source-parity/'
BASE_PATH = DOCROOT + 'SOURCE_PRESERVATION_V2.json'
BASE_SHA = '169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3'
OLD_PATH = DOCROOT + 'SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_467cfcab.json'
OLD_SHA = '75c2332849daa13718451e8bdf6695901fe9e0af8176fbb70669d07523da2e8b'
API_PATH = 'AI_HLY/Services/ChatServices/APIManager.swift'


def digest(data):
    return hashlib.sha256(data).hexdigest()


rows = [
    {
        'commit': 'b8fbe35c424b7e43a6bf70b9f793e1637d8c9b54',
        'patch': 'd7440d8758f807b24b4f5828e10ab3aac599dfc76dd980ab5ef80b9feed3faf2',
        'fromBytes': 226115,
        'fromSHA': 'fa423e890c1447a77dd8c978bc3124e9385d12098b04aec472303562d312be25',
        'toBytes': 227762,
        'toSHA': 'd7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02',
        'approval': {
            'rootSourceIntegrationSHA256': 'ca2dd0b5c75fb2d24935b1db712883dbd8a2b6016c2d453d5894c60da46a041d',
            'reason': 'Preserve the original fallback error text and execution identity while sending error presentation through the existing canonical tool card and recording its presentation decision.'
        },
    },
    {
        'commit': '8afb193e3ee67492ca4e6b8b750bf76efe4ded0c',
        'patch': '0b1d89172705b253c6d63e3180f3cb6fcd10de6d5151416e5985eea09a999eae',
        'fromBytes': 227762,
        'fromSHA': 'd7dbeebf232d1ab00e251920a7af0bdeeb52cf4ea6838e709f86385ff1d15f02',
        'toBytes': 232119,
        'toSHA': '6830f2541fb965402b0f86ddbd9ce278591151a184314fcfcdd66a4010541d84',
        'approval': {
            'independentRootSourceReviewSHA256': 'e6fc4e473bda2b2e8c1aa5e5ab9e73af3744071c01acf2d1ed23caf1977bef6f',
            'independentMacSourceReviewSHA256': '08f0a2879684871a55bc7a788191dd79a1a0cb001c39442cef7446da84793927',
            'rootSourceIntegrationSHA256': 'a4d2a7de62be0487a41caa4d5b30b512eb55a177e1497af8a9b4b2e2e7c435c5',
            'reason': 'Apply the reviewed same-manager and shared lifecycle admission checks, retire and join the real previous producer, and fence callbacks by current request ownership. Original engines, result identities and unresolved-write rules are preserved.'
        },
    },
]

previous_path, previous_sha = OLD_PATH, OLD_SHA
for row in rows:
    row['documentPath'] = DOCROOT + 'SOURCE_PRESERVATION_V2_APPROVED_TRANSITION_' + row['commit'][:8] + '.json'
    document = {
        'schemaVersion': 1,
        'purpose': 'Explicitly accept one previously reviewed APIManager source transition after the immutable V2 contract and preceding approved amendment. This does not retroactively pass a failed source guard or establish native behavior acceptance.',
        'baseContractPath': BASE_PATH,
        'baseContractSHA256': BASE_SHA,
        'previousAmendmentPath': previous_path,
        'previousAmendmentSHA256': previous_sha,
        'acceptedSourceCommit': row['commit'],
        'approvedSourcePatchSHA256': row['patch'],
        'approvalEvidence': row['approval'],
        'transitions': [{
            'path': API_PATH,
            'from': {'normalizedBytes': row['fromBytes'], 'normalizedSHA256': row['fromSHA']},
            'to': {'normalizedBytes': row['toBytes'], 'normalizedSHA256': row['toSHA']},
        }],
    }
    raw = (json.dumps(document, indent=2) + '\n').encode()
    target = ROOT / 'candidate' / row['documentPath']
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(raw)
    row['documentSHA'] = digest(raw)
    previous_path, previous_sha = row['documentPath'], row['documentSHA']

entries = []
for row in rows:
    entries.append('''        .init(
            documentPath: "%(documentPath)s",
            sourceCommit: "%(commit)s",
            sourcePatchSHA256: "%(patch)s",
            documentSHA256: "%(documentSHA)s",
            from: .init(normalizedBytes: %(fromBytes)d,
                        normalizedSHA256: "%(fromSHA)s"),
            to: .init(normalizedBytes: %(toBytes)d,
                      normalizedSHA256: "%(toSHA)s")
        )''' % row)

helper = '''    // Each later transition is independently pinned. The original V2 and
    // 467cfcab amendment validators remain unchanged and run first.
    private struct ApprovedSourceFollowup {
        let documentPath: String
        let sourceCommit: String
        let sourcePatchSHA256: String
        let documentSHA256: String
        let from: SourcePreservationContract.File
        let to: SourcePreservationContract.File
    }

    private static let approvedSourceFollowups: [ApprovedSourceFollowup] = [
''' + ',\n'.join(entries) + '''
    ]

    private func applyingApprovedFollowupAmendment(
        _ data: Data, to contract: SourcePreservationContract,
        authority: ApprovedSourceFollowup
    ) throws -> SourcePreservationContract {
        let amendment = try JSONDecoder().decode(SourcePreservationAmendment.self, from: data)
        guard amendment.schemaVersion == 1,
              amendment.baseContractPath == "docs/hanlin-dock-v33-source-parity/SOURCE_PRESERVATION_V2.json",
              amendment.baseContractSHA256 == "169e270d596fa000ce9cb043fa55f765cda62fd6043df49eb3bad8e2e160e6e3",
              amendment.acceptedSourceCommit == authority.sourceCommit,
              amendment.approvedSourcePatchSHA256 == authority.sourcePatchSHA256 else {
            throw SourcePreservationAmendmentError.invalidAuthority
        }
        guard amendment.transitions.count == 1, let transition = amendment.transitions.first else {
            throw SourcePreservationAmendmentError.invalidTransitionCount
        }
        guard transition.path == "AI_HLY/Services/ChatServices/APIManager.swift",
              let original = contract.files[transition.path] else {
            throw SourcePreservationAmendmentError.invalidPath
        }
        guard original.normalizedBytes == authority.from.normalizedBytes,
              original.normalizedSHA256 == authority.from.normalizedSHA256,
              transition.from.normalizedBytes == original.normalizedBytes,
              transition.from.normalizedSHA256 == original.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidPreimage
        }
        guard transition.to.normalizedBytes == authority.to.normalizedBytes,
              transition.to.normalizedSHA256 == authority.to.normalizedSHA256 else {
            throw SourcePreservationAmendmentError.invalidApprovedSource
        }
        // This also pins the complete prior-amendment and source-review metadata.
        // Expected values never come from the protected file under test.
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == authority.documentSHA256 else {
            throw SourcePreservationAmendmentError.digestMismatch
        }
        var files = contract.files
        files[transition.path] = transition.to
        return SourcePreservationContract(
            schemaVersion: contract.schemaVersion,
            files: files,
            identifierOwners: contract.identifierOwners,
            appDelegations: contract.appDelegations
        )
    }

'''

negative = '''
        // Preserve the original negative cases above and exercise both later,
        // explicitly approved transitions against their immutable preimages.
        var approvedCurrent = try applyingApprovedAmendment(data, to: original)
        for authority in Self.approvedSourceFollowups {
            let followupData = try Data(contentsOf: repoRoot.appendingPathComponent(authority.documentPath))
            let followupText = String(decoding: followupData, as: UTF8.self)
            let accepted = try applyingApprovedFollowupAmendment(
                followupData, to: approvedCurrent, authority: authority)

            let wrongAuthority = Data(followupText.replacingOccurrences(
                of: authority.sourceCommit, with: String(repeating: "0", count: 40)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidAuthority) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongAuthority, to: approvedCurrent, authority: authority)
            }
            let wrongFollowupPreimage = Data(followupText.replacingOccurrences(
                of: authority.from.normalizedSHA256, with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongFollowupPreimage, to: approvedCurrent, authority: authority)
            }
            let wrongFollowupPath = Data(followupText.replacingOccurrences(
                of: "AI_HLY/Services/ChatServices/APIManager.swift",
                with: "AI_HLY/Views/Components/ChatandFile.swift").utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidPath) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongFollowupPath, to: approvedCurrent, authority: authority)
            }
            let wrongApprovedSource = Data(followupText.replacingOccurrences(
                of: authority.to.normalizedSHA256, with: String(repeating: "0", count: 64)).utf8)
            #expect(throws: SourcePreservationAmendmentError.invalidApprovedSource) {
                _ = try applyingApprovedFollowupAmendment(
                    wrongApprovedSource, to: approvedCurrent, authority: authority)
            }
            var followupDocument = try #require(JSONSerialization.jsonObject(with: followupData) as? [String: Any])
            let followupTransitions = try #require(followupDocument["transitions"] as? [[String: Any]])
            followupDocument["transitions"] = followupTransitions + followupTransitions
            let extraFollowupEntry = try JSONSerialization.data(withJSONObject: followupDocument, options: [.sortedKeys])
            #expect(throws: SourcePreservationAmendmentError.invalidTransitionCount) {
                _ = try applyingApprovedFollowupAmendment(
                    extraFollowupEntry, to: approvedCurrent, authority: authority)
            }
            var changedFollowupBytes = followupData
            changedFollowupBytes.append(0x0A)
            #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
                _ = try applyingApprovedFollowupAmendment(
                    changedFollowupBytes, to: approvedCurrent, authority: authority)
            }
            // Skipping the preceding chain or applying the same transition twice
            // cannot silently reset a protected-file expectation.
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    followupData, to: original, authority: authority)
            }
            #expect(throws: SourcePreservationAmendmentError.invalidPreimage) {
                _ = try applyingApprovedFollowupAmendment(
                    followupData, to: accepted, authority: authority)
            }
            #expect(accepted.files.count == approvedCurrent.files.count)
            #expect(accepted.identifierOwners == approvedCurrent.identifierOwners)
            #expect(accepted.appDelegations == approvedCurrent.appDelegations)
            for (path, previous) in approvedCurrent.files
                where path != "AI_HLY/Services/ChatServices/APIManager.swift" {
                #expect(accepted.files[path]?.normalizedBytes == previous.normalizedBytes)
                #expect(accepted.files[path]?.normalizedSHA256 == previous.normalizedSHA256)
            }
            approvedCurrent = accepted
        }
'''

before = (ROOT / 'original' / TEST).read_text()
assert digest(before.encode()) == 'd090962be655a754cda61d861a1cf86989191f2befe206e6ccc2520c9ba9a8de'
anchor = '    private func preservationContract(repoRoot: URL) throws -> SourcePreservationContract {\n'
assert before.count(anchor) == 1
candidate = before.replace(anchor, helper + anchor, 1)
old_return = '        return try applyingApprovedAmendment(amendmentData, to: contract)\n'
new_return = '''        var current = try applyingApprovedAmendment(amendmentData, to: contract)
        for authority in Self.approvedSourceFollowups {
            let followupData = try Data(contentsOf: repoRoot.appendingPathComponent(authority.documentPath))
            current = try applyingApprovedFollowupAmendment(followupData, to: current, authority: authority)
        }
        return current
'''
assert candidate.count(old_return) == 1
candidate = candidate.replace(old_return, new_return, 1)
tail = '''        #expect(throws: SourcePreservationAmendmentError.digestMismatch) {
            _ = try applyingApprovedAmendment(mutatedBytes, to: original)
        }
'''
assert candidate.count(tail) == 1
candidate = candidate.replace(tail, tail + negative, 1)
inverse = candidate.replace(tail + negative, tail, 1).replace(new_return, old_return, 1).replace(helper + anchor, anchor, 1)
assert inverse == before
assert re.findall(r'@Test(?:\(|\s)', before) == re.findall(r'@Test(?:\(|\s)', candidate)
target = ROOT / 'candidate' / TEST
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(candidate)
patch = ''.join(difflib.unified_diff(before.splitlines(True), candidate.splitlines(True), fromfile='a/' + TEST, tofile='b/' + TEST))
(ROOT / 'test-source.patch').write_text(patch)
(ROOT / 'inverse-recipe.json').write_text(json.dumps({'helper': helper, 'anchor': anchor, 'oldReturn': old_return, 'newReturn': new_return, 'negativeTail': tail, 'negativeAddition': negative}, indent=2) + '\n')
receipt = {
    'status': 'UNSEALED_SCRATCH_SOURCE_PROPOSAL',
    'sourceBase': '4d65907322b243bb96263a554ab0f19443224f38',
    'originalTestSHA256': digest(before.encode()),
    'candidateTestSHA256': digest(candidate.encode()),
    'candidateTestBytes': len(candidate.encode()),
    'testSourcePatchSHA256': digest(patch.encode()),
    'wholeFileInverseExact': True,
    'originalV2And467AmendmentBytesUnchanged': True,
    'originalValidatorAndAssertionsPreserved': True,
    'originalTestMethodCountUnchanged': True,
    'sourceTransitions': rows,
    'productionChanges': 0,
    'compilerOrTestExecutions': 0,
    'pending': ['independent source/negative-case review', 'actual Git chain and original evidence binding on canonical host', 'source and proof seal', 'original native acceptance without retroactive PASS'],
}
(ROOT / 'scratch-receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(json.dumps({key: receipt[key] for key in ['status', 'candidateTestSHA256', 'candidateTestBytes', 'testSourcePatchSHA256', 'wholeFileInverseExact']}))
