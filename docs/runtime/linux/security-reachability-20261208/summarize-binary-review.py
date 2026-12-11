#!/usr/bin/env python3
"""Interpret retained govulncheck output; no network or executable execution."""
import argparse
import collections
import gzip
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent
INSTALLED = {'stdlib': ['1.26.8'], 'toolchain': ['1.26.8'],
             'golang.org/x/net': ['0.57.0'], 'golang.org/x/mod': ['0.31.0', '0.27.0']}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def write(name, data):
    (ROOT / name).write_text(json.dumps(data, indent=2, sort_keys=True) + '\n')


def version(value):
    if value == '0':
        return (0, 0, 0, 0)
    match = re.fullmatch(r'v?(\d+)\.(\d+)\.(\d+)(?:-([^+]+))?(?:\+.*)?', value)
    if match is None:
        raise ValueError('Unsupported retained version: ' + value)
    # Only the four explicitly listed stable installed versions are compared.
    # No relative ordering between two distinct prereleases is inferred.
    return (*map(int, match.groups()[:3]), 0 if match.group(4) else 1)


def normalized_affected(record):
    result = []
    for item in record.get('affected', []):
        imports = [{'path': package['path'], 'goos': sorted(package.get('goos', [])),
                    'goarch': sorted(package.get('goarch', [])),
                    'symbols': sorted(package.get('symbols', []))}
                   for package in item.get('ecosystem_specific', {}).get('imports', [])]
        result.append({'module': item.get('package', {}).get('name'),
                       'ecosystem': item.get('package', {}).get('ecosystem'),
                       'ranges': item.get('ranges', []),
                       'imports': sorted(imports, key=lambda value: value['path'])})
    return sorted(result, key=lambda value: json.dumps(value, sort_keys=True))


def main(original):
    raw_path = ROOT / 'govulncheck-binary.stdout'
    payload = raw_path.read_bytes() if raw_path.exists() else gzip.decompress((ROOT / 'govulncheck-binary.stdout.gz').read_bytes())
    if len(payload) > 32 * 1024 * 1024:
        raise ValueError('Retained scanner output exceeds bounded parser budget')
    invocation = json.loads((ROOT / 'govulncheck-binary.json').read_text())
    if sha(payload) != invocation['artifacts']['govulncheck-binary.stdout']['sha256']:
        raise ValueError('Scanner output differs from the actual invocation receipt')
    text, decoder, messages = payload.decode(), json.JSONDecoder(), []
    while text.strip():
        row, end = decoder.raw_decode(text.lstrip())
        text = text.lstrip()[end:]
        messages.append(row)
        if len(messages) > 10000:
            raise ValueError('Too many scanner messages')
    counts = collections.Counter(key for row in messages for key in row)
    if counts['config'] != 1 or counts['SBOM'] != 1:
        raise ValueError('Incomplete scanner provenance')
    config = next(row['config'] for row in messages if 'config' in row)
    sbom = next(row['SBOM'] for row in messages if 'SBOM' in row)
    if config.get('scan_mode') != 'binary' or config.get('scan_level') != 'symbol' or sbom.get('go_version') != 'go1.26.8':
        raise ValueError('Unexpected actual target or analysis mode')
    scanner_records = {row['osv']['id']: row['osv'] for row in messages if 'osv' in row}
    found = collections.defaultdict(list)
    for row in messages:
        if 'finding' in row:
            found[row['finding']['osv']].append(row['finding'])
    parent_bytes = (original / 'summary.json').read_bytes()
    parent = json.loads(parent_bytes)
    if not set(found) <= set(parent['details']):
        raise ValueError('Scanner reports additional IDs requiring separate review')
    rows, levels = [], collections.Counter()
    for ident in sorted(parent['details']):
        source_path = original / 'details' / (ident + '.json')
        source_bytes = source_path.read_bytes()
        record = json.loads(source_bytes)
        frames = [frame for finding in found[ident] for frame in finding.get('trace', [])]
        symbols = [frame for frame in frames if frame.get('function')]
        packages = sorted({frame['package'] for frame in frames if frame.get('package')})
        strongest = 'symbol' if symbols else 'package' if packages else 'module' if frames else 'not-reported-in-runtime-scan'
        levels[strongest] += 1
        updates = []
        for affected in record.get('affected', []):
            module = affected.get('package', {}).get('name')
            for installed in INSTALLED.get(module, []):
                fixed = set()
                for interval in affected.get('ranges', []):
                    if interval.get('type') != 'SEMVER':
                        continue
                    low = None
                    for event in interval['events']:
                        if 'introduced' in event:
                            low = event['introduced']
                        if 'fixed' in event:
                            if low is not None and version(low) <= version(installed) < version(event['fixed']):
                                fixed.add(event['fixed'])
                            low = None
                if fixed:
                    updates.append({'module': module, 'installed': installed,
                                    'fixedForThisRange': sorted(fixed),
                                    'packages': [item['path'] for item in affected.get('ecosystem_specific', {}).get('imports', [])]})
        row = {'id': ident, 'summary': record.get('summary'), 'binaryEvidence': strongest,
               'findingMessages': len(found[ident]), 'symbolMessages': len(symbols),
               'packages': packages, 'symbolExamples': symbols[:3],
               'applicableVersionRanges': updates, 'retainedOSVSHA256': sha(source_bytes),
               'rootOSVModified': record.get('modified'), 'callReachabilityProven': False,
               'exploitationProven': False}
        if frames:
            row.update(scannerRecordModified=scanner_records[ident].get('modified'),
                       affectedSemanticsMatchCurrentRetainedOSV=normalized_affected(record) == normalized_affected(scanner_records[ident]))
        elif ident in ('GO-2026-6179', 'GO-2026-6180'):
            row['remainingScope'] = 'x/mod absent from this runtime module metadata; original root/bootstrap build-tool use remains unassessed'
        elif ident == 'GO-2026-6604':
            row['remainingScope'] = 'Retained advisory imports are Windows-only; inspected executable explicitly records GOOS=darwin'
        else:
            row['remainingScope'] = 'Original Go compiler/build-toolchain advisory; inspecting the runtime executable does not assess it'
        rows.append(row)
    if dict(levels) != {'not-reported-in-runtime-scan': 16, 'module': 4, 'symbol': 11, 'package': 1}:
        raise ValueError('Observed classification differs from the reviewed fixed campaign')
    assessment = {'schemaVersion': 1, 'status': 'EXECUTED_BINARY_SYMBOL_ASSESSMENT',
                  'securityAcceptance': False, 'distributionAllowed': False,
                  'callReachabilityProven': False, 'sourceCallgraphRun': False, 'pocExecuted': False,
                  'rawOutputSHA256': sha(payload), 'originalAdvisorySummarySHA256': sha(parent_bytes),
                  'scannerConfig': config, 'actualBinarySBOM': sbom, 'messageCounts': dict(counts),
                  'uniqueRuntimeAdvisoryIDs': 16, 'classificationCounts': dict(levels),
                  'affectedSemanticsMatchCurrentRetainedOSVForAllRuntimeIDs': all(row.get('affectedSemanticsMatchCurrentRetainedOSV', True) for row in rows),
                  'mainModuleVersionKnownToScanner': False, 'rows': rows,
                  'limits': ['Symbol presence is not caller reachability or exploitation.',
                             'JSON-mode exit zero is not a clean scan.',
                             'R5 published-framework consumer evidence does not qualify differently rebuilt CI binaries.',
                             'No main-module vulnerability version can be inferred from the recorded (devel) marker.',
                             'No kernel/rootfs/C/Apple/product/physical-device acceptance is implied.']}
    write('assessment.json', assessment)
    write('advisory-version-mapping.json', {'scope': 'Per-advisory fixed versions for the exact installed stable versions in retained OSV SEMVER ranges; no producer pin changes', 'rows': rows})
    print(json.dumps({'classificationCounts': dict(levels), 'rawOutputSHA256': sha(payload),
                      'semanticAgreementForRuntimeIDs': assessment['affectedSemanticsMatchCurrentRetainedOSVForAllRuntimeIDs']}, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--original', type=Path, default=ROOT.parent / 'security-advisory-20261208')
    main(parser.parse_args().original)
