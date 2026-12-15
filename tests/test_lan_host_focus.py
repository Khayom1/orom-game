"""Synthetic receipt attacks only; these tests are not native LAN evidence."""
import copy
import importlib.util
import json
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('host_focus',ROOT/'tools/test_lan_host_focus.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)


class NativeReceiptTests(unittest.TestCase):
    def setUp(self):
        self.sources={name:'a'*64 for name in module.SOURCES}
        self.script='b'*64
        self.common=['full production world retains60Hz physics',
                     'actual native audio retires during teardown','runtime source unchanged during observation']

    def report(self,role='host'):
        labels=list(self.common)
        if role=='host':
            labels += ['client ready for driver input acknowledged',
                       'real phase message HF_CMD:host:1:DRIVE',
                       'fresh authorized foreground packet drives initial',
                       'fresh authorized foreground packet drives after-first-release',
                       'fresh authorized foreground packet drives after-second-release',
                       'original foreground550ms watchdog still brakes silence',
                       'background tests never disconnect or revoke ownership',
                       'real disconnect finally releases driver claim']
        else:
            labels += ['client input owns driver after boarding','real phase message HF_ACK:READY_DRIVER',
                       'actual W key reaches normal driver controls','actual W key reaches normal driver controls',
                       'actual W key reaches normal driver controls',
                       'actual client connects over loopback','client uses actual driver door',
                       'client ownership matches correct fleet seat','all host lifecycle phases complete',
                       'host lifecycle never evicts driver']
        result={'schema':'orom-lan-host-focus-v1','role':role,'complete':True,'passed':True,
                'checks':[{'passed':True,'label':label,'detail':''} for label in labels],
                'source_before':dict(self.sources),'source_after':dict(self.sources),
                'script_sha256':self.script,'engine':{'major':4,'minor':6,'patch':3,'build':'official','hash':module.ENGINE_BUILD},
                'observations':[],'received_controls':[]}
        if role=='client':
            command=0
            for row in result['checks']:
                if row['label']=='client input owns driver after boarding':
                    row['detail']={'transition':False,'enabled':True,'vehicle_mode':True,'driver_controls':True,'phone_focus':False,'seat':0}
                elif row['label']=='actual W key reaches normal driver controls':
                    command+=1;row['detail']={'command_id':str(command),'keyboard_w':True,'throttle':1.,'brake':0.}
        count=0
        if role=='host':
            for phase in module.PHASES:
                blocked='no-packet' not in phase
                end=count+(1 if blocked else 0)
                if blocked:result['received_controls'].append({'id':2,'gas':.8,'steer':0.,'brake':0.,'wall_ms':100+count})
                result['observations'].append({'phase':phase,'blocked':blocked,'product_paused':blocked,
                    'app_paused':phase in ('app-paused','focused-but-paused'),
                    'app_focused':phase not in ('focus-out','resumed-but-unfocused'),
                    'frames':10,'peer':2,'owner':2,'stamp_before':50,'stamp_after':50,
                    'max_abs_throttle':0.,'minimum_brake':1.,'received_before':count,'received_after':end})
                count=end
        return result

    def log(self,report):
        return 'Godot Engine v4.6.3.stable.official.7d41c59c4\n'+''.join(
            'OROM_HOST_FOCUS_CHECK '+json.dumps(row)+'\n' for row in report['checks'])+'OROM_HOST_FOCUS_PEER_OK\n'

    def accept(self,report,log=None):
        module.verify_peer(report,self.log(report) if log is None else log,report['role'],self.script,self.sources)

    def reject(self,mutator):
        report=self.report();mutator(report)
        with self.assertRaises(ValueError):self.accept(report)

    def test_synthetic_complete_host(self):self.accept(self.report())
    def test_synthetic_complete_client(self):self.accept(self.report('client'))
    def test_partial_report_rejected(self):self.reject(lambda r:r.update(complete=False))
    def test_failed_assertion_cannot_hide_under_passed(self):self.reject(lambda r:r['checks'][0].update(passed=False))
    def test_missing_lifecycle_phase_rejected(self):self.reject(lambda r:r['observations'].pop())
    def test_wrong_packet_owner_rejected(self):self.reject(lambda r:r['received_controls'][0].update(id=1))
    def test_zero_gas_packet_is_not_a_propulsion_challenge(self):self.reject(lambda r:r['received_controls'][0].update(gas=0.))
    def test_ownership_revocation_rejected(self):self.reject(lambda r:r['observations'][0].update(owner=0))
    def test_blocked_timestamp_refresh_rejected(self):self.reject(lambda r:r['observations'][0].update(stamp_after=51))
    def test_missing_timestamp_pair_rejected(self):
        def alter(r):
            r['observations'][0].pop('stamp_before');r['observations'][0].pop('stamp_after')
        self.reject(alter)
    def test_blocked_throttle_rejected(self):self.reject(lambda r:r['observations'][0].update(max_abs_throttle=.2))
    def test_coasting_in_background_rejected(self):self.reject(lambda r:r['observations'][0].update(minimum_brake=.5))
    def test_nan_throttle_rejected(self):self.reject(lambda r:r['observations'][0].update(max_abs_throttle=float('nan')))
    def test_boolean_brake_rejected(self):self.reject(lambda r:r['observations'][0].update(minimum_brake=True))
    def test_quiet_interval_with_new_packet_rejected(self):self.reject(lambda r:r['observations'][2].update(received_after=3))
    def test_partial_release_flag_lie_rejected(self):self.reject(lambda r:r['observations'][1].update(app_focused=True))
    def test_wrong_native_source_rejected(self):self.reject(lambda r:r['source_after'].update({'game/product_world.gd':'c'*64}))
    def test_wrong_fixture_rejected(self):self.reject(lambda r:r.update(script_sha256='c'*64))
    def test_wrong_engine_build_rejected(self):self.reject(lambda r:r['engine'].update(hash='c'*40))
    def test_missing_watchdog_assertion_rejected(self):self.reject(lambda r:r.update(checks=[x for x in r['checks'] if '550ms' not in x['label']]))
    def test_empty_actual_packets_rejected(self):self.reject(lambda r:r.update(received_controls=[]))
    def test_native_error_after_marker_rejected(self):
        r=self.report()
        with self.assertRaises(ValueError):self.accept(r,self.log(r)+'ERROR: resources still in use\n')
    def test_raw_report_disagreement_rejected(self):
        r=self.report();log=self.log(r);r['checks'][0]['detail']='changed after emission'
        with self.assertRaises(ValueError):self.accept(r,log)
    def test_missing_raw_assertion_rejected(self):
        r=self.report();lines=self.log(r).splitlines();lines.pop(1)
        with self.assertRaises(ValueError):self.accept(r,'\n'.join(lines))
    def test_duplicate_success_marker_rejected(self):
        r=self.report()
        with self.assertRaises(ValueError):self.accept(r,self.log(r)+'OROM_HOST_FOCUS_PEER_OK\n')


if __name__=='__main__':unittest.main()
