#!/usr/bin/env python3
"""Portable LR103 staged-file/refusal/fixture-logic controls. No engine, sockets or runtime launch."""
import argparse
from copy import deepcopy
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
import prepare_fixture as h
ARGS=None


def functions(source):
    return {m[1]:m[0] for m in re.finditer(r"(?m)^func (\w+)\(.*?(?=^func |\Z)",source,re.S|re.M)}


def example(**kw):
    row={"schema":"orom.lr103.lan-loopback-result/1","fixture":h.FIXTURE,
         "base":h.BASE,"lobby_release":h.RELEASE,"source_guarded":True,
         "scope":"single_process_real_loopback","engine_processes":1,"device_count":0,"failures":[],
         "cases":[{"id":n,"ok":True} for n in h.CASES],
         "gameplay_verified":False,"physical_device_verified":False,"external_network":False}
    row.update(kw)
    return row


def wire(row):return b"Godot fixture banner\n"+h.RESULT.encode()+h.canon(row).replace(b"\n",b" ")+b"\n"


class ReferenceRoom:
    """Independent finite roster expectations, not native ENet evidence."""
    def __init__(self):
        self.roster={1:False};self.epoch=1;self.revision=1;self.votes=set();self.pending=None
        self.receipt=None;self.gameplay=False;self.closed=False

    def join(self,actor):
        if len(self.roster)>=4 or self.pending or self.closed or actor in self.roster or actor<2:
            return False
        self.roster[actor]=False
        self.changed()
        return True

    def changed(self):
        self.revision+=1;self.epoch+=1
        self.roster={i:False for i in self.roster}

    def ready(self,actor,epoch):
        if epoch!=self.epoch or actor not in self.roster or self.closed or self.pending:
            return False
        if not self.roster[actor]:
            self.roster[actor]=True
            self.revision+=1
        return True

    def prepare(self,actor):
        if actor!=1 or self.pending or self.closed or len(self.roster)<2 or not all(self.roster.values()):
            return False
        self.revision+=1
        self.pending=(self.epoch,self.revision,tuple(sorted(self.roster)))
        return True

    def ack(self,actor,exact):
        if not self.pending or self.closed or actor<2 or actor in self.votes or exact!=self.pending or actor not in self.roster:
            return False
        self.votes.add(actor)
        if self.votes==set(self.roster)-{1}:
            self.receipt=self.pending
        return True

    def leave(self,actor):
        if actor not in self.roster or actor==1:
            return False
        self.roster.pop(actor)
        self.changed()
        if self.pending:
            self.closed=True;self.pending=None;self.receipt=None
        return True


class SourceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=h.dependencies(ARGS.stock,ARGS.lan)
        cls.script=(ROOT/h.SCRIPT).read_bytes()
        cls.src=cls.script.decode()
        cls.parts=functions(cls.src)
        cls.receipt=h.fixture_receipt(cls.data,cls.script)
        cls.manifest=h.delegated_manifest(cls.receipt)

    def test_immutable_guard_copies_exact_sources_and_script_only(self):
        self.assertEqual(h.quiet_json((ROOT/"launcher-case.json").read_bytes()),self.manifest)
        self.assertEqual(len(self.data),7)
        pins=dict(re.findall(r'"(game/[^"]+\.gd)": "([0-9a-f]{64})"',self.src))
        self.assertEqual(pins,{k:h.fp(v)[2] for k,v in self.data.items()})
        with tempfile.TemporaryDirectory(prefix="orom-lr103-stage-") as tmp:
            root=Path(tmp)/"inputs"
            self.assertEqual(h.stage(root,self.data,self.script,self.receipt,self.manifest),root)
            files={str(p.relative_to(root)) for p in root.rglob("*") if p.is_file()}
            self.assertEqual(files,set(self.data)|{h.SCRIPT,"SOURCE-ONLY-INPUTS.json","DELEGATED-LAUNCHER-CONTRACT.json"})
            self.assertFalse((root/"project.godot").exists())
            self.assertFalse(any(p.name.startswith(".orom") for p in root.rglob("*")))
            for k,v in self.data.items():
                self.assertEqual((root/k).read_bytes(),v)
            self.assertEqual((root/h.SCRIPT).read_bytes(),self.script)
            with self.assertRaises(ValueError):h.stage(root,self.data,self.script,self.receipt,self.manifest)

    def test_one_central_launch_authority_and_fixed_short_budgets(self):
        d=self.manifest
        for k in ("allow_egress","allow_external_targets","allow_wifi_or_broadcast",
                  "allow_existing_user_data","allow_engine_download","allow_main_scene"):
            self.assertIs(d[k],False,k)
        self.assertEqual(d["authority"],"existing LR103 checkpoint-native exclusive launcher only")
        self.assertEqual(d["argv_script"],h.SCRIPT)
        self.assertEqual(d["user_arguments"],["full-v1"])
        self.assertEqual((d["engine_processes"],d["scenario_max_loopback_contexts"],d["inner_budget_ms"],d["outer_timeout_seconds"]),
                         (1,5,65000,85))
        self.assertIn("OROM_CHECKPOINT_NATIVE_FIXTURE_NONCE",self.parts["_guard_source"])
        self.assertIn("dir.is_link(item)",self.parts["_guard_source"])
        self.assertIn('dir.get_next().is_empty()',self.parts["_guard_source"])
        self.assertLess(self.parts["_run"].index("_guard_source()"),self.parts["_run"].index("load(GROUP_SCRIPT)"))
        self.assertLess(self.parts["_run"].index("load(GROUP_SCRIPT)"),self.parts["_run"].index("multiplayer_poll = false"))
        self.assertFalse(re.search(r"OS\.execute|create_process|HTTPRequest|TCPServer|open_uri|set_dest_address",self.src))
        self.assertEqual(self.manifest["project_overrides"]["debug/file_logging/enable_file_logging.pc"],False)

    def test_exact_fixture_protocol_is_real_enet_not_fake_socket_or_stock_world(self):
        source=self.data["game/lr099/lan_group_session.gd"].decode()
        for k in ("_group_ready_rpc","group_join_manual","group_reconnect","group_host","group_start",
                  "lobby_view","group_set_ready"):
            self.assertRegex(source,r"\nfunc "+k+r"\(")
        self.assertIn("SceneMultiplayer.new()",self.parts["_new_peer"])
        self.assertRegex(self.parts["_new_peer"],r"set_multiplayer\(e.api,e.branch.get_path\(\)\)")
        self.assertIn('e.lobby.name = "LAN"',self.parts["_new_peer"])
        self.assertIn("e.api.poll()",self.parts["_step"])
        self.assertIn('allocator.bind(0,LOOPBACK,4096)',self.parts["_ephemeral_loopback_port"])
        self.assertIn('group_host("Мизбон",LOOPBACK,port,false)',self.parts["_open_host"])
        self.assertEqual(self.src.count('const LOOPBACK := "127.0.0.1"'),1)
        for k in ("group_discover","start_advertising","create_client","create_server","change_scene_to_",
                  "Main.new","ProductWorld.new","WorldSave.new"):
            self.assertNotIn(k,self.src)
        self.assertIn('publish_world_state',self.parts["_assert_no_gameplay"])
        self.assertIn('publish_player_state',self.parts["_assert_no_gameplay"])
        self.assertIn('world_state.is_empty()',self.parts["_assert_no_gameplay"])
        self.assertIn('and not e.lobby.profile_id.is_empty()',self.parts["_new_peer"])

    def test_real_native_cases_require_true_observations_not_only_returns(self):
        stale=self.parts["_case_stale_rejoin"]
        self.assertIn("_group_ready_rpc.rpc_id",stale)
        self.assertIn('host.lobby._rate.get(rate_key,-1))>old_rate',stale)
        self.assertIn('host.lobby.lobby_view()["revision"]==r["revision"]',stale)
        self.assertIn('now["generation"]>old["generation"]',stale)
        fifth=self.parts["_case_capacity"]
        self.assertIn("request",self.parts["_join"])
        self.assertIn("group_join_manual(LOOPBACK,port",fifth)
        self.assertIn("not fifth.lobby_seen",fifth)
        self.assertIn("_everyone_count(group,4)",fifth)
        ack=self.parts["_case_ack_interrupt"]
        self.assertLess(ack.index("delayed.poll_paused = true"),ack.index("start_votes.size()==1"))
        self.assertLess(ack.index("start_votes.size()==1"),ack.index("delayed.poll_paused = false"))
        self.assertIn('source_start_party_lost',ack)
        self.assertIn('source_start_vote_timeout',ack)
        self.assertIn('host.holds==0 and first.holds==0 and delayed.holds==0',ack)
        for token in ("not delayed.lobby._client_ack_sent","delayed.lobby._enet==null",
                      "delayed.lobby._ui_route_token==consumed_route",
                      "delayed.lobby._route_revision==original_route_revision+2",
                      "delayed.lobby._enet==original_transport"):
            self.assertIn(token,ack)
            self.assertLess(ack.index(token),ack.index('var reason :='))
        self.assertIn("_all_cases_passed()",self.parts["_run"])
        self.assertIn('if row.get("ok") != true:',self.parts["_all_cases_passed"])
        self.assertIn('and h.lobby._lobby.start_votes.size()==wanted-1', self.parts["_held_success"])

    def test_wrong_cut_and_substituted_input_and_output_roots_refused(self):
        with tempfile.TemporaryDirectory(prefix="orom-lr103-refuse-") as tmp:
            root=Path(tmp)
            bad=root/"wrong"
            path="game/lan_session.gd"
            candidate=bad/path
            candidate.parent.mkdir(parents=True)
            candidate.write_bytes(b"changed")
            with self.assertRaises(ValueError):h.dependencies(bad,ARGS.lan)
            candidate.unlink()
            candidate.symlink_to(ARGS.stock/path)
            with self.assertRaises(ValueError):h.dependencies(bad,ARGS.lan)
            char=bytearray(self.data[path]);char[-1]^=1
            candidate.unlink()
            candidate.write_bytes(char)
            with self.assertRaises(ValueError):h.dependencies(bad,ARGS.lan)
            occupied=root/"occupied";occupied.mkdir(mode=0o700)
            (occupied/"old-user-file.txt").write_text("synthetic")
            with self.assertRaises(ValueError):h.private_child(occupied/"payload")
            wide=root/"wide";wide.mkdir(mode=0o755)
            with self.assertRaises(ValueError):h.private_child(wide/"payload")
            alias=root/"alias";alias.symlink_to(wide)
            with self.assertRaises(ValueError):h.private_child(alias/"payload")
            checkpoint=root/"actual";checkpoint.mkdir(mode=0o700)
            (checkpoint/"project.godot").write_text("synthetic")
            with self.assertRaises(ValueError):h.private_child(checkpoint/"payload")
            with self.assertRaises(ValueError):h.dependencies(ARGS.stock,ARGS.stock)

    def test_structured_result_refuses_fake_scope_or_misordered_cases(self):
        pass_wire=wire(example())
        good=h.unauthenticated_report(pass_wire)
        self.assertEqual(good,{"reported_complete":True,"observed_cases":5,
                                "native_acceptance":False,"launcher_receipt_required":True})
        got=h.unauthenticated_report(wire(example(source_guarded=False,cases=[],failures=["launcher_or_source_guard_refused"])))
        self.assertFalse(got["reported_complete"])
        got=h.unauthenticated_report(wire(example(cases=[{"id":h.CASES[0],"ok":False}],failures=["example_failed"])))
        self.assertFalse(got["reported_complete"])
        late=example()
        late["cases"][-1]["ok"]=False
        self.assertFalse(h.unauthenticated_report(wire(late))["reported_complete"])
        for data in (b"",b"short",b"x"*49153,pass_wire+pass_wire,pass_wire+b"\xff",
                    wire(example(engine_processes=True)),wire(example(engine_processes=5)),
                    wire(example(device_count=2)),wire(example(external_network=True)),
                    wire(example(gameplay_verified=True)),wire(example(physical_device_verified=True)),
                    wire(example(fixture="other")),wire(example(base="f"*40)),wire(example(lobby_release="a"*40)),
                    wire(example(source_guarded=False)),wire(example(unexpected=True)),
                    wire(example(cases=[{"id":h.CASES[1],"ok":True}])),
                    wire(example(cases=[{"id":h.CASES[0],"ok":False},{"id":h.CASES[1],"ok":True}],failures=["early"])),
                    wire(example(cases=[{"id":h.CASES[0],"ok":True}])),
                    pass_wire.replace(b'"engine_processes": 1',b'"engine_processes": 2, "engine_processes": 1')):
            with self.subTest(length=len(data),previous=data[:24]):
                with self.assertRaises((ValueError,UnicodeDecodeError)):h.unauthenticated_report(data)

    def test_requested_cohort_table_and_partial_ack_reference(self):
        for n in range(2,5):
            r=ReferenceRoom()
            for q in range(2,n+1):self.assertTrue(r.join(q))
            self.assertFalse(r.prepare(1))
            if n==4:self.assertFalse(r.join(5))
            for q in range(1,n+1):self.assertTrue(r.ready(q,r.epoch))
            self.assertFalse(r.prepare(2))
            self.assertTrue(r.prepare(1))
            for q in range(2,n+1):
                self.assertTrue(r.ack(q,r.pending))
                self.assertEqual(r.receipt is not None,q==n)
                self.assertFalse(r.gameplay)
        r=ReferenceRoom()
        self.assertTrue(r.join(2))
        old=r.epoch
        self.assertTrue(r.ready(2,old))
        self.assertTrue(r.join(3))
        rev=r.revision
        self.assertFalse(r.ready(2,old))
        self.assertEqual(rev,r.revision)
        self.assertTrue(r.leave(2))
        self.assertTrue(r.join(2))
        self.assertFalse(any(r.roster.values()))
        for q in (1,2,3):self.assertTrue(r.ready(q,r.epoch))
        self.assertTrue(r.prepare(1))
        old_start=deepcopy(r.pending)
        self.assertTrue(r.ack(2,old_start))
        self.assertIsNone(r.receipt)
        self.assertTrue(r.leave(3))
        self.assertFalse(r.ack(3,old_start))
        self.assertIsNone(r.receipt)
        self.assertFalse(r.gameplay)

    def test_godotstandalone_syntax_without_launch_when_parser_provisioned(self):
        if ARGS.parser_dir is None:
            self.skipTest("existing standalone parser not provided")
        e=os.environ|{"PYTHONPATH":str(ARGS.parser_dir),"PYTHONDONTWRITEBYTECODE":"1"}
        with tempfile.TemporaryDirectory(prefix="orom-lr103-parser-") as t:
            files=[]
            for name,raw in {**self.data,h.SCRIPT:self.script}.items():
                f=Path(t)/Path(name).name
                f.write_bytes(raw);files.append(str(f))
            sync=subprocess.run([sys.executable,"-B",str(ARGS.parser_dir/"bin/gdparse"),*files],
                                env=e,check=False,timeout=30,capture_output=True)
            self.assertEqual(sync.returncode,0,sync.stderr.decode())


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--stock",type=Path,required=True)
    p.add_argument("--lan",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path)
    ARGS=p.parse_args()
    unittest.main(argv=[__file__],verbosity=2)
