#!/usr/bin/env python3
"""Independent incremental review for passive school v1.3. Synthetic inputs only."""
import hashlib
import json
from pathlib import Path
import re
import sys
from types import ModuleType

ROOT = Path(__file__).absolute().parent.parent
AUTH = ROOT / "orom-lr116-school-v1.3"
PREV = ROOT / "orom-lr116-school-v1.2-continue-peer"
SCOPE = {
    "author_manifest": "30980fa08475d5065875dead0832bc5e77afefa4950c504177f910c2d7e0e470",
    "author_sums": "e36b9226b98966740edfff490bf6ca6d4970cfb40673bb3b0d8fadf244831c26",
    "author_fixture": "ee1a5bd658d62beb0e64fc1f7dad1b1701323a851214ca2831b43de30c81682c",
    "author_replay": "6a1320201b7960c11ede1f2e036d55b1d79fa612537429c18d8cc23b0c807c2e",
    "v12_peer_sums": "873f0e2426716c5ca39c9e3aa0c59259ee86d51c867be5b10dee9f8a96040596",
    "v12_peer_bridge": "533d2ed8f67cdeac243d90f211fc0862a8cde7ce4087acb78b6b98e057ecb826",
    "v12_peer_evidence": "57350eb8aae269271a7a02efcf14f31dbdf4339d8377288c8fa3f5213aef1f25",
}


def check(value, reason):
    if not value:
        raise ValueError(reason)


def exact(path, pin):
    check(path.resolve() == path and path.is_file() and path.stat().st_size < 1024*1024, "file scope")
    b = path.read_bytes()
    check(hashlib.sha256(b).hexdigest() == pin, path.name)
    return b


def read_tree(folder, pin, count):
    items = {}
    for line in exact(folder/"SHA256SUMS", pin).decode().splitlines():
        digest, name = line.split("  ",1)
        check(name not in items and ".." not in name and not Path(name).is_absolute(), "manifest path")
        items[name] = exact(folder/name, digest)
    check(len(items) == count, "manifest count")
    return items


peer = read_tree(PREV, SCOPE["v12_peer_sums"], 3)
p = ModuleType("prior_independent_observer")
p.__file__ = str(PREV/"review_school_passive.py")
sys.modules[p.__name__] = p
exec(compile(exact(Path(p.__file__), SCOPE["v12_peer_bridge"]), p.__file__, "exec"), vars(p))


def fixed_inputs():
    article = read_tree(AUTH, SCOPE["author_sums"], 6)
    manifest = json.loads(exact(AUTH/"freeze-manifest.json", SCOPE["author_manifest"]))
    check(set(manifest["source_files"]) == set(article) - {"freeze-manifest.json"}, "fixture set")
    for name, row in manifest["source_files"].items():
        check(p.sha(article[name]) == row["sha256"] and len(article[name]) == row["bytes"], name)
    check(p.sha(article[p.NAME]) == SCOPE["author_fixture"] and
          p.sha(article["source-replay.json"]) == SCOPE["author_replay"], "wrong version")
    check(p.sha(peer["independent-school-v1.2.json"]) == SCOPE["v12_peer_evidence"] and
          manifest["predecessor_v1_2_independent_peer"]["replay"] == SCOPE["v12_peer_evidence"], "wrong lineage")
    check(manifest["native_engine_started"] is False and
          all(v is False for v in json.loads(article["handoff.NON_RUNNABLE.json"])["actual_capabilities"].values()),
          "non-passive handoff")
    vs, raw = p.load_inputs()
    ls, bs = p.source_contract(vs,raw)
    vs["1.3"] = article[p.NAME].decode()
    a, b = vs["1.2"], vs["1.3"]
    fields = lambda text: set(re.findall(r"(?m)^static func (\w+)\(",text))
    check(fields(b) == fields(a) | {"_current_fixture_names"}, "function delta")
    for name in fields(a) - {"_context","_reservation_bound","_new_reservation_current"}:
        check(p.body(a,name) == p.body(b,name), name + " changed")
    # Remove the added helper, its call and strictly the lease-stamp splice.
    restored = b[:b.index("# One extra bounded snapshot")] + b[b.index("static func _new_reservation_current"):]
    restored = restored.replace('\t\tand _current_fixture_names(lease,pin) \\\n',"")
    restored = restored.replace('\tvar lease_stamp: Dictionary = lease_row.duplicate(true)\n',"")
    restored = restored.replace(' \\\n\t\tor not _same_fields(lease.get("record"),lease_stamp,true) or Engine.get_physics_frames()!=tick:',
                                ' or Engine.get_physics_frames()!=tick:')
    restored = restored.replace('"pin":pin,"lease_stamp":lease_stamp,"release":release','"pin":pin,"release":release')
    check(restored == a, "unrelated v1.3 delta")
    helper = p.body(b,"_current_fixture_names")
    check(helper.count('lease.call("_names")') == helper.count('lease.call("_roots_valid")') == 1 and
          helper.index('lease.call("_roots_valid")') < helper.index('lease.call("_names")') < helper.index("for name:") and
          'name=="orom.cfg" or name==base or name.begins_with(base+".")' in helper, "joint names")
    check("OS.get_user_data_dir()" in p.body(ls,"_roots_valid") and
          "directory.include_hidden=true" in p.body(ls,"_names") and 'count>128' in p.body(ls,"_names"), "root/names")
    return vs,raw,ls,bs


class Row(dict):
    @property
    def project_root(self):
        return self["project_root"]
    @property
    def expires_unix(self):
        return self["expires_unix"]


class Current(p.Run):
    def __init__(self, fixed, number=4, epoch=6):
        super().__init__(fixed, "1.3", number, epoch)
        # Ordinary mapping with properties for the translated lease body,
        # now also deep-copyable for the new exact record snapshot.
        self.record = Row(self.record)
        self.lease.record = self.lenvironment["record"] = self.record
        self.trace_env(self.env,"_current_fixture_names")
        self.lease._roots_valid = self.root_snapshot
        self.lease._names = self.lenvironment["_names"]
        self.root_count = 0
        self.root_ok = True
        self.joint = 0
        self.original = self.lease._names
        self.overlay = lambda i, names:names
        self.lease._names = self.joint_names

    def root_snapshot(self):
        self.root_count += 1
        self.trace.append("root_snapshot")
        return self.root_ok

    def joint_names(self):
        self.joint += 1
        return self.overlay(self.joint, self.original())


def successful(fixed):
    d=Current(fixed)
    saved=p.wire([d.pin,d.receiver._pin,d.broker._storage,d.receiver._storage,d.record,d.names])
    d.expect(p.OK,33,68)
    check(saved==p.wire([d.pin,d.receiver._pin,d.broker._storage,d.receiver._storage,d.record,d.names]), "owner write")
    one=["_reservation_bound","inspect","alive","_names","storage","alive","_names","_names","_selected_names",
         "_current_fixture_names","root_snapshot","_names","_reservation_bound","_both"]
    shallow=["_context"]+one
    deep=["_exact_files","_context/deep"]+one
    full=deep+(shallow+["_local_flat","intersect"]+shallow+["_same_sample","_hit_object_gate","_ray_geometry"])*33
    full+=deep+["_same_sample","_decision","_receipt"]
    check(d.trace==full and d.scans==272 and d.joint==d.root_count==68, "guard order")
    return dict(guard_sequence_sha256=p.digest(full),single_owner_context=one,
                passive_broker_calls=len(d.inspections),joint_name_snapshots=d.joint,scans=d.scans,
                query_count=len(d.rays), all_native_flags_false=True)


def last_and_stale(fixed):
    # Recompute the exact peer counterexample, including the isolated broker.
    old=p.final_names(fixed)
    check(old==json.loads(peer["independent-school-v1.2.json"])["final_name_controls"],"prior projection drift")
    rows=[]
    final={}
    for entry in ("OROM.cfg","OROM-world-v2-slot-04.save","OROM-world-v2-slot-04.save.bak"):
        final[entry]=[]
        for scan in range(1,273):
            d=Current(fixed)
            d.on_scan=lambda n: d.names.insert(0,entry) if n==scan else None
            boundary=(scan-1)//4+1
            want=p.FIRST if boundary==1 else p.END if boundary==68 else p.PRE if boundary%2==0 else p.POST
            issued=p.BEFORE_RAYS[boundary-1]
            out=d.expect(want,issued,boundary)
            check(d.read_names[scan-1][0]==entry and (scan==1 or entry not in d.read_names[scan-2]), "name visibility")
            rows.append([entry,scan,boundary,issued,out["ray_samples"],out["reason"]])
            if scan>=269:
                final[entry].append(dict(first_seen=scan,reported=out["ray_samples"],issued=issued,
                                         reason=out["reason"],scans=d.scans))
    check(len(rows)==816,"coverage")
    return dict(prior_failure_exact=True, persistent_denials=len(rows), denial_trace_sha256=p.digest(rows),
                final_inspection=final)


def check_joint(fixed):
    cases=[]
    for slot in range(1,9):
        for suffix in ("",".","..",".BaK",".tmp.1",".directory","backup","d","_bak","-backup"):
            d=Current(fixed, number=slot, epoch=2147483647 if slot==8 else 1)
            name=d.basename.swapcase()+suffix
            d.on_scan=lambda n:d.names.insert(0,name) if n==272 else None
            if suffix==".directory":
                d.dirs.add(name)
            deny=not suffix or suffix.startswith(".")
            out=d.expect(p.END if deny else p.OK,33,68)
            check(d.read_names[-1][0]==name and d.joint==68,"scope")
            cases.append([slot,suffix,out["ray_samples"]])
    for name in ("orom.cfg.bak","xOROM.cfg","OROM-world-v2-slot-4.save","OROM-world-v2.save","OROM-world-v2-slot-05.save",
                 ".orom.cfg","OROM-world-v2-slot-08.save.bak"):
        d=Current(fixed)
        d.on_scan=lambda n:d.names.insert(0,name) if n==272 else None
        d.expect(p.OK,33,68)
    # Even after disappearing from the simulated directory, a veto already
    # captured in the normalized dictionary is still a veto for this run.
    transient=[]
    for names in (["orom.cfg"],["OROM-world-v2-slot-04.save.bak"],["OROM.Cfg","OROM-world-v2-slot-04.save"]):
        d=Current(fixed)
        d.on_scan=lambda n:d.names.extend(names) if n==272 else None
        def remove(i,seen):
            if i==68:
                for name in names:
                    d.names.remove(name)
            return seen
        d.overlay=remove
        d.expect(p.END,33,68)
        check(all(n in d.read_names[-1] and n not in d.names for n in names),"lost prior snapshot")
        transient.append(names)
    rejected=[]
    for label, unsafe in (
        ("missing",None),("not_dictionary",[]),("empty",{}),("false",{"@scan":False}),
        ("boolean_alias",{"@scan":1}),("text_alias",{"@scan":"true"}),
        ("wrong_key",{"@scan":True,1:{}}),("unlowered",{"@scan":True,"Other":{}}),
        ("forbidden_config",{"@scan":True,"orom.cfg":{}}),
        ("forbidden_sibling",{"@scan":True,"orom-world-v2-slot-04.save.":{}})):
        d=Current(fixed)
        d.overlay=lambda i,seen:unsafe if i==68 else seen
        d.expect(p.END,33,68)
        rejected.append(label)
    for label,change in {
        "link":lambda d:d.links.add(d.names[0]),"case_collision":lambda d:d.names.append(d.names[0].lower()),
        "scan_cap":lambda d:d.names.extend("reserved%03d"%i for i in range(126)),
        "unavailable":lambda d:setattr(d,"available",False)}.items():
        d=Current(fixed)
        d.on_scan=lambda n:change(d) if n==272 else None
        d.expect(p.END,33,68)
        rejected.append(label)
    d=Current(fixed)
    def unbind(i,out):
        if i==68:
            d.root_ok=False
        return out
    d.after=unbind
    d.expect(p.END,33,68)
    check(d.joint==67 and d.scans==271 and d.root_count==68,"root failure order")
    return dict(slot_controls=len(cases), slot_sha256=p.digest(cases), unrelated_positive_names=7,
                vetoes_retained_from_ephemeral_snapshot=transient, malformed_or_unsafe_metadata_held=rejected,
                lost_anchor_held_before_enumeration=True)


def check_ownership(fixed):
    denied={
        "broker_owner":lambda d:setattr(d.broker,"_owner",p.Obj()),
        "broker_lease":lambda d:setattr(d.broker,"_lease",p.Obj()),
        "receiver_owner":lambda d:setattr(d.receiver,"_owner_capability",p.Obj()),
        "receiver_broker":lambda d:setattr(d.receiver,"_broker",p.Obj()),
        "broker_ticket":lambda d:d.pin.update(ui_ticket=24),
        "receiver_ticket_type":lambda d:d.receiver._pin.update(ui_ticket=23.0),
        "broker_storage":lambda d:d.broker._storage.update(read_only=False),
        "receiver_storage":lambda d:d.receiver._storage.update(continuity_bound=True),
        "lease_record_epoch":lambda d:d.record.update(epoch=6),
        "lease_record_tree":lambda d:d.record.update(candidate_tree="0"*40),
        "lease_record_bool_alias":lambda d:d.record.update(exclusive=1),
        "lease_extra":lambda d:d.record.update(extra=False),
        "lease_id":lambda d:d.record.update(lease_id="1"*64),
        "server_space":lambda d:setattr(d.east.srv,"space",p.RID(99)),
        "body_world":lambda d:setattr(d.west.body,"world",p.Obj()),
        "shape_queued":lambda d:setattr(d.east.node,"queued",True),
        "frame":lambda d:setattr(d,"tick",92),
        "deadline":lambda d:setattr(d,"clock",65001),
    }
    for label,change in denied.items():
        d=Current(fixed)
        d.on_scan=lambda n:change(d) if n==272 else None
        d.expect(p.END,33,68)
        check(d.joint==68,label)
    # Changed by the *fixture*, not by the pinned passive methods. Show
    # where different owner/physics fields are sampled. No claimed native
    # means of mutating these fields mid-scan, nor an atomicity guarantee.
    windows={
        "entry_active_ticket":lambda d:setattr(d.entry,"_active_ticket",24),
        "entry_broker_reference":lambda d:setattr(d.entry,"_broker",p.Obj()),
        "world_space_field_only":lambda d:setattr(d.world,"space",p.RID(99)),
        "resident_writer_flag":lambda d:setattr(d.life,"save_enabled",True),
        "loaded_broker_source":lambda d:setattr(d.broker.script,"source_code","changed"),
    }
    limits={}
    for label,change in windows.items():
        d=Current(fixed)
        d.at_ray=lambda n,h:change(d) if n==33 else None
        earlier=d.expect(p.POST,33)
        d=Current(fixed)
        d.on_scan=lambda n:change(d) if n==272 else None
        later=d.expect(p.OK,33,68)
        limits[label]=dict(mutated_during_last_query=earlier["ray_samples"],
                           synthetic_mutation_after_prior_object_read=latest_count(later))
    d=Current(fixed)
    d.on_scan=lambda n:setattr(d,"clock",65000) if n==272 else None
    d.expect(p.OK,33,68)
    return dict(final_snapshot_drifts_held=list(denied), exact_deadline_portable_control=True,
                non_atomic_scope_controls=limits,
                caveat="Post-read object writes are injected by the independent model, not the source. No observed native path.")


def latest_count(value):
    check(value["native_admission"] is False and value["save_write"] is False, "authority")
    return value["ray_samples"]


def main():
    fixed=fixed_inputs()
    data={"schema":"orom.lr116.school-passive-independent-peer/1.3",
          "decision":"ACCEPT_NARROW_JOINT_NAME_SNAPSHOT_ONLY__NATIVE_AND_ATOMIC_SCOPE_HELD",
          "frozen_sources":SCOPE,"exact_parent_manifest_sha256":p.STAGE_MANIFEST,
          "verified_parent_source_preimages":len(fixed[1]),"order":successful(fixed),
          "name_controls":check_joint(fixed), "ownership_controls":check_ownership(fixed),
          "same_snapshot_regression":last_and_stale(fixed), "native_authority":False, "atomic_lock":False,
          "engine_or_profile_used":False,"real_slot_or_lease_access":False, "geometry_or_route_claim":False,
          "author_python_executed":False,"owner_object_mutation_in_native_scope_demonstrated":False}
    check(fixed_inputs()==fixed,"input drift")
    print(json.dumps(data,sort_keys=True,indent=2,ensure_ascii=False,allow_nan=False))


if __name__=="__main__":
    main()
