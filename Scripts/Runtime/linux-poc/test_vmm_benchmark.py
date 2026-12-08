"""Pure admission/custody controls. These never run either engine or a workload."""
import base64
import copy
import hashlib
import json
import os
from pathlib import Path
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest import mock

import vmm_benchmark_driver as b

FIXTURES = Path(__file__).with_name('testdata') / 'benchmark-0804-native'


def fixture_documents():
    return {'consumed': json.loads((FIXTURES / 'consumed.json').read_text()),
            'spec': json.loads((FIXTURES / 'candidate-spec.json').read_text()),
            'resolved': json.loads((FIXTURES / 'resolved.json').read_text())}


def binding():
    return b.validate_native_documents(fixture_documents(), (FIXTURES / 'main.swift').read_bytes())


def original_row(route='native'):
    raw = b.OUTPUT.replace(b'\n', b'\r\n')
    result = {'check': 'benchmark', 'status': 'passed', 'device_kind': 'macOS_host_not_iOS',
        'kernel_mode': route, 'guest_exit_status': 0, 'termination': 'exited(0)',
        'jit_enabled': False, 'jit_prepared': False, 'rootfs_sha256': b.poc.ROOTFS_SHA256,
        'script_sha256': b.SCRIPT_SHA, 'expected_output_sha256': b.OUTPUT_SHA,
        'upstream_revision': b.LEGACY if route == 'native' else b.PACKAGE,
        'output_raw_base64': base64.b64encode(raw).decode(), 'output_raw_sha256': hashlib.sha256(raw).hexdigest(),
        'output_normalized_lf': b.OUTPUT.decode(), 'output_normalized_sha256': b.OUTPUT_SHA,
        'unique_writable_root_claimed': True, 'fixed_drain_delay_seconds': 0,
        'drain_poll_interval_seconds': 0.001, 'drain_limit_seconds': 2}
    result.update({key: 0.05 for key in b.PHASE_FIELDS})
    if route == 'vmm':
        result.update(kernel_release='7.3.8-0-virt', kernel_apk_sha256=b.vmm.KERNEL_SHA,
                      blocks_device_pairing=False, network_confinement_proven=False)
    return result


def encoded(row):
    return json.dumps(row).encode()


def rows():
    result = []
    for number in range(35):
        order = ('native', 'vmm') if number % 2 == 0 else ('vmm', 'native')
        for position, route in enumerate(order):
            identifier = 'synthetic-control-%02d-%s' % (number, route)
            result.append({'engine': route, 'roundID': 'round-%02d' % number, 'sequence': number * 2 + position,
                'orderInPair': position, 'phase': 'warmup' if number < 5 else 'timed', 'status': 'passed',
                'outputSHA256': b.OUTPUT_SHA, 'sampleID': identifier, 'invocationID': identifier})
    return result


class IdentityControls(unittest.TestCase):
    def test_actual_0804_receipts_keep_all_three_old_source_labels_visible(self):
        result = binding()
        self.assertEqual([x['line'] for x in result['literalOccurrences']], [201, 273, 377])
        self.assertEqual(result['actualPackageRevision'], b.PACKAGE)
        self.assertEqual(result['historicalHarnessRevisionLiteral'], b.LEGACY)
        self.assertIs(result['rawLabelsRewritten'], False)

    def test_modified_source_rejected(self):
        with self.assertRaises(RuntimeError):
            b.validate_native_documents(fixture_documents(), (FIXTURES / 'main.swift').read_bytes() + b'\n')

    def test_old_receipt_cannot_bind_new_package(self):
        value = fixture_documents(); value['consumed']['revision'] = b.LEGACY
        with self.assertRaises(RuntimeError): b.validate_native_documents(value, (FIXTURES / 'main.swift').read_bytes())

    def test_false_consumed_identity_rejected(self):
        value = fixture_documents(); value['consumed']['verified'] = False
        with self.assertRaises(RuntimeError): b.validate_native_documents(value, (FIXTURES / 'main.swift').read_bytes())

    def test_wrong_actual_binary_rejected(self):
        value = fixture_documents(); value['consumed']['binary_sha256'] = '0' * 64
        with self.assertRaises(RuntimeError): b.validate_native_documents(value, (FIXTURES / 'main.swift').read_bytes())

    def test_changed_producer_or_asset_rejected(self):
        for change in ('producer', 'asset'):
            value = fixture_documents()
            if change == 'producer': value['spec']['producer_revision'] = b.LEGACY
            else: value['spec']['assets']['LibSwipterm']['sha256'] = '0' * 64
            with self.subTest(change=change), self.assertRaises(RuntimeError):
                b.validate_native_documents(value, (FIXTURES / 'main.swift').read_bytes())

    def test_resolved_old_package_rejected(self):
        value = fixture_documents(); value['resolved']['pins'][0]['state']['revision'] = b.LEGACY
        with self.assertRaises(RuntimeError): b.validate_native_documents(value, (FIXTURES / 'main.swift').read_bytes())


class ReceiptControls(unittest.TestCase):
    def test_native_raw_historical_label_is_preserved(self):
        raw = encoded(original_row()); before = bytes(raw)
        result, output = b.parse_benchmark(raw, 'native', binding())
        self.assertEqual(raw, before); self.assertEqual(result['upstream_revision'], b.LEGACY)
        self.assertEqual(output.replace(b'\r\n', b'\n'), b.OUTPUT)

    def test_silently_rewritten_native_label_rejected(self):
        row = original_row(); row['upstream_revision'] = b.PACKAGE
        with self.assertRaises(RuntimeError): b.parse_benchmark(encoded(row), 'native', binding())

    def test_changed_external_binding_rejected(self):
        for key in ('actualPackageRevision', 'binarySHA256', 'consumedReceiptSHA256'):
            value = binding(); value[key] = '0' * len(value[key])
            with self.subTest(key=key), self.assertRaises(RuntimeError):
                b.parse_benchmark(encoded(original_row()), 'native', value)

    def test_nonzero_or_boolean_exit_rejected(self):
        for code in (7, False, None):
            row = original_row(); row['guest_exit_status'] = code
            with self.subTest(code=code), self.assertRaises(RuntimeError): b.parse_benchmark(encoded(row), 'native', binding())

    def test_incomplete_output_rejected(self):
        row = original_row(); row['output_raw_base64'] = base64.b64encode(b'partial').decode()
        with self.assertRaises(RuntimeError): b.parse_benchmark(encoded(row), 'native', binding())

    def test_wrong_workload_or_rootfs_rejected(self):
        for key in ('script_sha256', 'rootfs_sha256', 'expected_output_sha256'):
            row = original_row(); row[key] = '0' * 64
            with self.subTest(key=key), self.assertRaises(RuntimeError): b.parse_benchmark(encoded(row), 'native', binding())

    def test_missing_negative_boolean_or_nonfinite_phase_rejected(self):
        for value in (None, -1, True, float('nan'), float('inf')):
            row = original_row(); row['process_seconds'] = value
            with self.subTest(value=value), self.assertRaises((RuntimeError, ValueError)):
                b.parse_benchmark(encoded(row), 'native', binding())

    def test_duplicate_json_status_rejected(self):
        raw = encoded(original_row())[:-1] + b', "status": "passed"}'
        with self.assertRaises(ValueError): b.parse_benchmark(raw, 'native', binding())

    def test_vmm_original_route_and_configuration(self):
        result, output = b.parse_benchmark(encoded(original_row('vmm')), 'vmm', binding())
        self.assertEqual(result['kernel_release'], '7.3.8-0-virt'); self.assertEqual(output.replace(b'\r\n', b'\n'), b.OUTPUT)

    def test_vmm_wrong_kernel_pairing_or_confinement_claim_rejected(self):
        for key, value in [('kernel_release', '6.12.120-swipterm'), ('blocks_device_pairing', True), ('network_confinement_proven', True)]:
            row = original_row('vmm'); row[key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError): b.parse_benchmark(encoded(row), 'vmm', binding())


class CampaignAndCustodyControls(unittest.TestCase):
    def test_exact_balanced_35_pairs(self):
        b.verify_complete(rows())

    def test_missing_invocation_cannot_be_replaced_or_ignored(self):
        with self.assertRaises(RuntimeError): b.verify_complete(rows()[:-1])

    def test_duplicate_identity_rejected(self):
        value = rows(); value[11]['sampleID'] = value[10]['sampleID']; value[11]['invocationID'] = value[10]['invocationID']
        with self.assertRaises(RuntimeError): b.verify_complete(value)

    def test_wrong_pair_order_or_phase_rejected(self):
        for key, value in [('orderInPair', 1), ('phase', 'timed'), ('status', 'failed')]:
            data = rows(); data[0][key] = value
            with self.subTest(key=key), self.assertRaises(RuntimeError): b.verify_complete(data)

    def with_root(self, temp):
        work = Path(temp); root = work / 'active-roots' / 'owned-id'; root.mkdir(parents=True)
        owner = b.OWNER + '\nowned-id\n'; (root / '.hanlin-comparison-owner').write_text(owner)
        receipt = work / 'receipts/owned-id.sample.json'; receipt.parent.mkdir()
        row = {'status': 'passed', 'sampleID': 'owned-id', 'invocationID': 'owned-id'}
        for label in ('stdout', 'stderr', 'nativeTime'):
            path = work / 'receipts' / ('owned-id.' + label + '.log'); path.write_text('retained-control\n')
            row[label] = b.artifact(work, path)
        receipt.write_text(json.dumps(row))
        return work, root, (root.stat().st_dev, root.stat().st_ino), owner, receipt

    def test_only_successful_owned_root_is_retired(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp)
            result = b.retire(work, root, 'owned-id', inode, owner, receipt)
            self.assertIs(result['rootRemoved'], True); self.assertTrue(receipt.exists())

    def test_failed_root_is_retained(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp); receipt.write_text('{"status":"failed"}\n')
            with self.assertRaises(RuntimeError): b.retire(work, root, 'owned-id', inode, owner, receipt)
            self.assertTrue(root.exists())

    def test_wrong_inode_or_owner_preserves_root(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp)
            with self.assertRaises(RuntimeError): b.retire(work, root, 'owned-id', (inode[0], inode[1] + 1), owner, receipt)
            with self.assertRaises(RuntimeError): b.retire(work, root, 'owned-id', inode, 'another owner', receipt)
            self.assertTrue(root.exists())

    def test_symlink_cannot_redirect_retirement(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp)
            outside = work / 'outside'; outside.mkdir(); protected = outside / 'keep'; protected.write_text('keep')
            link = work / 'active-roots' / 'redirect'; link.symlink_to(outside, target_is_directory=True)
            with self.assertRaises(RuntimeError): b.retire(work, link, 'redirect', inode, owner, receipt)
            self.assertEqual(protected.read_text(), 'keep')

    def test_changed_raw_output_prevents_retirement(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp)
            (work / 'receipts/owned-id.stdout.log').write_text('changed')
            with self.assertRaises(ValueError): b.retire(work, root, 'owned-id', inode, owner, receipt)
            self.assertTrue(root.exists())

    def test_template_storage_rejects_symlink(self):
        with tempfile.TemporaryDirectory() as temp:
            work, root, inode, owner, receipt = self.with_root(temp)
            (root / 'redirect').symlink_to(receipt)
            with self.assertRaises(RuntimeError): b.storage(root)


class DeadlineCleanupControls(unittest.TestCase):
    def test_campaign_alarm_during_shared_finally_preserves_cleanup_and_prevents_replay(self):
        window = b.CampaignWindow(600, clock=lambda: 590)
        events = []
        def guarded(command, work, environment, timeout, stem, *, cancellation_requested):
            self.assertEqual(timeout, 10)
            self.assertIsNone(cancellation_requested())
            try:
                events.append('owned-call')
            finally:
                events.append('identity-cleanup-start')
                window.alarm()
                self.assertEqual(cancellation_requested(), 'campaign_deadline')
                events.append('identity-cleanup-finished')
            return {'exit': 0}
        with self.assertRaises(b.CampaignDeadline):
            window.invoke(guarded, [], None, {}, 45, 'injected-alarm')
        self.assertEqual(events, ['owned-call', 'identity-cleanup-start', 'identity-cleanup-finished'])
        self.assertTrue(window.expired)
        self.assertFalse(window.inside_owned_call)
        with self.assertRaises(b.CampaignDeadline):
            window.invoke(guarded, [], None, {}, 45, 'forbidden-replacement')
        self.assertEqual(len(events), 3)

    def test_sigterm_during_shared_finally_preserves_cleanup_and_prevents_next_operation(self):
        window = b.CampaignWindow(float('inf'), clock=lambda: 0)
        events = []
        def guarded(command, work, environment, timeout, stem, *, cancellation_requested):
            self.assertEqual(timeout, 180)
            self.assertIsNone(cancellation_requested())
            try:
                events.append('owned-build')
            finally:
                events.append('identity-cleanup-start')
                window.terminate()
                self.assertEqual(cancellation_requested(), 'SIGTERM')
                events.append('identity-cleanup-finished')
            raise RuntimeError('owned operation exited before a resource sample')
        with self.assertRaises(KeyboardInterrupt):
            window.invoke(guarded, [], None, {}, 180, 'injected-termination')
        self.assertEqual(events, ['owned-build', 'identity-cleanup-start', 'identity-cleanup-finished'])
        self.assertTrue(window.termination_requested)
        self.assertFalse(window.inside_owned_call)
        with self.assertRaises(KeyboardInterrupt):
            window.invoke(guarded, [], None, {}, 180, 'forbidden-next-operation')
        self.assertEqual(len(events), 3)


class SharedCancellationControls(unittest.TestCase):
    def guard_fixture(self, callback):
        """Actual monitor logic; all process/telemetry/signalling endpoints are fakes."""
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp); (work / 'receipts').mkdir()
            process = SimpleNamespace(pid=987654)
            owner = {'pid': process.pid, 'ppid': os.getpid(), 'pgid': process.pid,
                     'started': 'pure-control-start', 'rss_bytes': 1024, 'command': 'pure-control-no-process'}
            table = {process.pid: owner}
            observed, cleaned = threading.Event(), threading.Event()
            def pressure():
                observed.set()
                return {'free_percent': 80}
            def cleanup(launched, identity, known):
                self.assertIs(launched, process)
                self.assertEqual(identity, owner)
                table.clear(); cleaned.set()
                return {'complete': True, 'scope': 'pure fake endpoints; no process signals'}
            def invoke(command, workspace, environment, timeout, stem, *, on_start):
                (work / 'receipts' / (stem + '-running.json')).write_text(json.dumps({'owned_pid': process.pid}))
                on_start(process)
                if callback is not None:
                    self.assertTrue(cleaned.wait(2), 'existing monitor did not promptly observe cancellation')
                    raise RuntimeError('pure injected process cancellation')
                self.assertTrue(observed.wait(2), 'default monitor did not sample')
                table.clear()
                return {'exit': 0}
            with mock.patch.object(b.vmm, 'processes', side_effect=lambda **kwargs: dict(table)), \
                 mock.patch.object(b.vmm, 'allocated_bytes', return_value=0), \
                 mock.patch.object(b.vmm.shutil, 'disk_usage', return_value=SimpleNamespace(free=10 * b.vmm.GiB)), \
                 mock.patch.object(b.vmm, 'memory_pressure', side_effect=pressure), \
                 mock.patch.object(b.vmm, 'cleanup_owned', side_effect=cleanup) as cleanup_mock, \
                 mock.patch.object(b.vmm.poc, 'invoke', side_effect=invoke):
                if callback is None:
                    result = b.vmm.guarded_invoke([], work, {}, 45, 'control')
                    self.assertEqual(result, {'exit': 0})
                    cleanup_mock.assert_not_called()
                else:
                    with self.assertRaisesRegex(RuntimeError, 'pure injected process cancellation'):
                        b.vmm.guarded_invoke([], work, {}, 45, 'control', cancellation_requested=callback)
                    cleanup_mock.assert_called_once()
            return json.loads((work / 'receipts/control-resource-summary.json').read_text())

    def test_monitor_observes_signal_request_and_uses_existing_owned_cleanup(self):
        result = self.guard_fixture(lambda: 'SIGTERM')
        self.assertEqual(result['reason'], 'caller_cancellation_requested')
        self.assertEqual(result['caller_cancellation_request'], 'SIGTERM')
        self.assertTrue(result['thread_closed'])
        self.assertTrue(result['cleanup']['complete'])

    def test_callback_error_fails_closed_through_existing_owned_cleanup(self):
        def error():
            raise ValueError('injected callback failure')
        result = self.guard_fixture(error)
        self.assertEqual(result['reason'], 'caller_cancellation_callback_error')
        self.assertIn('injected callback failure', result['caller_cancellation_callback_error'])
        self.assertTrue(result['cleanup']['complete'])

    def test_default_none_preserves_original_monitor_without_caller_cancellation(self):
        result = self.guard_fixture(None)
        self.assertIsNone(result['reason'])
        self.assertGreater(result['samples'], 0)
        self.assertNotIn('caller_cancellation_request', result)
        self.assertNotIn('caller_cancellation_callback_error', result)


if __name__ == '__main__':
    unittest.main()
