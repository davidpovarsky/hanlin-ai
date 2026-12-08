"""Read-only exact original0804 published versus locally rebuilt artifact comparison.
Reuses frozen existing ar/Mach-O parsers and member comparison; no runtime execution.
"""
import ast
from datetime import datetime, timezone
import collections
import hashlib
import json
from pathlib import Path
import struct
import zipfile
ROOT = Path('/Users/m1/builds/hanlin-linux-native-0804-ff770f81')
HELPER = ROOT / 'inspection/compare-framework-macho-sections.py'
EXPECTED_HELPER = '658e4d43fc5a61caef9fa9f627bf96f647f458fd30e3f06ff3aa1ef2295fb79f'
LOCAL = ROOT / 'evidence/native-r2'
PUBLISHED = Path('/Users/m1/builds/hanlin-linux-upstream-0804-assets-ff770f81/archives')
PUBLISHED_PINS = {
    'LibSwipterm': {'sizeBytes':24422555,'sha256':'696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8'},
    'LibSwiptermKernel': {'sizeBytes':30842714,'sha256':'b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b'},
}
OUT = ROOT / 'comparison'
OUT.mkdir(exist_ok=False)

def fingerprint(path):
    size = path.stat().st_size
    if not 0 < size <= 512 * 1024**2:
        raise ValueError('Input exceeds explicit bound')
    h = hashlib.sha256()
    with path.open('rb') as stream:
        while chunk := stream.read(1024 * 1024):
            h.update(chunk)
    return {'sizeBytes': size, 'sha256': h.hexdigest()}
def compare_ar(label, library, platform, left, right):
    result = {'baseline': label, 'library': library, 'platform': platform,
              'baselineARSHA256': hashlib.sha256(left).hexdigest(), 'localARSHA256': hashlib.sha256(right).hexdigest(),
              'wholeARIdentical': left == right, 'status': 'COMPARED', 'members': []}
    try:
        a, b = ar(left), ar(right)
        if [name for name, value in a] != [name for name, value in b]:
            raise ValueError('Archive member count/name/order differs; no positional equivalence inferred')
        for index, ((name, x), (name2, y)) in enumerate(zip(a, b)):
            sx, sy = sections(x), sections(y)
            row = {'index': index, 'name': name, 'payloadIdentical': x == y,
                   'baselinePayloadSHA256': hashlib.sha256(x).hexdigest(), 'localPayloadSHA256': hashlib.sha256(y).hexdigest()}
            if sx is None or sy is None:
                row['kind'] = 'NON_MACHO'
            else:
                if [(s['segment'], s['section']) for s in sx] != [(s['segment'], s['section']) for s in sy]:
                    raise ValueError('Mach-O section count/name/order differs at member ' + name)
                row.update(kind='MACHO64', sectionsIdentical=sx == sy,
                           differentSections=[{'baseline': xx, 'local': yy} for xx, yy in zip(sx, sy) if xx != yy])
            result['members'].append(row)
    except (AssertionError, ValueError, struct.error, UnicodeError) as error:
        result.update(status='PARSER_OR_LAYOUT_LIMITATION', error=type(error).__name__ + ': ' + str(error))
    return result


assert fingerprint(HELPER)['sha256'] == EXPECTED_HELPER
# Only the original pure parser functions execute; its historical path writes do not.
tree = ast.parse(HELPER.read_text())
functions = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in ('ar', 'sections')]
assert len(functions) == 2
scope = dict(struct=struct, hashlib=hashlib)
exec(compile(ast.Module(body=functions, type_ignores=[]), str(HELPER), 'exec'), scope)
ar, sections = scope['ar'], scope['sections']
(OUT / 'retained-original-comparison-helper.py').write_bytes(HELPER.read_bytes())
source_receipt = json.loads((LOCAL / 'receipt.json').read_bytes())
spec = json.loads((ROOT / 'local-spec-r2.json').read_bytes())
assert source_receipt['status'] == 'BUILT'
assert source_receipt['sourceRevision'] == '3e36254af48c34214e739f5b5a0c09ae220a49ca'
assert source_receipt['sourceProfile'] == spec['sourceProfile']
assert source_receipt['execution']['localRunID'] == 'hanlin-local-0804-ff770f81-20261208-02'
assert source_receipt['execution']['controllerRevision'] == '1b12fd54fcf7ad8377b84b0b4ffd2998b5c9cf96'
assert source_receipt['originExecution'] == {'GITHUB_REPOSITORY':'davidpovarsky/hanlin-ai','GITHUB_SHA':'08eb5e7c245fa31dfc2050c16def565f97a31599','GITHUB_RUN_ID':'48077466209','GITHUB_RUN_ATTEMPT':'1'}
assert source_receipt['originAuthentication'] == fingerprint(LOCAL / 'local-origin/authentication.json')
inputs = {'helper':fingerprint(HELPER),'sourceReceipt':fingerprint(LOCAL / 'receipt.json'),
          'specification':fingerprint(ROOT / 'local-spec-r2.json'),'archives':[]}


def zip_inventory(bundle):
    entries = bundle.infolist()
    if len(entries) > 512 or sum(i.file_size for i in entries) > 512 * 1024**2:
        raise ValueError('ZIP member or expanded size bound exceeded')
    inventory = {}
    for info in entries:
        if info.is_dir():
            continue
        if info.filename in inventory or not 0 <= info.file_size <= 128 * 1024**2 or info.flag_bits & 1:
            raise ValueError('Duplicate, encrypted or oversized ZIP member')
        h = hashlib.sha256(); count = 0
        with bundle.open(info) as stream:
            while chunk := stream.read(1024 * 1024):
                count += len(chunk)
                if count > info.file_size:
                    raise ValueError('ZIP expanded member exceeds declared size')
                h.update(chunk)
        if count != info.file_size:
            raise ValueError('ZIP expanded member size differs')
        inventory[info.filename] = {'sizeBytes':count,'sha256':h.hexdigest(),'crc32':info.CRC,
                                    'timestamp':list(info.date_time),'externalAttributes':info.external_attr,
                                    'compressionMethod':info.compress_type}
    return inventory


rows, zip_rows = [], []
for library in ('LibSwipterm', 'LibSwiptermKernel'):
    local_zip = LOCAL / 'payload/build' / (library + '.xcframework.zip')
    published_zip = PUBLISHED / (library + '.xcframework.zip')
    local_digest, published_digest = fingerprint(local_zip), fingerprint(published_zip)
    assert local_digest == source_receipt['outputs']['build/' + library + '.xcframework.zip']
    assert published_digest == PUBLISHED_PINS[library]
    inputs['archives'].extend([{'kind':'local','library':library,'path':str(local_zip),**local_digest},
                               {'kind':'published0804','library':library,'path':str(published_zip),**published_digest}])
    with zipfile.ZipFile(local_zip) as local_bundle, zipfile.ZipFile(published_zip) as published_bundle:
        li, pi = zip_inventory(local_bundle), zip_inventory(published_bundle)
        (OUT / (library + '-local-zip-members.json')).write_text(json.dumps(li,indent=2)+'\n')
        (OUT / (library + '-published-zip-members.json')).write_text(json.dumps(pi,indent=2)+'\n')
        common = sorted(set(li) & set(pi))
        payload_differences = [n for n in common if (li[n]['sha256'],li[n]['sizeBytes']) != (pi[n]['sha256'],pi[n]['sizeBytes'])]
        metadata_differences = [n for n in common if any(li[n][k] != pi[n][k] for k in ('timestamp','externalAttributes','compressionMethod'))]
        zip_rows.append({'library':library,'wholeZIPIdentical':local_digest==published_digest,
                         'localMemberCount':len(li),'publishedMemberCount':len(pi),'commonMemberCount':len(common),
                         'onlyLocal':sorted(set(li)-set(pi)),'onlyPublished':sorted(set(pi)-set(li)),
                         'identicalPayloadMembers':len(common)-len(payload_differences),
                         'differentPayloadMembers':payload_differences,'differentMetadataMembers':metadata_differences,
                         'crcVerifiedToEOF':True})
        for platform in ('macos-arm64','ios-arm64','ios-arm64-simulator'):
            member = library+'.xcframework/'+platform+'/'+library+'.framework/'+('Versions/A/' if platform=='macos-arm64' else '')+library
            left,right = published_bundle.read(member),local_bundle.read(member)
            rows.append(compare_ar('published0804',library,platform,left,right))
summary_rows = []
for row in rows:
    members = row['members']
    deltas = [(m['name'], d) for m in members for d in m.get('differentSections', [])]
    summary_rows.append({key: row.get(key) for key in ('baseline', 'library', 'platform', 'status', 'error')} | {
        'membersCompared': len(members), 'wholeARIdentical': row['wholeARIdentical'],
        'payloadIdenticalMembers': sum(m['payloadIdentical'] for m in members),
        'nonMachOPayloadDifferences': [m['name'] for m in members if m['kind'] == 'NON_MACHO' and not m['payloadIdentical']],
        'nonDWARFSectionDifferences': [{'member': name, 'segment': d['baseline']['segment'], 'section': d['baseline']['section'],
                                      'payloadChanged': d['baseline']['sha256'] != d['local']['sha256'],
                                      'sizeChanged': d['baseline']['size'] != d['local']['size'],
                                      'relocationsChanged': d['baseline']['relocationsSHA256'] != d['local']['relocationsSHA256'] or
                                          d['baseline']['relocationCount'] != d['local']['relocationCount']}
                                     for name, d in deltas if d['baseline']['segment'] != '__DWARF'],
        'relocationDifferences': [{'member': name, 'segment': d['baseline']['segment'], 'section': d['baseline']['section']}
                                  for name, d in deltas if d['baseline']['relocationsSHA256'] != d['local']['relocationsSHA256'] or
                                      d['baseline']['relocationCount'] != d['local']['relocationCount']],
        'differentSectionCounts': [{'segment': key[0], 'section': key[1], 'count': count}
                                  for key, count in collections.Counter((d['baseline']['segment'], d['baseline']['section']) for name, d in deltas).items()],
    })

receipt = {'completedAt':datetime.now(timezone.utc).isoformat(),
           'status':'COMPARED' if all(row['status']=='COMPARED' for row in rows) else 'LIMITED',
           'scope':'Exact original0804 published ZIPs versus this local continuation only. Frozen original ar/Mach-O section and relocation parser reused; NON_MACHO members compared only as payload bytes. No whole-binary equivalence, causal attribution, runtime rerun, security or distribution acceptance.',
           'sourceRevision':'3e36254af48c34214e739f5b5a0c09ae220a49ca',
           'localRunID':'hanlin-local-0804-ff770f81-20261208-02','originRunID':48077466209,'originAttempt':1,
           'inputs':inputs,'zipComparisons':zip_rows,'summary':summary_rows,'details':rows}
(OUT/'local-native-artifact-comparison.json').write_text(json.dumps(receipt,indent=2)+'\n')
print(json.dumps({'status':receipt['status'],'zip':[{k:r[k] for k in ('library','wholeZIPIdentical','localMemberCount','publishedMemberCount','identicalPayloadMembers','differentPayloadMembers')} for r in zip_rows],
                  'slices':[{k:r.get(k) for k in ('library','platform','status','error','membersCompared','wholeARIdentical','payloadIdenticalMembers','nonMachOPayloadDifferences')} | {'nonDWARFSectionDifferences':len(r['nonDWARFSectionDifferences']),'relocationDifferences':len(r['relocationDifferences'])} for r in summary_rows]}))
