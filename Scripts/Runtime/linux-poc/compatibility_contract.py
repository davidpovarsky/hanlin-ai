"""Pure admission checks for one ordinary original-apk compatibility fixture.

This module never resolves dependencies, downloads a package, or starts a guest.
It validates the original apk solver's retained output against authenticated data.
"""
import hashlib
import json
import math
from pathlib import Path, PurePosixPath
import re
import stat

PURPOSE = 'internal-original0804-ordinary-compatibility'
GUEST = '/work/hanlin-compat'
SOURCE = '3e36254af48c34214e739f5b5a0c09ae220a49ca'
SOURCE_RECEIPT = '630e275875626bf2ed1e96b0e260419ee98acc29e1ed9b232746f3c40fbcdb09'
GUARD_SHA = '69c32d2871d39ba9d1397d8da4ae8bfcf1d9cdde52eb7bb2623556a6059787b4'
INPUT_ROOT = Path('/Users/m1/builds/hanlin-linux-compatibility-inputs-ff770f81-r3')
INPUT_CLOSURE_SHA = '0d36e42fde8f23e89ef7b3693280f6839f81179899cd9c1e95e3662208155c3d'
ROOTFS_SHA = 'd5b86450b26f7c28fd3a9384615e5b7054d1fb16addcabd8444478598dfb7672'
INITIAL_DB_SHA = '3f2dc44df77d221b0c2ddb47fc4df82524d27770aab1ea94074a4697eaed7792'
INITIAL_WORLD = b'alpine-baselayout\nalpine-keys\nalpine-release\napk-tools\nbusybox\nmusl-utils\n'
APK_SHA = '2e91fc38c6409730c340d7979104cde549f6171b09fc0c159487d1ada06d4bca'
INDEXES = {
    'main': (539859, 'e35bba8d209f28d517ca8b4e991c282d2d7d9c05a30a11d9203cdd039bcd6191'),
    'community': (2498430, '2ec0ed465d00bd863eeb4a7174f6e7f285517fad0f7817f8e264bc861c6686a5'),
}
KEYS = {
    'alpine-devel@lists.alpinelinux.org-616ae350.rsa.pub': (800, 'd11f6b21c61b4274e182eb888883a8ba8acdbf820dcc7a6d82a7d9fc2fd2836d'),
    'alpine-devel@lists.alpinelinux.org-58199dcc.rsa.pub': (451, '73867d92083f2f8ab899a26ccda7ef63dfaa0032a938620eda605558958a8041'),
}
CAPS = dict(maximum_owned_allocated_bytes=1024**3, maximum_owned_group_rss_bytes=2*1024**3,
            minimum_host_free_disk_bytes=6*1024**3)
LIMITS = dict(maximum_new_packages=64, maximum_archive_bytes=100*1024**2,
              maximum_installed_bytes=300*1024**2, build_seconds=180,
              root_and_boot_seconds=45, package_seconds=180, tools_seconds=90,
              outer_seconds=540, stream_bytes=4*1024**2)
TOOLS = ('sh', 'git', 'bash', 'python', 'node', 'npm', 'pip')
STAGES = ('cli', 'indexes', 'fetch', 'install', 'tools', 'complete')
DISCOVERY_FIELDS = 'name,version,arch,license,origin,commit,file-size,installed-size,download-url'
FIELDS = DISCOVERY_FIELDS+',status'
SAFE = re.compile(r'[A-Za-z0-9_+.-]+\Z')
REPOSITORIES = b'v2 https://dl-cdn.alpinelinux.org/alpine/v3.25/main\nv2 https://dl-cdn.alpinelinux.org/alpine/v3.25/community\n'
GUEST_ENVIRONMENT = {'PATH':'/usr/sbin:/usr/bin:/sbin:/bin','HOME':GUEST+'/home','LANG':'C.UTF-8','LC_ALL':'C.UTF-8',
                     'APK_CONFIG':GUEST+'/apk.conf','GIT_CONFIG_NOSYSTEM':'1','GIT_CONFIG_GLOBAL':'/dev/null',
                     'GIT_TERMINAL_PROMPT':'0','PYTHONDONTWRITEBYTECODE':'1','PIP_CONFIG_FILE':'/dev/null',
                     'PIP_NO_INDEX':'1','npm_config_offline':'true','npm_config_ignore_scripts':'true'}


def require(ok, message):
    if not ok:
        raise RuntimeError('Compatibility admission: ' + message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def json_bytes(data):
    def bad(value):
        raise ValueError('non-finite JSON number: ' + value)
    def unique(items):
        result = {}
        for key, value in items:
            require(key not in result, 'duplicate JSON key')
            result[key] = value
        return result
    return json.loads(data, parse_constant=bad, object_pairs_hook=unique)


def bounded_file(path, maximum):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and 0 <= info.st_size <= maximum,
            'bounded regular evidence file required: ' + str(path))
    data = path.read_bytes()
    require(len(data) == info.st_size, 'evidence size changed during read')
    return data


def evidence_file(root, row, maximum):
    require(type(row) is dict and set(row) == {'path', 'guest_path', 'bytes', 'sha256'}, 'file record shape')
    relative = PurePosixPath(row['path'])
    require(not relative.is_absolute() and '..' not in relative.parts and relative.parts[0] == 'raw', 'evidence path escapes raw directory')
    path = root.joinpath(*relative.parts)
    require(path.resolve().is_relative_to(root.resolve()), 'evidence symlink escapes owned root')
    data = bounded_file(path, maximum)
    require(type(row['bytes']) is int and len(data) == row['bytes'] and sha(data) == row['sha256'], 'raw file identity differs')
    return data


def parse_database(data, maximum=8*1024**2, *, version_keys=False):
    require(len(data) <= maximum, 'package database exceeds bound')
    result = {}
    for block in data.decode('utf-8').strip().split('\n\n'):
        fields = {}
        for line in block.splitlines():
            if len(line) > 1 and line[1] == ':':
                fields.setdefault(line[0], []).append(line[2:])
        if 'P' not in fields:
            continue
        for key in ('P', 'V', 'A', 'C', 'L', 'S', 'I'):
            require(len(fields.get(key, [])) == 1, 'missing or repeated package metadata ' + key)
        name = fields['P'][0]
        key = (name,fields['V'][0]) if version_keys else name
        require(SAFE.fullmatch(name) and key not in result, 'duplicate or unsafe package identity')
        result[key] = fields
    require(result, 'empty package metadata')
    return result


def qualify_catalog(catalog, raw_by_repo, initial_database):
    require(catalog.get('schema') == 1 and len(catalog['records']) <= 80, 'bounded metadata catalog required')
    installed = parse_database(initial_database)
    require(sha(initial_database) == INITIAL_DB_SHA and set(installed) == set(catalog['installed_names']), 'initial installed metadata identity')
    # The authenticated community plaintext fits the explicit 16MiB bound. Its
    # input closure is hash-bound; the guest installed DB stays capped at 8MiB.
    # Original indexes can contain multiple versions of an unrelated name.
    # Index lookup uses the already-frozen exact version; it chooses no provider.
    sources = {name: parse_database(data,16*1024**2,version_keys=True) for name, data in raw_by_repo.items()}
    sources['installed-rootfs'] = installed
    mapping = {'version':'V', 'architecture':'A', 'licenseFromMetadata':'L', 'indexControlChecksum':'C',
               'aportsCommit':'c', 'originPackage':'o'}
    for name, record in catalog['records'].items():
        require(record['name'] == name and SAFE.fullmatch(name), 'catalog name mismatch')
        key = name if record['repository'] == 'installed-rootfs' else (name,record['version'])
        original = sources[record['repository']].get(key)
        require(original is not None, 'allowlisted package not in authenticated metadata')
        for key, field in mapping.items():
            require(record.get(key, '') == original.get(field, [''])[0], 'catalog differs from authenticated field: ' + name + ':' + field)
        require(record['archiveBytesFromMetadata'] == int(original['S'][0]) and
                record['installedBytesFromMetadata'] == int(original['I'][0]), 'catalog sizes differ')
    return installed


def apk(argv, offline=True, update=False):
    global_args = ['--repositories-file', GUEST+'/repositories', '--cache-dir', GUEST+'/cache',
                   '--cache-max-age', '0' if update else '999999', '--timeout', '20',
                   '--no-progress', '--no-interactive', '--no-pretty-print','--no-cache-predownload']
    if offline:
        global_args.append('--no-network')
    return ['/sbin/apk', *global_args, *argv]


def command(cid, argv, timeout=30):
    return dict(id=cid, argv=argv, timeout_seconds=timeout)


def fixed_commands(catalog):
    result = [command('apk-version', ['/sbin/apk','--version']), command('apk-help', ['/sbin/apk','--help'])]
    result += [command('apk-help-'+name, ['/sbin/apk',name,'--help']) for name in ('add','query','fetch','verify')]
    result += [command('apk-update', apk(['update'], offline=False, update=True), 45),
               command('apk-installed-before', apk(['query','--installed','--format','json','--fields',FIELDS,*sorted(catalog['installed_names'])])),
               command('apk-query', apk(['query','--world','--format','json','--fields',DISCOVERY_FIELDS,*catalog['constraints']],offline=False)),
               command('apk-simulate', apk(['--simulate','add',*catalog['constraints']],offline=False))]
    interpreters = dict(sh='/bin/sh',git='/bin/sh',bash='/bin/bash',python='/usr/bin/python3',node='/usr/bin/node',npm='/bin/sh',pip='/bin/sh')
    suffixes = dict(python='py',node='js')
    result += [command('tool-'+name,[interpreters[name],GUEST+'/fixtures/'+name+'.'+suffixes.get(name,'sh')], 45) for name in TOOLS]
    return {row['id']:row for row in result}


def expected_exit(item):
    # Original apk.c usage() returns1. The exception is bound to both the
    # fixed help ID and exact read-only argv, never to arbitrary exit1 output.
    help_argv = {'apk-help': ['/sbin/apk','--help']}
    help_argv.update({'apk-help-'+name: ['/sbin/apk',name,'--help']
                      for name in ('add','query','fetch','verify')})
    cid = item['id']
    if cid in help_argv:
        require(item['argv'] == help_argv[cid], 'help exception requires exact known argv')
        return 1
    require(not cid.startswith('apk-help'), 'unknown help command is not qualified')
    return 0


def command_evidence(root, cid, expected, run_id):
    row = json_bytes(bounded_file(root/'raw'/(cid+'.command.json'), 65536))
    require(row.get('run_id') == run_id and row.get('command') == expected, 'command/run identity differs: ' + cid)
    require(row.get('environment') == GUEST_ENVIRONMENT,'guest configuration environment differs')
    duration = row.get('seconds')
    require(type(duration) in (int,float) and math.isfinite(duration) and 0 <= duration <= expected['timeout_seconds']+5, 'invalid command duration')
    code = expected_exit(expected)
    require(row.get('timed_out') is False and row.get('termination') == 'exited('+str(code)+')' and row.get('shell_exit') == code,
            'command timeout, signal, or failure: ' + cid)
    for stream in ('stdout','stderr'):
        require(row[stream]['path'] == 'raw/'+cid+'.'+stream and row[stream]['guest_path'] == GUEST+'/logs/'+cid+'.'+stream,
                'command stream path was relabelled')
    output = evidence_file(root,row['stdout'],LIMITS['stream_bytes'])
    errors = evidence_file(root,row['stderr'],LIMITS['stream_bytes'])
    return output, errors


def qualify_help(outputs):
    version = outputs['apk-version'][0].decode('utf-8')
    require(re.search(r'\bapk-tools 3\.0\.11(?:-r0)?(?:,|\s|$)',version) is not None and 'aarch64' in version, 'unexpected original apk version/architecture')
    require(outputs['apk-version'][1] == b'', 'version diagnostic is not qualified')
    help_text = {}
    for cid in ('apk-help','apk-help-add','apk-help-query','apk-help-fetch','apk-help-verify'):
        output, errors = outputs[cid]
        require(errors == b'', 'help diagnostic is not qualified: '+cid)
        text = output.decode('utf-8')
        require(text.startswith(version), 'help version/architecture prefix differs: '+cid)
        help_text[cid] = text
    # applet.c selects only APK for top-level help, independently of verbosity.
    # A named applet selects its own group plus GLOBAL and enabled COMMIT/QUERY.
    top = help_text['apk-help']
    require('Usage: apk [<GLOBAL OPTIONS>...] COMMAND [<OPTIONS>...] [<ARGUMENTS>...]\n' in top and
            'For more information: man 8 apk\n' in top and
            all(re.search(r'^  '+name+r'\s+\S', top, re.MULTILINE) for name in ('add','update','query','fetch','verify')),
            'top-level help does not qualify the command-list scope')
    required = {
        'add': ('--repositories-file','--cache-dir','--cache-max-age','--timeout','--progress','--interactive','--pretty-print','--network','--cache-predownload','--simulate'),
        'query': ('--world','--format','--fields','--installed'),
        'fetch': ('--output',),
        'verify': (),
    }
    for applet, flags in required.items():
        cid = 'apk-help-'+applet
        text = help_text[cid]
        require(re.search(r'^Usage: apk '+applet+r'\s',text,re.MULTILINE) is not None and
                'Global options:\n' in text, 'applet/global help scope differs: '+cid)
        if applet in ('add','query'):
            require(('Commit' if applet == 'add' else 'Query')+' options:\n' in text, 'missing original option group: '+cid)
        # The original bool help may display the documented --[no-]option form.
        normalized = text.replace('--[no-]','--').replace('--no-','--')
        require(all(re.search(r'^  '+re.escape(flag)+r'(?:[\s,=\[]|$)',normalized,re.MULTILINE) for flag in flags),
                'original CLI does not qualify required syntax: ' + cid)


def qualify_indexes(rows, root, payloads=None):
    require(type(rows) is list and 2 <= len(rows) <= 66, 'bounded original cache inventory required')
    actual = []
    seen = set()
    allowed_payloads = {(p['bytes'],p['sha256']) for p in (payloads or [])}
    for row in rows:
        guest = row['guest_path']
        require(guest.startswith(GUEST+'/cache/') and guest not in seen, 'unexpected or repeated cache path')
        seen.add(guest)
        name = PurePosixPath(guest).name
        if name.startswith('APKINDEX.') and name.endswith('.tar.gz'):
            data = evidence_file(root,row,8*1024**2)
            actual.append((len(data),sha(data)))
        else:
            # Original apk enables its package cache for an explicit cache-dir.
            # Admit only exact already-verified payload copies, never new bytes.
            require(name.endswith('.apk') and allowed_payloads, 'non-index cache file appeared before package admission')
            data = evidence_file(root,row,LIMITS['maximum_archive_bytes'])
            require((len(data),sha(data)) in allowed_payloads,'original cache contains an unqualified package')
    require(sorted(actual) == sorted(INDEXES.values()), 'repository index drift; no payload admission')
    return sorted(actual)


def qualify_solver(data, catalog):
    rows = json_bytes(data)
    require(type(rows) is list and 0 < len(rows) <= 80, 'original solver JSON must be a bounded array')
    seen = set()
    new = []
    for row in rows:
        require(type(row) is dict, 'solver record must be an object')
        name = row.get('name')
        require(type(name) is str and name not in seen and name in catalog['records'], 'unqualified or duplicate solver package')
        seen.add(name)
        expected = catalog['records'][name]
        for field,key in [('version','version'),('arch','architecture'),('license','licenseFromMetadata'),('origin','originPackage'),('commit','aportsCommit')]:
            require(row.get(field,'') == expected.get(key,''), 'solver metadata differs: '+name+':'+field)
        for field,key in [('file-size','archiveBytesFromMetadata'),('installed-size','installedBytesFromMetadata')]:
            value = row.get(field,0)  # Original serializer omits numeric zero.
            require(type(value) is int and value >= 0 and value == expected[key], 'solver size differs: '+name)
        # Original apk treats status as installed-only and returns1 when it is
        # requested for a new package. The separate original --installed query
        # must verify all initial statuses before this solution can admit fetch.
        require('status' not in row, 'discovery contains an unrequested installed-only status field')
        if name in catalog['installed_names']:
            continue
        url = 'https://dl-cdn.alpinelinux.org/alpine/v3.25/'+expected['repository']+'/aarch64/'+name+'-'+expected['version']+'.apk'
        require(row.get('download-url') == url, 'unqualified package download location')
        new.append(expected)
    require(set(catalog['installed_names']).issubset(seen), 'original solver omitted initial installed world closure')
    for item in catalog['constraints']:
        name,version = item.split('=',1)
        require(name in seen and catalog['records'][name]['version'] == version, 'explicit package pin absent')
    require(0 < len(new) <= LIMITS['maximum_new_packages'], 'new package count exceeds admission')
    archive_bytes = sum(r['archiveBytesFromMetadata'] for r in new)
    installed_bytes = sum(r['installedBytesFromMetadata'] for r in new)
    require(archive_bytes <= LIMITS['maximum_archive_bytes'] and installed_bytes <= LIMITS['maximum_installed_bytes'], 'original solver set exceeds byte budget')
    return dict(packages=sorted(new,key=lambda r:r['name']), initial_packages=sorted(catalog['installed_names']),
                archive_bytes_from_metadata=archive_bytes, installed_bytes_from_metadata=installed_bytes,
                original_solver=True, archive_sha256='NOT_DOWNLOADED')


def qualify_payloads(rows, root, selection):
    require(type(rows) is list and len(rows) == len(selection['packages']), 'partial or extra package payload set')
    expected = {r['name']+'-'+r['version']+'.apk':r for r in selection['packages']}
    result = []
    seen = set()
    for row in rows:
        name = PurePosixPath(row['guest_path']).name
        require(row['guest_path'] == GUEST+'/payload/'+name and name in expected and name not in seen, 'payload name/path does not match admitted solver result')
        seen.add(name)
        data = evidence_file(root,row,LIMITS['maximum_archive_bytes'])
        require(len(data) == expected[name]['archiveBytesFromMetadata'], 'payload size differs from authenticated index')
        result.append(dict(filename=name,sha256=sha(data),bytes=len(data),index_control_checksum=expected[name]['indexControlChecksum']))
    require(seen == set(expected) and sum(r['bytes'] for r in result) <= LIMITS['maximum_archive_bytes'], 'payload closure incomplete or overbudget')
    return sorted(result,key=lambda r:r['filename'])


def qualify_installed(data, catalog, selection):
    records = parse_database(data)
    expected_names = set(catalog['installed_names']) | {r['name'] for r in selection['packages']}
    require(set(records) == expected_names, 'installed set differs from qualified original solver solution')
    for name,fields in records.items():
        expected = catalog['records'][name]
        for field,key in [('V','version'),('A','architecture'),('L','licenseFromMetadata'),('C','indexControlChecksum')]:
            require(fields[field][0] == expected[key], 'installed metadata identity changed: '+name+':'+field)
    return records


def qualify_installed_query(data, catalog, selection):
    rows = json_bytes(data)
    names = set(catalog['installed_names']) | {p['name'] for p in selection['packages']}
    require(type(rows) is list and len(rows) == len(names), 'installed query must cover the exact final set')
    seen = set()
    for row in rows:
        name = row.get('name')
        require(name in names and name not in seen and row.get('status') == ['installed'], 'missing, duplicate or broken installed package')
        seen.add(name)
        require(row.get('version') == catalog['records'][name]['version'], 'installed query version differs')
    require(seen == names, 'installed query incomplete')


def qualify_tools(root, commands, run_id, fixture_manifest, output_rows):
    require(set(output_rows) == set(TOOLS), 'seven tool outputs required')
    results = []
    for name in TOOLS:
        stdout,stderr = command_evidence(root,'tool-'+name,commands['tool-'+name],run_id)
        expected = fixture_manifest['expected_outputs'][name]
        output = evidence_file(root,output_rows[name],65536)
        require(output == bytes.fromhex(expected['hex']), 'ordinary tool output differs: '+name)
        marker = ('HANLIN_RESULT_'+name+'='+expected['sha256']).encode()
        lines = stdout.splitlines()
        require(lines and lines[-1] == marker and lines.count(marker) == 1 and
                sum(line.startswith(('HANLIN_RESULT_'+name+'=').encode()) for line in lines) == 1,
                'ordinary tool success identity missing or ambiguous: '+name)
        results.append(dict(tool=name,output_sha256=sha(output),stdout_sha256=sha(stdout),stderr_sha256=sha(stderr),exit=0))
    return results
