#!/usr/bin/env python3
"""Derive the detached candidate in memory from exactly one public #90 file."""
from hashlib import sha256
from difflib import unified_diff

OLD="c9001e5a556664b44f81bf35e33c29850afcd350aa771f0bd479fa82b4575d63"


def replace1(s,a,b):
    if s.count(a)!=1:
        raise ValueError("exact authored patch context")
    return s.replace(a,b,1)


def candidate(raw):
    if sha256(raw).hexdigest()!=OLD:
        raise ValueError("public stock preimage")
    s=raw.decode("utf-8")
    s=replace1(s,"const MAX_FLOOR_SLIDES:=8\n","""const MAX_FLOOR_SLIDES:=8
# A short publish-time recheck only. Oversized paths wait for current passage.
const MAX_COMMIT_SUPPORT_POINTS:=24
const MAX_COMMIT_SEGMENTS:=8
const MAX_COMMIT_ORIGIN_DRIFT:=.055
const MAX_COMMIT_FLOOR_DRIFT:=.055
""")
    s=replace1(s,"var _local_waypoints:=0\n","""var _local_waypoints:=0
var _job_world:World3D
var _job_tree:SceneTree
var _job_owner:Node
var _job_rid:=RID()
var _candidate:Array[Vector3]=[]
var _candidate_local:=0
""")
    s=replace1(s,"\t_actor_ref=weakref(actor)\n\t_original.assign(actor.route)\n",
"""\t_actor_ref=weakref(actor)
\t_job_world=actor.get_world_3d();_job_tree=actor.get_tree();_job_owner=actor.ecosystem;_job_rid=actor.get_rid()
\t_original.assign(actor.route)
""")
    s=replace1(s,"""func _advance(actor:CharacterBody3D)->void:
\tif actor.global_position.distance_to(_origin)>.55:
\t\tcancellations+=1;_cancel();_retry=.25;return
""","""func _job_current(actor:CharacterBody3D)->bool:
\treturn is_instance_valid(actor) and actor.is_inside_tree() and actor.is_physics_processing() and _actor_ref.get_ref()==actor and actor.get_rid()==_job_rid and actor.get_tree()==_job_tree and actor.get_world_3d()==_job_world and actor.ecosystem==_job_owner and retains_goal(actor) and actor.route==_original

func _stale_job()->void:
\tcancellations+=1;_cancel();_retry=.25

func _advance(actor:CharacterBody3D)->void:
\tif not _job_current(actor) or actor.global_position.distance_to(_origin)>.55:
\t\t_stale_job();return
""")
    s=replace1(s,"""\t\tactor.route=result;_local_waypoints=local_count
\t\tdetours+=1;waiting=false;_blocked_age=0.0;_probe_timer=.12
\t\t_cancel()

func _failed()->void:
""","""\t\t_candidate.assign(result);_candidate_local=local_count;_phase="commit"
\tif _phase=="commit":_commit_current_prefix(actor)

func _commit_support(actor:CharacterBody3D,at:Vector3)->int:
\tif not at.is_finite():return 0
\tvar navigation:AStarGrid2D=actor.ecosystem.nav
\tvar cell:=Vector2i(roundi(at.x/navigation.cell_size.x),roundi(at.z/navigation.cell_size.y))
\tif not navigation.region.has_point(cell):return 0
\tvar water:float=actor.water_surface_at(at.x,at.z)
\tif is_finite(water) and water-at.y>.72:return 0
\tif not _reserve_queries(1):return -1
\tvar ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.55,at-Vector3.UP*.55,1)
\tray.exclude=[actor.get_rid()]
\tphysics_queries+=1
\tvar hit:=actor.get_world_3d().direct_space_state.intersect_ray(ray)
\tif hit.is_empty():return 0
\tvar normal:Vector3=hit.normal
\tvar point:Vector3=hit.position
\treturn 1 if normal.y>=.72 and absf(point.y-at.y)<=MAX_COMMIT_FLOOR_DRIFT else 0

func _commit_current_prefix(actor:CharacterBody3D)->void:
\tif not _job_current(actor) or actor.global_position.distance_to(_origin)>MAX_COMMIT_ORIGIN_DRIFT:
\t\t_stale_job();return
\tif _path.size()>MAX_COMMIT_SUPPORT_POINTS or _candidate_local<1 or _candidate_local>MAX_COMMIT_SEGMENTS:
\t\t_failed();return
\t# Do not retain any successful commit-time check across a physics tick or
\t# budget shortfall. The ordinary walker remains braked for every HOLD.
\tvar frame:=Engine.get_physics_frames()
\tvar origin:Vector3=actor.global_position
\tfor index in _path.size():
\t\tvar at:Vector3=origin if index==0 else _path[index]
\t\tvar support:=_commit_support(actor,at)
\t\tif support<0:return
\t\tif support==0:_failed();return
\tvar start:=origin
\tfor index in _candidate_local:
\t\tif not _reserve_queries(1):return
\t\tvar finish:Vector3=_candidate[index]
\t\tvar swept:=_cast_clear(actor,start,finish)
\t\tif swept<0:return
\t\tif swept==0:_failed();return
\t\tstart=finish
\tif not _job_current(actor) or Engine.get_physics_frames()!=frame or actor.global_position!=origin:
\t\t_stale_job();return
\tactor.route=_candidate.duplicate();_local_waypoints=_candidate_local
\tdetours+=1;waiting=false;_blocked_age=0.0;_probe_timer=.12
\t_cancel()

func _failed()->void:
""")
    s=replace1(s,"\t_phase=\"\";_grid=null;_heights.clear();_original.clear();_path.clear();_path_cells.clear();_goal_index=-1\n",
"""\t_phase="";_grid=null;_heights.clear();_original.clear();_path.clear();_path_cells.clear();_goal_index=-1
\t_job_world=null;_job_tree=null;_job_owner=null;_job_rid=RID();_candidate.clear();_candidate_local=0
""")
    return s.encode("utf-8")


def patch(raw,out):
    return "".join(unified_diff(raw.decode().splitlines(True),out.decode().splitlines(True),
            "public90/game/npc_obstacle_steering.gd","candidate/npc_obstacle_steering.gd",n=3)).encode()
