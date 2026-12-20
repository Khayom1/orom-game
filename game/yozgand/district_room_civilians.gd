extends "res://game/yozgand/district_market_life.gd"
## Shared civic staff use exactly the same authored doorway / stall positions,
## duty table and skinned workwear as Solo. No local economy or crowd AI runs
## twice. The host supplies one room timeline; each phone samples the same
## analytic motion on the public footpath even when the host is in another town.
## Only nearby people acquire a visual rig. They are not authoritative blockers.
const Rig := preload("res://game/character_visual.gd")
const Outfit := preload("res://game/yozgand/panj_workwear.gd")
const STEP_SPEED := 1.26
const MAX_NEAR := 4
var wire: RefCounted
var tracks := {}
var focus_seconds := 0.
var enabled_last := false
var _feet := {}
var _anim_age := {}
var _schedule := {}
var _evaluated := -1
var _rig_available := false

class Replica extends CharacterBody3D:
	var avatar: Node3D
	var destination := Vector3.ZERO
	var ecosystem: Node3D

func mount(terrain: Node3D, observer: CharacterBody3D, channel: RefCounted) -> void:
	land=terrain; player=observer; wire=channel
	_prepare_sites()
	_rig_available=ResourceLoader.exists(Rig.MODELS[4])

func _build_drop_box(_site: Node3D) -> void:
	pass # Physical inventory / economy is owned by Solo; no duplicate collision.

func _clear_people() -> void:
	for role: StringName in workers: workers[role].queue_free()
	workers.clear(); tracks.clear(); _anim_age.clear(); _evaluated=-1

func _resolve_feet(role: StringName) -> PackedVector3Array:
	if _feet.has(role):return _feet[role]
	var result:=PackedVector3Array()
	for p: Vector3 in anchors[role]:
		var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.72,p-Vector3.UP*.64,1)
		var h:=get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty() or h.normal.y<.78 or absf(h.position.y-p.y)>.46:return PackedVector3Array()
		result.append(h.position)
	_feet[role]=result
	return result

func _materialize(role: StringName, pos: Vector3) -> void:
	if workers.has(role):return
	var b:=Replica.new()
	b.name="Room_"+String(role); b.ecosystem=self
	b.collision_layer=0; b.collision_mask=0
	b.set_meta(&"district_job",role)
	b.set_meta(&"display_name","Борбардори мағоза" if role==&"loader" else ("Фурӯшандаи бозор" if role==&"seller" else Day.SERVICES[role][2]))
	b.position=to_local(pos)
	add_child(b)
	b.avatar=Rig.new(); b.avatar.model_index=4; b.add_child(b.avatar)
	Outfit.dress(b,role)
	workers[role]=b; _anim_age[role]=0.
	# Authored accessories stay attached and visible. This presentation does
	# not run an independent wearer locomotion/inspection simulation.
	var kit:=b.get_node_or_null("PanjShiftKit")
	if is_instance_valid(kit):kit.set_physics_process(false)

func _nearby() -> void:
	_resolve_sites()
	var best:=&""; var best_d:=IN_RANGE*IN_RANGE
	for role: StringName in _all_roles:
		if not anchors.has(role):continue
		var p:Vector3=anchors[role][1]
		var d:=player.global_position.distance_squared_to(p)
		var eligible:bool=state[role] not in [&"off_shift",&"taxi_shift"]
		if workers.has(role):
			if not eligible or d>OUT_RANGE*OUT_RANGE:
				workers[role].queue_free();workers.erase(role);tracks.erase(role);_anim_age.erase(role)
			continue
		if eligible and d<best_d and not _resolve_feet(role).is_empty():
			best=role;best_d=d
	if best!=&"" and workers.size()<MAX_NEAR:
		var t:=_track(best)
		_materialize(best,pose(t,wire.minutes()).origin)
		tracks[best]=t

func _track(role: StringName) -> Dictionary:
	var path:PackedVector3Array=_feet[role]
	var curr:=Day.post(state,role)
	var then:=curr;var elapsed:=7
	for step in range(1,8):
		var before:=Day.post(_schedule[step],role)
		if before!=curr:
			then=before; elapsed=step-1; break
	var from:=path[then]; var to:=path[curr]
	var dir:Vector3=(to-from).slide(Vector3.UP)
	if dir.length_squared()<.001:dir=(path[0]-path[2]).slide(Vector3.UP)
	return {"from":from,"to":to,"start":float(_evaluated-elapsed),"seconds":from.distance_to(to)/STEP_SPEED,"yaw":atan2(-dir.x,-dir.z)}

static func pose(track: Dictionary, absolute_minutes: float) -> Transform3D:
	var t:=1. if track.seconds<.01 else clampf((absolute_minutes-float(track.start))/float(track.seconds),0.,1.)
	return Transform3D(Basis(Vector3.UP,track.yaw),Vector3(track.from).lerp(track.to,t))

func _physics_process(delta: float) -> void:
	if wire==null or not is_instance_valid(player):return
	var time:float=wire.minutes()
	if time<0.:
		if enabled_last:_clear_people()
		enabled_last=false;return
	enabled_last=true
	if not _rig_available:return
	var whole:=floori(time)
	if whole!=_evaluated:
		_evaluated=whole; state=Day.at(whole)
		_schedule.clear()
		for step in range(1,8):_schedule[step]=Day.at(whole-step)
		for role: StringName in workers:tracks[role]=_track(role)
	focus_seconds-=delta
	if focus_seconds<=0:
		focus_seconds=LOOKUP_INTERVAL;_nearby()
	for role: StringName in workers:
		var b:Replica=workers[role]; var tr:Dictionary=tracks[role]
		var frame:=pose(tr,time)
		b.global_position=frame.origin
		b.destination=tr.to
		b.set_meta(&"market_duty",state[role])
		_anim_age[role]=float(_anim_age[role])+delta
		var dist:=b.global_position.distance_squared_to(player.global_position)
		if float(_anim_age[role])<(1./15. if dist>24.*24. else 1./30.):continue
		var dt:float=_anim_age[role];_anim_age[role]=0.
		var speed:Vector3=Vector3.ZERO if time-float(tr.start)>=float(tr.seconds) else (tr.to-tr.from).normalized()*STEP_SPEED
		b.avatar.update_motion(dt,speed,false,false,true,tr.yaw,false)
