#!/usr/bin/env python3
"""Frozen LR-116 Fleet v3.2 self-check, exact source and inert API only."""
import argparse
from copy import deepcopy
from hashlib import sha1,sha256
from importlib.util import module_from_spec, spec_from_file_location
import difflib
import inspect
from itertools import product
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
BASE="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
TAG="35e80b3a8822a9df9be390814b62f44c0a9c69e8"
PROJECT="6f8f99ac1eefe74376b7a4028d3c80fa36153d45e609c417357b8970bed64549"
PROJECT_OID="c90ac9d53b1f0496f0be56d97e7eeec7ee993338"
DOMAIN="orom.lr113.stock-registered-shapes-and-phase/3.2"
PHASE="godotphysics3d_scene_tree_pre_nodes_after_sync_exact_closed_pose_v1"
STAGE="exact90_stock_dry_parking_observer_v3_2"
MAN31="4eb251b078b6da78be8c91cd07d5c8f07c3726bb8753c8a08b0e59caf1d4d791"
OBS31="a301ebb4f0a7b44ebd203e60393b7e94cef6e8e414c67e8dae8e58bdd36e2686"
PEER31="f055962d6691b243a2e8de4c4f7a01645dcfac50670fb67f29ae5438a552aa7e"
ADAPTER="d6aedb6034b15d10583de1255483a84195fef41fe6edc02a0549d1b6f2f6d439"
PARSER={
 "gdscript.lark":"0d006ffdce0eec4c47f6356c215445fd142029d694e9245614ed8803fcd9d2e5",
 "gdscript_indenter.py":"c20fdc6197d4e413ed1f3dd38641bda6059230900b395d8b973e4e33daa1ac07",
 "parser.py":"7f38c7c2d4b1b95f404faf114ab2647835440e71f3d0956a176265c0ed78661a",
}
REFS={
 "animatable":("407e23a57ee1b597035a957fc1e9937fac38a2f7","c1013b5e8aa6b46dc41b432c43772119593ee24479527adf193d8c803215bef3"),
 "body":("397eb0d544bd406dc3b0a21530d2e7eac2586d6d","6bde36aaa736d5e3126d4616c9253215996a84ddf8c2a1941d20ee121aa538f0"),
 "local":("b8a3fe478221abaa2e3eae7628b28fdc91a004a2","f7bf88e4e5b33c593ddd79256888000d9e20d4f014f4b4a3763ca02b25c76e17"),
 "server_bindings":("b1e0905c08e332d6694f2c6f7c83d56f49f2f014","12e3a2b3d256ca5e1052ac8cc458f8f9a461e7cd48d03d1179fdba2a8dbf7296"),
 "native_server":("66ca5ca223b7f8ed6324524b7f82ab143593d18b","3d0abb21d322589d7f6ffa5850e3a3ac75897ce66559a747e2297d15a721fe83"),
 "main_loop":("7dc15057ad96bfa86b16ba99621ef1289e074656","a286542613447670ac3a8b409ae8af0a2dea3bb63b9a8829dfb4d4a3f7879c6a"),
 "scene_tree":("78e2181da18e6792ba51b318365fd4ee5f08a27d","ff390847c015422bfdb1f4401bc393ddedb1d04f327cc320e298ba700bbd8394"),
}
ADDED={"_independent_phase_attested","_phase_current","_pose_owner","_body_world_pose","_panel_physics_stamp"}
CHANGED={"_result","_matching_source","_approved_record","arm","_reset_interval","_mount_digest","_read_scope",
         "_area_current","_read_dry_tyre_support","_ground_still_current","observe"}


def need(ok,msg):
    if not ok:raise RuntimeError(msg)


def sha(b):return sha256(b).hexdigest()


def oid(kind,b):return sha1(f"{kind} {len(b)}\0".encode()+b).hexdigest()


def raw(path,pin=None):
    need(path.is_file() and not path.is_symlink(),"not_regular_"+path.name)
    v=path.read_bytes()
    need(pin is None or sha(v)==pin,"sha_mismatch_"+path.name)
    return v


def git(db,*args):
    return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(db),*args],env={
        "PATH":os.environ["PATH"],"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
        "GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0",
    })


def seq(s,*terms):
    at=0
    for term in terms:
        at=s.find(term,at)
        if at<0:return False
        at+=len(term)
    return True


def sources(args,mark):
    d=args.v31
    m=json.loads(raw(d/"freeze-manifest.json",MAN31))
    need(len(m["files"])==6,"v31_manifest_cardinality")
    for rel,r in m["files"].items():
        need(len(raw(d/rel,r["sha256"]))==r["bytes"],"v31_size_"+rel)
    mark("exact_six_v31_frozen_files",m["stock"]==BASE and m["tree"]==TREE)
    old=raw(d/"game/lr113_fleet_v3_1/dry_parking_observer.gd",OBS31).decode()
    old_policy=raw(d/"game/lr113_fleet_v3_1/dry_policy.gd").decode()
    reviewer=json.loads(raw(args.peer/"independent-fleet-v31-result.json",PEER31))
    prepared=json.loads(raw(args.peer/"freeze-manifest.json"))
    mark("peer_manifest_binds_exact_observer_and_ordered_residue",prepared["reviewed_author_manifest_sha256"]==MAN31
         and prepared["reviewed_observer_sha256"]==OBS31 and prepared["peer_files"]["independent-fleet-v31-result.json"]["sha256"]==PEER31
         and prepared["server_leaf_global_pose_residual_examples"]==12
         and prepared["same_gap_accepted_synthetic_window_frames"]==90)
    mark("peer_report_classification_no_native","HOLD_NATIVE_LEAF_GLOBAL_PHYSICS_POSE" in prepared["status"]
         and prepared["native_execution"] is False and reviewer["engine_or_native_started"] is False
         and reviewer["verdict"]==prepared["status"])
    o=raw(ROOT/"game/lr116_fleet_v3_2/dry_parking_observer.gd").decode()
    p=raw(ROOT/"game/lr116_fleet_v3_2/dry_policy.gd").decode()
    bodies=lambda s:{x.split("(",1)[0]:x.rstrip() for x in re.split(r"(?m)^func ",s)[1:]}
    old_funcs,cur_funcs=map(bodies,(old,o))
    mark("only_narrow_expected_observer_functions_changed",set(cur_funcs)-set(old_funcs)==ADDED
         and not set(old_funcs)-set(cur_funcs) and {k for k in old_funcs if old_funcs[k]!=cur_funcs[k]}==CHANGED)
    mark("policy_only_changes_stage_marker",p==old_policy.replace("exact90_stock_dry_parking_observer_v3_1",STAGE))
    expected_diff=list(difflib.unified_diff(old.splitlines(True),o.splitlines(True),
                  "v3.1/dry_parking_observer.gd","v3.2/dry_parking_observer.gd"))+list(
                  difflib.unified_diff(old_policy.splitlines(True),p.splitlines(True),"v3.1/dry_policy.gd","v3.2/dry_policy.gd"))
    mark("portable_patch_reconstructs_exact_source_delta","".join(expected_diff)==raw(ROOT/"qa/narrow-delta.patch").decode())
    mark("stock_car_fleet_role_bays_shore_and_panels_inherited_exactly",all(old_funcs[k]==cur_funcs[k] for k in (
         "_stock_car","_current_fleet","_bound_offline","_local_safe","_anchor_ground","_registered_ground",
         "_registered_server_shape","_ground_stamp","_panel_box","_panel_set","_mount_snapshot","_matches_expected","_mount_current")))
    mark("admission_literal_blank_and_phase_attester_always_false",'const NATIVE_RECEIPT_SHA256 := ""' in o and
         re.sub(r"(?m)^\s*#.*$","",cur_funcs["_independent_phase_attested"]).split(":\n",1)[1].strip()=="return false"
         and all(x in cur_funcs[k] for k,x in [("arm","if NATIVE_RECEIPT_SHA256.is_empty()"),
           ("observe","if NATIVE_RECEIPT_SHA256.is_empty()"),("_read_scope","if NATIVE_RECEIPT_SHA256.is_empty()")]))
    mark("phase_and_stock_project_and_engine_pin_received",all(x in cur_funcs["_approved_record"] and x in cur_funcs["_mount_digest"]
         for x in ("PHASE_CONTRACT","ENGINE_SOURCE_TAG","PROJECT_SHA256"))
         and all(f'"{x}"' in o for x in (PHASE,TAG,PROJECT,DOMAIN)))
    mark("body_mode_space_and_instance_before_and_after_finite_typed_global_state",
         seq(cur_funcs["_body_world_pose"],"not _pose_owner(", "body_get_state(rid,PhysicsServer3D.BODY_STATE_TRANSFORM)",
             "not _pose_owner(","not value is Transform3D","not value.is_finite()")
         and all(x in cur_funcs["_pose_owner"] for x in ("body.get_world_3d()!=world","world.space!=space",
             "body_get_space(rid)==space","body_get_object_instance_id(rid)==identity","body_get_mode(rid)==mode")))
    mark("expected_leaf_pose_composed_from_independent_applied_chassis_and_stock_pivots",
         seq(cur_funcs["_panel_physics_stamp"],"PhysicsServer3D.BODY_MODE_RIGID", "chassis_native!=car.global_transform",
             "var expected := chassis*Transform3D(Basis.IDENTITY,pivots[i])","leaf.global_transform!=expected",
             "PhysicsServer3D.BODY_MODE_KINEMATIC","physical!=expected"))
    mark("phase_seal_is_not_a_cross_frame_mount_digest_field",
         not any(x in cur_funcs["_mount_digest"] for x in ("BODY_STATE_TRANSFORM","panel_world_pose","physical","chassis_pose"))
         and "frame==_last_frame" in cur_funcs["observe"] and "_last_physics_stamp!=phase" in cur_funcs["observe"])
    mark("late_frame_and_elapsed_recheck",seq(cur_funcs["_read_scope"],"_mount_current","_panel_physics_stamp",
         "Time.get_ticks_msec()","_phase_current(frame) and Policy.same_sample"))
    mark("original_nominal_rays_and_limits_remain",all(x in cur_funcs["_read_dry_tyre_support"]
         for x in ("1|16,rids","Policy.support_fits","Policy.positive_spring_model","accepted_models.size()!=4"))
         and all(x in cur_funcs["_result"] for x in ('"native_phase_admitted":false','"native_tyre_load_measured":false',
                                                   '"hidden_server_shape_disabled_read":false')))
    active="\n".join(x.split("#",1)[0] for x in o.splitlines())
    mark("no_new_writer_launcher_or_runtime_connection",not re.search(
         r"\b(body_set_|shape_set_)|FileAccess\.open|FileAccess\.WRITE|user://|\.connect\(|ResourceLoader|\.instantiate\(|add_child\(|save_now|restore_state|\.rpc",
         active))
    base=git(args.stock_git,"cat-file","commit",BASE)
    tree=git(args.stock_git,"cat-file","tree",TREE)
    mark("exact_local_public_commit_and_tree",oid("commit",base)==BASE and oid("tree",tree)==TREE
         and base.startswith(("tree "+TREE+"\n").encode()))
    pins=re.findall(r'"res://([^"]+)":"([a-f0-9]{64})"',o)
    mark("same_17_stock_resources_in_new_cut",len(pins)==17 and pins==re.findall(r'"res://([^"]+)":"([a-f0-9]{64})"',old))
    stock={}
    for f,h in [*pins,("project.godot",PROJECT)]:
        b=git(args.stock_git,"cat-file","blob",BASE+":"+f)
        mark("pinned_stock_"+f,sha(b)==h and git(args.stock_git,"ls-tree",BASE,"--",f).decode()==f"100644 blob {oid('blob',b)}\t{f}\n")
        stock[f]=(oid("blob",b),h,b.decode())
    mark("project_has_tagged_backend_and_rate",stock["project.godot"][0]==PROJECT_OID
         and '3d/physics_engine="GodotPhysics3D"' in stock["project.godot"][2]
         and "common/physics_ticks_per_second=60" in stock["project.godot"][2])
    mark("stock_leaf_scene_sync_off", "leaf.sync_to_physics = false" in stock["game/vehicle_door.gd"][2])
    refs={}
    paths={"animatable":args.peer/"reference/animatable_body.cpp","body":args.peer/"reference/native_body.cpp",
           "local":args.peer/"reference/collision_obj.txt","server_bindings":args.server_bindings,
           "native_server":args.native_server,"main_loop":args.main_loop,"scene_tree":args.scene_tree}
    for k,path in paths.items():
        i,h=REFS[k]
        data=raw(path,h)
        mark("tagged_reference_"+k,i is None or oid("blob",data)==i)
        refs[k]=data.decode()
    mark("tagged_bound_getter_reaches_applied_global_transform",all(x in refs["server_bindings"] for x in
         ('D_METHOD("body_get_state"','D_METHOD("body_get_mode"','BIND_ENUM_CONSTANT(BODY_STATE_TRANSFORM)'))
         and seq(refs["native_server"],"GodotPhysicsServer3D::body_get_state","body_owner.get_or_null(p_body)",
                 "body->get_state(p_state)")
         and seq(refs["body"],"GodotBody3D::get_state","BODY_STATE_TRANSFORM","return get_transform()"))
    mark("kinematic_queue_is_not_applied_state",seq(refs["body"],"GodotBody3D::set_state","BODY_MODE_KINEMATIC",
         "new_transform = p_variant","if (first_time_kinematic)")
         and seq(refs["body"],"GodotBody3D::integrate_velocities","BODY_MODE_KINEMATIC","_set_transform(new_transform, false)"))
    mark("no_scene_sync_when_enabled_flag_false",seq(refs["animatable"],"_body_state_changed","if (!sync_to_physics)",
         "return;","set_global_transform(last_valid_transform)"))
    step=refs["main_loop"].split('for (int iters = 0; iters < advance.physics_steps; ++iters) {',1)[1]
    mark("tagged_phase_precedes_node_process_and_actual_step",seq(step,"_physics_frames++",
         "PhysicsServer3D::get_singleton()->sync()","PhysicsServer3D::get_singleton()->flush_queries()",
         "get_main_loop()->physics_process(", "PhysicsServer3D::get_singleton()->step(")
         and seq(refs["scene_tree"],"bool SceneTree::physics_process","flush_transform_notifications()",
                 'emit_signal(SNAME("physics_frame"))',"_process(true)"))
    mark("hidden_disabled_bit_has_no_bound_match",'"body_set_shape_disabled"' in refs["server_bindings"]
        and not re.search(r"body_get_shape_disabled|body_is_shape_disabled",refs["server_bindings"]))
    mark("gds_backend_flag_not_treated_as_phase_admission",all(x in cur_funcs["_phase_current"] for x in
         ("physics_ticks_per_second==60","physics/3d/physics_engine","_independent_phase_attested(frame)","Engine.is_in_physics_frame()")))
    mark("all_required_provider_returns_use_same_phase_guard",all(seq(cur_funcs[k],provider,"_read_scope(row,scope,frame,stamp,car,pose,phase)")
         for k,provider in [("_area_current",'_stream.call("is_area_ready",pose.origin'),
                    ("_area_current",'_stream.call("is_area_ready",at'),("_area_current",'_stream.call("cell_for"'),
                    ("_read_dry_tyre_support","scene_space.intersect_ray(ray)"),("_read_dry_tyre_support",'live_stream.call("is_ground_ready"'),
                    ("_read_dry_tyre_support",'live_game.call("_shore_height"'),("_read_dry_tyre_support",'live_player.call("water_surface_at"'),
                    ("observe",'_game.call("_shore_height"'),("observe","_ground_still_current(row,frame,car,evidence,phase)")]))
    return old,old_policy,o,p,{k:list(v[:2]) for k,v in stock.items()},reviewer["directed"]


def parse_pair(folder,o,p,mark):
    path=folder/"gdtoolkit/parser"
    for k,v in PARSER.items():raw(path/k,v)
    sys.path.insert(1,str(folder))
    from lark import Lark
    from gdtoolkit.parser.gdscript_indenter import GDScriptIndenter
    grammar=Lark.open(str(path/"gdscript.lark"),parser="lalr",start="start",postlex=GDScriptIndenter(),
                      maybe_placeholders=False,cache=False,regex=True)
    for name,source in (("observer",o),("policy",p)):
        mark("standalone_syntax_only_"+name,grammar.parse(source+"\n").data=="start")


def adapter(path):
    raw(path,ADAPTER)
    spec=spec_from_file_location("frozen_v31_adapter",path);module=module_from_spec(spec);spec.loader.exec_module(module)
    old=inspect.getsource(module.compiler)
    start='        "duplicate","pose_fits","dot","get_instance_id"})'
    need(old.count(start)==1,"adapter_methods")
    s=old.replace(start,'        "duplicate","pose_fits","dot","get_instance_id","get_setting","body_get_mode","body_get_state"})')
    need(s.count('Array|Dictionary|Vector3|int|float|bool"')==1,"adapter_types")
    s=s.replace('Array|Dictionary|Vector3|int|float|bool"','Array|Dictionary|Vector3|Transform3D|int|float|bool"')
    exec(compile(s,"<restricted-v32-adapter>","exec"),module.__dict__)
    return module


def fixtures(b,old,old_policy,o,p):
    oldpol,oldconst=b.convert_parts(old,old_policy)
    newpol,newconst=b.convert_parts(o,p)
    V,T,D,NS=b.V,b.T,b.D,b.NS
    v=lambda seq:V(*seq)
    class Matrix:
        def __init__(self,columns):self.columns=tuple(v(x) if x.__class__!=V else x for x in columns)
        @property
        def y(self):return self.columns[1]
        @property
        def z(self):return self.columns[2]
        def mul(self,r):
            return v(sum(axis.data()[k]*x for x,axis in zip(r.data(),self.columns)) for k in range(3))
        def __eq__(self,other):
            return isinstance(other,Matrix) and self.columns==other.columns
        def orthonormalized(self):return self
    identity=Matrix(((1.,0.,0.),(0.,1.,0.),(0.,0.,1.)))
    def yaw(angle):
        s,c=math.sin(angle),math.cos(angle)
        return Matrix(((c,0.,-s),(0.,1.,0.),(s,0.,c)))
    class Applied(T):
        def __init__(self,basis,origin):super().__init__(identity if basis=="I" else basis,origin)
        def __mul__(self,q):
            if isinstance(q,Applied):
                return Applied(Matrix(self.basis.mul(a) for a in q.basis.columns),self.origin+self.basis.mul(q.origin))
            return self.origin+self.basis.mul(q)
        def is_finite(self):return self.origin.is_finite() and all(axis.is_finite() for axis in self.basis.columns)
    def legacy(slot):return b.make_mock(old,oldpol,oldconst,slot,synthetic_positive=True)
    def seal(t,contract=PHASE):
        # Separate legacy convention + added immutable v3.2 domain members.
        # No sampled native/global leaf poses are authorized across frames here.
        c=t.ctx;g,co,res=t.terrain;car=t.car
        members=[DOMAIN,BASE,TREE,b.OWNER,b.LR116,STAGE,contract,TAG,PROJECT,9,t.row["slot"],
                 [t.main.uid,t.tree.uid,t.root.uid,t.world.uid,t.world.space.n,c._products.uid,c._save.uid,
                  c._lan.uid,t.stream.uid,t.player.uid,car.parent.uid,car.uid,car.rid.n],
                 g.parent.uid,g.uid,g.rid.n,co.uid,res.uid,res.rid.n,t.exact["stage_ready_frame"],
                 co.global_transform,g.owner_id,0,res.rid.n,co.transform]
        for i,panel in enumerate(t.panels):
            l,x=panel.leaf,panel.collider;r=x.shape
            members.append([i,panel.uid,l.uid,l.rid.n,x.uid,r.uid,r.rid.n,r.size,l.owner_id,0,r.rid.n,x.transform])
        return b.GateText(sha(b.Packed(members).hex_encode().encode()))
    def prep_pose(t,pose):
        """Inert fixtures define an independently authored orientation, not an OROM scene."""
        slot=t.row["slot"]
        expected=((- .943,.47,-.88),(.943,.47,-.88),(-.943,.47,.31),(.943,.47,.31),(0,.65,-.92),(0,.10,3.12)) if slot==3 \
            else ((-.988,.47,-.88),(.988,.47,-.88),(-.988,.47,.31),(.988,.47,.31),(0,.65,-.92),(0,1.23,2.18))
        t.car.global_transform=pose
        t.server.rec(t.car.rid).mode=2
        t.server.rec(t.car.rid).applied=pose
        for i,panel in enumerate(t.panels):
            at=Applied(pose.basis,pose.origin+pose.basis.mul(v(expected[i])))
            panel.global_transform=panel.leaf.global_transform=at
            state=t.server.rec(panel.leaf.rid)
            state.mode=1;state.applied=at
    def new(slot=3,positive=True,attester=True,arm=True):
        t=b.make_mock(old,oldpol,oldconst,slot,synthetic_positive=False)
        ctx=t.ctx;server=t.server;role=t.role
        role.phase="after_sync_pre_nodes"
        role.hz=60;role.time_scale=1.;role.backend="GodotPhysics3D";role.main_thread=True;role.in_physics=True
        t.state_reads=0;t.state_events=[];t.on_state=lambda rid,n:None
        t.backend_reads=0
        server.BODY_MODE_KINEMATIC=1;server.BODY_MODE_RIGID=2;server.BODY_STATE_TRANSFORM="applied_global"
        server.body_get_mode=lambda rid:server.rec(rid).mode
        def get_state(rid,sel):
            need(sel=="applied_global","wrong_server_state_selector")
            t.state_reads+=1;t.state_events.append(rid.n);t.on_state(rid,t.state_reads)
            return server.rec(rid).applied
        server.body_get_state=get_state
        prep_pose(t,Applied(yaw((-math.pi/2) if slot!=3 else 0.),t.expected_pose.origin))
        policy=NS(**vars(newpol),BASE=BASE,OWNER=b.OWNER,STAGE=STAGE,IDS=b.A(b.V2_IDS),REQUIRED_FRAMES=90,
           bay=lambda key:t.row if key==b.V2_IDS[slot] else D(),pose_fits=lambda r,pose,y:y==t.row["ground_y"])
        class Engine:
            @property
            def physics_ticks_per_second(self):return role.hz
            @property
            def time_scale(self):return role.time_scale
            def is_in_physics_frame(self):return role.in_physics
            def get_physics_frames(self):return role.value
        def backend(key):
            need(key=="physics/3d/physics_engine","wrong_backend_key")
            t.backend_reads+=1
            return role.backend
        env=dict(newconst,PhysicsServer3D=server,Policy=policy,Engine=Engine(),Time=NS(get_ticks_msec=lambda:role.ms),
                 Thread=NS(is_main_thread=lambda:role.main_thread),ProjectSettings=NS(get_setting=backend),
                 NATIVE_RECEIPT_SHA256=b.GateText("PORTABLE_ONLY" if positive else ""),
                 OWNER_LR116=b.LR116, MOUNT_DOMAIN=DOMAIN,TREE=TREE, PROFILE="isolated_offline_dry_observer",
                 WORLD="game",PRODUCT="products",MAIN="res://game/main.tscn",PHASE_CONTRACT=PHASE,
                 ENGINE_SOURCE_TAG=TAG,PROJECT_SHA256=PROJECT,Transform3D=Applied)
        def link(name,args,scopes):
            fn=b.translate(o,name,"ctx"+(","+args if args else ""),tuple(scopes.split()),env)
            setattr(ctx,name,lambda *a:fn(ctx,*a))
        link("_independent_phase_attested","_frame","")
        if attester:
            ctx._independent_phase_attested=lambda f:role.phase=="after_sync_pre_nodes" and role.value==f
        link("_phase_current","frame","_independent_phase_attested")
        link("_pose_owner","body,world,space,rid,identity,mode,frame","_phase_current _game")
        link("_body_world_pose","body,world,space,mode,frame","_phase_current _pose_owner")
        link("_panel_physics_stamp","row,car,frame,panels","_phase_current _game _same_mount _body_world_pose")
        link("_mount_digest","stamp,epoch","")
        link("_read_scope","row,scope,frame,stamp,car,pose,phase",
             "_scope _lease_role _live_role _local_safe _mount_current _mounted _panel_physics_stamp _phase_current")
        link("_area_current","row,car,scope,frame,stamp,pose,phase","_stream _read_scope")
        link("_read_dry_tyre_support","row,car,scope,frame,stamp,pose,phase","_read_scope _area_current _mounted _game _stream _player")
        link("_ground_still_current","row,frame,car,evidence,phase","_panel_set _ground_stamp _anchor_ground")
        window="_last_frame _last_physics_stamp _frames _support_identity _shape_identity _stage_ready_frame _resource_identity _support_frame _panel_signature _anchor_pose"
        link("_reset_interval","",window)
        link("_result","state,why,id","_frames")
        link("observe","scope,id",window+" _scope _vehicle _result _live_role revoke _fleet _read_scope _reset_interval _game _read_dry_tyre_support _ground_still_current _phase_current _panel_physics_stamp _mounted")
        link("arm","game,epoch,id,external_record","_scope _high_scope _approved_record _script_is _matching_source _game _products _save _stream _player _clear _lan _bound_offline _stock_car _fleet _mount_snapshot _matches_expected _current_fleet _expected_mount _mounted _issued_ms _limit_ms _lease_role _vehicle _phase_current _panel_physics_stamp")
        ctx._reset_interval()
        t.precommit=seal(t)
        ctx._approved_record=lambda raw,epoch,id:D(mount_sha256=t.precommit,age_limit_ms=7000)
        def choose():
            ctx._clear()
            return ctx.arm(t.main,9,b.V2_IDS[slot],"INERT_APPROVAL")
        t.arm=choose
        t.stamp=lambda:ctx._panel_physics_stamp(t.row,t.car,role.value,ctx._mounted.get("panel_signature",D()))
        t.go=lambda phase=None:ctx._read_dry_tyre_support(t.row,t.car,9,role.value,role.ms,t.car.global_transform,
                                                       t.stamp() if phase is None else phase)
        t.observe=lambda:ctx.observe(9,b.V2_IDS[slot])
        if positive and attester and arm:need(t.arm(),"synthetic_fresh_arm")
        t.state_reads=0;t.state_events.clear()
        return t
    return legacy,new,Applied,yaw,prep_pose,seal


def exercises(b,old,oldp,o,p,peer_directed,mark):
    legacy,new,Applied,yaw,prep,seal=fixtures(b,old,oldp,o,p)
    empty=b.D()
    V=b.V
    drift=lambda f,delta=.20:Applied(f.basis,f.origin+V(delta,0,0))
    def server_at(t,i=5):return t.server.rec(t.panels[i].leaf.rid)
    def trace(slot):
        return ["height","area","area"]+(["cell"] if slot==3 else [])+["ray","ready","height","water"]*4
    def coordinates(stages):
        return [(a,stages[:i].count(a)+1) for i,a in enumerate(stages)]
    def no_action(r):
        return not any(v for k,v in r.items() if k.startswith("may_") or k in
                       ("native_phase_admitted","native_tyre_load_measured","hidden_server_shape_disabled_read"))
    for label,positive in (("literal_empty_receipt",False),("nonempty_mock_receipt_without_dispatch_attester",True)):
        t=new(positive=positive,attester=False,arm=False)
        mark(label,not t.arm() and t.observe()["state"]=="hold" and not t.go(empty)
             and not t.ctx._independent_phase_attested(70)
             and t.ctx._body_world_pose(t.car,t.world,t.world.space,2,70) is None
             and not t.state_reads and not t.count["trace"])
    for slot in (1,2,3):
        t=new(slot)
        stamp=t.stamp()
        result=t.go(stamp)
        mark("coherent_yawed_6_applied_leaves_and_4_nominal_rays_"+str(slot),
             stamp and stamp["world"]==t.world.uid and stamp["space"]==t.world.space and len(stamp["leaves"])==6
             and result["count"]==4 and result["panel_world_pose"]==stamp and
             [a[2] for a in stamp["leaves"]]==[x.leaf.rid for x in t.panels])
        mark("independent_v32_precommit_and_no_v31_reuse_"+str(slot),t.precommit==seal(t) and
             t.ctx._mount_digest(t.ctx._mounted,9)==t.precommit and t.precommit!=b.fixture_digest(t)
             and not t.ctx._matches_expected(t.ctx._mounted,seal(t,"other_phase"),9))
        t.role.value+=1
        mark("old_frame_seal_refused_"+str(slot),not t.go(stamp))
        mark("classified_read_never_grants_actions_"+str(slot),no_action(t.observe()))
    # Reconstruct the prior twelve same-RID examples, including the false
    # positive in v3.1 rather than assuming the peer prose describes execution.
    old_new=[]
    for slot,(stage,num) in product((1,2,3),(("ray",1),("ready",2),("height",3),("water",4))):
        prev=legacy(slot)
        rec=server_at(prev)
        mount=b.T(b.Basis.IDENTITY,prev.expected_pose.origin+prev.panels[5].position)
        prev.panels[5].leaf.global_transform=mount;rec.applied=mount
        prev.server.body_get_state=lambda rid,_:prev.server.rec(rid).applied
        def change_old(a,n):
            if (a,n)==(stage,num):rec.applied=b.T(mount.basis,mount.origin+V(.20,0,0))
        prev.hooks.on_event=change_old
        before=prev.go()
        need(before["count"]==4 and rec.applied!=prev.panels[5].leaf.global_transform
             and prev.ctx._matches_expected(prev.ctx._mount_snapshot(prev.row,prev.car,70),prev.precommit,9),
             "exact_prior_residue_"+str((slot,stage,num)))
        t=new(slot);rec2=server_at(t);f=rec2.applied
        def change_new(a,n):
            if (a,n)==(stage,num):rec2.applied=drift(f)
        t.hooks.on_event=change_new
        # The peer's private replay omitted the initial height query.
        sequence=trace(slot)[1:]
        start=coordinates(sequence).index((stage,num))+1
        after=t.go()
        need(not after and t.count["trace"]==sequence[:start] and rec2.applied!=f,"residue_not_cut_at_boundary")
        old_new.append(dict(slot=slot,stage=stage,ordinal=num,v31_count=before["count"],v32_count=0))
    mark("all_12_exact_prior_false_positives_refused",len(old_new)==12 and
         [[x["slot"],x["stage"],x["ordinal"],x["v31_count"],.2] for x in old_new]==
         peer_directed["same_context_server_global_pose_discrepancies_still_accepted"])
    matrix=0
    for slot in (1,2,3):
        all_steps=trace(slot)
        for panel,(phase,n),mode in product(range(6),coordinates(all_steps),("shift","rotation")):
            t=new(slot);rec=server_at(t,panel);initial=rec.applied
            altered=drift(initial) if mode=="shift" else Applied(yaw(.31),initial.origin)
            boundary=coordinates(all_steps).index((phase,n))+1
            def hook(a,q):
                if (a,q)==(phase,n):rec.applied=altered
            t.hooks.on_event=hook
            r=t.observe()
            need(r["state"]=="hold" and r["consecutive_frames"]==0 and t.count["trace"]==all_steps[:boundary]
                 and t.panels[panel].leaf.global_transform==initial and no_action(r),
                 "retained_or_misplaced_read_"+str((slot,panel,phase,n,mode)))
            matrix+=1
    mark("every_registered_leaf_each_provider_boundary_translation_and_rotation",matrix==696)

    for field,value in (("mode",2),("applied",None),("applied",[1,2,3]),("uid",42),("space",b.I(19))):
        t=new();setattr(server_at(t),field,value)
        mark("pre_provider_reject_"+field+"_"+str(value if field!="space" else "foreign"),t.observe()["state"]=="hold" and not t.count["trace"])
    for f in (lambda q:Applied(q.basis,V(math.nan,q.origin.y,0.)),lambda q:Applied(yaw(math.nan),q.origin),
              lambda q:Applied(q.basis,V(q.origin.x,math.inf,q.origin.z))):
        t=new();rec=server_at(t);rec.applied=f(rec.applied)
        need(t.observe()["state"]=="hold" and not t.count["trace"],"bad_typed_transform")
    mark("nonfinite_basis_or_origin_does_not_certify",True)
    for key,val in (("phase","node_physics_callback"),("phase","after_step"),("hz",30),
                    ("backend","Jolt Physics"),("time_scale",2.),("main_thread",False),("in_physics",False)):
        t=new();setattr(t.role,key,val)
        mark("phase_gate_"+key+"_"+str(val),t.observe()["state"]=="hold" and not t.state_reads and not t.count["trace"])
    t=new();f=server_at(t).applied
    server_at(t).applied=drift(f);server_at(t).queued=f
    mark("queued_target_does_not_grant_applied_match",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new();f=server_at(t).applied
    server_at(t).queued=drift(f)
    first=t.observe()
    server_at(t).applied=server_at(t).queued;t.role.value+=1
    mark("matching_applied_state_does_not_certify_hidden_queue_or_next_frame",first["consecutive_frames"]==1
         and t.observe()["state"]=="hold" and len(t.count["trace"])==len(trace(3)))
    t=new();pnl=t.panels[5];pending=drift(pnl.leaf.global_transform)
    pnl.global_transform=pnl.leaf.global_transform=server_at(t).applied=pending
    mark("same_injected_node_and_server_pose_not_a_reference",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new();t.server.rec(t.car.rid).applied=drift(t.car.global_transform)
    mark("authoritative_chassis_and_scene_mismatch_held",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new();t.ctx._high_scope=0;rec=server_at(t);rec.applied=drift(rec.applied)
    mark("incorrect_physical_pose_refuses_arm_even_if_local_mount_digest_same",not t.arm()
         and not t.ctx._mounted and not t.count["trace"])
    t=new();rec=server_at(t);q=rec.applied
    def fail_getter(rid,n):
        if rid==t.panels[5].leaf.rid:
            t.role.value+=1
    t.on_state=fail_getter
    mark("body_stamp_refuses_frame_change_during_applied_getter",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new();q=server_at(t).applied
    t.on_state=lambda rid,n:setattr(server_at(t),"space",b.I(999)) if rid==t.panels[5].leaf.rid else None
    mark("body_stamp_refuses_space_rebind_during_applied_getter",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new()
    t.on_state=lambda rid,n:setattr(t.role,"ms",500) if rid==t.panels[5].leaf.rid else None
    mark("body_read_cannot_outlive_sample_time_budget",t.observe()["state"]=="hold" and not t.count["trace"])
    t=new()
    init=t.observe()
    prep(t,drift(t.car.global_transform,.001))
    second=t.observe()
    mark("coherent_pose_change_on_duplicate_frame_resets_window",init["consecutive_frames"]==1 and
         second["state"]=="hold" and second["consecutive_frames"]==0
         and second["reason"]=="same_frame_applied_panel_pose_changed" and len(t.count["trace"])==len(trace(3)))
    t=new();before=t.car.global_transform;seal_digest=t.precommit
    for i in range(90):
        t.role.value=70+i
        prep(t,drift(before,.0001*i))
        result=t.observe()
        need(result["consecutive_frames"]==i+1 and (result["state"]=="source_sample")== (i==89)
             and t.ctx._expected_mount==seal_digest and no_action(result),"valid_inert_window_with_varying_aligned_poses")
        old_reads=t.count["rays"]
        repeated=t.observe()
        need(repeated["consecutive_frames"]==i+1 and repeated["reason"]=="repeated_physics_frame_not_counted"
             and t.count["rays"]==old_reads,"duplicate_sample")
    mark("90_coherent_inert_frames_without_hashing_world_poses_across_frames",t.count["rays"]==360)
    old_window=legacy(3)
    rec=server_at(old_window)
    mount=b.T(b.Basis.IDENTITY,old_window.expected_pose.origin+old_window.panels[5].position)
    old_window.panels[5].leaf.global_transform=mount
    rec.applied=b.T(mount.basis,mount.origin+V(.20,0,0))
    for i in range(90):
        old_window.role.value=70+i
        previous=old_window.observe()
        need(previous["consecutive_frames"]==i+1,"prior_false_positives_not_reproduced")
    mark("exact_v31_90_frame_inert_residual_recreated",previous["state"]=="source_sample"
         and old_window.count["rays"]==360 and peer_directed["global_pose_mismatch_synthetic_frames_still_accepted"]==90)
    t=new();t.ctx._frames=89;t.ctx._last_frame=69
    f=server_at(t).applied
    def break_window(a,n):
        if (a,n)==("ray",1):server_at(t).applied=drift(f)
    t.hooks.on_event=break_window
    r=t.observe()
    need(r["state"]=="hold" and r["consecutive_frames"]==0,"89_plus_bad_frame")
    for i in range(1,90):
        t.role.value=70+i
        r=t.observe()
        need(r["state"]=="hold" and r["consecutive_frames"]==0,"mismatched_window_cannot_promote")
    mark("90_frame_persisted_mismatch_no_positive_frame",t.count["rays"]==1)
    t=new()
    def hidden(a,n):
        if (a,n)==("ray",1):server_at(t).simulated_hidden_disabled=True
    t.hooks.on_event=hidden
    r=t.observe()
    mark("hidden_per_shape_native_disabled_still_outside_readback",r["consecutive_frames"]==1
          and no_action(r) and server_at(t).simulated_hidden_disabled)
    preserved=("node_disabled","owner_disabled","box_resource_changed","box_transform_changed","server_actor",
               "wrong_server_data","coherent_owner_change","ground_resource_change","terrain_ready_changed")
    for name in preserved:
        t=new()
        prior={k:(r.mode,r.applied) for k,r in t.server.bodies.items() if hasattr(r,"mode")}
        b.change(t,name)
        # v3.1's inert register overwrites an entire record. Preserve the
        # unrelated applied body fields to isolate each local shape edit.
        for k,(mode,pose) in prior.items():
            r=t.server.bodies.get(k)
            if r is not None and not hasattr(r,"mode"):
                r.mode=mode;r.applied=pose
        mark("v31_registration_hold_retained_"+name,t.observe()["state"]=="hold" and not t.count["trace"])
    return dict(prior_exact_residue_replaced=old_new,all_panel_provider_mismatch_controls=matrix,
                coherent_inert_consecutive_frames=90,prior_negative_90_frame_window_now_held=True,
                real_phase_attested=False,actual_physics_samples=0,
                observational_limit="Only bracket-visible applied transforms. No hidden disabled bit, future pending target, or fully reverted interior change observed.")


def main():
    cli=argparse.ArgumentParser()
    for flag in ("v31","peer","stock-git","parser-dir","server-bindings","native-server","main-loop","scene-tree"):
        cli.add_argument("--"+flag,type=Path,required=True)
    a=cli.parse_args()
    checks={}
    def section(k):
        checks[k]=[]
        def mark(n,ok):
            need(ok,n)
            need(n not in checks[k],"duplicate_"+n)
            checks[k].append(n)
        return mark
    old,old_policy,o,p,blobs,directed=sources(a,section("source"))
    parse_pair(a.parser_dir,o,p,section("standalone_syntax"))
    b=adapter(a.v31/"qa/replay_fleet_v3_1.py")
    run=exercises(b,old,old_policy,o,p,directed,section("inert_paths"))
    receipt={"schema":"orom.lr116.fleet-v3.2.source-checks/1",
      "result":"PASS_NARROW_APPLIED_LEAF_GLOBAL_POSE_CORRECTION__INDEPENDENT_REVIEW_AND_NATIVE_HOLD",
      "stock":BASE,"stock_tree":TREE,"stock_blobs_and_sha256":blobs,"reviewed_v31_manifest":MAN31,"reviewed_v31_observer":OBS31,
      "reviewed_v31_independent_receipt":PEER31,"tagged_engine_source":TAG,"tagged_source_pins":REFS,
      "prospective_phase":PHASE,"native_or_real_vehicle_tests":0,"native_admission":False,
      "check_counts":{k:len(v) for k,v in checks.items()},"checks":checks,"inert":run,
      "exact_observer_sha256":sha(o.encode()),"exact_policy_sha256":sha(p.encode()),"parser_pins":PARSER}
    print(json.dumps(receipt,ensure_ascii=False,indent=2,sort_keys=True,allow_nan=False))


if __name__=="__main__":
    main()
