#!/usr/bin/env python3
"""Write human-reviewed, source-linked observations; never licensing approval."""
import collections
import datetime
import hashlib
import json
import pathlib
import zipfile

ROOT = pathlib.Path('/Users/m1/builds/hanlin-linux-benchmark-ff770f81/docs/runtime/linux/go-license-review-20261208')
ARTIFACT = pathlib.Path('/Users/m1/builds/hanlin-linux-ci-ff770f81/run-48047989349/native')

NOTES = {
    'github.com/miekg/dns': ('BSD 3-Clause License (explicit title)', 'COPYRIGHT separately identifies Go Authors, Miek Gieben and CloudFlare; AUTHORS and CONTRIBUTORS retained.'),
    'github.com/sagernet/gomobile': ('Three-condition BSD-style redistribution text', 'Go Authors copyright and separate PATENTS grant retained. This archive is also the bootstrap tool main module, but actual executable dependency closure is separate. bootstrap.bin is a testdata binary candidate.'),
    'github.com/sagernet/sing': ('GNU GPL version 3 or any later version (explicit notice)', 'Root LICENSE is a 674-byte licensing notice. contrab/freelru has its own Apache License 2.0 and Elasticsearch NOTICE; retain that nested scope. Full GPL license-copy packaging remains open.'),
    'github.com/sagernet/sing-tun': ('GNU GPL version 3 or any later version (explicit notice)', 'Root LICENSE is the same 674-byte notice. 35 exact SPDX source headers declare MIT (33 files) or BSD-3-Clause (2 files); those declarations apply to their files. Four embedded Wintun DLLs require separate binary provenance/licensing review. No inference of Apple-target linkage.'),
    'golang.org/x/sync': ('Three-condition BSD-style redistribution text', 'Go Authors/Google LLC terms and separate PATENTS grant retained; bootstrap v0.16.0 is a distinct source version, not reviewed here.'),
    'golang.org/x/sys': ('Three-condition BSD-style redistribution text', 'Go Authors/Google LLC terms and separate PATENTS grant retained. windows/testdata/ev-signed-file.exe is an additional binary candidate; its name is not signature validation.'),
    'github.com/florianl/go-nfqueue/v2': ('MIT License (explicit title)', 'Florian Lehner copyright and complete permission/disclaimer text retained.'),
    'github.com/fsnotify/fsnotify': ('Three-condition BSD-style redistribution text', 'Go Authors/fsnotify Authors root text. internal/ztest/diff.go carries separate Patrick Mezard attribution and three-condition grant; its source comments describe a copied test helper.'),
    'github.com/go-ole/go-ole': ('MIT License (explicit title)', 'Root MIT text is complete. _example/libreoffice/libreoffice.go labels its notice MIT but omits the usual copyright/permission-inclusion condition after “following conditions”; retain exact text and review that example separately, without assigning an inferred SPDX expression.'),
    'github.com/google/btree': ('Apache License, Version 2.0 (explicit title)', 'Complete root Apache text retained; no separate NOTICE filename was found in this archive scan.'),
    'github.com/google/go-cmp': ('Three-condition BSD-style redistribution text', 'Go Authors/Google Inc. root text. CONTRIBUTING.md describes a contribution CLA; it is not used as the package redistribution grant.'),
    'github.com/mdlayher/netlink': ('MIT License (explicit title)', 'LICENSE.md names Matt Layher, 2016–2026; complete root permission/disclaimer text retained.'),
    'github.com/mdlayher/socket': ('MIT License (explicit title)', 'LICENSE.md names Matt Layher, 2021; complete root permission/disclaimer text retained.'),
    'github.com/sagernet/fswatch': ('GNU GPL version 3 or any later version (explicit notice)', 'Root LICENSE is the same abbreviated 674-byte notice as sing/sing-tun; complete GPL distribution-copy packaging remains open.'),
    'github.com/sagernet/gvisor': ('Apache 2.0 text plus separate MIT-style and BSD file scopes', 'Root LICENSE explicitly states that some files have separate permission or BSD text at their tops. pkg/safecopy/memcpy_amd64.s retains Lucent/Vita Nuova/Go Authors notices and the permission grant. AUTHORS retained. Do not flatten this module to one file-wide license.'),
    'github.com/sagernet/netlink': ('Apache License, Version 2.0 (explicit title)', 'Root text includes Vishvananda Ishaya and Docker, Inc. copyright notices. Byte-identical license text is present in vishvananda/netns.'),
    'github.com/sagernet/nftables': ('Apache License, Version 2.0 (explicit title)', 'Complete root text retained. CONTRIBUTING.md is contribution policy, not a replacement redistribution license.'),
    'github.com/vishvananda/netns': ('Apache License, Version 2.0 (explicit title)', 'Root text includes Vishvananda Ishaya and Docker, Inc. copyright notices; its bytes match sagernet/netlink LICENSE.'),
    'go4.org/netipx': ('Three-condition BSD-style redistribution text', 'Root names Inet.af AUTHORS and a Tailscale non-endorsement clause; separate AUTHORS retained.'),
    'golang.org/x/exp': ('Three-condition BSD-style redistribution text', 'Root Go license and PATENTS retained. 31 shootout source prefixes carry a separate identical three-condition grant naming the Computer Language Benchmarks Game/Shootout; original contributor comments retained. Actual target inclusion remains unproven.'),
    'golang.org/x/mod': ('Three-condition BSD-style redistribution text', 'Root Go license and PATENTS retained. Exact sumdb/dirhash/hash.go retained to document h1 calculation. Bootstrap v0.27.0 remains a separate, pending source version.'),
    'golang.org/x/net': ('Three-condition BSD-style redistribution text', 'Root Go license and PATENTS retained. html/testdata/html5lib-tests/README calls its license BSD-style but reproduces MIT-style permission text; preserve that description/text discrepancy rather than infer a normalized SPDX label.'),
    'golang.org/x/time': ('Three-condition BSD-style redistribution text', 'Root Go license and separate PATENTS grant retained.'),
    'golang.org/x/tools': ('Three-condition BSD-style redistribution text', 'Root Go license/PATENTS retained. cmd/goyacc/yacc.go has an explicit Lucent/Inferno directory notice and permission grant. internal/mcp/create-repo.sh contains a license template for another repository. copyright.go/copyright_test.go are code, not separate legal documents. Binary testdata and bootstrap v0.36.0 remain separate scope.'),
}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def main():
    archive_bytes = (ROOT/'archives/archive-review.json').read_bytes()
    archive = json.loads(archive_bytes)
    assert archive['summary']['hash_verified'] == 24
    assert len(NOTES) == 24
    inline = json.loads((ROOT/'inline-notices.json').read_text())
    source_scan = json.loads((ROOT/'source-notice-scan.json').read_text())
    additional_scan = json.loads((ROOT/'additional-source-notice-scan.json').read_text())
    modules = []
    for module in archive['modules']:
        assert module['status'] == 'HASH_VERIFIED_AWAITING_LICENSE_REVIEW'
        root_licenses = [f for f in module['license_files'] if f['source_path'] in ('LICENSE', 'LICENSE.md')]
        assert len(root_licenses) == 1
        classification, notes = NOTES[module['module']]
        modules.append({
            'module': module['module'], 'version': module['version'], 'indirect': module['indirect'],
            'archive_sha256': module['zip_sha256'], 'archive_bytes': module['zip_bytes'],
            'go_h1': module['recomputed_go_h1'], 'go_mod_h1': module['archive_go_mod_h1'],
            'observed_primary_text': classification, 'notes': notes,
            'root_license': root_licenses[0],
            'all_legal_filename_candidates': module['license_files'],
            'literal_source_spdx': module['source_spdx_headers'],
            'normalized_module_spdx_expression': None,
            'status': 'BOUNDED_TEXT_REVIEW_COMPLETE', 'distribution_approved': False,
        })
    # Retain the two additional contribution-policy matches exactly; do not
    # classify their generic permission wording as the package license.
    supplemental = []
    index = {m['module']:m for m in archive['modules']}
    for finding in additional_scan['new_candidate_files']:
        module = index[finding['module']]
        with zipfile.ZipFile(ARTIFACT/module['retained_archive_relative_path']) as z:
            name = module['module']+'@'+module['version']+'/'+finding['path']
            assert z.getinfo(name).file_size == finding['source_bytes'] < 65536
            raw = z.read(name)
        assert sha(raw) == finding['prefix_sha256']
        destination = pathlib.Path('additional-notices')/sha((module['module']+'@'+module['version']).encode())[:16]/finding['path']
        path = ROOT/destination; path.parent.mkdir(parents=True,exist_ok=True); path.write_bytes(raw)
        supplemental.append({'module':module['module'],'version':module['version'],'source_path':finding['path'],
            'retained_path':destination.as_posix(),'bytes':len(raw),'sha256':sha(raw),
            'classification':'contribution policy, not a redistribution-license replacement'})
    legal_candidates = [f for m in archive['modules'] for f in m['license_files']]
    summary = {
        'declared_root_modules':24, 'direct':6, 'indirect':18,
        'zip_identities_verified':24,'content_h1_matches':24,'go_mod_h1_matches':24,
        'root_license_documents_found':24,'missing_root_license_documents':0,
        'candidate_legal_files_retained':len(legal_candidates),
        'legal_and_attribution_files':39,'filename_false_positive_source_files':2,
        'candidate_legal_file_bytes':sum(f['bytes'] for f in legal_candidates),
        'additional_source_prefixes_retained':inline['files_retained'],
        'additional_source_prefix_bytes':inline['bytes_retained'],
        'contribution_policy_files_retained':len(supplemental),
        'source_files_content_hashed':sum(m['archive_files'] for m in archive['modules']),
        'module_zip_bytes':sum(m['zip_bytes'] for m in archive['modules']),
        'module_uncompressed_bytes':sum(m['archive_uncompressed_bytes'] for m in archive['modules']),
        'literal_spdx_source_files':sum(len(m['source_spdx_headers']) for m in archive['modules']),
        'literal_spdx_expressions':dict(collections.Counter(s for m in archive['modules'] for f in m['source_spdx_headers'] for s in f['expressions_verbatim'])),
    }
    open_items = [
        {'id':'GPL-DISTRIBUTION','status':'OPEN','detail':'sing/sing-tun/fswatch explicitly choose GNU GPL version 3 or any later version. Their named root legal files contain abbreviated notices, not the full GPL text. No full GPL text was found by this bounded legal-file/header review; complete license-copy and corresponding-source/product-distribution obligations are not demonstrated.'},
        {'id':'NESTED-SCOPES','status':'RECORDED_NOT_CLEARED','detail':'freelru Apache NOTICE, gvisor per-file scopes, goyacc directory notice, shootout and test/example notices require scope-aware attribution. Exact texts are preserved; a single module-wide SPDX expression is intentionally not inferred.'},
        {'id':'NOTICE-AMBIGUITY','status':'OPEN','detail':'html5lib test README description and permission text use different license terminology; go-ole LibreOffice example labels itself MIT but omits the usual notice-inclusion condition from its inline text. Exact source text is retained without repair or legal interpretation.'},
        {'id':'EMBEDDED-WINTUN','status':'OPEN','detail':'Four Wintun DLLs are present in the exact sing-tun archive. Wrapper MIT SPDX is not proof of DLL license, source provenance or signature validity. All DLL member hashes are retained; actual Apple-target inclusion is not asserted.'},
        {'id':'BOOTSTRAP-VERSIONS','status':'WAITING_CORRECTIVE_CI','detail':'Actual gomobile/gobind executable metadata and retained bootstrap x/mod v0.27.0, x/sync v0.16.0, x/tools v0.36.0 archives are pending the separately corrected source pipeline. Root versions do not stand in for them.'},
        {'id':'TARGET-LINKAGE','status':'NOT_ESTABLISHED','detail':'A go.mod requirement or downloaded module is not proof of a package/file being linked into each Apple target. This CI inventory has no target-selected package graph; runtime, build-tool, example and test scopes remain distinct.'},
        {'id':'OUTSIDE-ROOT24','status':'NOT_REVIEWED_HERE','detail':'Five go.sum-only module paths and an older x/sys go.mod entry, Go toolchain/standard library, original C/kernel/rootfs inputs, generated-data sources and final app/distribution terms are outside this 24-module audit. Vendor/nested modules omitted by the Go ZIP format are not covered implicitly.'},
        {'id':'SCAN-LIMITS','status':'DECLARED','detail':'All archive contents were hashed, but legal text review uses matching legal filenames plus bounded 64 KiB source-prefix scans and retained notice examples. This is not an exhaustive legal interpretation of every line or recursive audit of embedded binaries/archives.'},
    ]
    review = {'schema_version':1,'reviewed_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
        'conversation_id':'conv-ff770f81be75451e8b0afb40f1d7e7da',
        'status':'BOUNDED_ROOT24_LICENSE_TEXT_INVENTORY_COMPLETE',
        'source_revision':archive['source_revision'],'ci_run':'48047989349','artifact_id':'16164075534',
        'ci_url':'https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349',
        'artifact_zip_sha256':'ce9bc18fc5852e47cec9f27e4414274ce1f5d19f6f44dbd7dd85b8dfc2a537cc',
        'artifact_zip_bytes':72733491,'archive_review_sha256':sha(archive_bytes),
        'summary':summary,'modules':modules,'supplemental_contribution_policies':supplemental,'open_items':open_items,
        'legal_clearance':'NOT_ESTABLISHED','full_build_graph_license_closure':'NOT_ESTABLISHED',
        'distribution_approved':False,'product_acceptance':False,'physical_device_acceptance':False,
        'module_spdx_policy':'No module SPDX identifier is guessed. Literal SPDX strings are copied only from source; other labels describe the read text.',
        'native_builds_or_engine_runs_in_this_audit':0,'dependency_downloads_in_this_audit':0,
        'read_method':'Read all distinct named legal/attribution texts; byte-identical texts share reading, Apache variants were checked with complete unified diffs; reviewed scoped inline grant/notice cases separately.'}
    (ROOT/'review.json').write_text(json.dumps(review,indent=2,ensure_ascii=False)+'\n')
    scope=json.loads((ROOT/'inventory-scope.json').read_text())
    scope['license_review_status']='BOUNDED_ROOT24_LICENSE_TEXT_INVENTORY_COMPLETE'
    scope['distribution_approval']=False
    (ROOT/'inventory-scope.json').write_text(json.dumps(scope,indent=2)+'\n')
    relative=ROOT.name
    lines=[
        '# Original Swipterm producer: exact Go dependency license review', '',
        '**Result: the bounded license-text inventory for all 24 root `go.mod` requirements is complete. G0 distribution clearance and full build-graph license closure remain open.**', '',
        'The review used the exact module ZIPs retained by [source CI run 48047989349](https://github.com/davidpovarsky/hanlin-ai/actions/runs/48047989349), native artifact `16164075534`. It did not download dependencies, install Go, run dependency code, rebuild an engine, or change production code. The original producer revision is `05619decd1b7af167232d589cbd9081931d2ad51`.', '',
        f'The [source input identity]({relative}/source-identity.json), [CI producer receipt]({relative}/ci-receipt.json), [artifact download receipt]({relative}/ci-native-download.json) and [machine-readable review]({relative}/review.json) bind the scope. The containing artifact ZIP is 72,733,491 bytes, SHA-256 `ce9bc18fc5852e47cec9f27e4414274ce1f5d19f6f44dbd7dd85b8dfc2a537cc`. The source producer built successfully, but its receipt explicitly does not establish byte reproducibility or distribution approval; this audit does not change those states.', '',
        '## Verified evidence', '',
        '| Check | Observed result |', '|---|---|',
        '| Root requirements | 24: 6 direct and 18 indirect |',
        '| ZIP byte count and SHA-256 against retained CI inventory | 24/24 match |',
        '| Independently recomputed Go content `h1` against original `go.sum` | 24/24 match |',
        '| Independently recomputed module `go.mod` `h1` | 24/24 match |',
        '| Root LICENSE / LICENSE.md | Present in all 24 archives |',
        '| Legal filename candidates retained | 41 files; 39 legal/attribution documents and 2 copyright-checker Go source files |',
        '| Additional exact source prefixes retained | 73 prefixes, 71,518 bytes |',
        '| Additional contribution-policy documents | 2 files; neither treated as a redistribution grant |',
        '| Literal SPDX source declarations | 35 files in sing-tun: 33 `MIT`, 2 `BSD-3-Clause` |',
        f'| Content hashed | {summary["source_files_content_hashed"]:,} archive members; {summary["module_uncompressed_bytes"]:,} uncompressed bytes |',
        '| Engine runs and dependency downloads in this audit | 0 |', '',
        f'The [raw collector result]({relative}/archives/archive-review.json) preserves every ZIP hash, expected/recomputed Go sum, exact version, legal-file path/hash, and complete archive-member hash inventory. [The actual command receipt]({relative}/collection-command.json) records exit 0 and 24 verified modules. Hash agreement establishes consistency with the pinned producer inputs; it is not a license decision or a new publisher-signature attestation.', '',
        f'Go `h1` hashes a sorted description of file names and file content, rather than ZIP compression bytes. Both identities are therefore retained. The calculation was checked against [the exact x/mod v0.31.0 implementation]({relative}/tools/original-xmod-dirhash.go.txt) and the [official dirhash reference](https://pkg.go.dev/golang.org/x/mod@v0.31.0/sumdb/dirhash). The [Go module reference](https://go.dev/ref/mod#authenticating) explains the distinct `.mod`, ZIP and content checksums.', '',
        '## Per-module observations', '',
        'The following labels describe the read license text. They are not inferred module-wide SPDX expressions. The machine-readable module SPDX field is deliberately null; literal file-level SPDX declarations are retained separately. All listed versions are exact producer requirements, including pseudo-versions.', '',
        '| Module | Exact version | Requirement | Root text observed | Original root text |',
        '|---|---|---|---|---|',
    ]
    for m in modules:
        f=m['root_license'];link=f'{relative}/archives/{f["retained_path"]}'
        lines.append(f'| `{m["module"]}` | `{m["version"]}` | {"indirect" if m["indirect"] else "direct"} | {m["observed_primary_text"]} | [{f["source_path"]}]({link}) |')
    lines += ['', '## Scoped notices and unresolved points', '',
        f'The complete observations and source references are in [review.json]({relative}/review.json). Exact supplemental prefixes are indexed in [inline-notices.json]({relative}/inline-notices.json), with original full-file SHA-256, retained byte range and prefix SHA-256. The [literal scan]({relative}/source-notice-scan.json) and [additional case-insensitive scan]({relative}/additional-source-notice-scan.json) retain their search scope and matches.', '',
        '- **GPL notices:** `sing`, `sing-tun` and `fswatch` explicitly permit GPL version 3 or any later version. Their root LICENSE files are identical 674-byte notices. No full GPL text was found among the legal files or bounded source-prefix review. Complete license-copy packaging, corresponding source and the combined product distribution decision remain open.',
        '- **Nested terms:** `sing/contrab/freelru` contains Apache 2.0 plus an Elasticsearch NOTICE. The gvisor root LICENSE explicitly preserves separate permission/BSD scopes for some files, with Lucent/Vita Nuova/Go notices visible in its assembly source. `x/tools/cmd/goyacc/yacc.go` states a notice scope covering its directory and subdirectories unless overridden. These texts must remain associated with the relevant source scope.',
        '- **Explicit file declarations:** sing-tun includes 33 MIT SPDX headers and two BSD-3-Clause headers. They include platform-specific files, test files and the iOS gvisor buffer source. The actual target-selected package/file graph was not retained in this CI inventory, so presence in the module is not treated as proof of inclusion in an Apple binary.',
        '- **Description/text ambiguity:** the x/net html5lib test README describes a BSD-style license while reproducing MIT-style permission text. The go-ole LibreOffice example labels its notice MIT but omits the usual notice-inclusion condition from that inline notice. Both original texts are preserved without silently repairing or normalizing them.',
        '- **Attribution beyond the module root:** fsnotify retains a Patrick Mezard notice in its copied test helper. All 31 x/exp shootout headers have the same separate three-condition grant naming the Computer Language Benchmarks Game/Shootout, with contributor comments preserved. Root COPYRIGHT, AUTHORS, CONTRIBUTORS and the eight PATENTS documents are retained.',
        f'- **Embedded binaries:** [the exact member inventory]({relative}/embedded-content-inventory.json) identifies four Wintun DLLs inside sing-tun, with their own SHA-256 hashes, plus binary testdata in gomobile, x/sys and x/tools. MIT labels on Go wrappers do not establish the DLL license, matching source or signature validity. No claim is made that Windows DLLs are linked into Apple targets.',
        '- **Filename and keyword false positives:** the two x/tools copyright-checker `.go` files are source, not standalone legal terms. The MCP repository-creation script contains a license template for a different repository. The two CONTRIBUTING files describe contributor policy. These matches are retained but do not replace module licenses.', '',
        '## What remains outside this completed inventory', '',
        'The original gomobile/gobind bootstrap executables use `x/mod v0.27.0`, `x/sync v0.16.0` and `x/tools v0.36.0`, which differ from the root requirements reviewed here. Their exact retained source archives and actual executable build metadata are expected from the separately corrected source pipeline. The shared gomobile module version alone does not close that bootstrap graph.', '',
        f'The [scope inventory]({relative}/inventory-scope.json) also records five additional module paths represented only in `go.sum`, plus an older x/sys `.mod` entry. They are not silently counted among these 24 source archives, nor assumed to be linked or test-only. The Go toolchain/standard library, C and kernel sources, rootfs packages, generated-data sources, embedded-binary provenance and final app/distribution terms are separate reviews.', '',
        'All module members were content-hashed. Legal-text discovery used matching LICENSE/LICENCE/COPYING/COPYRIGHT/NOTICE/PATENTS names, root AUTHORS/CONTRIBUTORS, explicit SPDX headers and bounded 64 KiB source-prefix scans. This is a reproducible bounded inventory, not an exhaustive legal interpretation of every source line, every nested binary/archive or every possible target. The Go ZIP format also omits some vendor/nested-module contents; those are not implicitly covered.', '',
        '**Final gate state:** `BOUNDED_ROOT24_LICENSE_TEXT_INVENTORY_COMPLETE`; `full_build_graph_license_closure=NOT_ESTABLISHED`; `legal_clearance=NOT_ESTABLISHED`; `distribution_approved=false`. No product or physical-device acceptance state is changed.', '',
        '## Reproducing the read-only collection', '',
        'Use the retained native artifact, the exact source inputs and a new output directory. The helper refuses to overwrite an existing collection and never downloads or executes module code.', '',
        '```sh',
        'python3 go-license-review-20261208/tools/collect_go_licenses.py \\',
        '  --artifact-root /path/to/run-48047989349/native \\',
        '  --inputs go-license-review-20261208/source \\',
        '  --output /path/to/new-root24-review \\',
        '  --ci-run 48047989349',
        '```', '',
        'Raw texts use scoped Git attributes to preserve their original bytes. The evidence manifest and committed-blob verification bind the saved files; no module archive or original engine source was modified.', '',
    ]
    (ROOT.parent/'go-license-review-20261208.md').write_text('\n'.join(lines))
    print(json.dumps({'status':review['status'],'summary':summary},indent=2))


if __name__ == '__main__':
    main()
