"""Sequencing attacks against synthetic receipts; no native success is implied."""
import importlib.util
from pathlib import Path
import re
import unittest

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('ready_receipt_fixtures',ROOT/'tests/test_lan_host_focus.py')
T=importlib.util.module_from_spec(spec);spec.loader.exec_module(T)
R=T.module


class ReadyDriverReceiptTests(unittest.TestCase):
    def setUp(self):
        self.fixture=T.NativeReceiptTests();self.fixture.setUp()
    def report(self,role='client'):return self.fixture.report(role)
    def row(self,r,label):return next(x for x in r['checks'] if x['label']==label)
    def ready(self,r):return self.row(r,'client input owns driver after boarding')['detail']
    def key(self,r):return self.row(r,'actual W key reaches normal driver controls')['detail']
    def refuses(self,r):
        with self.assertRaises(ValueError):self.fixture.accept(r)
    def test_actual_ready_state_and_three_real_key_challenges_are_required(self):
        self.fixture.accept(self.report());self.fixture.accept(self.report('host'))
    def test_host_drive_before_ready_ack_rejected_even_if_later_throttle_passes(self):
        r=self.report('host');checks=r['checks'];ready=self.row(r,'client ready for driver input acknowledged');checks.remove(ready)
        checks.insert(checks.index(self.row(r,'fresh authorized foreground packet drives initial')),ready);self.refuses(r)
    def test_missing_ready_ack_is_not_authoritative_seat_readiness(self):
        r=self.report('host');r['checks'].remove(self.row(r,'client ready for driver input acknowledged'));self.refuses(r)
    def test_client_ready_while_boarding_rejected(self):
        r=self.report();self.ready(r)['transition']=True;self.refuses(r)
    def test_disabled_input_cannot_ack_ready(self):
        r=self.report();self.ready(r)['enabled']=False;self.refuses(r)
    def test_nonvehicle_input_cannot_ack_ready(self):
        r=self.report();self.ready(r)['vehicle_mode']=False;self.refuses(r)
    def test_passenger_input_cannot_ack_ready(self):
        r=self.report();self.ready(r)['driver_controls']=False;self.ready(r)['seat']=1;self.refuses(r)
    def test_phone_focus_is_not_driver_input(self):
        r=self.report();self.ready(r)['phone_focus']=True;self.refuses(r)
    def test_missing_observed_state_rejected(self):
        r=self.report();self.row(r,'client input owns driver after boarding')['detail']={};self.refuses(r)
    def test_ready_ack_cannot_precede_real_state_observation(self):
        r=self.report();ack=self.row(r,'real phase message HF_ACK:READY_DRIVER');r['checks'].remove(ack);r['checks'].insert(0,ack);self.refuses(r)
    def test_key_before_ready_ack_rejected(self):
        r=self.report();key=self.row(r,'actual W key reaches normal driver controls');r['checks'].remove(key);r['checks'].insert(0,key);self.refuses(r)
    def test_zero_gas_receipt_matches_failed_original_precondition_and_is_refused(self):
        r=self.report();self.key(r)['throttle']=0.;self.refuses(r)
    def test_direct_gas_without_captured_keyboard_is_refused(self):
        r=self.report();self.key(r)['keyboard_w']=False;self.refuses(r)
    def test_braking_is_not_a_real_drive_challenge(self):
        r=self.report();self.key(r)['brake']=1.;self.refuses(r)
    def test_missing_later_key_challenge_is_refused(self):
        r=self.report();r['checks'].remove(self.row(r,'actual W key reaches normal driver controls'));self.refuses(r)
    def test_reused_command_is_not_three_distinct_challenges(self):
        r=self.report()
        for row in r['checks']:
            if row['label']=='actual W key reaches normal driver controls':row['detail']['command_id']='1'
        self.refuses(r)
    def test_nonnumeric_or_ambiguous_command_id_refused(self):
        for command in ('01','',True,{'forged':1}):
            with self.subTest(command=command):
                r=self.report();self.key(r)['command_id']=command;self.refuses(r)
    def test_nonfinite_key_measurement_is_refused(self):
        r=self.report();self.key(r)['throttle']=float('nan');self.refuses(r)


class NativeFixtureScopeTests(unittest.TestCase):
    def setUp(self):self.source=(ROOT/'qa/lan_host_focus_peer.gd').read_text()
    def body(self,name):return self.source.split('func '+name+'(',1)[1].split('\nfunc ',1)[0]
    def test_original_native_bounds_and_input_route_preserved(self):
        self.assertIn('const PEER_LIMIT_MS:=90000',self.source)
        self.assertRegex(self.body('host_run'),r'acknowledgments\.has\("READY_DRIVER"\),20\)')
        self.assertRegex(self.body('client_run'),r'not game\.controls\.phone_focus,15\)')
        self.assertIn('done,45',self.body('client_run'))
        self.assertIn('Input.parse_input_event(event);Input.flush_buffered_events()',self.body('key'))
        self.assertNotRegex(self.source,r'(?m)^\s*(?:game\.controls\.keyboard_keys\[.*\]|car\.throttle|car\.brake_input)\s*=')
        self.assertNotIn('set_drive_input(',self.source)
        self.assertNotIn('_update_remote_control_watchdog',self.source)
    def test_client_ready_send_follows_existing_boarding_wait(self):
        body=self.body('client_run')
        self.assertLess(body.index('actual authoritative entry completes'),body.index('client input owns driver after boarding'))
        self.assertLess(body.index('client input owns driver after boarding'),body.index('HF_ACK:READY_DRIVER'))
        self.assertLess(self.body('host_run').index('READY_DRIVER'),self.body('host_run').index('drive("initial")'))


if __name__=='__main__':unittest.main()
