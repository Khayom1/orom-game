import hashlib
from pathlib import Path
import sys
import difflib

v, new = map(Path,sys.argv[1:3])
old = v/"game/lr113_fleet_v3_1"
out = new/"game/lr116_fleet_v3_2"
obs = old/"dry_parking_observer.gd"
policy = old/"dry_policy.gd"
need=lambda x: x or sys.exit("unmatched input")
need(hashlib.sha256((v/"freeze-manifest.json").read_bytes()).hexdigest()=="4eb251b078b6da78be8c91cd07d5c8f07c3726bb8753c8a08b0e59caf1d4d791")
need(hashlib.sha256(obs.read_bytes()).hexdigest()=="a301ebb4f0a7b44ebd203e60393b7e94cef6e8e414c67e8dae8e58bdd36e2686")
need(hashlib.sha256(policy.read_bytes()).hexdigest()=="8939dd218e7f5542d23a3dfe76808cd14b07c7ce0b653af053f2e1149ab2ffa3")
a=obs.read_text()
s=a
def change(before,after,n=1):
    global s
    need(s.count(before)==n)
    s=s.replace(before,after)

change('res://game/lr113_fleet_v3_1/dry_policy.gd','res://game/lr116_fleet_v3_2/dry_policy.gd')
change('const MOUNT_DOMAIN := "orom.lr113.stock-registered-shapes/3.1"',
       'const MOUNT_DOMAIN := "orom.lr113.stock-registered-shapes-and-phase/3.2"\n'
       'const PHASE_CONTRACT := "godotphysics3d_scene_tree_pre_nodes_after_sync_exact_closed_pose_v1"\n'
       'const ENGINE_SOURCE_TAG := "35e80b3a8822a9df9be390814b62f44c0a9c69e8"\n'
       'const PROJECT_SHA256 := "6f8f99ac1eefe74376b7a4028d3c80fa36153d45e609c417357b8970bed64549"')
change('var _last_frame := -1','var _last_frame := -1\nvar _last_physics_stamp: Dictionary = {}')
change('\t\t"native_tyre_load_measured":false,',
       '\t\t"native_phase_admitted":false,"hidden_server_shape_disabled_read":false,\n'
       '\t\t"native_tyre_load_measured":false,')
change('\t\tif FileAccess.get_sha256(p)!=STOCK_PINS[p]:\n\t\t\treturn false\n\treturn true',
       '\t\tif FileAccess.get_sha256(p)!=STOCK_PINS[p]:\n\t\t\treturn false\n'
       '\treturn FileAccess.get_sha256("res://project.godot")==PROJECT_SHA256')
change('r.size()!=11 or r.get("schema")!="orom.lr113.independent-dry-stock-observer/3.1"',
       'r.size()!=14 or r.get("schema")!="orom.lr113.independent-dry-stock-observer/3.2" \\\n'
       '\t\t\tor r.get("phase_contract")!=PHASE_CONTRACT or r.get("engine_source_tag")!=ENGINE_SOURCE_TAG \\\n'
       '\t\t\tor r.get("project_sha256")!=PROJECT_SHA256')
change('\tvar approved := _approved_record(external_record,epoch,id)',
       '\tvar frame := Engine.get_physics_frames()\n'
       '\tif not _phase_current(frame):\n\t\treturn false\n'
       '\tvar approved := _approved_record(external_record,epoch,id)')
change('\tvar frame := Engine.get_physics_frames()\n\tvar selected: RigidBody3D', '\tvar selected: RigidBody3D')
change('or frame!=Engine.get_physics_frames():\n\t\t_clear()\n\t\treturn false\n\t_expected_mount=expected',
       'or not _phase_current(frame):\n\t\t_clear()\n\t\treturn false\n'
       '\tif _panel_physics_stamp(lane,selected,frame,stamp["panel_signature"]).is_empty() \\\n'
       '\t\t\tor not _bound_offline() or not _current_fleet() or not _phase_current(frame):\n'
       '\t\t_clear()\n\t\treturn false\n\t_expected_mount=expected')
change('\t_last_frame=-1\n\t_support_identity', '\t_last_frame=-1\n\t_last_physics_stamp={}\n\t_support_identity')
change('func _mount_snapshot(row:',sys.stdin.read().rstrip()+"\n\n\nfunc _mount_snapshot(row:")
change('[MOUNT_DOMAIN,Policy.BASE,TREE,Policy.OWNER,OWNER_LR116,Policy.STAGE,epoch,stamp["slot"],stamp["actors"],',
       '[MOUNT_DOMAIN,Policy.BASE,TREE,Policy.OWNER,OWNER_LR116,Policy.STAGE,\n'
       '\t\tPHASE_CONTRACT,ENGINE_SOURCE_TAG,PROJECT_SHA256,epoch,stamp["slot"],stamp["actors"],')
change('func _read_scope(row: Dictionary, scope: int, frame: int, stamp: int, car: RigidBody3D, pose: Transform3D) -> bool:',
       'func _read_scope(row: Dictionary, scope: int, frame: int, stamp: int, car: RigidBody3D, pose: Transform3D, phase: Dictionary) -> bool:')
change('or frame!=Engine.get_physics_frames():\n\t\treturn false\n\tvar now := Time.get_ticks_msec()',
       'or phase.is_empty() or phase.get("frame")!=frame or not _phase_current(frame):\n'
       '\t\treturn false\n\tvar now := Time.get_ticks_msec()')
change('\treturn car.global_transform==pose and _local_safe(car) and _mount_current(row,car,frame,scope)',
       '\tif car.global_transform!=pose or not _local_safe(car) or not _mount_current(row,car,frame,scope):\n'
       '\t\treturn false\n'
       '\tif _panel_physics_stamp(row,car,frame,_mounted["panel_signature"])!=phase:\n'
       '\t\treturn false\n'
       '\tvar after := Time.get_ticks_msec()\n'
       '\treturn _phase_current(frame) and Policy.same_sample(scope,_scope,_live_role(scope,after),_lease_role,stamp,after) \\\n'
       '\t\tand is_instance_valid(car) and car.global_transform==pose and _local_safe(car)')
change('func _area_current(row: Dictionary, car: RigidBody3D, scope: int, frame: int, stamp: int, pose: Transform3D) -> bool:',
       'func _area_current(row: Dictionary, car: RigidBody3D, scope: int, frame: int, stamp: int, pose: Transform3D, phase: Dictionary) -> bool:')
change('stamp: int, pose: Transform3D) -> Dictionary:\n\tif not _read_scope','stamp: int, pose: Transform3D, phase: Dictionary) -> Dictionary:\n\tif not _read_scope')
n=s.count('_read_scope(row,scope,frame,stamp,car,pose)')
need(n==16)
change('_read_scope(row,scope,frame,stamp,car,pose)','_read_scope(row,scope,frame,stamp,car,pose,phase)',n)
change('_area_current(row,car,scope,frame,stamp,pose)','_area_current(row,car,scope,frame,stamp,pose,phase)')
change('_read_dry_tyre_support(row,car,scope,frame,stamp,pose)','_read_dry_tyre_support(row,car,scope,frame,stamp,pose,phase)')
change('\tvar scene_space := space.direct_space_state\n\tvar rids:',
       '\tvar scene_space := space.direct_space_state\n'
       '\tif not _read_scope(row,scope,frame,stamp,car,pose,phase):\n\t\treturn {}\n\tvar rids:')
change('"min_modeled_compression_m":accepted_models.min()}', '"min_modeled_compression_m":accepted_models.min(),"panel_world_pose":phase.duplicate(true)}')
change('evidence: Dictionary) -> bool:\n\treturn not evidence.is_empty() and evidence.get("count")==4',
       'evidence: Dictionary, phase: Dictionary) -> bool:\n'
       '\treturn not evidence.is_empty() and evidence.get("count")==4 and evidence.get("panel_world_pose")==phase')
change('\tvar stamp: int = Time.get_ticks_msec()\n\tif not _live_role',
       '\tvar frame: int = Engine.get_physics_frames()\n'
       '\tif not _phase_current(frame):\n\t\t_reset_interval()\n'
       '\t\treturn _result("hold","no_independent_pre_node_solver_phase",id)\n'
       '\tvar stamp: int = Time.get_ticks_msec()\n\tif not _live_role')
change('\tvar frame: int = Engine.get_physics_frames()\n\tvar pose := car.global_transform',
       '\tvar pose := car.global_transform\n'
       '\tvar phase := _panel_physics_stamp(row,car,frame,_mounted.get("panel_signature",{}))')
change('\tvar phase := _panel_physics_stamp(row,car,frame,_mounted.get("panel_signature",{}))\n\tif not _read_scope',
       '\tvar phase := _panel_physics_stamp(row,car,frame,_mounted.get("panel_signature",{}))\n'
       '\tif phase.is_empty():\n\t\t_reset_interval()\n'
       '\t\treturn _result("hold","applied_chassis_or_panel_pose_unmatched",id)\n\tif not _read_scope')
change('\tif frame==_last_frame:\n\t\treturn _result("observe","repeated_physics_frame_not_counted",id)',
       '\tif frame==_last_frame:\n'
       '\t\tif _last_physics_stamp!=phase:\n'
       '\t\t\t_reset_interval()\n'
       '\t\t\treturn _result("hold","same_frame_applied_panel_pose_changed",id)\n'
       '\t\treturn _result("observe","repeated_physics_frame_not_counted",id)')
change('_ground_still_current(row,frame,car,evidence)', '_ground_still_current(row,frame,car,evidence,phase)')
change('\t_last_frame=frame\n\t_frames=', '\t_last_frame=frame\n\t_last_physics_stamp=phase.duplicate(true)\n\t_frames=')

p=policy.read_text()
nextp=p.replace('exact90_stock_dry_parking_observer_v3_1','exact90_stock_dry_parking_observer_v3_2')
need(nextp!=p)
(out/"dry_parking_observer.gd").write_text(s)
(out/"dry_policy.gd").write_text(nextp)
diff=list(difflib.unified_diff(a.splitlines(True),s.splitlines(True),
     fromfile="v3.1/dry_parking_observer.gd",tofile="v3.2/dry_parking_observer.gd")) + list(
     difflib.unified_diff(p.splitlines(True),nextp.splitlines(True),fromfile="v3.1/dry_policy.gd",tofile="v3.2/dry_policy.gd"))
(new/"qa/narrow-delta.patch").write_text("".join(diff))
