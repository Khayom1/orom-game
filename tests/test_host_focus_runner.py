"""Runner failure paths with small Python processes, never Godot or LAN peers."""
import ast
from contextlib import redirect_stderr, redirect_stdout
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('host_focus_runner',ROOT/'tools/test_lan_host_focus.py')
R=importlib.util.module_from_spec(spec);spec.loader.exec_module(R)


class RunnerContractTests(unittest.TestCase):
    def args(self):return ['--godot','/tmp/engine','--commit','a'*40,'--output','/tmp/new-proof']
    def test_donor_and_local_modes_are_exclusive(self):
        with redirect_stderr(io.StringIO()),self.assertRaises(SystemExit):
            R.parser().parse_args(self.args()+['--prepared-local','--prepared-receipt','/tmp/receipt'])
    def test_missing_input_mode_is_not_a_fallback(self):
        with redirect_stderr(io.StringIO()),self.assertRaises(SystemExit):R.parser().parse_args(self.args())
    def test_donor_mode_remains_available(self):
        a=R.parser().parse_args(self.args()+['--prepared-receipt','/tmp/receipt'])
        self.assertFalse(a.prepared_local);self.assertEqual(a.prepared_receipt,Path('/tmp/receipt'))
    def test_literal_resource_is_the_same_native_fixture(self):
        self.assertEqual(R.QA_RESOURCE,'res://qa/lan_host_focus_peer.gd')
        self.assertEqual((R.PEER_SECONDS,R.RUNNER_SECONDS,R.OUTER_SECONDS),(90,105,120))
    def test_existing_donor_and_native_assertion_validators_are_unmodified(self):
        source=(ROOT/'tools/test_lan_host_focus.py').read_text()
        expected={'input_snapshot':'256f0f05819ab4e62363718b1d5ef01965611ec85c8834f3ca051c9898ed2239',
                  'verify_peer':'710fe10b1294a08ba0dd459f682005a094708d0ac0c8a7baec36c95be64ae6f9'}
        for name,digest in expected.items():
            node=next(n for n in ast.parse(source).body if isinstance(n,ast.FunctionDef) and n.name==name)
            segment=ast.get_source_segment(source,node)
            if name=='verify_peer':
                self.assertEqual(segment.count('    verify_readiness(report, role)\n'),1)
                segment=segment.replace('    verify_readiness(report, role)\n','')
            self.assertEqual(hashlib.sha256(segment.encode()).hexdigest(),digest,name)
    def test_atomic_write_keeps_previous_valid_receipt_on_serialization_error(self):
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/'proof.json';R.write(path,{'passed':False})
            with self.assertRaises(ValueError):R.write(path,{'bad':float('nan')})
            self.assertEqual(json.loads(path.read_text()),{'passed':False})


class ControllerIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.names=['tools/test_lan_host_focus.py','tools/host_focus_inputs.py','qa/lan_host_focus_peer.gd']
        for name in self.names:
            path=self.root/name;path.parent.mkdir(parents=True,exist_ok=True);path.write_text('fixture '+name+'\n')
        subprocess.run(['git','init','-q'],cwd=self.root,check=True,stdout=subprocess.DEVNULL)
        subprocess.run(['git','add','.'],cwd=self.root,check=True)
        subprocess.run(['git','-c','user.name=Synthetic','-c','user.email=synthetic@example.invalid','commit','-qm','synthetic fixture'],cwd=self.root,check=True)
    def snapshot(self):
        with mock.patch.object(R,'ROOT',self.root):return R.controller_snapshot()
    def test_three_exact_tracked_controller_inputs(self):
        result=self.snapshot();self.assertEqual(set(result['files']),set(self.names))
        self.assertEqual(len(result['commit']),40);self.assertEqual(len(result['tree']),40)
    def test_uncommitted_checker_refused(self):
        (self.root/self.names[1]).write_text('changed')
        with self.assertRaises(ValueError):self.snapshot()
    def test_changed_fixture_mode_refused(self):
        (self.root/self.names[2]).chmod(0o755)
        with self.assertRaises(ValueError):self.snapshot()
    def test_controller_leaf_link_refused(self):
        path=self.root/self.names[0];copy=self.root/'duplicate';copy.write_bytes(path.read_bytes());path.unlink();path.symlink_to(copy)
        with self.assertRaises(ValueError):self.snapshot()


class PythonProcessCleanupTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name);self.peers=[]
        self.addCleanup(self.cleanup)
    def cleanup(self):
        if self.peers:R.cleanup_peers(self.peers);self.peers=[]
    def spawn(self,role,code):
        path=self.root/(role+'.log');log=path.open('x')
        command=[sys.executable,'-u','-c',code]
        process=R.register_peer(self.peers,role,command,log,self.root,os.environ.copy())
        end=time.monotonic()+3
        while not path.read_text() and process.poll() is None and time.monotonic()<end:time.sleep(.01)
        self.assertTrue(path.read_text(),'Synthetic child did not become ready')
        return process,path
    def test_registered_child_does_not_inherit_blocked_term(self):
        _,path=self.spawn('mask','import signal,time; print(int(signal.SIGTERM in signal.pthread_sigmask(signal.SIG_BLOCK,set())),flush=True); time.sleep(30)')
        self.assertEqual(path.read_text().strip(),'0','Popen registration leaked the parent signal mask into the child')
    def test_two_term_resistant_groups_are_killed_and_reaped_with_one_shared_bound(self):
        for role in ('host','client'):
            self.spawn(role,'import signal,time; signal.signal(signal.SIGTERM,signal.SIG_IGN); print("ready",flush=True); time.sleep(30)')
        started=time.monotonic();result=R.cleanup_peers(self.peers);self.peers=[]
        self.assertTrue(result['all_reaped']);self.assertTrue(all(r['kill_sent'] and r['returncode']==-signal.SIGKILL for r in result['peers']))
        self.assertLess(time.monotonic()-started,4.8,'Cleanup used serial per-peer timeout instead of the shared bound')
    def test_already_exited_peer_is_reaped_without_timeout(self):
        process,_=self.spawn('done','print("done",flush=True)');process.wait(timeout=3)
        result=R.cleanup_peers(self.peers);self.peers=[]
        self.assertTrue(result['all_reaped']);self.assertFalse(result['peers'][0]['timed_out'])
    def test_cleanup_attempts_second_group_after_first_signal_error(self):
        first,_=self.spawn('first','import time; print("ready",flush=True); time.sleep(30)')
        second,_=self.spawn('second','import time; print("ready",flush=True); time.sleep(30)')
        actual=os.killpg;blocked=[False]
        def fail_once(pid,sig):
            if pid==first.pid and sig==signal.SIGTERM and not blocked[0]:
                blocked[0]=True;raise PermissionError('synthetic denial')
            return actual(pid,sig)
        with mock.patch.object(R.os,'killpg',side_effect=fail_once):result=R.cleanup_peers(self.peers)
        self.peers=[]
        self.assertFalse(result['all_reaped']);self.assertTrue(result['peers'][1]['reaped'])
        self.assertTrue(result['peers'][0]['errors']);self.assertIsNotNone(second.returncode)
    def test_failed_launch_receipt_does_not_lose_process_ownership(self):
        log=(self.root/'failed-proof.log').open('x')
        def fail(_process):raise OSError('synthetic evidence-write failure')
        with self.assertRaises(OSError):
            R.register_peer(self.peers,'host',[sys.executable,'-c','import time; time.sleep(30)'],
                            log,self.root,os.environ.copy(),fail)
        self.assertEqual(len(self.peers),1)
        result=R.cleanup_peers(self.peers);self.peers=[]
        self.assertTrue(result['all_reaped'])


class InterruptedRunnerTests(unittest.TestCase):
    """Mock only integrity input/engine identity; child processes are real Python."""
    def interrupted_run(self,in_popen=False):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);project=root/'project';project.mkdir();out=root/'evidence'
            source={'commit':'a'*40,'tree':'b'*40,'files':{n:{'sha256':'c'*64} for n in R.SOURCES}}
            source['files'][R.QA_RESOURCE.removeprefix('res://')]={'sha256':'c'*64}
            controller={'commit':'a'*40,'tree':'b'*40,'files':{}}
            original=R.register_peer;actual_popen=subprocess.Popen;spawned=[];old_term=signal.getsignal(signal.SIGTERM)
            def popen(command,**kwargs):
                process=actual_popen(command,**kwargs);spawned.append(process)
                if in_popen:os.kill(os.getpid(),signal.SIGTERM)
                return process
            def launch(peers,role,command,log,cwd,env,on_registered=None):
                process=original(peers,role,[sys.executable,'-u','-c','import time; print("synthetic child",flush=True); time.sleep(30)'],log,cwd,env,on_registered)
                if not in_popen:os.kill(os.getpid(),signal.SIGTERM)
                return process
            def hashing(path):return R.ENGINE if Path(path).name=='engine' else 'c'*64
            with mock.patch.object(R,'sha',side_effect=hashing),mock.patch.object(R,'controller_snapshot',return_value=controller),\
                 mock.patch.object(R,'source_snapshot',return_value=source) as source_call,\
                 mock.patch.object(R,'input_snapshot',return_value={'files':{}}),mock.patch.object(R,'register_peer',side_effect=launch),\
                 mock.patch.object(R.subprocess,'Popen',side_effect=popen),\
                 redirect_stdout(io.StringIO()):
                status=R.main(['--godot',str(root/'engine'),'--project',str(project),'--commit','a'*40,
                               '--prepared-receipt',str(root/'fake-receipt'),'--output',str(out)])
            proof=json.loads((out/'proof.json').read_text())
            self.assertEqual(status,1);self.assertFalse(proof['passed']);self.assertTrue(proof['interrupted'])
            self.assertTrue(proof['native_started']);self.assertTrue(proof['cleanup_summary']['all_reaped'])
            self.assertEqual(len(proof['cleanup']),1);self.assertEqual(proof['cleanup'][0]['role'],'host')
            self.assertEqual(len(proof['launches']),1);self.assertEqual(proof['launches'][0]['pid'],spawned[0].pid)
            self.assertIn('Outer signal',proof['failure']);self.assertIn('Not attempted',proof['post_integrity'])
            self.assertEqual(source_call.call_count,1,'Interrupted runner must prioritize cleanup over a second large hash pass')
            self.assertIsNotNone(spawned[0].returncode);self.assertEqual(signal.getsignal(signal.SIGTERM),old_term)
    def test_outer_term_during_first_launch_preserves_partial_receipt_and_reaps(self):self.interrupted_run()
    def test_signal_between_popen_and_registration_is_delivered_only_after_owned_receipt(self):self.interrupted_run(in_popen=True)


if __name__=='__main__':unittest.main()
