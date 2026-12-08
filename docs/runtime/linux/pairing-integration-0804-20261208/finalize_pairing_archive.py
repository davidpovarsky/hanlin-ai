"""Finalize closed metadata only; no compiler, engine, scanner or network call."""
import hashlib
import json
from pathlib import Path
import shutil
import zipfile

E = Path('/Users/m1/builds/hanlin-linux-pairing-source-ff770f81/docs/runtime/linux/pairing-integration-0804-20261208')
D = Path('/Users/m1/builds/hanlin-linux-pairing-dispatch-0804-ff770f81')
C = Path('/Users/m1/builds/hanlin-linux-pairing-0804-closed-ff770f81')
Z = Path('/Users/m1/builds/hanlin-linux-pairing-0804-closed-ff770f81-r2.zip')


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda: f.read(1024 * 1024), b''):
            h.update(b)
    return h.hexdigest()


def write(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


assert not Z.exists()
first = json.loads((E / 'archive-receipt.json').read_text())
assert first['sha256'] == '6c28e1a17201d78452bb6f27502dcdc338b02daa9b6f67ea1d3f660b2644b0ab'
assert sha(Path(first['path'])) == first['sha256']
assert sha(E / 'assessment.json') == '95489f2bf7c6df0286a98a69733f9ab35eec653dbaea0a1fdabbec6b6c6e099d'
shutil.copyfile(E / 'archive-receipt.json', E / 'archive-first-receipt.json')
shutil.copyfile(E / 'raw-manifest.json', E / 'raw-manifest-first.json')
changes = {}
for name in ('closeout.stdout', 'closeout.stderr'):
    target, completed = E / 'dispatch' / name, D / name
    assert target.stat().st_size == 0
    changes[str(target.relative_to(E))] = {
        'first_snapshot_bytes': 0, 'first_snapshot_sha256': sha(target),
        'completed_bytes': completed.stat().st_size, 'completed_sha256': sha(completed)}
    shutil.copyfile(completed, target)
    assert sha(target) == changes[str(target.relative_to(E))]['completed_sha256']
write(E / 'postprocessing-correction.json', {
    'schema': 1, 'status': 'ANCILLARY_POSTPROCESS_LOG_CAPTURE_CORRECTED',
    'reason': 'The initial assembler copied its own still-open stdout/stderr. Final assembly consumes the completed logs only.',
    'first_closed_archive': first, 'corrected_entries': changes,
    'native_receipts_modified': False, 'source_or_executed_binary_modified': False,
    'runtime_or_compilation_repeated': False,
    'first_archive_preserved_unchanged': True,
})
shutil.copyfile(Path(__file__), E / 'finalize_pairing_archive.py')
files = {str(p.relative_to(E)): {'bytes': p.stat().st_size, 'sha256': sha(p)}
         for p in sorted(E.rglob('*')) if p.is_file() and p.name not in ('raw-manifest.json', 'archive-receipt.json')}
write(E / 'raw-manifest.json', {'schema': 1, 'files': files, 'scope': 'Completed native and postprocess files; final archive receipt is kept outside the ZIP to avoid a self-hash cycle.'})
entries = {str(p.relative_to(C)): p for p in sorted(C.rglob('*')) if p.is_file() and p.name != 'closed-manifest.json'}
for p in sorted(E.rglob('*')):
    if p.is_file() and p.name != 'archive-receipt.json':
        entries['evidence/' + p.relative_to(E).as_posix()] = p
manifest = {n: {'bytes': p.stat().st_size, 'sha256': sha(p)} for n, p in entries.items()}
assert manifest['executed/HanlinLinuxUpstreamPOC']['sha256'] == '8cadc067f31bda78af3772df5ebba8660b2c34cfd9db37943cc5e44f1a9f5754'
manifest_bytes = (json.dumps({'schema': 2, 'files': manifest,
    'input_archive_policy': 'Existing earlier closed source/native/rootfs artifacts remain content-bound by original producer receipt and retained inventories; no live cache or guest image copied.'}, indent=2, sort_keys=True) + '\n').encode()
with zipfile.ZipFile(Z, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
    for name, p in sorted(entries.items()):
        z.write(p, name)
        assert sha(p) == manifest[name]['sha256']
    z.writestr('closed-manifest.json', manifest_bytes)
with zipfile.ZipFile(Z) as z:
    assert z.testzip() is None and len(z.infolist()) == len(manifest) + 1
    for name, expected in manifest.items():
        b = z.read(name)
        assert len(b) == expected['bytes'] and hashlib.sha256(b).hexdigest() == expected['sha256']
receipt = {'schema': 2, 'status': 'CLOSED_SELECTED_RUN_EVIDENCE_READY_FOR_ROOT_ARCHIVE',
           'path': str(Z), 'bytes': Z.stat().st_size, 'sha256': sha(Z), 'member_count': len(manifest) + 1,
           'all_members_CRC_and_SHA256_verified': True,
           'closed_manifest_sha256': hashlib.sha256(manifest_bytes).hexdigest(),
           'contains_actual_executed_binary': True, 'contains_live_caches_or_guest_images': False,
           'uploaded': False, 'archive_owner': '/root', 'supersedes_metadata_only_archive_sha256': first['sha256']}
write(E / 'archive-receipt.json', receipt)
Z.chmod(0o444)
print(json.dumps(receipt, indent=2))
