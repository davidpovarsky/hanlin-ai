"""Seven source-configuration cases; no Xcode, network, Git, filesystem staging, or resolver execution."""
from pathlib import Path
from types import SimpleNamespace
import ast
import difflib
import hashlib
import pathlib
import unittest

ROOT = Path(__file__).resolve().parents[1]
ORIGINAL = ROOT / 'original-resolver52eeb.sh'
CANDIDATE = ROOT / 'Scripts/CI/IntegrationValidation/resolve_skill_format_app.sh'
ORIGINAL_SHA = '52eeb197b29c8ea6af5fd83b8fcb33b1a60cc1c94738be72c0a79a2b5a452561'
CANDIDATE_SHA = '160d1b468b170196b663466a34316fa8578730339b6f839bc5cb2480b9946568'


def inline_source(path):
    raw = path.read_bytes()
    expected = ORIGINAL_SHA if path == ORIGINAL else CANDIDATE_SHA
    assert hashlib.sha256(raw).hexdigest() == expected
    text = raw.decode()
    return text, text.split("<<'PY'\n", 1)[1].rsplit('\nPY', 1)[0]


def actual_configuration(path, environment):
    """Execute the actual script's configuration nodes, ending before any file write or child call."""
    _, code = inline_source(path)
    module = ast.parse(code)
    start = next(i for i, node in enumerate(module.body)
                 if isinstance(node, ast.Assign)
                 and any(isinstance(target, ast.Name) and target.id == 'command' for target in node.targets))
    stop = next(i for i in range(start + 1, len(module.body))
                if 'command.json' in (ast.get_source_segment(code, module.body[i]) or ''))
    nodes = module.body[start:stop]
    # The test imports the genuine configuration only. A future hidden child call is a test failure.
    for node in ast.walk(ast.Module(body=nodes, type_ignores=[])):
        if isinstance(node, ast.Call):
            root = node.func
            if isinstance(root, ast.Attribute):
                assert root.attr in {'get', 'Path', 'is_absolute', 'extend'}, ast.dump(root)
            else:
                assert isinstance(root, ast.Name) and root.id in {'str', 'ValueError'}, ast.dump(root)
    copied_environment = dict(environment)
    namespace = {'os': SimpleNamespace(environ=copied_environment), 'pathlib': pathlib}
    exec(compile(ast.Module(body=nodes, type_ignores=[]), str(path), 'exec'), namespace)
    return namespace['command'], copied_environment


def base_environment():
    return {'RUNNER_TEMP': '/tmp/owned runner source test',
            'HOME': '/home/source-test-placeholder', 'UNRELATED': 'unchanged',
            'TMPDIR': '/tmp/previous-source-test',
            'SWIFTPM_MODULECACHE_OVERRIDE': '/tmp/previous-source-test-module-cache'}


class OriginalResolverOwnedPathsTests(unittest.TestCase):
    def test_unset_opt_in_keeps_original_command_and_environment(self):
        env = base_environment()
        self.assertEqual(actual_configuration(CANDIDATE, env), actual_configuration(ORIGINAL, env))
        self.assertEqual(actual_configuration(CANDIDATE, env)[1], env)

    def test_explicit_zero_keeps_original_command_and_environment(self):
        env = dict(base_environment(), HANLIN_RESOLVE_OWNED_PATHS='0')
        self.assertEqual(actual_configuration(CANDIDATE, env), actual_configuration(ORIGINAL, env))
        self.assertEqual(actual_configuration(CANDIDATE, env)[1], env)

    def test_opt_in_adds_exact_public_pairs_with_space_preserved(self):
        env = dict(base_environment(), HANLIN_RESOLVE_OWNED_PATHS='1')
        command, _ = actual_configuration(CANDIDATE, env)
        old_command, _ = actual_configuration(ORIGINAL, env)
        self.assertEqual(command, old_command + [
            '-packageCachePath', '/tmp/owned runner source test/skill-format-app-package-cache',
            '-derivedDataPath', '/tmp/owned runner source test/skill-format-app-derived-data'])
        # Bind the actual installed-help spellings, without claiming a resolver used them.
        help_text = (ROOT / 'primary-cache/xcodebuild-help.stderr').read_bytes()
        self.assertEqual(hashlib.sha256(help_text).hexdigest(),
                         '064a5601e8bcf52832de994a2e0e7764208f6bb5ecb03b4139724d8a505366da')
        self.assertIn(b'-packageCachePath', help_text)
        self.assertIn(b'-derivedDataPath', help_text)

    def test_only_opt_in_replaces_two_task_local_environment_values(self):
        env = dict(base_environment(), HANLIN_RESOLVE_OWNED_PATHS='1')
        _, after = actual_configuration(CANDIDATE, env)
        expected = dict(env, TMPDIR=env['RUNNER_TEMP'],
                        SWIFTPM_MODULECACHE_OVERRIDE=env['RUNNER_TEMP'] + '/skill-format-app-module-cache')
        self.assertEqual(after, expected)
        self.assertEqual(after['HOME'], env['HOME'])
        self.assertEqual(env['TMPDIR'], '/tmp/previous-source-test')

    def test_invalid_flags_raise_before_execution_nodes(self):
        for invalid in ['true', 'yes', '2', '', '-1']:
            with self.subTest(flag=invalid):
                with self.assertRaisesRegex(ValueError, 'must be 0 or 1'):
                    actual_configuration(CANDIDATE, dict(base_environment(), HANLIN_RESOLVE_OWNED_PATHS=invalid))

    def test_relative_temp_is_rejected_only_when_opted_in(self):
        env = dict(base_environment(), RUNNER_TEMP='relative owned directory')
        self.assertEqual(actual_configuration(CANDIDATE, env), actual_configuration(ORIGINAL, env))
        with self.assertRaisesRegex(ValueError, 'absolute RUNNER_TEMP'):
            actual_configuration(CANDIDATE, dict(env, HANLIN_RESOLVE_OWNED_PATHS='1'))

    def test_exact_original_remainder_preflight_timeout_and_assertions(self):
        original, old_python = inline_source(ORIGINAL)
        candidate, new_python = inline_source(CANDIDATE)
        edits = [item for item in difflib.SequenceMatcher(None, original.splitlines(True), candidate.splitlines(True)).get_opcodes()
                 if item[0] != 'equal']
        self.assertEqual(len(edits), 1)
        kind, old_start, old_end, new_start, new_end = edits[0]
        self.assertEqual(kind, 'insert')
        self.assertEqual(old_start, old_end)
        candidate_lines = candidate.splitlines(True)
        self.assertEqual(''.join(candidate_lines[:new_start] + candidate_lines[new_end:]), original)
        self.assertEqual(candidate.split("<<'PY'\n", 1)[0], original.split("<<'PY'\n", 1)[0])
        old_tree, new_tree = ast.parse(old_python), ast.parse(new_python)
        old_try = [ast.dump(node, include_attributes=False) for node in old_tree.body if isinstance(node, ast.Try)]
        new_try = [ast.dump(node, include_attributes=False) for node in new_tree.body if isinstance(node, ast.Try)]
        self.assertEqual(new_try, old_try)
        timeout_values = [keyword.value.value for node in ast.walk(new_tree)
                          if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute)
                          and isinstance(node.func.value, ast.Name) and node.func.value.id == 'subprocess'
                          and node.func.attr == 'run' for keyword in node.keywords
                          if keyword.arg == 'timeout' and isinstance(keyword.value, ast.Constant)]
        self.assertEqual(timeout_values, [900])
        self.assertIn("assert yams['state']=={'version':'6.2.2','revision':'a27b21e0c81c5bf42049b897a62aaf387e80f279'}", candidate)


if __name__ == '__main__':
    unittest.main(verbosity=2)
