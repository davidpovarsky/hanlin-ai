"""Exercise the real main dispatcher without credentials or live GitHub calls."""

import base64
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
WORKFLOW = ROOT / '.github/workflows/check-runtime-dependency-updates.yml'
BASES = ('codex/hanlin-product-completion-20261117',
         'codex/upstream-acceptance-base-20261119-v3')
OPERATIONS = ('audit', 'renovate', 'candidate', 'failure-demo',
              'swiftpm-candidate', 'swiftpm-pin-only', 'native-candidate')
HEAD = 'a' * 40


def job_body(source, name):
    body = source.split('  ' + name + ':\n', 1)[1]
    return re.split(r'^  [A-Za-z][A-Za-z0-9_-]*:\s*$', body,
                    maxsplit=1, flags=re.MULTILINE)[0]


def dispatcher_code(source):
    body = job_body(source, 'dispatch').split('        run: |\n', 1)[1]
    lines = []
    for line in body.splitlines():
        if line and not line.startswith('          '):
            break
        lines.append(line[10:])
    return compile('\n'.join(lines), str(WORKFLOW) + ':dispatch', 'exec')


class DispatchHarness:
    def __init__(self, operation='renovate', base=BASES[0], **overrides):
        self.source = WORKFLOW.read_bytes()
        self.environment = {
            'REPOSITORY': 'davidpovarsky/hanlin-ai',
            'UPDATE_OPERATION': operation,
            'BASE_BRANCH': base,
            'CANDIDATE_PR': '',
            'PACKAGE_NAME': 'semver',
            'RUNTIME_BASELINE_RUN_ID': '42926628418',
            'DISPATCH_PARENT_RUN': '12345',
        }
        self.environment.update(overrides)
        self.calls = []
        self.posts = []
        self.polls = 0
        self.receipt = None
        self.run_mode = 'matched'
        self.pr = {'state': 'open', 'base': {'ref': base},
                   'head': {'ref': 'codex/scoped-dependency-candidate',
                            'repo': {'full_name': self.environment['REPOSITORY']}}}

    def api(self, argv, **kwargs):
        assert argv[:2] == ['gh', 'api'], argv
        assert kwargs['timeout'] == 45 and kwargs['check'] is True
        prefix = 'repos/' + self.environment['REPOSITORY'] + '/'
        assert argv[2].startswith(prefix), argv
        path = argv[2][len(prefix):]
        self.calls.append(path)
        if len(argv) > 3:
            assert argv[3:] == ['--method', 'POST', '--input', '-'], argv
            assert path == 'actions/workflows/check-runtime-dependency-updates.yml/dispatches'
            self.posts.append(json.loads(kwargs['input']))
            if self.run_mode == 'api-error':
                raise subprocess.CalledProcessError(1, argv, stderr='simulated API failure')
            return SimpleNamespace(stdout='')
        if path.startswith('pulls/'):
            result = self.pr
        elif path.startswith('branches/'):
            result = {'commit': {'sha': HEAD}}
        elif path.startswith('contents/'):
            assert path.endswith('?ref=' + HEAD), path
            result = {'content': base64.b64encode(self.source).decode()}
        elif path.startswith('actions/workflows/'):
            self.polls += 1
            token = self.posts[0]['inputs']['dispatch_token']
            run = {'id': 67890, 'html_url': 'https://github.com/example/run/67890',
                   'display_title': 'Upstream candidate PR42 ' + token,
                   'head_sha': 'b' * 40 if self.run_mode == 'moved' else HEAD}
            runs = [] if self.run_mode == 'missing' else [run]
            if self.run_mode == 'ambiguous':
                runs.append(dict(run, id=67891))
            result = {'workflow_runs': runs}
        else:
            raise AssertionError('Unexpected API path: ' + path)
        return SimpleNamespace(stdout=json.dumps(result))

    def execute(self):
        previous = Path.cwd()
        with tempfile.TemporaryDirectory(prefix='hanlin-dispatch-test-') as tmp:
            try:
                os.chdir(tmp)
                with patch.dict(os.environ, self.environment, clear=True), \
                        patch('subprocess.run', side_effect=self.api), \
                        patch('time.sleep'), contextlib.redirect_stdout(io.StringIO()):
                    exec(dispatcher_code(WORKFLOW.read_text()), {'__name__': '__main__'})
            finally:
                receipt = Path(tmp) / 'upstream-dispatch/receipt.json'
                if receipt.exists():
                    self.receipt = json.loads(receipt.read_text())
                os.chdir(previous)


class RoutingTests(unittest.TestCase):
    def selected_jobs(self, ref, operation, event='workflow_dispatch'):
        source = WORKFLOW.read_text()
        context = {'github': SimpleNamespace(repository='davidpovarsky/hanlin-ai',
                                            ref_name=ref, event_name=event),
                   'inputs': SimpleNamespace(operation=operation)}
        selected = []
        for name in ('dispatch', 'update-and-verify', 'upstream', 'swiftpm'):
            guard = re.search(r'^    if: (.+)$', job_body(source, name), re.MULTILINE).group(1)
            # These job predicates use only boolean operators and string comparisons.
            expression = guard.replace('&&', ' and ').replace('||', ' or ')
            if eval(expression, {'__builtins__': {}}, context):
                selected.append(name)
        return selected

    def test_main_schedule_runs_only_dispatch(self):
        self.assertEqual(self.selected_jobs('main', '', 'schedule'), ['dispatch'])

    def test_main_manual_operations_run_only_dispatch(self):
        for operation in OPERATIONS:
            with self.subTest(operation=operation):
                self.assertEqual(self.selected_jobs('main', operation), ['dispatch'])

    def test_branch_operations_select_exactly_one_original_producer(self):
        for operation in OPERATIONS:
            expected = ('update-and-verify' if operation == 'native-candidate' else
                        'swiftpm' if operation.startswith('swiftpm-') else 'upstream')
            with self.subTest(operation=operation):
                self.assertEqual(self.selected_jobs(BASES[0], operation), [expected])

    def test_branch_schedule_retains_original_upstream_path(self):
        self.assertEqual(self.selected_jobs(BASES[0], '', 'schedule'), ['upstream'])


class DispatcherTests(unittest.TestCase):
    def test_non_candidate_operations_preserve_base_and_input_receipt(self):
        for base in BASES:
            for operation in ('audit', 'renovate', 'swiftpm-pin-only', 'native-candidate'):
                with self.subTest(base=base, operation=operation):
                    h = DispatchHarness(operation, base)
                    h.execute()
                    self.assertEqual(len(h.posts), 1)
                    self.assertEqual(h.posts[0]['ref'], base)
                    self.assertEqual(h.posts[0]['inputs']['operation'], operation)
                    self.assertEqual(h.posts[0]['inputs']['package_name'], 'semver')
                    self.assertEqual(h.posts[0]['inputs']['runtime_baseline_run_id'], '42926628418')
                    self.assertRegex(h.posts[0]['inputs']['dispatch_token'], r'^dispatch-12345-[0-9a-f]{12}$')
                    self.assertEqual(h.receipt['expectedHead'], HEAD)
                    self.assertEqual(h.receipt['actualHead'], HEAD)
                    self.assertEqual(h.receipt['workflowSHA256'], hashlib.sha256(h.source).hexdigest())
                    self.assertTrue(h.receipt['sourceMatched'])

    def test_candidate_operations_dispatch_validated_pr_head(self):
        for base in BASES:
            for operation in ('candidate', 'failure-demo', 'swiftpm-candidate'):
                with self.subTest(base=base, operation=operation):
                    h = DispatchHarness(operation, base, CANDIDATE_PR='42')
                    h.execute()
                    self.assertEqual(h.posts[0]['ref'], h.pr['head']['ref'])
                    self.assertEqual(h.receipt['base'], base)
                    self.assertEqual(h.receipt['candidatePR'], '42')

    def test_invalid_repository_base_or_origin_refuses_before_api(self):
        for override in ({'REPOSITORY': 'fork/hanlin-ai'},
                         {'BASE_BRANCH': 'main'},
                         {'RUNTIME_BASELINE_RUN_ID': 'not-a-run'}):
            with self.subTest(override=override):
                h = DispatchHarness(**override)
                with self.assertRaisesRegex(RuntimeError, 'Unrecognized original'):
                    h.execute()
                self.assertEqual(h.calls, [])

    def test_candidate_requires_numeric_pr(self):
        h = DispatchHarness('candidate', CANDIDATE_PR='')
        with self.assertRaisesRegex(RuntimeError, 'requires a real PR'):
            h.execute()
        self.assertEqual(h.calls, [])

    def test_closed_wrong_base_and_fork_candidates_cannot_dispatch(self):
        for invalid in ('closed', 'base', 'fork'):
            with self.subTest(invalid=invalid):
                h = DispatchHarness('candidate', CANDIDATE_PR='42')
                if invalid == 'closed':
                    h.pr['state'] = 'closed'
                elif invalid == 'base':
                    h.pr['base']['ref'] = 'main'
                else:
                    h.pr['head']['repo']['full_name'] = 'fork/hanlin-ai'
                with self.assertRaisesRegex(RuntimeError, 'open original-repository proposal'):
                    h.execute()
                self.assertEqual(h.posts, [])

    def test_non_candidate_rejects_unexpected_pr(self):
        h = DispatchHarness(CANDIDATE_PR='42')
        with self.assertRaisesRegex(RuntimeError, 'Unexpected PR'):
            h.execute()
        self.assertEqual(h.calls, [])

    def test_unreviewed_workflow_refuses_before_dispatch(self):
        for marker in (b'upstream-host-accounting.mjs capture native-origin', b'dispatch_token:'):
            with self.subTest(marker=marker):
                h = DispatchHarness()
                h.source = h.source.replace(marker, b'removed-review-marker')
                with self.assertRaisesRegex(RuntimeError, 'lacks the reviewed original schema2 producer'):
                    h.execute()
                self.assertEqual(h.posts, [])

    def test_moved_branch_rejected_with_actual_head_receipt(self):
        h = DispatchHarness()
        h.run_mode = 'moved'
        with self.assertRaisesRegex(RuntimeError, 'branch moved before dispatch'):
            h.execute()
        self.assertFalse(h.receipt['sourceMatched'])
        self.assertEqual(h.receipt['actualHead'], 'b' * 40)

    def test_ambiguous_run_is_not_accepted(self):
        h = DispatchHarness()
        h.run_mode = 'ambiguous'
        with self.assertRaisesRegex(RuntimeError, 'Ambiguous correlated run'):
            h.execute()
        self.assertNotIn('sourceMatched', h.receipt)

    def test_missing_correlated_run_has_bounded_observation(self):
        h = DispatchHarness()
        h.run_mode = 'missing'
        with self.assertRaisesRegex(RuntimeError, 'no uniquely correlated run'):
            h.execute()
        self.assertEqual(h.polls, 8)
        self.assertEqual(len(h.posts), 1)
        self.assertNotIn('sourceMatched', h.receipt)

    def test_api_failure_does_not_claim_a_successful_dispatch(self):
        h = DispatchHarness()
        h.run_mode = 'api-error'
        with self.assertRaises(subprocess.CalledProcessError):
            h.execute()
        self.assertEqual(h.polls, 0)
        self.assertNotIn('sourceMatched', h.receipt)


if __name__ == '__main__':
    unittest.main(verbosity=2)
