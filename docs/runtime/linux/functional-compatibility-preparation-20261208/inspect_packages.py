#!/usr/bin/env python3
"""Read authenticated package metadata; never run apk or solve/install packages."""
import datetime
import hashlib
import json
from pathlib import Path
import re
import tarfile

INPUT = Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81')
ROOTFS = Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81/functional/alpine-minirootfs-3.25.0-aarch64.tar.gz')
OUT = Path('/Users/m1/builds/hanlin-linux-pairing-source-ff770f81/docs/runtime/linux/functional-compatibility-preparation-20261208')
PINNED = {'git': '2.56.1-r0', 'bash': '5.3.9-r2', 'python3': '3.14.10-r1', 'nodejs': '26.13.1-r1', 'npm': '12.2.3-r0', 'py3-pip': '26.2.1-r1', 'icu-data-full': '78.3-r0'}
SUMMARY_SHA = 'a1a890d6cc89659d708140da2b1240dbe297e16b84d956cb078fee4b61646020'
ROOTFS_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def identity(path):
    data = path.read_bytes()
    return {'path': str(path), 'bytes': len(data), 'sha256': sha(data)}


def save(name, data):
    path = OUT / name
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('xb') as stream:
        stream.write(data)


def save_json(name, value):
    save(name, (json.dumps(value, indent=2, sort_keys=True) + '\n').encode())


def records(data, repository):
    result = []
    for block in data.decode().strip().split('\n\n'):
        fields = {}
        for line in block.splitlines():
            if len(line) > 1 and line[1] == ':':
                fields.setdefault(line[0], []).append(line[2:])
        if 'P' not in fields:
            continue
        for field in ('P', 'V', 'C', 'A', 'L', 'S', 'I'):
            if len(fields.get(field, [])) != 1:
                raise ValueError('unexpected package identity field')
        result.append({'repository': repository, 'fields': fields, 'record': block + '\n'})
    return result


def base_name(dependency):
    return re.split('[<>=~]', dependency, 1)[0]


def brief(record):
    fields = record['fields']
    return {
        'repository': record['repository'], 'name': fields['P'][0], 'version': fields['V'][0],
        'architecture': fields['A'][0], 'licenseFromMetadata': fields['L'][0],
        'indexControlChecksum': fields['C'][0],
        'archiveSha256': 'NOT_DOWNLOADED',
        'archiveBytesFromMetadata': int(fields['S'][0]),
        'installedBytesFromMetadata': int(fields['I'][0]),
        'dependencies': fields.get('D', [''])[0].split(),
        'provides': fields.get('p', [''])[0].split(),
        'installIf': fields.get('i', [''])[0].split(),
        'providerPriority': fields.get('k', [None])[0],
        'aportsCommit': fields.get('c', [None])[0],
        'originPackage': fields.get('o', [None])[0],
        'recordSha256': sha(record['record'].encode()),
    }


def providers(rows):
    mapping = {}
    for record in rows:
        fields = record['fields']
        names = [fields['P'][0]] + [base_name(item) for item in fields.get('p', [''])[0].split()]
        for name in names:
            mapping.setdefault(name, []).append(record)
    return mapping


def unique(rows):
    return list({(r['repository'], r['fields']['P'][0], r['fields']['V'][0]): r for r in rows}.values())


def main():
    if OUT.exists():
        raise ValueError('evidence destination must be new')
    summary_bytes = (INPUT / 'summary.json').read_bytes()
    if sha(summary_bytes) != SUMMARY_SHA or sha(ROOTFS.read_bytes()) != ROOTFS_SHA:
        raise ValueError('input snapshot identity mismatch')
    summary = json.loads(summary_bytes)
    if summary['status'] != 'AUTHENTICATED_METADATA_ONLY':
        raise ValueError('index authentication did not close')
    rows = []
    for index in summary['indexes']:
        for field in ('index', 'plainIndex', 'authentication'):
            item = index[field]
            if identity(Path(item['path'])) != item:
                raise ValueError('changed authenticated metadata')
        auth = json.loads(Path(index['authentication']['path']).read_bytes())
        if auth['exitCode'] != 0 or auth['stdout'].strip() != 'Verified OK':
            raise ValueError('signature success receipt mismatch')
        if identity(Path(auth['key']['path'])) != auth['key']:
            raise ValueError('changed authenticated key')
        rows.extend(records(Path(index['plainIndex']['path']).read_bytes(), index['repository']))
    with tarfile.open(ROOTFS, 'r:gz') as archive:
        members = {member.name.lstrip('./'): member for member in archive.getmembers()}
        installed_bytes = archive.extractfile(members['lib/apk/db/installed']).read()
        installed = records(installed_bytes, 'installed-rootfs')
        binaries = {}
        for path in ('bin/sh', 'bin/bash', 'usr/bin/bash', 'usr/bin/git', 'usr/bin/python3', 'usr/bin/python', 'usr/bin/node', 'usr/bin/npm', 'usr/bin/pip', 'usr/bin/pip3', 'sbin/apk', 'bin/busybox'):
            member = members.get(path)
            item = {'present': member is not None}
            if member:
                item.update({'type': member.type.decode(), 'linkName': member.linkname, 'bytes': member.size})
                if member.isfile():
                    item['sha256'] = sha(archive.extractfile(member).read())
            binaries[path] = item
        repositories = archive.extractfile(members['etc/apk/repositories']).read()
        world = archive.extractfile(members['etc/apk/world']).read()
    selected = {}
    for name, version in PINNED.items():
        matches = [row for row in rows if row['fields']['P'] == [name] and row['fields']['V'] == [version]]
        if len(matches) != 1 or matches[0]['fields']['A'] != ['aarch64']:
            raise ValueError('explicit candidate record unavailable or ambiguous')
        selected[name] = matches[0]
    ip, rp = providers(installed), providers(rows)
    assumptions = {'nodejs': selected['nodejs'], 'icu-data': selected['icu-data-full']}
    pending = list(selected.values())
    visited, edges, unresolved = {}, [], []
    while pending:
        record = pending.pop(0)
        key = (record['repository'], record['fields']['P'][0], record['fields']['V'][0])
        if key in visited:
            continue
        visited[key] = record
        for dependency in record['fields'].get('D', [''])[0].split():
            name = base_name(dependency)
            source = 'explicit proposed package constraint' if name in assumptions else ('already installed provider' if ip.get(name) else 'available index provider')
            choices = [assumptions[name]] if name in assumptions else unique(ip.get(name, []) or rp.get(name, []))
            edge = {'from': key[1], 'dependency': dependency, 'candidateProviders': [brief(row) for row in choices], 'selectionAssumption': source, 'versionConstraintEvaluatedByApk': False}
            edges.append(edge)
            if dependency.startswith('!') or len(choices) != 1:
                unresolved.append(edge)
            else:
                pending.extend(choices)
    new = [row for row in visited.values() if row['repository'] != 'installed-rootfs']
    visited_names = {row['fields']['P'][0] for row in visited.values()}
    conditional = [row for row in rows if row['fields'].get('i') and any(base_name(token) in visited_names for token in row['fields']['i'][0].split())]
    OUT.mkdir(parents=True)
    save('inspect_packages.py', Path(__file__).read_bytes())
    save('fetch_indexes.py', (INPUT / 'fetch_indexes.py').read_bytes())
    save('raw/installed.db', installed_bytes)
    save('raw/repositories', repositories)
    save('raw/world', world)
    save('raw/index-summary.json', summary_bytes)
    for repo in ('main', 'community'):
        for name in ('authentication.json', 'download.json', 'http.headers', 'curl.stdout', 'curl.stderr', 'verify.stdout', 'verify.stderr', 'DESCRIPTION'):
            save('raw/' + repo + '/' + name, (INPUT / repo / name).read_bytes())
    input_identity = {
        'timeUTC': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'scope': 'metadata-only read; no apk process, package download, installation, native build, or guest runtime',
        'rootfs': identity(ROOTFS), 'rootfsInstalledDatabaseSha256': sha(installed_bytes),
        'indexSummary': identity(INPUT / 'summary.json'), 'indexes': summary['indexes'],
        'rootfsRepositories': repositories.decode().splitlines(),
        'rootfsWorld': world.decode().splitlines(),
        'installedPackageCount': len(installed), 'installedPackages': [brief(row) for row in installed], 'binaryInventory': binaries,
        'previousMainObservationUTC': '2026-12-08T14:57:41Z',
        'freshMainByteEqualPrevious': next(x for x in summary['indexes'] if x['repository'] == 'main')['index']['sha256'] == 'e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191',
        'snapshotLimits': 'Same release/architecture; separately published indexes observed in one sub-second window. Their description revisions differ. No atomic repository snapshot or actual solver success is claimed.'
    }
    save_json('input-identity.json', input_identity)
    save_json('requested-packages.json', {name: brief(record) for name, record in sorted(selected.items())})
    save('raw/requested-APKINDEX-records.txt', '\n'.join(selected[name]['record'] for name in sorted(selected)).encode())
    alternatives = {name: [brief(row) for row in unique(rp.get(name, []))] for name in ('nodejs', 'icu-data')}
    save_json('dependency-inventory.json', {
        'status': 'READ_ONLY_METADATA_INVENTORY_NOT_A_SOLVER_RESULT',
        'explicitProposedConstraints': [name + '=' + version for name, version in PINNED.items()],
        'providerAlternatives': alternatives,
        'records': [brief(row) for key, row in sorted(visited.items())], 'edges': edges, 'unresolved': unresolved,
        'potentialInstallIfRecords': [brief(row) for row in conditional],
        'newPackageCountExcludingConditionalPackages': len(new),
        'downloadBytesFromMetadataExcludingConditionalPackages': sum(int(row['fields']['S'][0]) for row in new),
        'installedBytesFromMetadataExcludingConditionalPackages': sum(int(row['fields']['I'][0]) for row in new),
        'limits': ['Version constraints and conflicts have not been evaluated by apk.', 'Conditional install_if packages are recorded as candidates, not automatically admitted.', 'Metadata license fields are retained verbatim; this is not complete bundled-source license review or legal distribution clearance.', 'APKINDEX C is an original package control checksum, not a whole-archive SHA-256.', 'All package payloads are NOT_DOWNLOADED.']
    })
    print(json.dumps({'destination': str(OUT), 'requested': {name: brief(record) for name, record in sorted(selected.items())}, 'newPackageCountExcludingConditionalPackages': len(new), 'downloadBytesExcludingConditionalPackages': sum(int(row['fields']['S'][0]) for row in new), 'installedBytesExcludingConditionalPackages': sum(int(row['fields']['I'][0]) for row in new), 'potentialConditionalPackages': [brief(row) for row in conditional], 'unresolvedCount': len(unresolved), 'noExecution': True}, sort_keys=True))


if __name__ == '__main__':
    main()
