"""Strict text-only hunk validation; no patch subprocess and no target execution."""
from pathlib import Path
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent


def sha(data):
    return hashlib.sha256(data).hexdigest()


def parse(text):
    files = []
    current = None
    hunk = None
    for line in text.splitlines():
        if line.startswith('diff --git '):
            m = re.fullmatch(r'diff --git a/(\S+) b/(\S+)', line)
            if not m or m[1] != m[2]:
                raise ValueError('unsupported file header/rename')
            current = {'path': m[1], 'hunks': []}
            files.append(current)
            hunk = None
        elif line.startswith('@@ '):
            if current is None:
                raise ValueError('hunk without file')
            m = re.match(r'@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@', line)
            if not m:
                raise ValueError('invalid hunk header')
            hunk = {'header': line, 'old_start': int(m[1]), 'new_start': int(m[3]), 'old_count': int(m[2] or 1), 'new_count': int(m[4] or 1), 'old': [], 'new': []}
            current['hunks'].append(hunk)
        elif hunk is not None:
            if line.rstrip() == '--':
                hunk = None
            elif line == '\\ No newline at end of file':
                raise ValueError('newline-free source requires explicit handling')
            elif line.startswith(' '):
                hunk['old'].append(line[1:]); hunk['new'].append(line[1:])
            elif line.startswith('-'):
                hunk['old'].append(line[1:])
            elif line.startswith('+'):
                hunk['new'].append(line[1:])
            elif line == '':
                # Some mailing-list HTML omits the context prefix of blank lines.
                if len(hunk['old']) < hunk['old_count'] or len(hunk['new']) < hunk['new_count']:
                    hunk['old'].append(''); hunk['new'].append('')
            else:
                raise ValueError('unsupported hunk content: ' + line[:80])
    for file in files:
        if not file['hunks']:
            raise ValueError('file without hunks')
        for hunk in file['hunks']:
            if len(hunk['old']) != hunk['old_count'] or len(hunk['new']) != hunk['new_count']:
                raise ValueError('hunk line counts mismatch: ' + hunk['header'])
    if not files:
        raise ValueError('no diff files')
    return files


def occurrences(lines, pattern):
    if not pattern:
        raise ValueError('empty context is unsupported')
    return [i for i in range(len(lines) - len(pattern) + 1) if lines[i:i+len(pattern)] == pattern]


def main():
    originals = {name: (ROOT/'inputs/upstream'/name).read_bytes() for name in ['editors/awk.c', 'shell/ash.c']}
    models = {name: data.decode().splitlines() for name, data in originals.items()}
    applications = json.loads((ROOT/'patch-application.json').read_text())
    reconstruction = []
    for app in applications:
        if not app['target_diff_blocks']:
            continue
        patch = (ROOT/'selected-patches'/app['patch']).read_text()
        for file in parse(patch):
            if file['path'] not in models:
                raise ValueError('unexpected selected path')
            lines = models[file['path']]
            for index, hunk in enumerate(file['hunks']):
                matches = occurrences(lines, hunk['old'])
                if len(matches) != 1:
                    raise ValueError('old hunk not uniquely exact: '+app['patch']+' '+hunk['header']+' '+repr(matches))
                at = matches[0]
                lines[at:at+len(hunk['old'])] = hunk['new']
                reconstruction.append({'patch': app['patch'], 'file': file['path'], 'hunk_index': index, 'header': hunk['header'], 'exact_old_match_count': 1, 'applied_at_current_line': at+1, 'fuzz': 0})
    identities = []
    for name, lines in models.items():
        calculated = ('\n'.join(lines)+'\n').encode()
        observed = (ROOT/'packaged'/name).read_bytes()
        if calculated != observed:
            raise ValueError('strict reconstruction differs from patch-tool output: '+name)
        identities.append({'path': name, 'bytes': len(observed), 'sha256': sha(observed), 'strict_text_model_equals_patch_tool_output': True})
    probes = []
    for path in sorted((ROOT/'advisory-patches').glob('*.patch')):
        for file in parse(path.read_text()):
            lines = models[file['path']]
            hunks = []
            for hunk in file['hunks']:
                old_matches = occurrences(lines, hunk['old'])
                new_matches = occurrences(lines, hunk['new'])
                hunks.append({'header': hunk['header'], 'exact_old_match_lines': [v+1 for v in old_matches], 'exact_new_match_lines': [v+1 for v in new_matches], 'old_line_count': len(hunk['old']), 'new_line_count': len(hunk['new']), 'old_sha256': sha(('\n'.join(hunk['old'])+'\n').encode()), 'new_sha256': sha(('\n'.join(hunk['new'])+'\n').encode())})
            probes.append({'advisory_reference': path.stem, 'source_file': file['path'], 'hunks': hunks, 'all_old_hunks_uniquely_present': all(len(h['exact_old_match_lines'])==1 for h in hunks), 'all_new_hunks_absent': all(not h['exact_new_match_lines'] for h in hunks)})
    result = {'method': 'Strict exact-line hunk reconstruction and matching; no shell/native/guest execution, fuzzy context, or automatic reversal', 'reconstruction_hunks': reconstruction, 'packaged_source_files': identities, 'advisory_hunks': probes, 'binary_exploit_proof': False}
    (ROOT/'strict-source-comparison.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print(json.dumps({'strict_reconstruction_hunks':len(reconstruction),'source_files':identities,'advisories':[{'id': p['advisory_reference'],'hunks':len(p['hunks']),'all_old_hunks_uniquely_present':p['all_old_hunks_uniquely_present'],'all_new_hunks_absent':p['all_new_hunks_absent']} for p in probes]},indent=2))


if __name__ == '__main__':
    main()
