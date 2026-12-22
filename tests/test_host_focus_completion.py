"""Final-delivery receipt failures; synthetic data, never native LAN success."""
import ast
import copy
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('completion_receipt_fixtures', ROOT / 'tests/test_lan_host_focus.py')
T = importlib.util.module_from_spec(spec); spec.loader.exec_module(T)
R = T.module


class CompletionReceiptTests(unittest.TestCase):
    def setUp(self):
        self.original = T.NativeReceiptTests(); self.original.setUp()

    def report(self, role):
        value = self.original.report(role)
        checks = value['checks']
        def take(label):
            row = next(x for x in checks if x['label'] == label); checks.remove(row); return row
        def row(label, detail=''):
            return {'passed': True, 'label': label, 'detail': detail}
        retired = take('actual native audio retires during teardown')
        unchanged = take('runtime source unchanged during observation')
        if role == 'host':
            disconnected = take('real disconnect finally releases driver claim')
            checks.extend([row('real phase message HF_CMD:host:7:DONE'),
                           row('acknowledged client DONE', '7'),
                           row('real phase message HF_RELEASE:7'), disconnected])
        else:
            completed = take('all host lifecycle phases complete')
            owned = take('host lifecycle never evicts driver')
            checks.extend([row('real phase message HF_ACK:7'),
                           row('host confirms DONE receipt before client disconnect',
                               {'command_id': '7', 'acknowledged_command_id': '7'}),
                           completed, owned])
        checks.extend([retired, unchanged])
        return value

    def row(self, report, label):
        return next(x for x in report['checks'] if x['label'] == label)

    def accept(self, report):
        # Both the unchanged full native validator and the additive delivery
        # validator are required. The raw log here is explicitly synthetic.
        self.original.accept(report)
        R.verify_completion(report, report['role'])

    def refuses(self, report):
        with self.assertRaises(ValueError): self.accept(report)

    def test_ordered_host_and_client_completion_pass_synthetic_receipts(self):
        self.accept(self.report('host')); self.accept(self.report('client'))

    def test_queued_ack_then_client_disconnect_is_not_actual_host_receipt(self):
        report = self.report('client')
        report['checks'].remove(self.row(report, 'host confirms DONE receipt before client disconnect'))
        self.refuses(report)

    def test_missing_actual_host_done_ack_rejected(self):
        report = self.report('host')
        report['checks'].remove(self.row(report, 'acknowledged client DONE'))
        self.refuses(report)

    def test_host_release_before_done_ack_rejected(self):
        report = self.report('host'); checks = report['checks']
        release = self.row(report, 'real phase message HF_RELEASE:7'); checks.remove(release)
        checks.insert(checks.index(self.row(report, 'acknowledged client DONE')), release)
        self.refuses(report)

    def test_host_release_for_another_command_rejected(self):
        report = self.report('host')
        self.row(report, 'real phase message HF_RELEASE:7')['label'] = 'real phase message HF_RELEASE:8'
        self.refuses(report)

    def test_host_ack_detail_for_another_command_rejected(self):
        report = self.report('host'); self.row(report, 'acknowledged client DONE')['detail'] = '8'
        self.refuses(report)

    def test_duplicate_done_ack_is_not_an_unambiguous_delivery(self):
        report = self.report('host')
        report['checks'].append(copy.deepcopy(self.row(report, 'acknowledged client DONE')))
        self.refuses(report)

    def test_host_disconnect_before_final_release_rejected(self):
        report = self.report('host'); checks = report['checks']
        disconnected = self.row(report, 'real disconnect finally releases driver claim'); checks.remove(disconnected)
        checks.insert(checks.index(self.row(report, 'real phase message HF_RELEASE:7')), disconnected)
        self.refuses(report)

    def test_client_confirmation_must_match_the_done_ack(self):
        report = self.report('client')
        self.row(report, 'host confirms DONE receipt before client disconnect')['detail']['acknowledged_command_id'] = '6'
        self.refuses(report)

    def test_client_confirmation_before_queued_ack_rejected(self):
        report = self.report('client'); checks = report['checks']
        confirmed = self.row(report, 'host confirms DONE receipt before client disconnect'); checks.remove(confirmed)
        checks.insert(checks.index(self.row(report, 'real phase message HF_ACK:7')), confirmed)
        self.refuses(report)

    def test_client_completion_before_host_confirmation_rejected(self):
        report = self.report('client'); checks = report['checks']
        completed = self.row(report, 'all host lifecycle phases complete'); checks.remove(completed)
        checks.insert(checks.index(self.row(report, 'host confirms DONE receipt before client disconnect')), completed)
        self.refuses(report)

    def test_final_confirmation_cannot_reuse_an_earlier_driving_command(self):
        report = self.report('client')
        self.row(report, 'real phase message HF_ACK:7')['label'] = 'real phase message HF_ACK:1'
        self.row(report, 'host confirms DONE receipt before client disconnect')['detail'] = {
            'command_id': '1', 'acknowledged_command_id': '1'}
        self.refuses(report)

    def test_invalid_final_command_id_rejected(self):
        for bad in ('07', '', True, {'pretend': '7'}):
            with self.subTest(value=bad):
                report = self.report('client')
                self.row(report, 'host confirms DONE receipt before client disconnect')['detail']['command_id'] = bad
                self.refuses(report)

    def test_duplicate_host_confirmation_rejected(self):
        report = self.report('client')
        report['checks'].append(copy.deepcopy(self.row(report, 'host confirms DONE receipt before client disconnect')))
        self.refuses(report)

    def test_complete_delivery_never_hides_original_background_propulsion_failure(self):
        report = self.report('host'); report['observations'][0]['max_abs_throttle'] = 1.0
        self.refuses(report)


class VerificationIntegrationTests(unittest.TestCase):
    def test_controller_checks_final_delivery_after_each_original_peer_validation(self):
        syntax = ast.parse((ROOT / 'tools/test_lan_host_focus.py').read_text())
        main = next(node for node in syntax.body if isinstance(node, ast.FunctionDef) and node.name == 'main')
        peer_loop = next(node for node in ast.walk(main) if isinstance(node, ast.For) and
                         isinstance(node.target, ast.Name) and node.target.id == 'role' and
                         any(isinstance(stmt, ast.Expr) and isinstance(stmt.value, ast.Call) and
                             isinstance(stmt.value.func, ast.Name) and stmt.value.func.id == 'verify_peer'
                             for stmt in node.body))
        calls = [stmt.value for stmt in peer_loop.body if isinstance(stmt, ast.Expr) and isinstance(stmt.value, ast.Call)]
        names = [call.func.id for call in calls if isinstance(call.func, ast.Name)]
        self.assertEqual(names, ['verify_peer', 'verify_completion'])
        completion = next(call for call in calls if isinstance(call.func, ast.Name) and call.func.id == 'verify_completion')
        self.assertEqual([ast.unparse(arg) for arg in completion.args], ['report', 'role'])


if __name__ == '__main__': unittest.main()
