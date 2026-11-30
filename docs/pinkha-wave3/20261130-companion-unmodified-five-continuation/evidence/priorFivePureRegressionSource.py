"""Five new pure admission boundaries; never invoke Swift, Xcode, tests or downloads.

Set COMPANION_SOURCE_DIRECTORY to the frozen after/ directory and
UNMODIFIED_ORIGINAL_DIRECTORY to Root's already-preserved 57 original members.
This does not claim a current Darwin/runtime/source installation.
"""
import ast
import copy
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import unittest


class UnmodifiedFiveReuseBoundaries(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = Path(os.environ['COMPANION_SOURCE_DIRECTORY'])
        cls.originals = Path(os.environ['UNMODIFIED_ORIGINAL_DIRECTORY'])
        cls.value = json.loads((cls.source/'spec.json').read_text())
        loader = importlib.util.spec_from_file_location('unmodified_reuse_under_test', cls.source/'lifetime_reuse.py')
        cls.module = importlib.util.module_from_spec(loader)
        loader.loader.exec_module(cls.module)
        cls.cfg = cls.module.configuration(cls.value)
        cls.raw = {}
        for pin in cls.cfg['members']:
            body = (cls.originals/pin['path']).read_bytes()
            if len(body) != pin['bytes'] or hashlib.sha256(body).hexdigest() != pin['sha256']:
                raise ValueError('Exact already-preserved original differs: '+pin['path'])
            cls.raw[pin['path']] = body
        tree = ast.parse((cls.source/'controller.py').read_bytes())
        scope = {'re':re}
        nodes = [n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('require','lifetime_results')]
        if len(nodes) != 2:
            raise ValueError('Exact original result parser unavailable')
        exec(compile(ast.Module(body=nodes,type_ignores=[]),'original_result_parser','exec'),scope)
        cls.parser = staticmethod(scope['lifetime_results'])
        cls.receipt, cls.snapshot, cls.results = cls.module.verify_originals(
            cls.value,cls.cfg,cls.raw.__getitem__,cls.parser)
        tree = ast.parse((cls.source/'helper.py').read_bytes())
        names = {'require','join_prepared_source','join_current_preparation_source',
                 'fixture_source_selection','join_fixture_preparation_source',
                 'join_family_preparation_source','join_companion_preparation_source'}
        nodes = [n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in names]
        if len(nodes) != len(names):
            raise ValueError('Exact full lineage predicate closure unavailable')
        cls.lineage = {'re':re,'json':json,'hashlib':hashlib}
        exec(compile(ast.Module(body=nodes,type_ignores=[]),'actual_lineage_predicates','exec'),cls.lineage)

    def test_all_exercised_sources_reject_body_and_membership_drift(self):
        current = {'head':'a'*40,'rows':{r['path']:{k:r[k] for k in self.module.KEYS}
                                        for r in self.snapshot['rows']}}
        self.assertEqual(self.module.join_source(self.value,self.snapshot,current)['files'],384)
        path = self.value['lifetimePackage']['testSource']['path']
        for kind in ('fixture','lock','missing','addition'):
            changed = copy.deepcopy(current)
            if kind == 'fixture': changed['rows'][path]['sha256'] = '0'*64
            elif kind == 'lock': changed['rows']['Packages/HanlinPlatform/Package.resolved']['gitBlob'] = '0'*40
            elif kind == 'missing': changed['rows'].pop(path)
            else: changed['rows']['Packages/HanlinPlatform/Sources/Unexpected.swift'] = changed['rows'][path]
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                self.module.join_source(self.value,self.snapshot,changed)

    def test_original_result_overlay_and_ownership_cannot_be_promoted(self):
        for kind in ('aggregate','overlay','test-count','group','command'):
            raw = dict(self.raw)
            receipt = copy.deepcopy(self.receipt)
            if kind == 'aggregate': receipt['status'] = 'FAIL'
            elif kind == 'overlay': receipt['instrumentedSourceOverlayFiles'] = 1
            elif kind == 'test-count': receipt['unmodifiedTestInvocations'] = 0
            else:
                name = 'diagnostic-original-current-lifetime-five.command.json'
                command = json.loads(raw[name])
                old = copy.deepcopy(command)
                if kind == 'group': command['descendantClosure']['observedGroups'][0]['positiveAbsence'] = False
                else: command['exitCode'] = 1
                receipt['commands'][receipt['commands'].index(old)] = command
                raw[name] = json.dumps(command).encode()
            raw['receipt.original.json'] = json.dumps(receipt).encode()
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                self.module.verify_originals(self.value,self.cfg,raw.__getitem__,self.parser)

    def test_runtime_join_requires_whole_original_outputs_and_stable_tool(self):
        compiler = self.receipt['systemCompilerBefore']
        # Deliberate test data from the original record; no libproc/stat/compiler call.
        metadata = {'testOnlyOriginalMetadata':compiler['metadata']}
        current = {'status':'VERIFIED_FIXED_SYSTEM_COMPILER','path':'/usr/bin/swiftc',
            'resolvedPath':'/usr/bin/swiftc','platform':'darwin','architecture':'arm64',
            'developerDirectory':'/Applications/Xcode_27.2.app/Contents/Developer',
            'identity':{k:compiler[k] for k in ('bytes','sha256')},'metadata':metadata,
            'openedBefore':metadata,'openedAfter':metadata,'pathAfter':metadata}
        args = [self.receipt,self.raw.__getitem__,self.raw['diagnostic-swift-version.log'],
                self.raw['diagnostic-macos-version.log'],self.raw['diagnostic-xcode-version.log'],current]
        self.assertEqual(self.module.join_runtime(*args)['status'],'EXACT_CURRENT_TOOLCHAIN_JOIN')
        for kind in ('swift','macos','xcode','compiler','metadata'):
            changed=list(args);changed[-1]=copy.deepcopy(current)
            if kind in ('swift','macos','xcode'): changed[{'swift':2,'macos':3,'xcode':4}[kind]] += b'changed'
            elif kind == 'compiler': changed[-1]['identity']['sha256']='0'*64
            else: changed[-1]['pathAfter']={'changed':True}
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                self.module.join_runtime(*changed)

    def test_full_graph_keeps_exact_revisions_and_only_literal_url_pair(self):
        good={'pins':copy.deepcopy(self.value['expectedResolvedPins'])}
        self.assertEqual(len(self.module.join_full_dependency_graph(self.value,json.dumps(good).encode())['rows']),6)
        for kind in ('revision','url','duplicate'):
            bad=copy.deepcopy(good)
            row=next(x for x in bad['pins'] if x['identity']=='zipfoundation')
            if kind=='revision':row['state']['revision']='0'*40
            elif kind=='url':row['location']+='/'
            else:bad['pins'].append(copy.deepcopy(row))
            with self.subTest(kind=kind),self.assertRaises(ValueError):
                self.module.join_full_dependency_graph(self.value,json.dumps(bad).encode())

    def test_exact_direct_parent_and_nested_historical_generations_remain_required(self):
        previous=copy.deepcopy(self.value['companionContinuation']['source'])
        current={**previous,'commit':'a'*40,'tree':'b'*40,'parent':previous['commit'],
                 'companionPredecessor':previous}
        join=self.lineage['join_companion_preparation_source']
        origin=self.value['preparationEvidenceReuse']['source']
        join(current,origin,self.value,current['commit'])
        for kind in ('parent','shipping','nested','extra-field'):
            changed=copy.deepcopy(current)
            if kind=='parent':changed['parent']=origin['commit']
            elif kind=='shipping':changed['shippingCommit']='0'*40
            elif kind=='nested':changed['companionPredecessor']['familyPredecessor']['commit']='0'*40
            else:changed['ancestorAccepted']=True
            with self.subTest(kind=kind),self.assertRaises(ValueError):
                join(changed,origin,self.value,current['commit'])


if __name__ == '__main__':
    unittest.main(verbosity=2)
