"""Exercise the real main dispatcher without credentials or live GitHub calls."""

import base64
import ast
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


def embedded_python(source, job):
    body = job_body(source, job).split('        run: |\n', 1)[1]
    lines = []
    for line in body.splitlines():
        if line and not line.startswith('          '):
            break
        lines.append(line[10:])
    return '\n'.join(lines)


def dispatcher_code(source):
    return compile(embedded_python(source, 'dispatch'), str(WORKFLOW) + ':dispatch', 'exec')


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
    def selected_jobs(self, ref, operation, event='workflow_dispatch', executor='hosted', repository='davidpovarsky/hanlin-ai', attempt='1'):
        source = WORKFLOW.read_text()
        context = {'github': SimpleNamespace(repository=repository,
                                            ref_name=ref, event_name=event, run_attempt=attempt),
                   'inputs': SimpleNamespace(operation=operation, source_native_executor=executor)}
        selected = []
        for name in ('dispatch', 'update-and-verify', 'upstream', 'swiftpm', 'linux-source',
                     'linux-source-native', 'linux-poc-controls', 'linux-source-archive'):
            guard = re.search(r'^    if: (.+)$', job_body(source, name), re.MULTILINE).group(1)
            # These job predicates use only boolean operators and string comparisons.
            expression = guard.replace('&&', ' and ').replace('||', ' or ')
            if eval(expression, {'__builtins__': {}}, context):
                selected.append(name)
        return selected

    def test_archive_operation_selects_only_fixed_branch_job(self):
        for ref in (BASES[0], 'hanlin/linux-admission-20261208-ff770f81'):
            for executor in ('hosted', 'local'):
                with self.subTest(ref=ref, executor=executor):
                    self.assertEqual(self.selected_jobs(ref, 'linux-source-archive', executor=executor),
                                     ['linux-source-archive'])

    def test_archive_operation_refuses_main_foreign_repository_and_nonmanual_events(self):
        for ref in ('main', BASES[0]):
            with self.subTest(ref=ref, repository='fork/hanlin-ai'):
                self.assertEqual(self.selected_jobs(ref, 'linux-source-archive',
                                                    repository='fork/hanlin-ai'), [])
        self.assertEqual(self.selected_jobs('main', 'linux-source-archive'), [])
        for event in ('schedule', 'workflow_call', 'push', 'workflow_run'):
            for ref in ('main', BASES[0]):
                with self.subTest(ref=ref, event=event):
                    self.assertEqual(self.selected_jobs(ref, 'linux-source-archive', event=event), [])

    def test_archive_rerun_cannot_repeat_collector_and_other_operations_are_unchanged(self):
        for attempt in ('2', '3', '10'):
            with self.subTest(attempt=attempt):
                self.assertEqual(self.selected_jobs(BASES[0], 'linux-source-archive', attempt=attempt), [])
        for operation in OPERATIONS:
            expected = ('update-and-verify' if operation == 'native-candidate' else
                        'swiftpm' if operation.startswith('swiftpm-') else 'upstream')
            with self.subTest(operation=operation):
                self.assertEqual(self.selected_jobs(BASES[0], operation, attempt='2'), [expected])
                self.assertEqual(self.selected_jobs('main', operation, attempt='2'), ['dispatch'])
        self.assertEqual(self.selected_jobs(BASES[0], 'linux-poc-controls', attempt='2'),
                         ['linux-poc-controls'])
        self.assertEqual(self.selected_jobs(BASES[0], 'linux-source-poc', attempt='2'),
                         ['linux-source', 'linux-source-native'])

    def test_archive_job_preserves_fixed_read_only_two_commit_setup(self):
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        self.assertIn('permissions:\n      contents: read', job)
        self.assertIn('runs-on: ubuntu-24.04', job)
        self.assertIn('timeout-minutes: 15', job)
        self.assertEqual(job.count('uses: actions/checkout@v7.0.1'), 2)
        self.assertEqual(job.count('persist-credentials: false'), 2)
        self.assertEqual(job.count('fetch-depth: 1'), 2)
        refs = re.findall(r'^          ref: (.+)$', job, re.MULTILINE)
        self.assertEqual(refs[0], '${{ github.sha }}')
        self.assertEqual(len(refs), 2)
        self.assertRegex(refs[1], r'^[0-9a-f]{40}$')
        source_literals = re.findall(r"SOURCE_COMMIT = '([0-9a-f]{40})'", job)
        self.assertTrue(source_literals)
        self.assertEqual(set(source_literals), {refs[1]})
        self.assertEqual(job.count('            docs/runtime/linux/pax-utils-source-ci-20261210'), 2)
        self.assertNotIn('${{ inputs.', job)
        self.assertNotRegex(job, r'secrets\.|contents: write|actions: write|GH_TOKEN:|GITHUB_TOKEN:')
        self.assertNotRegex(job, r'actions/cache@|git push|gh release|apt-get|pip install|setup-go|setup-python')
        self.assertEqual(job.count("['/usr/bin/git', 'index-pack', '--stdin']"), 1)
        self.assertIn("timeout=10, check=False", job)
        self.assertIn("'GIT_ALLOW_PROTOCOL': ''", job)
        self.assertIn("'GIT_NO_LAZY_FETCH': '1'", job)
        self.assertIn("'GIT_NO_REPLACE_OBJECTS': '1'", job)
        self.assertIn("'GIT_OPTIONAL_LOCKS': '0'", job)
        invocation = job.split('      - name: Invoke the original bounded outer once\n', 1)[1]
        invocation = invocation.split('      - name:', 1)[0]
        for name in ('GIT_ALLOW_PROTOCOL', 'GIT_NO_LAZY_FETCH', 'GIT_NO_REPLACE_OBJECTS', 'GIT_OPTIONAL_LOCKS'):
            self.assertNotIn(name, invocation)
        self.assertEqual(invocation.count('/usr/bin/timeout --signal=TERM --kill-after=5s 655s'), 1)
        self.assertNotIn('--preserve-status', invocation)
        self.assertIn('exit "$external_status"', invocation)
        self.assertNotIn('--execute-authorized-once', job)

    def test_archive_metadata_steps_parse_without_executing_their_commands(self):
        job = job_body(WORKFLOW.read_text(), 'linux-source-archive')
        blocks = job.split('        shell: /usr/bin/python3 {0}\n        run: |\n')[1:]
        self.assertEqual(len(blocks), 4)
        for number, block in enumerate(blocks):
            lines = []
            for line in block.splitlines():
                if line and not line.startswith('          '):
                    break
                lines.append(line[10:] if line.startswith('          ') else line)
            with self.subTest(block=number):
                self.assertIsInstance(ast.parse('\n'.join(lines)), ast.Module)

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

    def test_explicit_controls_select_only_the_read_only_job_on_main_and_branches(self):
        for ref in ('main', BASES[0], 'hanlin/linux-admission-20261208-ff770f81'):
            with self.subTest(ref=ref):
                self.assertEqual(self.selected_jobs(ref, 'linux-poc-controls'), ['linux-poc-controls'])

    def test_controls_cannot_route_a_foreign_repository(self):
        for ref in ('main', BASES[0]):
            with self.subTest(ref=ref):
                self.assertEqual(self.selected_jobs(ref, 'linux-poc-controls', repository='fork/hanlin-ai'), [])

    def test_original_source_executor_routing_is_preserved(self):
        self.assertEqual(self.selected_jobs(BASES[0], 'linux-source-poc'), ['linux-source', 'linux-source-native'])
        self.assertEqual(self.selected_jobs(BASES[0], 'linux-source-poc', executor='local'), ['linux-source'])
        self.assertEqual(self.selected_jobs('main', 'linux-source-poc'), [])

    def test_controls_concurrency_is_separate_and_original_groups_are_unchanged(self):
        source = WORKFLOW.read_text()
        expression = re.search(r'^  group: \$\{\{ (.+) \}\}$', source, re.MULTILINE).group(1)
        expression = expression.replace('&&', ' and ').replace('||', ' or ')
        def group(ref, operation):
            context = {'github': SimpleNamespace(ref_name=ref, ref='refs/heads/' + ref),
                       'inputs': SimpleNamespace(operation=operation),
                       'format': lambda template, value: template.format(value)}
            return eval(expression, {'__builtins__': {}}, context)
        for ref in ('main', BASES[0]):
            self.assertEqual(group(ref, 'linux-source-archive'), 'linux-source-archive-refs/heads/' + ref)
            self.assertEqual(group(ref, 'linux-poc-controls'), 'linux-poc-controls-refs/heads/' + ref)
            self.assertEqual(group(ref, 'linux-source-poc'), 'linux-source-poc-refs/heads/' + ref)
            for operation in ('',) + OPERATIONS:
                self.assertEqual(group(ref, operation), 'upstream-default-dispatcher' if ref == 'main' else
                                 'runtime-core-update-check-refs/heads/' + ref)


class ControlJobHarness:
    """Execute the real workflow receipt code with synthetic suite processes only."""
    def __init__(self, mode='pass'):
        self.mode = mode
        self.calls = []
        self.receipt = None
        self.raw = {}

    def execute(self):
        source = WORKFLOW.read_text()
        code = embedded_python(source, 'linux-poc-controls')
        tree = ast.parse(code)
        required = next(ast.literal_eval(node.value) for node in tree.body
                        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'SOURCE_FILES' for t in node.targets))
        def git(argv, **kwargs):
            self.assert_git_contract(argv, kwargs)
            if argv[1:] == ['rev-parse', 'HEAD']:
                return ('b' * 40 if self.mode == 'moved' else HEAD) + '\n'
            if argv[1] == 'status':
                return ''
            return 'c' * 40 + '\n'
        def suite(argv, **kwargs):
            if argv[-1] == 'Scripts/Runtime/Tests/test_updater_dispatcher.py':
                name, count = 'dispatcher', 24
            elif argv[1:5] == ['-m', 'unittest', '-v', 'test_vmm']:
                assert argv[5:] == ['test_vmm_benchmark', 'test_pairing'], argv
                name, count = 'poc', 91
            elif argv[-1] == 'Scripts/Runtime/Tests/test_framework_artifact_sections.py':
                name, count = 'framework-identity', 24
            elif argv[1:] == ['-m', 'unittest', '-v', 'test_compatibility']:
                name, count = 'compatibility', 43 if self.mode == 'compatibility-undercount' else 44
            else:
                raise AssertionError('Unexpected configured child: ' + repr(argv))
            assert kwargs['timeout'] == 120 and kwargs['check'] is False
            self.calls.append(name)
            kwargs['stdout'].write(('synthetic control stdout: ' + name + '\n').encode())
            ending = 'FAILED (failures=1)' if self.mode == 'failed-suite' and name == 'poc' else (
                'OK (skipped=1)' if self.mode == 'skipped' and name == 'poc' else 'OK')
            kwargs['stderr'].write(('synthetic control stderr\n\nRan %d tests in 0.001s\n\n%s\n' % (count, ending)).encode())
            return SimpleNamespace(returncode=1 if ending.startswith('FAILED') else 0)
        previous = Path.cwd()
        with tempfile.TemporaryDirectory(prefix='hanlin-poc-ci-control-') as tmp:
            root = Path(tmp)
            for name in required:
                if self.mode == 'missing' and name.endswith('/test_compatibility.py'):
                    continue
                if self.mode == 'missing-fetch-binding' and name.endswith('/fetch-name-bindings.json'):
                    continue
                path = root / name; path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(source if name == '.github/workflows/check-runtime-dependency-updates.yml' else
                                'synthetic input for receipt-controller test\n')
            try:
                os.chdir(root)
                environment = {'GITHUB_SHA': HEAD, 'GITHUB_RUN_ID': '54321', 'GITHUB_RUN_ATTEMPT': '2',
                               'GITHUB_REF': 'refs/heads/owned-ci-controls',
                               'GITHUB_WORKFLOW_REF': 'davidpovarsky/hanlin-ai/.github/workflows/check-runtime-dependency-updates.yml@refs/heads/owned-ci-controls'}
                with patch.dict(os.environ, environment, clear=True), \
                        patch('platform.platform', return_value='synthetic-ci-fixture'), \
                        patch('platform.machine', return_value='synthetic-architecture'), \
                        patch('subprocess.check_output', side_effect=git), \
                        patch('subprocess.run', side_effect=suite), contextlib.redirect_stdout(io.StringIO()):
                    exec(compile(code, str(WORKFLOW) + ':linux-poc-controls', 'exec'), {'__name__': '__main__'})
            finally:
                output = root / 'build/upstream-updates/linux-poc-controls'
                if (output / 'receipt.json').exists():
                    self.receipt = json.loads((output / 'receipt.json').read_text())
                self.raw = {p.name: p.read_bytes() for p in output.glob('*.log')}
                os.chdir(previous)

    @staticmethod
    def assert_git_contract(argv, kwargs):
        assert argv[0] == 'git' and kwargs['text'] is True and kwargs['timeout'] == 15
        assert argv[1] in ('rev-parse', 'status'), argv


class ControlJobTests(unittest.TestCase):
    def test_exact_read_only_job_captures_source_run_and_raw_suite_evidence(self):
        body = job_body(WORKFLOW.read_text(), 'linux-poc-controls')
        self.assertIn('    permissions:\n      contents: read\n', body)
        self.assertIn('    runs-on: ubuntu-24.04\n', body)
        self.assertIn('          ref: ${{ github.sha }}\n', body)
        self.assertIn('            Scripts/CI\n', body)
        self.assertIn('        if: always()\n        uses: actions/upload-artifact@v7.0.2\n', body)
        self.assertNotIn('npm ', body)
        self.assertNotIn('setup-go', body)
        h = ControlJobHarness(); h.execute()
        self.assertEqual(h.calls, ['dispatcher', 'poc', 'framework-identity', 'compatibility'])
        self.assertEqual(h.receipt['status'], 'PASS')
        self.assertEqual(h.receipt['executedSuites'][-1]['reportedTestCount'], 44)
        self.assertEqual(h.receipt['executedSuites'][-1]['minimumTests'], 44)
        self.assertEqual(h.receipt['sourceFilesSHA256'][
            'Scripts/Runtime/linux-poc/compatibility/fetch-name-bindings.json'],
            hashlib.sha256(b'synthetic input for receipt-controller test\n').hexdigest())
        self.assertEqual(len(h.receipt['sourceFilesSHA256']), 39)
        self.assertEqual(h.receipt['sourceSHA'], HEAD)
        self.assertEqual((h.receipt['runID'], h.receipt['runAttempt']), ('54321', '2'))
        self.assertIs(h.receipt['runtimeAcceptance'], False)
        self.assertIs(h.receipt['physicalDeviceAcceptance'], False)
        self.assertEqual(h.receipt['sourceFilesSHA256']['.github/workflows/check-runtime-dependency-updates.yml'],
                         hashlib.sha256(WORKFLOW.read_bytes()).hexdigest())
        for row in h.receipt['executedSuites']:
            self.assertEqual(row['status'], 'PASS')
            for reference in row['raw'].values():
                self.assertEqual(reference['sha256'], hashlib.sha256(h.raw[reference['path']]).hexdigest())
                self.assertEqual(reference['bytes'], len(h.raw[reference['path']]))

    def test_failed_suite_retains_raw_failure_and_does_not_run_later_suites(self):
        h = ControlJobHarness('failed-suite')
        with self.assertRaises(SystemExit) as result: h.execute()
        self.assertEqual(result.exception.code, 1)
        self.assertEqual(h.calls, ['dispatcher', 'poc'])
        self.assertEqual(h.receipt['status'], 'FAILED')
        self.assertEqual(h.receipt['executedSuites'][-1]['status'], 'FAILED')
        self.assertIn(b'FAILED (failures=1)', h.raw['poc.stderr.log'])
        self.assertIn('controller-error.log', h.raw)

    def test_missing_required_control_is_a_recorded_failure_without_execution(self):
        h = ControlJobHarness('missing')
        with self.assertRaises(SystemExit): h.execute()
        self.assertEqual(h.calls, [])
        self.assertEqual(h.receipt['status'], 'FAILED')
        self.assertIn('Required control input missing', h.receipt['error'])
        self.assertEqual(h.receipt['executedSuites'], [])

        h = ControlJobHarness('missing-fetch-binding')
        with self.assertRaises(SystemExit): h.execute()
        self.assertEqual(h.calls, [])
        self.assertEqual(h.receipt['status'], 'FAILED')
        self.assertIn('Required control input missing', h.receipt['error'])
        self.assertIn('fetch-name-bindings.json', h.receipt['error'])
        self.assertEqual(h.receipt['executedSuites'], [])

    def test_changed_source_head_cannot_enter_controls(self):
        h = ControlJobHarness('moved')
        with self.assertRaises(SystemExit): h.execute()
        self.assertEqual(h.calls, [])
        self.assertEqual(h.receipt['status'], 'FAILED')
        self.assertIn('Checkout is not the dispatched source SHA', h.receipt['error'])

    def test_zero_exit_with_skipped_or_insufficient_controls_is_not_accepted(self):
        h = ControlJobHarness('skipped')
        with self.assertRaises(SystemExit): h.execute()
        self.assertEqual(h.calls, ['dispatcher', 'poc'])
        self.assertEqual(h.receipt['status'], 'FAILED')
        self.assertIn(b'OK (skipped=1)', h.raw['poc.stderr.log'])

        h = ControlJobHarness('compatibility-undercount')
        with self.assertRaises(SystemExit): h.execute()
        self.assertEqual(h.calls, ['dispatcher', 'poc', 'framework-identity', 'compatibility'])
        self.assertEqual(h.receipt['status'], 'FAILED')
        row = h.receipt['executedSuites'][-1]
        self.assertEqual((row['exitCode'], row['reportedTestCount'], row['minimumTests']), (0, 43, 44))
        self.assertEqual(row['status'], 'FAILED')
        self.assertIn(b'Ran 43 tests', h.raw['compatibility.stderr.log'])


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
