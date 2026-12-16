#!/usr/bin/env python3
"""Deterministic source/geometry handoff. No Godot, real saves, Git or network."""
import argparse
import ast
import difflib
import hashlib
import itertools
import json
import re
import sys
import textwrap
import unicodedata
from pathlib import Path
from types import SimpleNamespace

BASE = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE))
from verify_spawn_geometry import Failure, require, verify_geometry  # only sibling authored verifier

STOCK_PIN = "54f779354d782788746bfa0cbb3616c74862da48bd0dba3548e5f05e483870af"
HEAD = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
TARGETS = {"game/village_layout.gd", "game/rural_layout.gd", "game/settlement.gd", "game/phone_ui.gd"}
IDENTITIES = [("sarband","village","Ёҳғанд", [0,6.5,154], None, "village_doors"),
              ("bogiston","bogiston","Чикал",[-250,34,800],0,"rural_world.doors.bogiston"),
              ("chashmasor","chashmasor","Дебланд",[280,92,1530],1,"rural_world.doors.chashmasor")]
UNCHANGED = {"game/main.gd","game/main.tscn","game/shore.gd","game/world_stream.gd","game/world_save.gd",
             "game/player.gd","game/touch_controls.gd","game/rural_world.gd","game/product_world.gd","game/lan_session.gd",
             "game/rural_anchors.gd","game/rural_life.gd","game/rural_profiles.gd","game/village_residents.gd",
             "game/phone.gd","game/phone_map.gd","game/dialogue.gd","game/living_world.gd","project.godot"}
SAVE_MAIN = "OROM-world-v2.save"


def blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def stock_snapshot(stock):
    lock=(BASE/"handoff/stock-source-lock.json").read_bytes()
    require(sha(lock)==STOCK_PIN,"snapshot lock differs from pinned historical bytes")
    pack=json.loads(lock)
    require(pack["commit"]==HEAD and pack["tree"]==TREE and len(pack["source"])==38,"snapshot revision or coverage mismatch")
    pins, src={}, {}
    for row in pack["source"]:
        name=row["path"]
        path=(stock/name)
        require(name not in src and path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(stock.resolve()),
                "unsafe/missing stock path " + name)
        raw=path.read_bytes()
        require(blob(raw)==row["sha"] and len(raw)==row["size"],"wrong immutable stock blob: " + name)
        src[name]=raw.decode("utf-8")
        pins[name]=row["sha"]
    return src,pins


def plan_labels(src, pins, contract, transforms):
    require(set(transforms)==TARGETS==set(contract["preimages"]),"non-label path or incomplete presentation subset")
    result={}
    for name, changes in sorted(transforms.items()):
        require(name in src and pins[name]==contract["preimages"][name],"patch not anchored to the exact blob "+name)
        text=src[name]
        for old,new in changes:
            require(text.count(old)==1 and old!=new,"label preimage ambiguous in "+name)
            text=text.replace(old,new,1)
        result[name]=text
    return result


def diff(src, output):
    return "".join("".join(difflib.unified_diff(src[path].splitlines(keepends=True),new.splitlines(keepends=True),
                        fromfile="a/"+path,tofile="b/"+path)) for path,new in sorted(output.items()))


def literal_functions(source, names, extras=None, allow_names=()):
    """Run reviewed, side-effect-free narrow GDScript scalar code with shims.
    Does not run the engine or evaluate arbitrary expressions from disk."""
    env = {"__builtins__": {}, "str": Text, "range": range, "list": list}
    if extras:
        env.update(extras)
    functions={}
    # Script member expressions intentionally disallow arbitrary Python introspection.
    allowed=(ast.Module,ast.FunctionDef,ast.arguments,ast.arg,ast.If,ast.Return,ast.Compare,ast.Eq,ast.NotEq,
             ast.Name,ast.Constant,ast.Load,ast.Store,ast.BoolOp,ast.Or,ast.And,ast.UnaryOp,ast.Not,
             ast.In,ast.NotIn,ast.Is,ast.BinOp,ast.Add,ast.Mod,ast.Assign,ast.AugAssign,ast.Gt,ast.Call,ast.Attribute,ast.List,ast.For,ast.While,ast.Expr)
    attrs={"get","open","is_empty","to_lower","include_hidden","include_navigational","list_dir_begin","get_next",
           "current_is_dir","list_dir_end","is_link","dir_exists","file_exists","append"}
    for name,params in names.items():
        line=re.search(r"^static func " + re.escape(name) + r"\([^\n]+?\)[^\n]*\n",source,re.M)
        require(line is not None,"missing exact scalar function "+name)
        remain=source[line.end():]
        split=re.search(r"^[^\s#]",remain,re.M)
        block=textwrap.dedent(remain[:split.start()] if split else remain).strip()
        block="\n".join(row for row in block.split("\n") if not row.lstrip().startswith("#"))
        block=re.sub(r"\bvar (\w+)(?:: [\w]+)?\s*:?= ",r"\1 = ",block)
        block=block.replace('"OROM-world-v2-slot-%02d.save" % index', 'str("OROM-world-v2-slot-%02d.save" % index)')
        block=block.replace(" not pending is Dictionary", " not is_dict(pending)").replace("if name.is_empty():", "if not name:").replace("reserved.duplicate()", "list(reserved)")
        block=re.sub(r"\b(true|false|null)\b",lambda m:{"true":"True","false":"False","null":"None"}[m.group(1)],block)
        tree=ast.parse("def "+name+"("+",".join(params)+"):\n"+textwrap.indent(block,"    "))
        names_ok=set(params)|set(env)|set(allow_names)|{"files","directories","name","dir","pending","entry","reserved","relevant","relevant_lower","index","slot_name","seen","hazardous","saw_current","saw_parent","count","target","exists"}
        require(all(isinstance(t,allowed) and (not isinstance(t,ast.Attribute) or t.attr in attrs) and
                    (not isinstance(t,ast.Name) or t.id in names_ok) for t in ast.walk(tree)), "unexpected scalar syntax "+name)
        exec(compile(tree,name,"exec"),env)
        functions[name]=env[name]
    return functions


def verify_identities(identity, output, source, contract):
    require([(v["site"],v["phone_point"],v["display"],v["position"],v["rural_lan_index"],v["save_storage"]) for v in contract["mapping"]]
            == IDENTITIES,"wrong exact owner mapping or persistent address")
    displays=[v[2] for v in IDENTITIES]
    require(all(unicodedata.normalize("NFC", name)==name for name in displays) and "Ёзғанд" not in identity,
            "provisional spelling must not become fourth alias/site")
    strings=dict(re.findall(r'^const ([A-Z_]+) := "([^"\n]+)"$',identity,re.M))
    require(strings==dict(zip(("SARBAND","BOGISTON","CHASHMASOR"),displays)),"identity display constants do not match owner")
    exact=literal_functions(identity,{"display_name":["site_id"],"service_sign":["site_id","fallback"]},strings)
    require([exact["display_name"](x[0]) for x in IDENTITIES]==displays,"candidate lookup mismatch")
    sign_names=[exact["service_sign"](x[0],"unreachable") for x in IDENTITIES]
    require([v.splitlines()[0] for v in sign_names]==displays and all(len(v.splitlines())==2 and len(v.splitlines()[1])<=19 for v in sign_names),
            "existing service sign does not expose the exact village name in its first line")
    for unknown in ("","village",*displays,"Ёзғанд","yozghand","sarband "):
        require(exact["display_name"](unknown)=="" and exact["service_sign"](unknown,"stock")=="stock",
                "unknown or translated identifier became a Village ID")
    loc=output["game/village_layout.gd"]; rural=output["game/rural_layout.gd"]; settlement=output["game/settlement.gd"]; phone=output["game/phone_ui.gd"]
    require('"id":"village", "name":VillageIdentity.SARBAND' in loc and 'Vector3(0,LEVEL,154)' in loc,
            "old Sarband phone ID, coordinate or display binding changed")
    ids=lambda x:re.findall(r'"(?:id|household)":"([^"]+)"',x)
    for key in ("game/village_layout.gd","game/rural_layout.gd"):
        require(ids(source[key])==ids(output[key]),"persistent road/home/site/map IDs changed")
        numbers=lambda t:re.findall(r"(?<![A-Za-z_])[-+]?(?:[0-9]+\.[0-9]*|\.[0-9]+|[0-9]+)",t)
        require(numbers(source[key])==numbers(output[key]),"layout geography changed")
    require('for site in VILLAGES:' in rural and '["bogiston","chashmasor"]' in phone and
            'VillageIdentity.display_name(id)' in phone and '_map.destination=id' in phone and
            'site_name=str(definition.name)' in settlement and 'VillageIdentity.service_sign(site_id,service_name)' in settlement and
            settlement.count("Model.sign_text(")==source["game/settlement.gd"].count("Model.sign_text("),
            "presentation routing, pre-existing real signs or phone stable selection changed")
    return {"display":displays,"service_signs":sign_names,"old_ids_preserved":True,"same_sign_nodes":True,
            "distinct_shore_song_car_labels_untouched":True}


def verify_save_boundary(src, policy, adapter, output):
    require(UNCHANGED.issubset(src) and not set(output).intersection(UNCHANGED),
            "protected save, gameplay, menu, protocol or geographic source changed")
    save=src["game/world_save.gd"]; rural=src["game/rural_world.gd"]; lanes=src["game/lan_session.gd"]; main=src["game/main.gd"]
    for needle in ('const MAGIC:="OROMWORLD2"', 'var path:="user://OROM-world-v2.save"', 'value.version!=2',
                   'if primary and _valid(stored):','elif backup and _valid(previous):','_preserve_primary=primary',
                   'restore_state(stored)', 'restore_state(previous)', 'file.get_buffer(MAGIC.length())',
                   'payload.decode_var(0,false)','var remote:=state in ["connecting","connected"]',
                   'if not enabled or _remote or _restore_blocked or not _pending.is_empty():return ERR_UNAVAILABLE',
                   'game.player.global_position=value.player.position+Vector3.UP*.06',
                   'game.player.yaw=float(value.player.yaw);game.player.first_person=bool(value.player.get("first_person",false))',
                   'game.settlement.doors[i]._set_open(value.village_doors[i],1000)','game.rural_world.receive_state(value.rural_world)',
                   'if value.has("ridge_revision"):return true','value.player.position=_migrate_pose(value.player.position,PLAYER_RADIUS,obstacles,poses)'):
        require(needle in save,"stock WorldSave witness missing: "+needle)
    require('for i in Rural.VILLAGES.size():' in rural and 'return Vector2i(i,index)' in rural and
        'key not in ["bogiston","chashmasor"]' in rural and 'Rural.VILLAGES[site_index].id' in rural and
        'const PROTOCOL_VERSION := 10' in lanes and 'const MAX_PLAYERS := 4' in lanes,
        "exact LAN and rural durable-address code changed")
    require('player.position=Vector3(0,_shore_height(0,8)+0.1,8)' in main and
        'world_save.setup(self)' in main and 'const START_SITE_ID := "sarband"' in policy,
        "historical boot seam or intended first village changed")
    forbidden=("FileAccess.",".store_",".save_now(", ".restore_state(", ".read_file(", "get_file_as_bytes",
               "DirAccess.rename","DirAccess.remove","_session_changed","multiplayer_peer",'"Ёзғанд"')
    adapter_code="\n".join(line for line in adapter.splitlines() if not line.lstrip().startswith("#"))
    require(not any(x in adapter_code.replace("FileAccess.file_exists(CHECKPOINT_ROOT + target)","approved_file_metadata") for x in forbidden),
            "startup adapter acquired save or LAN ownership")
    syntax_order=["if _placed:", "var role := str(lan.get", 'if early != "hold_unknown_storage":', "if not has_checkpoint_only_resident_storage(game):", "var checkpoint: Node", 'if intent == "new" and checkpoint.get("enabled") != false:',
                  'var plan := Policy.decision(intent, role, _slot_status(checkpoint, save_mode))', 'if plan != "probe_new_spawn":',
                  'if not Engine.is_in_physics_frame():','player.get("enabled") != false or controls.get("enabled") != false','var boot_pose := Vector3(0.0',
                  'stream.call("is_area_ready"', "_has_legacy_terrain(ray.get", "normal.y < Policy.MIN_SUPPORT_NORMAL_Y",
                  "var at := ground + Vector3.UP * Policy.START_FOOT_LIFT", "clearance.exclude = [player.get_rid()]",
                  "space.intersect_shape(clearance, 1)", 'str(lan.get("state")) != "offline" or checkpoint.get("enabled") != false or _slot_status(checkpoint, save_mode) != "empty"',
                  "not has_checkpoint_only_resident_storage(game) or player.get",
                  "_placed = true","player.global_position = at",'player.set("last_safe_position", at)']
    last=-1
    for token in syntax_order:
        idx=adapter.find(token,last+1)
        require(idx>=0,"missing/reordered source guard: "+token)
        last=idx
    require(adapter.count("player.global_position =")==1 and 'player.set("enabled"' not in adapter and
            'checkpoint.set("enabled"' not in adapter,
            "an unguarded teleport or premature play enable was added")
    living=src["game/living_world.gd"]; village=src["game/village_residents.gd"]; touch=src["game/touch_controls.gd"]
    require('config.set_value("relationships", npc.actor_id, npc.relationship)' in living and
            'config.save("user://orom-life.cfg")' in living and 'config.load("user://orom-life.cfg")' in living and
            'if save_enabled:\n\t\t_load_memory()' in living and 'save_memory()' in living.split("func _notification")[1] and
            'var storage_path := "user://OROM-village.json"' in village and 'if save_enabled: _load_memory()' in village and
            'FileAccess.open(storage_path+".tmp",FileAccess.WRITE)' in village and
            '"guests":game.life.dialogue.snapshot(),"households":game.village._memory_snapshot()' in save and
            '"relationships"' not in save, "stock resident persistence witness changed")
    require("var enabled := true" in touch and "func _input(event: InputEvent) -> void:\n\tif not enabled:" in touch and
            'actor.is_inside_tree() or actor.is_node_ready() or actor.get_parent() != null' in adapter and
            'actor.get("player") != null or not humans is Array or not humans.is_empty()' in adapter and
            adapter.count('actor.set("save_enabled", false)')==2 and
            'game.get("life") == _locked_life and game.get("village") == _locked_village' in adapter and
            '_locked_life.get("save_enabled") == false and _locked_village.get("save_enabled") == false' in adapter,
            "fresh pre-attach resident lock or physical input witness changed")
    require("dir.get_files()" not in adapter and "dir.get_directories()" not in adapter and
            'if dir.list_dir_begin() != OK:' in adapter and "dir.is_link(entry)" in adapter and "dir.is_link(target)" in adapter and
            'if not saw_current or not saw_parent:' in adapter and 'return "preserve"\n\tif name in seen or name + ".bak" in seen:' in adapter,
            "directory error, reserved link or legacy relationships are not fail closed")
    return {"checkpoint":{"engine_envelope":"OROMWORLD2","version":2,"source_revision_existing":1,
             "bytes_written_by_candidate":0,"absolute_position_untouched_by_candidate":True,
             "historical_ridge_migration_and_plus_0_06_lift_untouched":True,
             "legacy_default_with_sidecars":"preserve and defer; historic LivingWorld relationship values are not in atomic v2"},
            "sidecars":{"locked_before_attach":True,"standalone_load_or_write_in_managed_session":False,
                        "legacy_files_preserved":True,"numbered_session_relationship_persistence_requires_integration":True},
            "lan":{"unchanged_protocol":10,"historical_player_limit":4,"rural_indices":{"bogiston":0,"chashmasor":1},
                   "distinct_legacy_village_panel_indices":True,"no_transport_test":True},
            "protected_exact_blob_count":len(UNCHANGED)}


class Text(str):
    def is_empty(self):
        return not self

    def to_lower(self):
        return Text(self.lower())

    def __add__(self, other):
        return Text(super().__add__(other))

    def __mod__(self, other):
        return Text(super().__mod__(other))


class Box(dict):
    def is_empty(self):
        return not self


def verify_behavior(policy, adapter):
    funcs=literal_functions(policy,{"decision":["intent","role","slot"],"evidence_decision":["terrain_ready","physical_support","volume_clear"]})
    outcomes={}
    case_count=0
    expectation={
        "new":{"empty":"probe_new_spawn","checkpoint":"hold_existing_checkpoint","preserve":"hold_preserve_checkpoint"},
        "continue":{"empty":"no_checkpoint","checkpoint":"checkpoint_owned","preserve":"hold_preserve_checkpoint"},
    }
    for role, intent, slot in itertools.product(("offline","hosting","connecting","connected","error","", "future"),
                                                 ("new","continue","", "host", "NEW"),
                                                 ("empty","checkpoint","preserve","unknown","")):
        case_count+=1
        if role in {"connecting","connected"}:
            want="lan_guest_owned"
        elif role=="hosting":
            want="lan_host_owned"
        elif role!="offline":
            want="hold_unknown_authority"
        elif intent not in expectation:
            want="hold_unknown_intent"
        else:
            want=expectation[intent].get(slot,"hold_unknown_storage")
        got=funcs["decision"](intent,role,slot)
        require(got==want,f"policy mismatch: {role=} {intent=} {slot=} {got=} {want=}")
        outcomes[got]=outcomes.get(got,0)+1
    for ready,support,clear in itertools.product((False,True), repeat=3):
        want=(("place_once" if clear else "hold_occupied") if support else "hold_bad_support") if ready else "wait_ground"
        require(funcs["evidence_decision"](ready,support,clear)==want,"incorrect physical gate")
    checked=0
    disk_events=[]
    opaque={}
    directory=[]
    links={}
    special=set()
    mock={"begin":0,"limit":None,"omit":set(),"missing_nav":False}
    class MetadataRead:
        @staticmethod
        def file_exists(where):
            require(where.startswith("user://"),"metadata escaped literal private game root")
            return where[len("user://"):] in opaque
    class Listing:
        def __init__(self):
            self.include_hidden=False
            self.include_navigational=False
            self.pos=0
            self.names=[]
            self.live=False
            self.last=""
        def list_dir_begin(self):
            require(self.include_hidden and self.include_navigational,"listing didn't require visible aliases and navigation sentinels")
            if mock["begin"]!=0:return mock["begin"]
            self.names=[] if mock["missing_nav"] else [".",".."]
            self.names.extend(x for x in [*opaque,*directory,*links,*special] if x not in mock["omit"])
            if mock["limit"] is not None:self.names=self.names[:mock["limit"]]
            self.live=True
            return 0
        def get_next(self):
            require(self.live,"listing used without a successful begin")
            self.last=self.names[self.pos] if self.pos<len(self.names) else ""
            self.pos+=1
            return Text(self.last)
        def current_is_dir(self):return self.last in directory or self.last in (".","..")
        def list_dir_end(self):self.live=False
        def is_link(self,name):return name in links
        def dir_exists(self,name):return name in directory
        def file_exists(self,name):return name in opaque or name in special
    def directory_input(where):
        require(where=="user://","slot check escaped literal private game root")
        disk_events.append(where)
        return None if directory is None else Listing()
    probed=literal_functions(adapter,{"_checkpoint_name":["path","mode"], "_slot_status":["checkpoint","mode"]},
            {"CHECKPOINT_NAME":Text(SAVE_MAIN),"CHECKPOINT_ROOT":Text("user://"),"OK":0,
             "LEGACY_LIFE_MEMORY":Text("orom-life.cfg"),"LEGACY_VILLAGE_MEMORY":Text("OROM-village.json"),
             "DirAccess":SimpleNamespace(open=directory_input),"FileAccess":MetadataRead,
             "is_dict":lambda x:isinstance(x,dict)})["_slot_status"]
    ck={"path":"user://"+SAVE_MAIN,"enabled":True,"_disk_error":"","_restore_blocked":False,"_pending":Box()}
    def drive(intent,role,checkpoint, pose):
        # Only the reviewed scalar planning and disk-probing portions execute
        # here. Disk payloads remain opaque; no native restore is simulated.
        before=(dict(opaque),tuple(pose))
        early=funcs["decision"](intent,role,"unknown")
        if early=="hold_unknown_storage":
            early=funcs["decision"](intent,role,probed(checkpoint,"default"))
        require(before==(opaque,tuple(pose)),"the model changed opaque bytes or existing pose")
        return early
    suffixes=("",".bak",".tmp",".rejected")
    for mask in range(16):
        opaque.clear()
        for i,suffix in enumerate(suffixes):
            if mask>>i&1:
                opaque[SAVE_MAIN+suffix]=b"opaque checkpoint fixture, not Variant bytes"+bytes((mask,i))
        classification="checkpoint" if mask&3 else ("preserve" if mask else "empty")
        require(probed(ck,"default")==classification,"existing checkpoint, backup, interrupted write or quarantine misclassified")
        # Witness positions from stock QA include the old first shoreline,
        # dry distant village, submerged location, and already revised ridge.
        for pose in ((0,.84,8),(-250,34.08,800),(0,-1.03,-14),(380,142.25238,1900),(-8.75,6.5,154)):
            for intent in ("new","continue"):
                plan=drive(intent,"offline",ck,pose)
                require(plan==expectation[intent][classification],"old checkpoint routing changed")
                checked+=1
            prior=len(disk_events)
            for role in ("hosting","connecting","connected"):
                require(drive("new",role,ck,pose) in ("lan_host_owned","lan_guest_owned"),"LAN pose not preserved")
                checked+=1
            require(len(disk_events)==prior,"LAN traversed the local save directory")
    opaque.clear()
    for key,val in (("path","user://other.save"),("_disk_error","corrupt"),
                    ("_restore_blocked",True),("_pending",Box({"player":1})),("_pending",None)):
        require(probed({**ck,key:val},"default") in ("preserve","unknown"),"unsafe path, disk block or pending save accepted")
        checked+=1
    for suffix in suffixes:
        directory[:]=[SAVE_MAIN+suffix]
        require(probed(ck,"default")=="preserve","checkpoint-name directory was treated as an empty/regular slot")
        checked+=1
    directory=[]
    opaque[SAVE_MAIN]=b"legacy original is never reused or invalidated"
    require(probed(ck,"create_distinct_new_slot")=="unknown","distinct slot mode reused default checkpoint")
    for index in range(1,9):
        prefix="OROM-world-v2-slot-%02d.save"%index
        choice={**ck,"path":"user://"+prefix}
        require(probed(choice,"create_distinct_new_slot")=="empty" and probed(choice,"default")=="unknown" and
            probed(choice,"continue_selected")=="empty","numbered slot did not remain separate from legacy slot")
        for suffix in suffixes:
            opaque[prefix+suffix]=b"preserved numbered-slot bytes"
            require(probed(choice,"create_distinct_new_slot") in ("preserve","checkpoint"),"occupied numbered slot was treated as empty")
            require(opaque.pop(prefix+suffix)==b"preserved numbered-slot bytes","occupied numbered slot was modified")
            checked+=1
    require(opaque[SAVE_MAIN]==b"legacy original is never reused or invalidated","default checkpoint was modified")
    for name in ("orom-world-v2-slot-01.save","OROM-world-v2-slot-1.save","OROM-world-v2-slot-00.save",
                 "OROM-world-v2-slot-09.save","outside/OROM-world-v2-slot-01.save","../OROM-world-v2-slot-01.save"):
        require(probed({**ck,"path":"user://"+name},"create_distinct_new_slot")=="unknown","invalid slot alias accepted")
        checked+=1
    opaque["orom-world-v2-slot-01.save"]=b"potential case alias"
    require(probed({**ck,"path":"user://OROM-world-v2-slot-01.save"},"create_distinct_new_slot")=="preserve","case-alias save ignored")
    checked+=1
    opaque.clear()
    for state in ({"begin":19}, {"limit":0}, {"limit":1}, {"missing_nav":True}):
        before=mock.copy()
        mock.update(state)
        require(probed(ck,"default")=="unknown","failed/short directory enumeration was treated as empty")
        mock.clear();mock.update(before)
        checked+=1
    for suffix in suffixes:
        links[SAVE_MAIN+suffix]="unrelated safe fixture path"
        for mode in ("default","continue_selected"):
            require(probed(ck,mode)=="preserve","reserved symlink would delegate a read or allow New")
            checked+=1
        mock["omit"]={SAVE_MAIN+suffix}
        require(probed(ck,"default")=="preserve","reserved symlink missed by listing was not caught by direct checking")
        checked+=1
        mock["omit"].clear()
        links.clear()
    for sidecar in ("orom-life.cfg","orom-life.cfg.tmp","OROM-village.json","OROM-village.json.tmp"):
        for primary in (False,True):
            opaque.clear()
            if primary:opaque[SAVE_MAIN]=b"atomic checkpoint opaque fixture"
            opaque[sidecar]=b"legacy relationships/households opaque fixture"
            require(probed(ck,"default")=="preserve","legacy sidecar was silently bypassed in default start")
            require(probed({**ck,"path":"user://OROM-world-v2-slot-01.save"},"create_distinct_new_slot")=="empty",
                    "independent numbered slot borrowed or overwrote legacy resident state")
            checked+=2
    opaque.clear()
    special.add(SAVE_MAIN)
    require(probed(ck,"default")=="preserve","platform-special reserved entity was accepted as a save")
    special.clear()
    opaque[SAVE_MAIN]=b"excluded by simulated incomplete listing"
    mock["omit"]={SAVE_MAIN}
    require(probed(ck,"default")=="unknown","direct/stream disagreement did not block")
    mock["omit"].clear();opaque.clear()
    for i in range(4100):
        opaque["unrelated_%d"%i]=b"fixture"
    require(probed(ck,"default")=="unknown","unbounded directory listing did not stop safely")
    opaque.clear()
    checked+=3
    directory=None
    require(probed(ck,"default")=="unknown","unreadable save directory was treated as empty")
    return {"policy_cases":case_count,"physical_gate_cases":8,"modeled_slot_and_opaque_pose_cases":checked+1,
            "all_session_authorities_verified_before_storage":True,"policy_result_counts":outcomes,
            "method":"Narrow translation of actual GDScript scalar functions. In-memory directory/opaque bytes; no Godot or real save IO."}


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--stock",type=Path,required=True,help="exact public #90 source files; never point to active J1")
    ap.add_argument("--emit-patch",action="store_true",help="emit deterministic historic presentation-only patch to stdout")
    args=ap.parse_args()
    src,pins=stock_snapshot(args.stock)
    contract=json.loads((BASE/"handoff/contract.json").read_text())
    transforms=json.loads((BASE/"handoff/presentation-transforms.json").read_text())
    require(contract["historical_source"]["head"]==HEAD and contract["historical_source"]["tree"]==TREE and
            contract["publication"]=="isolated-source-candidate-only" and contract["native"] is False and
            contract["external_publish"] is False and contract["production_ready"] is False, "scope, hash, hold or publication drift")
    identity, policy, adapter=[(BASE/"game"/f"village_{p}.gd").read_text() for p in ("identity","start_policy","start_adapter")]
    output=plan_labels(src,pins,contract,transforms)
    labels=verify_identities(identity,output,src,contract)
    preserved=verify_save_boundary(src,policy,adapter,output)
    state=verify_behavior(policy,adapter)
    geometry=verify_geometry(src,contract,policy,adapter)
    alteration_controls={}
    def refusal(label,case):
        try:
            case()
        except Failure as e:
            alteration_controls[label]=str(e)
        else:
            raise Failure("case unexpectedly accepted: "+label)
    refusal("secret_alternate_village",lambda:verify_identities(identity.replace("Ёҳғанд","Ёзғанд"),output,src,contract))
    refusal("changed_rural_id",lambda:verify_identities(identity,{**output,"game/rural_layout.gd":output["game/rural_layout.gd"].replace('"id":"bogiston"','"id":"chikal"')},src,contract))
    refusal("new_boot_autosave_not_locked",lambda:verify_save_boundary(src,policy,adapter.replace('if intent == "new" and checkpoint.get("enabled") != false:','if false:'),output))
    refusal("unguarded_relocation",lambda:verify_save_boundary(src,policy,adapter.replace('if not Engine.is_in_physics_frame():','if false:'),output))
    refusal("read_error_treated_as_empty",lambda:verify_save_boundary(src,policy,adapter.replace("if dir.list_dir_begin() != OK:","if false:"),output))
    refusal("reserved_link_stat_bypass",lambda:verify_save_boundary(src,policy,adapter.replace("dir.is_link(target)","false"),output))
    refusal("managed_resident_lock_bypass",lambda:verify_save_boundary(src,policy,adapter.replace('actor.set("save_enabled", false)','actor.set("save_enabled", true)',1),output))
    refusal("startup_touch_lock_bypass",lambda:verify_save_boundary(src,policy,adapter.replace(' or controls.get("enabled") != false',''),output))
    refusal("save_write",lambda:verify_save_boundary(src,policy,adapter+'\nfunc write(): FileAccess.open("",9)\n',output))
    refusal("new_backup_bypass",lambda:verify_behavior(policy,adapter.replace('name + ".bak" in seen','false')))
    refusal("lan_guest_falls_into_solo",lambda:verify_behavior(policy.replace('if role == "connecting" or role == "connected":','if role == "connecting":'),adapter))
    refusal("changed_spawn_guard",lambda: verify_geometry(src,contract,policy.replace("GUARD_RADIUS := 0.33","GUARD_RADIUS := 0.29"),adapter))
    patch=diff(src,output)
    if args.emit_patch:
        print(patch,end="")
    else:
        require((BASE/"handoff/labels-only.patch").read_bytes()==patch.encode(),"published historic patch differs from replay")
        result={"status":"PASS_ISOLATED_SOURCE_NATIVE_HOLD","head":HEAD,"tree":TREE,"stock_exact_blob_count":len(pins),
                "presentation_patch_sha256":sha(patch.encode()),"presentation_output_blobs":{k:blob(t.encode()) for k,t in output.items()},
                "labels":labels,"saved_content_and_roles":preserved,"startup_logic":state,"geometry":geometry,
                "alteration_controls":alteration_controls}
        print(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2))


if __name__=="__main__":
    try:
        main()
    except (Failure, OSError, SyntaxError, KeyError) as exc:
        sys.exit("REFUSED: "+str(exc))
