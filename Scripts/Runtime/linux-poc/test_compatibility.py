"""Focused pure admission controls; no guest, compiler, network or package install."""
import base64
import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
import zipfile

import compatibility_contract as c
import compatibility_driver as driver

ROOT = Path(__file__).resolve().parent
CATALOG = json.loads((ROOT/'compatibility/catalog.json').read_text())
FIXTURES = json.loads((ROOT/'compatibility/fixtures.json').read_text())
FETCH_PROOF = (ROOT/'compatibility/fetch-name-bindings.json').read_bytes()
RUN = 'compatibility-control-only'


def solver_rows(catalog=CATALOG):
    rows = []
    for name,p in catalog['records'].items():
        row = dict(name=name,version=p['version'],arch=p['architecture'],license=p['licenseFromMetadata'],
                   origin=p['originPackage'],commit=p['aportsCommit'])
        if p['archiveBytesFromMetadata']:
            row['file-size'] = p['archiveBytesFromMetadata']
        if p['installedBytesFromMetadata']:
            row['installed-size'] = p['installedBytesFromMetadata']
        if name not in catalog['installed_names']:
            row['download-url'] = 'https://dl-cdn.alpinelinux.org/alpine/v3.25/'+p['repository']+'/aarch64/'+name+'-'+p['version']+'.apk'
        rows.append(row)
    return rows


def initial_status_rows():
    return [dict(name=name,version=CATALOG['records'][name]['version'],status=['installed'])
            for name in sorted(CATALOG['installed_names'])]


def database(catalog=CATALOG, names=None):
    return ('\n\n'.join('\n'.join(k+':'+str(p[v]) for k,v in [('P','name'),('V','version'),('A','architecture'),
        ('C','indexControlChecksum'),('L','licenseFromMetadata'),('S','archiveBytesFromMetadata'),('I','installedBytesFromMetadata')])
        for name,p in catalog['records'].items() if names is None or name in names)+'\n').encode()


def file_row(root,name,data,guest):
    target = root/'raw'/name
    target.parent.mkdir(exist_ok=True)
    target.write_bytes(data)
    return dict(path='raw/'+name,guest_path=guest,bytes=len(data),sha256=c.sha(data))


def command_row(root,item,output=b'',errors=b''):
    cid = item['id']
    row = dict(run_id=RUN,command=item,environment=c.GUEST_ENVIRONMENT,seconds=0.01,timed_out=False,termination='exited(0)',shell_exit=0,
        stdout=file_row(root,cid+'.stdout',output,c.GUEST+'/logs/'+cid+'.stdout'),
        stderr=file_row(root,cid+'.stderr',errors,c.GUEST+'/logs/'+cid+'.stderr'))
    (root/'raw'/(cid+'.command.json')).write_text(json.dumps(row))
    return row


def help_outputs():
    version = b'apk-tools 3.0.11-r0, compiled for aarch64.\n'
    top = version+b'\nUsage: apk [<GLOBAL OPTIONS>...] COMMAND [<OPTIONS>...] [<ARGUMENTS>...]\n'
    top += b'  add        Add or modify constraints\n  update     Update indexes\n  query      Query packages\n'
    top += b'  fetch      Download packages\n  verify     Verify package integrity and signature\nFor more information: man 8 apk\n'
    outputs = {'apk-version':(version,b''),'apk-help':(top,b'')}
    for name in ('add','query','fetch','verify'):
        text = version+('\nUsage: apk '+name+' [<OPTIONS>...] ARGUMENTS...\n\nGlobal options:\n').encode()
        if name == 'add':
            text += b'  --repositories-file FILE\n  --cache-dir DIR\n  --cache-max-age AGE\n  --timeout TIME\n'
            text += b'  --[no-]progress[=AUTO]\n  --interactive[=AUTO]\n  --pretty-print[=AUTO]\n  --network[=BOOL]\n'
            text += b'  --cache-predownload[=BOOL]\n\nCommit options:\n  --simulate[=BOOL], -s\n'
        elif name == 'query': text += b'Query options:\n  --world\n  --format FORMAT\n  --fields FIELDS\n  --installed\n'
        elif name == 'fetch': text += b'Fetch options:\n  --output, -o DIR\n'
        outputs['apk-help-'+name] = (text,b'')
    return outputs


class SolverAdmissionTests(unittest.TestCase):
    def test_metadata_index_can_retain_two_versions_without_choosing_one(self):
        base = database(names={'nodejs'})
        other = base.replace(b'V:26.13.1-r1',b'V:26.13.1-r2')
        records = c.parse_database(base+b'\n'+other,version_keys=True)
        self.assertEqual(set(records),{('nodejs','26.13.1-r1'),('nodejs','26.13.1-r2')})
        with self.assertRaises(RuntimeError): c.parse_database(base+b'\n'+other)

    def test_original_json_array_and_conditional_zero_size_records_are_accepted(self):
        result = c.qualify_solver(json.dumps(solver_rows()).encode(),CATALOG)
        self.assertEqual(len(result['packages']),40)
        self.assertEqual(result['archive_sha256'],'NOT_DOWNLOADED')
        self.assertIn('python3-pyc',{p['name'] for p in result['packages']})

    def test_unknown_duplicate_and_missing_world_packages_are_rejected(self):
        for change in ('unknown','duplicate','missing-installed','missing-required'):
            rows = solver_rows()
            if change == 'unknown': rows[0]['name'] = 'unqualified-tool'
            elif change == 'duplicate': rows.append(copy.deepcopy(rows[0]))
            else: rows = [r for r in rows if r['name'] != ('apk-tools' if change == 'missing-installed' else 'nodejs')]
            with self.subTest(change=change),self.assertRaises(RuntimeError): c.qualify_solver(json.dumps(rows).encode(),CATALOG)

    def test_wrong_node_provider_or_metadata_cannot_be_admitted(self):
        for field,value in [('name','nodejs-current'),('version','26.13.1-r2'),('arch','x86_64'),('license','unknown'),
                            ('commit','0'*40),('file-size',1),('installed-size',True),('download-url','http://example.invalid/node.apk'),('status',['installed'])]:
            rows = solver_rows(); next(r for r in rows if r['name']=='nodejs')[field] = value
            with self.subTest(field=field),self.assertRaises(RuntimeError): c.qualify_solver(json.dumps(rows).encode(),CATALOG)

    def test_archive_and_installed_budget_rejection_occurs_on_original_selection(self):
        for field,key,limit in [('file-size','archiveBytesFromMetadata','maximum_archive_bytes'),('installed-size','installedBytesFromMetadata','maximum_installed_bytes')]:
            catalog = copy.deepcopy(CATALOG);catalog['records']['nodejs'][key] = c.LIMITS[limit]+1
            with self.subTest(limit=limit),self.assertRaisesRegex(RuntimeError,'byte budget'):
                c.qualify_solver(json.dumps(solver_rows(catalog)).encode(),catalog)

    def test_non_array_duplicate_keys_and_nonfinite_json_are_rejected(self):
        for raw in (b'{}',b'[]',b'[{"name":"a","name":"b"}]',b'[NaN]',b'[Infinity]'):
            with self.subTest(raw=raw),self.assertRaises((ValueError,RuntimeError)): c.qualify_solver(raw,CATALOG)

    def test_broken_initial_package_is_rejected(self):
        rows = initial_status_rows();next(r for r in rows if r['name']=='busybox')['status'] = ['installed','broken-script']
        with self.assertRaisesRegex(RuntimeError,'broken'): c.qualify_installed_query(json.dumps(rows).encode(),CATALOG,{'packages':[]})


class EvidenceAdmissionTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        (self.root/'raw').mkdir()
        (self.root/'gates').mkdir()
        (self.root/'receipts').mkdir()
        self.commands = c.fixed_commands(CATALOG)

    def tearDown(self):
        self.temporary.cleanup()

    def test_qualified_help_and_original_version(self):
        c.qualify_help(help_outputs())
        outputs = {cid:(out.replace(b'3.0.11-r0',b'3.0.11'),err) for cid,(out,err) in help_outputs().items()}
        c.qualify_help(outputs)

    def test_exact_known_help_requires_one_and_rejects_other_statuses(self):
        outputs = help_outputs()
        for cid in ('apk-help','apk-help-add','apk-help-query','apk-help-fetch','apk-help-verify'):
            item = self.commands[cid]
            self.assertEqual(c.expected_exit(item),1)
            row = command_row(self.root,item,*outputs[cid])
            row.update(termination='exited(1)',shell_exit=1)
            path = self.root/'raw'/(cid+'.command.json')
            path.write_text(json.dumps(row))
            self.assertEqual(c.command_evidence(self.root,cid,item,RUN),outputs[cid])
            for field,value in [('shell_exit',0),('shell_exit',2),('termination','exited(0)'),('termination','signaled(9)'),('timed_out',True)]:
                changed = copy.deepcopy(row);changed[field] = value;path.write_text(json.dumps(changed))
                with self.subTest(cid=cid,field=field,value=value),self.assertRaises(RuntimeError):
                    c.command_evidence(self.root,cid,item,RUN)

    def test_help_exit_exception_rejects_relabelled_argv_and_unknown_id(self):
        cases = [c.command('apk-help',['/sbin/apk','add','git']),
                 c.command('apk-help-add',['/sbin/apk','--help','add']),
                 c.command('apk-help-extra',['/sbin/apk','--help'])]
        for item in cases:
            with self.subTest(item=item),self.assertRaises(RuntimeError): c.expected_exit(item)
        for cid in ('apk-version','apk-update','apk-installed-before','apk-query','apk-simulate',*['tool-'+n for n in c.TOOLS]):
            item = self.commands[cid];row = command_row(self.root,item)
            row.update(termination='exited(1)',shell_exit=1)
            (self.root/'raw'/(cid+'.command.json')).write_text(json.dumps(row))
            with self.subTest(cid=cid),self.assertRaises(RuntimeError): c.command_evidence(self.root,cid,item,RUN)

    def test_help_groups_diagnostics_and_option_token_boundaries_are_qualified(self):
        outputs = help_outputs()
        self.assertNotIn(b'--cache-dir',outputs['apk-help'][0])
        c.qualify_help(outputs)
        for cid,old,new in [('apk-help-add',b'--cache-dir',b'--cache-directory'),
                            ('apk-help-add',b'Commit options:',b'Other options:'),
                            ('apk-help-query',b'Query options:',b'Other options:'),
                            ('apk-help-fetch',b'Usage: apk fetch',b'Usage: apk add')]:
            changed = copy.deepcopy(outputs);changed[cid] = (changed[cid][0].replace(old,new),b'')
            with self.subTest(cid=cid,old=old),self.assertRaises(RuntimeError): c.qualify_help(changed)
        changed = copy.deepcopy(outputs)
        changed['apk-help-add'] = (changed['apk-help-add'][0].replace(b'  --cache-dir DIR\n',b''),b'')
        changed['apk-help'] = (changed['apk-help'][0]+b'  --cache-dir DIR\n',b'')
        with self.assertRaises(RuntimeError): c.qualify_help(changed)
        for cid in outputs:
            changed = copy.deepcopy(outputs);changed[cid] = (changed[cid][0],b'ERROR: unrelated failure\n')
            with self.subTest(cid=cid),self.assertRaises(RuntimeError): c.qualify_help(changed)

    def test_unsupported_original_cli_fails_before_payload(self):
        for cid,substitute in [('apk-version',b'apk-tools 2.14.0 aarch64'),('apk-help',b'--timeout'),
                               ('apk-help-query',b'--format'),('apk-help-fetch',b'fetch')]:
            outputs = help_outputs();outputs[cid] = (substitute,b'')
            with self.subTest(cid=cid),self.assertRaises(RuntimeError): c.qualify_help(outputs)

    def test_nonzero_timeout_signal_and_nan_duration_cannot_pass(self):
        item = self.commands['apk-simulate']
        for field,value in [('shell_exit',1),('timed_out',True),('termination','signaled(9)'),('seconds',float('nan'))]:
            row = command_row(self.root,item)
            row[field] = value;(self.root/'raw/apk-simulate.command.json').write_text(json.dumps(row))
            with self.subTest(field=field),self.assertRaises((RuntimeError,ValueError)):
                c.command_evidence(self.root,item['id'],item,RUN)

    def test_command_and_run_identity_cannot_be_relabelled(self):
        item = self.commands['apk-query'];row = command_row(self.root,item)
        row['command']['argv'].append('--allow-untrusted')
        (self.root/'raw/apk-query.command.json').write_text(json.dumps(row))
        with self.assertRaises(RuntimeError): c.command_evidence(self.root,'apk-query',c.fixed_commands(CATALOG)['apk-query'],RUN)
        command_row(self.root,c.fixed_commands(CATALOG)['apk-query'])
        with self.assertRaises(RuntimeError): c.command_evidence(self.root,'apk-query',c.fixed_commands(CATALOG)['apk-query'],'another-run')

    def test_missing_mutated_or_escaping_raw_output_cannot_pass(self):
        item = self.commands['apk-query']; row = command_row(self.root,item,b'original')
        (self.root/'raw/apk-query.stdout').write_bytes(b'changed')
        with self.assertRaises(RuntimeError): c.command_evidence(self.root,item['id'],item,RUN)
        row = command_row(self.root,item);row['stdout']['path'] = '../outside'
        (self.root/'raw/apk-query.command.json').write_text(json.dumps(row))
        with self.assertRaises(RuntimeError): c.command_evidence(self.root,item['id'],item,RUN)

    def test_index_drift_and_early_package_cache_are_rejected(self):
        rows = [file_row(self.root,'index-'+n,b'n'+n.encode(),c.GUEST+'/cache/APKINDEX.'+n+'.tar.gz') for n in ('main','community')]
        expected = {n:(r['bytes'],r['sha256']) for n,r in zip(('main','community'),rows)}
        with mock.patch.object(c,'INDEXES',expected):
            c.qualify_indexes(rows,self.root)
            changed = copy.deepcopy(rows);changed[0]['sha256'] = '0'*64
            with self.assertRaises(RuntimeError): c.qualify_indexes(changed,self.root)
            extra = file_row(self.root,'early.apk',b'payload',c.GUEST+'/cache/early.apk')
            with self.assertRaisesRegex(RuntimeError,'before package admission'): c.qualify_indexes(rows+[extra],self.root)

    def test_original_package_cache_requires_exact_verified_payload_bytes(self):
        rows = [file_row(self.root,'index-'+n,b'n'+n.encode(),c.GUEST+'/cache/APKINDEX.'+n+'.tar.gz') for n in ('main','community')]
        expected = {n:(r['bytes'],r['sha256']) for n,r in zip(('main','community'),rows)}
        extra = file_row(self.root,'cache.apk',b'closed-payload',c.GUEST+'/cache/name.version.hash.apk')
        with mock.patch.object(c,'INDEXES',expected):
            c.qualify_indexes(rows+[extra],self.root,[dict(bytes=extra['bytes'],sha256=extra['sha256'])])
            with self.assertRaises(RuntimeError): c.qualify_indexes(rows+[extra],self.root,[dict(bytes=extra['bytes'],sha256='0'*64)])

    def test_partial_extra_or_wrong_size_payload_cannot_install(self):
        selection = {'packages':[dict(name='fixture',version='1-r0',archiveBytesFromMetadata=7,indexControlChecksum='Q1original-control-not-archive-sha')]}
        row = file_row(self.root,'fixture.apk',b'payload',c.GUEST+'/payload/fixture-1-r0.apk')
        self.assertEqual(c.qualify_payloads([row],self.root,selection)[0]['sha256'],c.sha(b'payload'))
        for rows in ([],[row,row]):
            with self.subTest(count=len(rows)),self.assertRaises(RuntimeError): c.qualify_payloads(rows,self.root,selection)
        row['bytes'] = 6
        with self.assertRaises(RuntimeError): c.qualify_payloads([row],self.root,selection)

    def fetch_gate(self,query=None,simulate_exit=0):
        phase = dict(run_id=RUN,commands=list(c.fixed_commands(CATALOG).values()))
        # Small synthetic bytes exercise the real closed-file identity gate.
        # No copy of the full real indexes, provider scan or solver is needed.
        proof = json.loads(FETCH_PROOF)
        metadata = self.root/'metadata';metadata.mkdir()
        for repo,item in proof['indexes'].items():
            for kind,row in item.items():
                if kind == 'record_count': continue
                data = (b'n'+repo.encode()) if kind == 'archive' else (kind+'-'+repo).encode()
                path = metadata/row['path'];path.parent.mkdir(exist_ok=True);path.write_bytes(data)
                row.update(bytes=len(data),sha256=c.sha(data))
        closure = b'{"synthetic_control":true}\n'
        (metadata/'closure-manifest.json').write_bytes(closure)
        proof['input_closure_sha256'] = c.sha(closure)
        proof_data = (json.dumps(proof,sort_keys=True)+'\n').encode()
        for key,value in [('INPUT_ROOT',metadata),('INPUT_CLOSURE_SHA',c.sha(closure)),('FETCH_BINDING_SHA',c.sha(proof_data))]:
            patch = mock.patch.object(c,key,value);patch.start();self.addCleanup(patch.stop)
        admission = driver.Admission(self.root,phase,CATALOG,FIXTURES,'1'*64,lambda:None,proof_data)
        admission.done = ['cli','indexes']
        command_row(self.root,admission.commands['apk-installed-before'],json.dumps(initial_status_rows()).encode())
        command_row(self.root,admission.commands['apk-query'],json.dumps(query or solver_rows()).encode())
        row = command_row(self.root,admission.commands['apk-simulate'])
        row['shell_exit'] = simulate_exit;(self.root/'raw/apk-simulate.command.json').write_text(json.dumps(row))
        indexes = [file_row(self.root,'index-'+n,b'n'+n.encode(),c.GUEST+'/cache/APKINDEX.'+n+'.tar.gz') for n in ('main','community')]
        files = {'simulated-db':file_row(self.root,'simulated-db',(ROOT/'compatibility/installed-rootfs.db').read_bytes(),'/lib/apk/db/installed'),
                 'simulated-world':file_row(self.root,'simulated-world',c.INITIAL_WORLD,'/etc/apk/world'),
                 'fetch-repositories':file_row(self.root,'fetch-repositories',c.REPOSITORIES,c.GUEST+'/repositories'),
                 'fetch-apk-config':file_row(self.root,'fetch-apk-config',b'',c.GUEST+'/apk.conf')}
        driver.save(self.root/'gates/fetch.request.json',dict(schema=1,stage='fetch',run_id=RUN,phase_spec_sha256='1'*64,indexes=indexes,
                                                           files=files,payload_files_before_fetch=[]))
        return admission,{n:(r['bytes'],r['sha256']) for n,r in zip(('main','community'),indexes)}

    def test_failed_original_simulation_prevents_any_fetch_admission(self):
        admission,expected = self.fetch_gate(simulate_exit=1)
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())
        self.assertNotIn('apk-fetch',admission.commands)

    def test_discovery_and_installed_queries_use_separate_original_field_scopes(self):
        discovery = self.commands['apk-query']['argv']
        installed = self.commands['apk-installed-before']['argv']
        self.assertNotIn('status',discovery[discovery.index('--fields')+1].split(','))
        self.assertIn('--world',discovery)
        self.assertNotIn('--no-network',discovery)
        self.assertIn('status',installed[installed.index('--fields')+1].split(','))
        self.assertIn('--installed',installed)
        self.assertIn('--no-network',installed)
        self.assertNotIn('--world',installed)
        self.assertEqual(installed[installed.index('--fields')+2:],sorted(CATALOG['installed_names']))
        for cid in ('apk-query','apk-installed-before'):
            self.assertEqual(c.expected_exit(self.commands[cid]),0)

    def test_initial_installed_status_failure_cannot_admit_fetch(self):
        admission,expected = self.fetch_gate()
        item = admission.commands['apk-installed-before']
        cases = [initial_status_rows()[:-1],initial_status_rows()+[dict(name='extra',version='1',status=['installed'])]]
        broken = initial_status_rows();broken[0]['status'] = ['installed','broken-files'];cases.append(broken)
        for rows in cases:
            command_row(self.root,item,json.dumps(rows).encode())
            with self.subTest(rows=len(rows)),mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
            self.assertFalse((self.root/'gates/fetch.admission.json').exists())
        row = command_row(self.root,item,json.dumps(initial_status_rows()).encode())
        row.update(termination='exited(1)',shell_exit=1)
        (self.root/'raw/apk-installed-before.command.json').write_text(json.dumps(row))
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())
        self.assertNotIn('apk-fetch',admission.commands)

    def test_unqualified_solver_prevents_any_fetch_admission(self):
        query = solver_rows();query[-1]['name'] = 'unknown'
        admission,expected = self.fetch_gate(query=query)
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())

    def test_successful_admission_is_bound_once_to_actual_request(self):
        admission,expected = self.fetch_gate()
        with mock.patch.object(c,'INDEXES',expected): self.assertIsNone(admission())
        result = json.loads((self.root/'gates/fetch.admission.json').read_text())
        self.assertEqual(result['request_sha256'],c.sha((self.root/'gates/fetch.request.json').read_bytes()))
        self.assertEqual(len(result['packages']),40)
        self.assertEqual([x['id'] for x in result['commands']],['apk-fetch','apk-verify','apk-simulate-local'])
        argv = result['commands'][0]['argv'];names = argv[argv.index('--output')+2:]
        self.assertEqual(names,sorted(p['name'] for p in result['packages']))
        self.assertTrue(all(c.SAFE.fullmatch(n) and '=' not in n for n in names))
        self.assertNotIn('--recursive',argv)
        binding = (self.root/'receipts/fetch-name-binding.json').read_bytes()
        self.assertEqual(result['fetch_name_binding_receipt_sha256'],c.sha(binding))
        self.assertEqual(json.loads(binding)['run_id'],RUN)
        self.assertEqual(json.loads(binding)['original_query_stdout_sha256'],c.sha((self.root/'raw/apk-query.stdout').read_bytes()))
        for cid in ('apk-query','apk-simulate'):
            self.assertEqual(admission.commands[cid]['argv'][-len(CATALOG['constraints']):],CATALOG['constraints'])
        self.assertIn('--no-network',result['commands'][1]['argv'])
        self.assertIn('--no-network',result['commands'][2]['argv'])
        with self.assertRaises(FileExistsError): driver.save(self.root/'gates/fetch.admission.json',result)

    def test_fetch_identity_proof_is_required_and_byte_bound(self):
        admission,expected = self.fetch_gate()
        original = admission.fetch_proof
        for value in (None,b'',original+b'\n',original.replace(b'nodejs-current',b'nodejs-changed')):
            admission.fetch_proof = value
            with self.subTest(value_type=type(value).__name__),mock.patch.object(c,'INDEXES',expected),self.assertRaisesRegex(RuntimeError,'proof'):
                admission()
            self.assertFalse((self.root/'gates/fetch.admission.json').exists())
            self.assertNotIn('apk-fetch',admission.commands)

    def test_fetch_identity_rejects_ambiguous_or_incomplete_names(self):
        selection = c.qualify_solver(json.dumps(solver_rows()).encode(),CATALOG)
        for variant in ('two-candidates','no-candidate','missing-binding','duplicate-binding','missing-selection','duplicate-selection'):
            proof = json.loads(FETCH_PROOF);chosen = copy.deepcopy(selection)
            if variant == 'two-candidates': proof['packages'][0]['direct_candidates'] *= 2
            elif variant == 'no-candidate': proof['packages'][0]['direct_candidates'] = []
            elif variant == 'missing-binding': proof['packages'].pop()
            elif variant == 'duplicate-binding': proof['packages'][-1] = copy.deepcopy(proof['packages'][0])
            elif variant == 'missing-selection': chosen['packages'].pop()
            else: chosen['packages'][-1] = copy.deepcopy(chosen['packages'][0])
            data = json.dumps(proof).encode()
            with self.subTest(variant=variant),mock.patch.object(c,'FETCH_BINDING_SHA',c.sha(data)),self.assertRaises(RuntimeError):
                c.qualify_fetch_names(chosen,data)

    def test_fetch_identity_rejects_wrong_candidate_fields(self):
        selection = c.qualify_solver(json.dumps(solver_rows()).encode(),CATALOG)
        for field,value in [('version','changed'),('architecture','x86_64'),('repository','other'),
                            ('indexControlChecksum','Q1unqualified'),('archiveBytesFromMetadata',1),
                            ('installedBytesFromMetadata',1),('downloadURL','https://example.invalid/other.apk'),
                            ('recordTextSHA256','')]:
            proof = json.loads(FETCH_PROOF);proof['packages'][0]['direct_candidates'][0][field] = value
            data = json.dumps(proof).encode()
            with self.subTest(field=field),mock.patch.object(c,'FETCH_BINDING_SHA',c.sha(data)),self.assertRaises(RuntimeError):
                c.qualify_fetch_names(selection,data)
        proof = json.loads(FETCH_PROOF)
        zero = next(p for p in proof['packages'] if p['name'] == 'pyc')['direct_candidates'][0]
        zero['installedBytesFromMetadata'] = False
        data = json.dumps(proof).encode()
        with mock.patch.object(c,'FETCH_BINDING_SHA',c.sha(data)),self.assertRaises(RuntimeError):
            c.qualify_fetch_names(selection,data)

    def test_fetch_identity_rejects_unqualified_alias_or_source(self):
        selection = c.qualify_solver(json.dumps(solver_rows()).encode(),CATALOG)
        for variant in ('recursive','different-apk','missing-disposition','missing-alias','different-alias'):
            proof = json.loads(FETCH_PROOF)
            node = next(p for p in proof['packages'] if p['name'] == 'nodejs')
            if variant == 'recursive': proof['original_selector'] = 'recursive'
            elif variant == 'different-apk': proof['apk_executable_sha256'] = '0'*64
            elif variant == 'missing-disposition': proof['metadata_reviews_sha256'].pop('zero-disposition/disposition.json')
            elif variant == 'missing-alias': node['excluded_aliases'] = []
            else: node['excluded_aliases'][0]['candidate']['name'] = 'nodejs'
            data = json.dumps(proof).encode()
            with self.subTest(variant=variant),mock.patch.object(c,'FETCH_BINDING_SHA',c.sha(data)),self.assertRaises(RuntimeError):
                c.qualify_fetch_names(selection,data)

    def test_fetch_rebinds_complete_index_and_authentication_bytes(self):
        admission,expected = self.fetch_gate()
        for name in ('main/APKINDEX','community/APKINDEX','main/APKINDEX.tar.gz',
                     'community/APKINDEX.tar.gz','main/authentication.json','community/authentication.json',
                     'closure-manifest.json'):
            path = c.INPUT_ROOT/name;data = path.read_bytes();path.write_bytes(data+b'changed')
            with self.subTest(path=name),mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
            self.assertFalse((self.root/'gates/fetch.admission.json').exists())
            self.assertNotIn('apk-fetch',admission.commands)
            path.write_bytes(data)
        path = c.INPUT_ROOT/'community/APKINDEX';path.unlink()
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(FileNotFoundError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())

    def test_fetch_requires_fresh_repository_and_config_captures(self):
        admission,expected = self.fetch_gate()
        path = self.root/'gates/fetch.request.json';original = json.loads(path.read_bytes())
        for label,data in [('fetch-repositories',b'v2 https://example.invalid/other\n'),('fetch-apk-config',b'allow-untrusted\n')]:
            absent = copy.deepcopy(original);absent['files'].pop(label);path.write_text(json.dumps(absent))
            with self.subTest(label=label,case='absent'),mock.patch.object(c,'INDEXES',expected),self.assertRaises(KeyError): admission()
            changed = copy.deepcopy(original)
            changed['files'][label] = file_row(self.root,'changed-'+label,data,original['files'][label]['guest_path'])
            path.write_text(json.dumps(changed))
            with self.subTest(label=label,case='changed'),mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
            self.assertFalse((self.root/'gates/fetch.admission.json').exists())
            self.assertNotIn('apk-fetch',admission.commands)

    def test_fetch_configuration_captures_precede_existing_gate(self):
        swift = (ROOT/'Sources/HanlinLinuxUpstreamPOC/main.swift').read_text()
        body = swift.split('let simulatedDB =',1)[1].split('try addCommands(fetch)',1)[0]
        gate = body.index('let fetch = try await compatibilityGate("fetch"')
        for variable,guest,label in [('fetchRepositories','repositories','fetch-repositories'),('fetchAPKConfig','apk.conf','fetch-apk-config')]:
            line = 'let '+variable+' = try await compatibilityCopy(runtime, guest: "/work/hanlin-compat/'+guest+'", label: "'+label+'", work: work, maximum: 4096)'
            self.assertEqual(body.count(line),1)
            self.assertLess(body.index(line),gate)
            self.assertIn('"'+label+'": '+variable,body[gate:])

    def test_cancellation_never_produces_later_admission(self):
        admission,expected = self.fetch_gate();admission.cancel = lambda:'SIGTERM'
        self.assertEqual(admission(),'SIGTERM')
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())

    def test_stale_phase_or_request_identity_is_rejected(self):
        admission,expected = self.fetch_gate()
        path = self.root/'gates/fetch.request.json';row = json.loads(path.read_text());row['run_id'] = 'another-run';path.write_text(json.dumps(row))
        with self.assertRaises(RuntimeError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())

    def test_simulation_mutation_or_early_payload_prevents_fetch(self):
        admission,expected = self.fetch_gate()
        path = self.root/'gates/fetch.request.json';row = json.loads(path.read_text());row['payload_files_before_fetch']=['unexpected.apk'];path.write_text(json.dumps(row))
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()
        self.assertFalse((self.root/'gates/fetch.admission.json').exists())
        row['payload_files_before_fetch']=[];path.write_text(json.dumps(row));(self.root/'raw/simulated-world').write_bytes(b'changed')
        with mock.patch.object(c,'INDEXES',expected),self.assertRaises(RuntimeError): admission()

    def test_query_and_strict_simulation_use_availability_without_predownload(self):
        for cid in ('apk-query','apk-simulate'):
            argv = self.commands[cid]['argv']
            self.assertNotIn('--no-network',argv)
            self.assertIn('--no-cache-predownload',argv)
            self.assertEqual(argv[argv.index('--cache-max-age')+1],'999999')
        self.assertIn('--simulate',self.commands['apk-simulate']['argv'])


class FinalOutcomeTests(unittest.TestCase):
    def setUp(self):
        self.selection = c.qualify_solver(json.dumps(solver_rows()).encode(),CATALOG)

    def test_exact_installed_identity_is_accepted(self):
        self.assertEqual(len(c.qualify_installed(database(),CATALOG,self.selection)),56)

    def test_changed_removed_and_extra_installed_packages_are_rejected(self):
        changed = copy.deepcopy(CATALOG);changed['records']['nodejs']['version'] = 'changed'
        variants = [database(changed),database(names=set(CATALOG['records'])-{'nodejs'}),database()+b'\nP:extra\nV:1\nA:aarch64\nL:MIT\nC:Q1x\nS:1\nI:1\n']
        for data in variants:
            with self.subTest(size=len(data)),self.assertRaises(RuntimeError): c.qualify_installed(data,CATALOG,self.selection)

    def test_installed_broken_script_or_missing_query_row_is_rejected(self):
        rows = solver_rows()
        for row in rows: row['status'] = ['installed']
        c.qualify_installed_query(json.dumps(rows).encode(),CATALOG,self.selection)
        rows[0]['status'].append('broken-script')
        with self.assertRaises(RuntimeError): c.qualify_installed_query(json.dumps(rows).encode(),CATALOG,self.selection)

    def test_exact_tool_outputs_and_markers_required(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory);(root/'raw').mkdir()
            commands = c.fixed_commands(CATALOG);rows = {}
            for name in c.TOOLS:
                expected = FIXTURES['expected_outputs'][name]
                command_row(root,commands['tool-'+name],('version observed\nHANLIN_RESULT_'+name+'='+expected['sha256']+'\n').encode())
                rows[name] = file_row(root,'output-'+name,bytes.fromhex(expected['hex']),c.GUEST+'/out/'+name+'.txt')
            self.assertEqual(len(c.qualify_tools(root,commands,RUN,FIXTURES,rows)),7)
            (root/'raw/output-node').write_bytes(b'wrong arithmetic or file data')
            with self.assertRaises(RuntimeError): c.qualify_tools(root,commands,RUN,FIXTURES,rows)

    def test_owned_wheel_has_valid_record_and_no_dependency_or_hooks(self):
        wheel = ROOT/'compatibility/fixtures/hanlin_compat_fixture-1.0.0-py3-none-any.whl'
        with zipfile.ZipFile(wheel) as archive:
            self.assertEqual(len(archive.namelist()),4)
            metadata = archive.read('hanlin_compat_fixture-1.0.0.dist-info/METADATA')
            self.assertNotIn(b'Requires-Dist:',metadata)
            for line in archive.read('hanlin_compat_fixture-1.0.0.dist-info/RECORD').decode().splitlines():
                name,digest,size = line.split(',')
                if digest:
                    data = archive.read(name)
                    self.assertEqual(int(size),len(data))
                    self.assertEqual(digest,'sha256='+base64.urlsafe_b64encode(hashlib.sha256(data).digest()).decode().rstrip('='))
        package = json.loads((ROOT/'compatibility/fixtures/npm-package/package.json').read_text())
        self.assertNotIn('dependencies',package)
        self.assertNotIn('scripts',package)

    def test_shared_guard_and_original_canonical_modes_remain_byte_exact(self):
        self.assertEqual(c.sha((ROOT/'vmm_driver.py').read_bytes()),c.GUARD_SHA)
        source = (ROOT/'Sources/HanlinLinuxUpstreamPOC/main.swift').read_text()
        original = source.split('\n// Ordinary package/tool fixture only.')[0]
        original = original.replace('        if args.count > 1 && args[1] == "compatibility" { try await compatibility(args); return }\n','')
        self.assertEqual(c.sha(original.encode()),'4054cb485374c2ba31d71fcb416f61326b894c212953e2baf14acf670f78aaf8')

    def test_generated_phase_matches_swift_fixed_command_shape(self):
        import ast
        import re
        source = (ROOT/'Sources/HanlinLinuxUpstreamPOC/main.swift').read_text()
        generated = list(c.fixed_commands(CATALOG).values())
        driver_tree = ast.parse((ROOT/'compatibility_driver.py').read_text())
        dynamic_calls = sorted((node for node in ast.walk(driver_tree)
            if isinstance(node,ast.Call) and isinstance(node.func,ast.Attribute)
            and isinstance(node.func.value,ast.Name) and node.func.value.id == 'c'
            and node.func.attr == 'command'),key=lambda node:(node.lineno,node.col_offset))
        dynamic_ids = [node.args[0].value for node in dynamic_calls]

        def check(swift,commands):
            body = swift.split('static func compatibility(_ args: [String]) async throws {',1)[1]
            initial = body.split('let fetch = try await compatibilityGate("fetch"',1)[0]
            counts = re.findall(r'plan\.commands\.count == (\d+)',initial)
            self.assertEqual(len(counts),1)
            ids = [command['id'] for command in commands]
            self.assertEqual(int(counts[0]),len(ids))
            self.assertEqual(len(ids),len(set(ids)))
            help_loop = re.search(r'for id in (\[[^\n]+\]) \{ try await runCommand\(id, runtime: runtime\) \}',initial)
            self.assertIsNotNone(help_loop)
            help_ids = json.loads(help_loop.group(1))
            initial_calls = re.findall(r'try await runCommand\("([^"]+)", runtime: runtime\)',initial)
            tool_order = json.loads(re.search(r'plan\.tool_order == (\[[^\n]+\])',initial).group(1))
            self.assertEqual(tool_order,list(c.TOOLS))
            self.assertRegex(body,r'for tool in plan\.tool_order \{\s*try await runCommand\("tool-" \+ tool, runtime: runtime\)')
            self.assertEqual(ids,help_ids+initial_calls+['tool-'+tool for tool in tool_order])
            self.assertRegex(initial,r'for item in plan\.commands \{\s*try require\(commands\[item\.id\] == nil,')
            allowed = re.search(r'try require\((\[[^\n]+\])\.contains\(item\.id\) &&\s*commands\[item\.id\] == nil && item\.argv\.first == "/sbin/apk"',initial)
            self.assertIsNotNone(allowed)
            self.assertEqual(json.loads(allowed.group(1)),dynamic_ids)
            self.assertFalse(set(ids)&set(dynamic_ids))
            later = body.split('let fetch = try await compatibilityGate("fetch"',1)[1]
            self.assertEqual(re.findall(r'try await runCommand\("([^"]+)", runtime: runtime\)',later),dynamic_ids)
            self.assertEqual(re.findall(r'compatibilityGate\("([^"]+)"',body),list(c.STAGES))
            self.assertEqual(int(re.search(r'plan\.fixtures\.count == (\d+)',initial).group(1)),len(FIXTURES['files']))
            for key in ('root_and_boot_seconds','package_seconds','tools_seconds'):
                self.assertEqual(int(re.search(r'plan\.limits\["'+key+r'"\] == (\d+)',initial).group(1)),c.LIMITS[key])

        check(source,generated)
        rejected = [source.replace('plan.commands.count == 17','plan.commands.count == 16'),
                    source.replace('        try await runCommand("apk-installed-before", runtime: runtime)\n','')]
        for changed in rejected:
            with self.subTest(change=c.sha(changed.encode())),self.assertRaises(AssertionError): check(changed,generated)
        with self.assertRaises(AssertionError): check(source,generated[:-1]+[generated[0]])

    def test_explicit_launcher_conflict_is_rejected_before_execution(self):
        result = subprocess.run([sys.executable,str(ROOT/'run_poc.py'),'--workspace','/nonexistent-owned-fixture',
            '--compatibility-spec','/not-read','--pairing-spec','/not-read'],capture_output=True,text=True,timeout=10)
        self.assertEqual(result.returncode,2)
        self.assertIn('cannot be combined',result.stderr)

    def test_fixed_registry_tools_are_offline_and_install_to_owned_targets(self):
        npm = (ROOT/'compatibility/fixtures/npm.sh').read_text()
        pip = (ROOT/'compatibility/fixtures/pip.sh').read_text()
        self.assertIn('--offline --ignore-scripts --no-audit --no-fund',npm)
        self.assertIn('--no-index --no-deps --no-compile',pip)
        self.assertIn('--target /work/hanlin-compat/site-packages',pip)
        self.assertNotIn('--break-system-packages',pip)

    def test_frozen_spec_rejects_wrong_producer_receipt_guard_and_source_bytes(self):
        spec = dict(schema=1,purpose=c.PURPOSE,run_id=RUN,source_revision=c.SOURCE,
                    source_receipt_sha256=c.SOURCE_RECEIPT,watchdog_limits=c.CAPS,limits=c.LIMITS,
                    input_closure_sha256=c.INPUT_CLOSURE_SHA,rootfs_sha256=c.ROOTFS_SHA,
                    source_files_sha256={name:c.sha((ROOT/name).read_bytes()) for name in driver.SOURCE_FILES})
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)/'spec.json'
            path.write_text(json.dumps(spec))
            self.assertEqual(driver.read_spec(path,ROOT)[0]['run_id'],RUN)
            for field in ('source_revision','source_receipt_sha256','input_closure_sha256','rootfs_sha256'):
                changed = copy.deepcopy(spec);changed[field] = '0'*64;path.write_text(json.dumps(changed))
                with self.subTest(field=field),self.assertRaises(RuntimeError): driver.read_spec(path,ROOT)
            changed = copy.deepcopy(spec);changed['source_files_sha256']['compatibility_contract.py'] = '0'*64;path.write_text(json.dumps(changed))
            with self.assertRaises(RuntimeError): driver.read_spec(path,ROOT)


if __name__ == '__main__':
    unittest.main()
