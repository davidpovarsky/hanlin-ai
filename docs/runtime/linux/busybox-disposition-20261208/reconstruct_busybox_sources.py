"""Reconstruct only two source files from authenticated Alpine source inputs.

No package build or guest execution. Patches operate inside this evidence lane.
"""
from pathlib import Path
import hashlib
import html
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parent
TARGETS = {'editors/awk.c', 'shell/ash.c'}
APKBUILD = (ROOT / 'inputs/APKBUILD').read_text()
CHECKSUMS = json.loads((ROOT / 'inputs/checksums.json').read_text())


def sha(data):
    return hashlib.sha256(data).hexdigest()


def put_json(path, value):
    (ROOT / path).write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def main():
    block = re.search(r'(?ms)^source="(.*?)^"\s*$', APKBUILD)
    if not block:
        raise ValueError('source list not recognized')
    patch_order = re.findall(r'^\s*(\d{4}-[^\s"]+\.patch)\s*$', block.group(1), re.M)
    expected = sorted(name for name in CHECKSUMS if name.endswith('.patch'))
    if patch_order != expected or len(expected) != 42:
        raise ValueError('declared/checksummed patch list mismatch')
    source = ROOT / 'busybox-1.38.0.tar.bz2'
    if hashlib.sha512(source.read_bytes()).hexdigest() != CHECKSUMS[source.name]:
        raise ValueError('upstream tar checksum mismatch')
    if hashlib.sha512((ROOT / 'inputs/busyboxconfig').read_bytes()).hexdigest() != CHECKSUMS['busyboxconfig']:
        raise ValueError('config checksum mismatch')
    packaged = ROOT / 'packaged'
    if packaged.exists():
        raise ValueError('refuse to overwrite already reconstructed source')
    for target in sorted(TARGETS):
        dest = packaged / target
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes((ROOT / 'inputs/upstream' / target).read_bytes())
    (ROOT / 'selected-patches').mkdir()
    records = []
    for name in patch_order:
        data = (ROOT / 'patches' / name).read_bytes()
        if hashlib.sha512(data).hexdigest() != CHECKSUMS[name]:
            raise ValueError('patch checksum mismatch: ' + name)
        chunks = re.split(r'(?m)(?=^diff --git )', data.decode())
        files, selected = [], []
        for chunk in chunks:
            if not chunk.startswith('diff --git '):
                continue
            header = re.match(r'diff --git a/(\S+) b/(\S+)\n', chunk)
            if not header:
                raise ValueError('unrecognized diff header: ' + name)
            old, new = header.groups()
            files.append({'old': old, 'new': new})
            if old in TARGETS or new in TARGETS:
                if old != new or old not in TARGETS:
                    raise ValueError('unexpected target rename')
                selected.append(chunk)
        if not files:
            raise ValueError('patch has no identified files')
        row = {'patch': name, 'bytes': len(data), 'sha256': sha(data), 'sha512_verified': True, 'files': files, 'target_diff_blocks': len(selected)}
        if selected:
            subset = ''.join(selected).encode()
            path = ROOT / 'selected-patches' / name
            path.write_bytes(subset)
            argv = ['/usr/bin/patch', '--batch', '--forward', '--fuzz=0', '-p1', '-i', str(path)]
            result = subprocess.run(argv, cwd=packaged, capture_output=True, timeout=10)
            (ROOT / 'selected-patches' / (name + '.stdout')).write_bytes(result.stdout)
            (ROOT / 'selected-patches' / (name + '.stderr')).write_bytes(result.stderr)
            row['application'] = {'command': argv, 'cwd': str(packaged), 'exit_code': result.returncode, 'selected_diff_sha256': sha(subset), 'stdout_sha256': sha(result.stdout), 'stderr_sha256': sha(result.stderr)}
            if result.returncode:
                put_json('patch-application.json', records + [row])
                raise ValueError('patch failed: ' + name)
        records.append(row)
    put_json('patch-application.json', records)
    files = []
    for target in sorted(TARGETS):
        before = (ROOT / 'inputs/upstream' / target).read_bytes()
        after = (packaged / target).read_bytes()
        files.append({'path': target, 'upstream_bytes': len(before), 'upstream_sha256': sha(before), 'packaged_bytes': len(after), 'packaged_sha256': sha(after)})
    put_json('reconstructed-source-identities.json', files)
    (ROOT / 'advisory-patches').mkdir()
    probes = []
    for identifier in ['38753', '38755']:
        body = (ROOT / 'http' / ('advisory-' + identifier + '.body')).read_text()
        pre = re.search(r'<PRE>(.*?)</PRE>', body, re.S | re.I)
        if not pre:
            raise ValueError('missing official advisory-linked PRE')
        text = html.unescape(re.sub(r'<[^>]*>', '', pre.group(1)))
        diff = text[text.index('diff --git '):]
        diff = re.split(r'(?m)^--\s*$', diff)[0].rstrip() + '\n'
        path = ROOT / 'advisory-patches' / ('CVE-2026-' + identifier + '.patch')
        path.write_text(diff)
        for direction, flags in [('forward', ['--forward']), ('reverse', ['--reverse'])]:
            argv = ['/usr/bin/patch', '--dry-run', '--batch', '--fuzz=0', *flags, '-p1', '-i', str(path)]
            result = subprocess.run(argv, cwd=packaged, capture_output=True, timeout=10)
            stem = path.name + '.' + direction
            (ROOT / 'advisory-patches' / (stem + '.stdout')).write_bytes(result.stdout)
            (ROOT / 'advisory-patches' / (stem + '.stderr')).write_bytes(result.stderr)
            probes.append({'id': 'CVE-2026-' + identifier, 'direction': direction, 'command': argv, 'cwd': str(packaged), 'exit_code': result.returncode, 'diff_sha256': sha(diff.encode()), 'stdout_sha256': sha(result.stdout), 'stderr_sha256': sha(result.stderr), 'scope': 'Source patch applicability only; dry run does not apply the advisory repair or execute BusyBox'})
    put_json('advisory-patch-applicability.json', probes)
    print(json.dumps({'authenticated_patch_count': len(records), 'target_affecting_patch_count': sum(row['target_diff_blocks'] > 0 for row in records), 'source_files': files, 'advisory_dry_runs': [{'id': p['id'], 'direction': p['direction'], 'exit_code': p['exit_code']} for p in probes]}, indent=2))


if __name__ == '__main__':
    main()
