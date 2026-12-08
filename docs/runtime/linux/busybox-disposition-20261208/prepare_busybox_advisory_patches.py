"""Preserve trailing unified-diff context before replaying text-only probes."""
from pathlib import Path
import hashlib
import html
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parent


def main():
    initial = ROOT / 'initial-probes'
    initial.mkdir()
    for name in ['advisory-patch-applicability.json', 'strict-comparison.stdout', 'strict-comparison.stderr', 'strict-comparison-execution.json']:
        path = ROOT / name
        if path.exists():
            path.rename(initial / name)
    for path in (ROOT / 'advisory-patches').iterdir():
        if path.is_file():
            path.rename(initial / path.name)
    (initial / 'README.md').write_text('''# Initial advisory extraction probe retained

The first HTML-to-diff extraction used rstrip() on the complete patch. That
removed the final blank context line from the AWK patch, leaving its final hunk
line count invalid. The strict source comparison correctly rejected it.

Apple patch dry-run exit status alone did not expose this invalid extraction:
both forward and reverse probes returned zero. These initial probes are invalid
for deciding repair presence or absence and are not counted as acceptance.

The source tarball, all Alpine patches, and the reconstructed package source
were unaffected. prepare_busybox_advisory_patches.py re-extracts the original
retained HTML while preserving every final context line. The strict comparison
then independently validates hunk counts, exact reconstruction, and old/new
contexts. No BusyBox binary was built or executed.
''')
    results = []
    for identifier in ['38753', '38755']:
        body = (ROOT / 'http' / ('advisory-' + identifier + '.body')).read_text()
        pre = re.search(r'<PRE>(.*?)</PRE>', body, re.S | re.I)
        if not pre:
            raise ValueError('missing original advisory text')
        decoded = html.unescape(re.sub(r'<[^>]*>', '', pre.group(1)))
        diff = decoded[decoded.index('diff --git '):]
        # Keep the whitespace-only context line immediately before the signature.
        diff = re.split(r'(?m)^--[ \t]*\r?\n', diff)[0]
        if not diff.endswith('\n'):
            diff += '\n'
        path = ROOT/'advisory-patches'/('CVE-2026-'+identifier+'.patch')
        path.write_text(diff)
        for direction, flags in [('forward', ['--forward']), ('reverse', ['--reverse'])]:
            argv = ['/usr/bin/patch', '--dry-run', '--batch', '--fuzz=0', *flags, '-p1', '-i', str(path)]
            result = subprocess.run(argv, cwd=ROOT/'packaged', capture_output=True, timeout=10)
            stem = path.name+'.'+direction
            (ROOT/'advisory-patches'/(stem+'.stdout')).write_bytes(result.stdout)
            (ROOT/'advisory-patches'/(stem+'.stderr')).write_bytes(result.stderr)
            results.append({'id':'CVE-2026-'+identifier,'direction':direction,'command':argv,'exit_code':result.returncode,'patch_sha256':hashlib.sha256(diff.encode()).hexdigest(),'stdout_sha256':hashlib.sha256(result.stdout).hexdigest(),'stderr_sha256':hashlib.sha256(result.stderr).hexdigest(),'scope':'Corrected source-only dry-run probe; strict hunk matcher is authoritative for exact text presence'})
    (ROOT/'advisory-patch-applicability.json').write_text(json.dumps(results,indent=2,sort_keys=True)+'\n')
    print(json.dumps([{'id':r['id'],'direction':r['direction'],'exit_code':r['exit_code']} for r in results],indent=2))


if __name__ == '__main__':
    main()
