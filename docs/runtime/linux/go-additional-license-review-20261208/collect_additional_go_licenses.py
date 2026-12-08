"""Authenticate four prospective source inputs with the retained h1 helper.

This does not install Go, compile modules, run bootstrap tools, or claim CI use.
"""
from pathlib import Path
import base64
import hashlib
import importlib.util
import json
import re
import sys
import zipfile

ROOT = Path(__file__).resolve().parent
sys.dont_write_bytecode = True


def digest(data):
    return hashlib.sha256(data).hexdigest()


def mod_h1(data):
    content = hashlib.sha256((digest(data) + '  go.mod\n').encode()).digest()
    return 'h1:' + base64.b64encode(content).decode()


def main():
    helper = ROOT/'tools/collect_go_licenses.py'
    if digest(helper.read_bytes()) != '4bc9629e3be539a6128b785b07ebcc734bbcb246b28b3ac664849f7cee77bfa7':
        raise ValueError('previously verified helper identity mismatch')
    spec = importlib.util.spec_from_file_location('retained_go_license_helper', helper)
    helper_module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(helper_module)
    # Tighten per-task resource bounds without changing the verified h1 helper.
    helper_module.MAX_ARCHIVE_BYTES = 8 * 1024 * 1024
    helper_module.MAX_MODULE_BYTES = 64 * 1024 * 1024
    helper_module.MAX_FILE_BYTES = 8 * 1024 * 1024
    modules = json.loads((ROOT/'requested-modules.json').read_text())
    if len(modules) != 4:
        raise ValueError('this audit is scoped to exactly four additional module versions')
    results = []
    for row in modules:
        anchor = 'refresh' if row['index'] == 0 else 'gomobile-v0.1.13'
        declaration = (ROOT/'inputs'/(anchor+'-go.mod')).read_text()
        if not re.search(r'(?m)^\s*'+re.escape(row['module'])+r'\s+'+re.escape(row['version'])+r'(?:\s|$)', declaration):
            raise ValueError('requested source is not declared by selected anchor')
        sums = {}
        for line in (ROOT/'inputs'/(anchor+'-go.sum')).read_text().splitlines():
            module, version, value = line.split()
            if (module, version) in sums:
                raise ValueError('duplicate anchor sum')
            sums[(module, version)] = value
        if row['go_sum_h1'] != sums[(row['module'], row['version'])] or row['go_mod_sum_h1'] != sums[(row['module'], row['version']+'/go.mod')]:
            raise ValueError('anchor sum changed')
        for ext in ['zip', 'mod', 'info']:
            receipt = json.loads((ROOT/'http'/(str(row['index'])+'-'+ext+'.receipt.json')).read_text())
            path = ROOT/'downloads'/(str(row['index'])+'.'+ext)
            if receipt['status'] != 'FETCHED' or receipt['http_status'] != 200 or path.stat().st_size != receipt['body_bytes']:
                raise ValueError('source fetch incomplete')
            if digest(path.read_bytes()) != receipt['body_sha256']:
                raise ValueError('retained HTTP bytes changed')
        archive = ROOT/'downloads'/(str(row['index'])+'.zip')
        audit = helper_module.safe_archive(archive, row['module'], row['version'], ROOT)
        mod = (ROOT/'downloads'/(str(row['index'])+'.mod')).read_bytes()
        info = json.loads((ROOT/'downloads'/(str(row['index'])+'.info')).read_text())
        with zipfile.ZipFile(archive) as z:
            original_mod = z.read(row['module']+'@'+row['version']+'/go.mod')
        verified = {
            'zip_content_h1_matches_anchor': audit['recomputed_go_h1'] == row['go_sum_h1'],
            'zip_go_mod_h1_matches_anchor': audit['archive_go_mod_h1'] == row['go_mod_sum_h1'],
            'proxy_go_mod_h1_matches_anchor': mod_h1(mod) == row['go_mod_sum_h1'],
            'proxy_go_mod_equals_archive_go_mod': mod == original_mod,
            'proxy_info_version_matches': info.get('Version') == row['version'],
        }
        if not all(verified.values()):
            raise ValueError('source authentication failed: '+row['module'])
        results.append({**row, **audit, 'verified': verified, 'proxy_mod_h1': mod_h1(mod), 'proxy_info': info,
                        'status':'PROSPECTIVE_SOURCE_AUTHENTICATED_AWAITING_LICENSE_REVIEW',
                        'ci3_installed_or_executed_claim':False, 'normalized_module_spdx_expression':None})
    result = {'scope':'Only candidate0802 changed sing-tun plus three original bootstrap module versions; not a repeat of the root24 audit',
              'helper_sha256':digest(helper.read_bytes()), 'modules':results, 'security_accepted':False,
              'distribution_accepted':False, 'ci3_usage_proven':False, 'legal_clearance':'NOT_ESTABLISHED'}
    (ROOT/'archive-review.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print(json.dumps([{'module':r['module'],'version':r['version'],'bytes':r['zip_bytes'],'sha256':r['zip_sha256'],
                      'h1':r['recomputed_go_h1'],'go_mod_h1':r['archive_go_mod_h1'],'files':r['archive_files'],
                      'candidate_legal_files':len(r['license_files']),'explicit_spdx_headers':len(r['source_spdx_headers'])} for r in results],indent=2))


if __name__ == '__main__':
    main()
