extends "res://game/yozgand/district_market_life.gd"
## Shared civic staff use exactly the same authored doorway / stall positions,
## duty table and skinned workwear as Solo. No local economy or crowd AI runs
## twice. The host supplies one room timeline; each phone samples the same
## analytic motion on the public footpath even when the host is in another town.
## Only nearby people acquire a visual rig. They are not authoritative blockers.
const RetireVisuals := preload("res://game/yozgand/transit_visual_retire.gd")
const Rural := preload("res://game/rural_layout.gd")
const KEYS := [&"loader",&"seller",&"school_keeper",&"clinic_attendant",&"bus_dispatcher",&"water_keeper",&"panj_grocery_clerk",&"panj_pharmacy_assistant",&"panj_hospital_orderly"]
const VOICES := ["shop","market","work","clinic","bus","water","shop","clinic","clinic"]
const BUILDINGS := {"seller":Rural.CHASHMASOR_BAZAAR,"panj_grocery_clerk":Rural.CHASHMASOR_SHOP,
	"panj_pharmacy_assistant":Rural.CHASHMASOR_PHARMACY,"panj_hospital_orderly":Rural.CHASHMASOR_HOSPITAL}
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
var talk_near := -1
var last_greeting: Dictionary = {}
var _offer_timer := 0.
var hearing := {}
var _nominal_paths := {}

class Replica extends CharacterBody3D:
	var avatar: Node3D
	var destination := Vector3.ZERO
	var ecosystem: Node3D

func mount(terrain: Node3D, observer: CharacterBody3D, channel: RefCounted) -> void:
	land=terrain; player=observer; wire=channel
	_prepare_sites()
	var main:Node=channel.lan.get_parent()
	session=main.get("session") as CanvasLayer if main and "session" in main else null
	if is_instance_valid(session) and is_instance_valid(session.visit_controls):
		session.visit_controls.action_requested.connect(_civilian_action)
	_rig_available=ResourceLoader.exists(Rig.MODELS[4])

func _build_drop_box(_site: Node3D) -> void:
	pass # Physical inventory / economy is owned by Solo; no duplicate collision.

func _clear_people() -> void:
	_clear_talk();hearing.clear()
	for role: StringName in workers:
		RetireVisuals.detach(workers[role]);workers[role].queue_free()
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
				RetireVisuals.detach(workers[role]);workers[role].queue_free();workers.erase(role);tracks.erase(role);_anim_age.erase(role)
			continue
		if eligible and d<best_d and not _resolve_feet(role).is_empty():
			best=role;best_d=d
	if best!=&"" and workers.size()<MAX_NEAR:
		var t:=_track(best)
		_materialize(best,pose(t,wire.minutes()).origin)
		tracks[best]=t

func _track(role: StringName) -> Dictionary:
	return _track_for(role,_feet[role])

func _track_for(role: StringName,path: PackedVector3Array) -> Dictionary:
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
	_offer_timer-=delta
	if _offer_timer<=0.:
		_offer_timer=.15; _offer_talk()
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
		var yaw:float=tr.yaw
		if hearing.has(role):
			var h:Dictionary=hearing[role]
			if Time.get_ticks_msec()-int(h.start)<float(h.duration)*1000.:
				var face:Vector3=h.at-b.global_position
				if face.length_squared()>.02:yaw=atan2(-face.x,-face.z)
			else: hearing.erase(role)
		b.avatar.update_motion(dt,speed,false,false,true,yaw,false)


# Host validates taps even when the host player is kilometres away. Service
# anchors use the same authored map transforms; this never loads a distant rig.
func nominal_position(index:int, stamp:float) -> Vector3:
	if index<0 or index>=KEYS.size() or stamp<0. or _evaluated<0:return Vector3.INF
	var role:StringName=KEYS[index]
	if state.get(role,&"off_shift") in [&"off_shift",&"taxi_shift"]:return Vector3.INF
	if _feet.has(role):return pose(_track_for(role,_feet[role]),stamp).origin
	if not _nominal_paths.has(role):
		var points:=PackedVector3Array()
		if _village_posts.has(role):
			for v:Vector2 in _village_posts[role]:points.append(Vector3(v.x,ground(v.x,v.y),v.y))
		elif BUILDINGS.has(role) and is_instance_valid(land.panj) and land.panj.prepared:
			var desc:Dictionary=BUILDINGS[role]
			var panj:Node3D=land.panj
			if role==&"seller":
				var t:Transform3D=panj.global_transform*Transform3D(Basis(Vector3.UP,desc.yaw),desc.position-panj.LEGACY_ARRIVAL)
				for v:Vector3 in [Vector3(1.1,0,7.7),Vector3(1.1,0,4.),Vector3(1.1,0,2.5)]:points.append(t*v)
			else:
				var gate:Vector3=panj._ref(desc.entrance)
				var toward:Vector3=(gate-panj._ref(desc.position)).slide(Vector3.UP).normalized()
				for dist:float in [.55,2.25,3.95]:
					var pt:=gate+Vector3(-toward.z,0,toward.x)*.82+toward*dist
					pt.y=ground(pt.x,pt.z);points.append(pt)
		if points.size()!=3:return Vector3.INF
		_nominal_paths[role]=points
	return pose(_track_for(role,_nominal_paths[role]),stamp).origin

func _talk_enabled() -> bool:
	if not is_instance_valid(session) or not session.active() or session._app_paused or not session._app_focused:return false
	var c:Control=session.visit_controls
	return enabled_last and (wire.features()&8)!=0 and player.enabled and not player.in_water and c.enabled and c.hud_visible and not c.menu_open and not c.vehicle_mode and not c.phone_focus and (not session.handset or not session.handset.is_out()) and (not session.district_map or not session.district_map.is_large_open())

func _clear_talk() -> void:
	if talk_near<0:return
	talk_near=-1
	if not is_instance_valid(session) or not is_instance_valid(session.visit_controls):return
	var c:Control=session.visit_controls
	if str(c.get_meta("qualified_context_identity","")).begins_with("room-person:"):c.remove_meta("qualified_context_identity")
	if c.context_action!=&"talk":return
	c.context_action=&"";c.context_label="";c.queue_redraw()

func _nearest_speaker() -> int:
	var best:=-1;var best_sq:=2.55*2.55
	for role:StringName in workers:
		var pos:Vector3=workers[role].global_position
		var d:=pos.distance_squared_to(player.global_position)
		if d>=best_sq or absf(pos.y-player.global_position.y)>.65:continue
		var ray:=PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*1.45,pos+Vector3.UP*1.45,1|16)
		ray.exclude=[player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
		best=KEYS.find(role);best_sq=d
	return best

func _offer_talk() -> void:
	if not _talk_enabled():_clear_talk();return
	var c:Control=session.visit_controls
	if c.context_action not in [&"",&"talk"]:_clear_talk();return
	var nearest:=_nearest_speaker()
	if nearest<0:_clear_talk();return
	var label:String=workers[KEYS[nearest]].get_meta("display_name")
	var identity:="room-person:"+str(KEYS[nearest])
	if c.context_action==&"talk" and c.context_label==label and talk_near==nearest and str(c.get_meta("qualified_context_identity",""))==identity:return
	c.set_meta("qualified_context_identity",identity)
	talk_near=nearest;c.context_action=&"talk";c.context_label=label;c.context_icon="hand";c.queue_redraw()

func _civilian_action(action:StringName) -> void:
	if action!=&"talk" or talk_near<0 or not _talk_enabled() or _nearest_speaker()!=talk_near:return
	wire.request_greeting(talk_near)

func hear_civic(index:int, slot:int, order:int, source_position:Vector3) -> void:
	if index<0 or index>=KEYS.size() or not workers.has(KEYS[index]):return
	var role:StringName=KEYS[index];var b:Replica=workers[role]
	if b.global_position.distance_squared_to(player.global_position)>17.*17.:return
	var audio:=b.get_node_or_null("DistrictReply") as AudioStreamPlayer3D
	if not is_instance_valid(audio):
		audio=AudioStreamPlayer3D.new();audio.name="DistrictReply";audio.max_distance=17.;audio.unit_size=2.8;audio.volume_db=-4.
		audio.position=Vector3(0,1.47,0);b.add_child(audio)
	var tag:String=VOICES[index]; var path:="res://game/people/voices/%s_%d.res"%[tag,order%2]
	var duration:=1.8
	if (wire.features()&4)!=0 and ResourceLoader.exists(path):
		audio.stream=load(path) as AudioStream
		if audio.stream:
			duration=clampf(audio.stream.get_length(),.6,5.);audio.play()
	b.avatar.play_action("talk" if is_instance_valid(audio.stream) else "wave")
	hearing[role]={"at":source_position,"start":Time.get_ticks_msec(),"duration":duration}
	last_greeting={"role":index,"slot":slot,"order":order,"clip":path if is_instance_valid(audio.stream) else "","at":source_position}

func _exit_tree() -> void:
	_clear_talk()
