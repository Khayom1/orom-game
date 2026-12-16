extends Node3D
## Optional offline pilot; ten stable records, at most four real capsules.
## This is deliberately separate from the established save and LAN registries.
const Registry=preload("res://game/infill_household_registry.gd")
const Actor=preload("res://game/infill_household_actor.gd")
const Fit=preload("res://game/household_appearance.gd")
const APPROACH_M:=43.0
const LEAVE_M:=66.0
const STEP:=.34
const MAX_ACTIVE:=4
var records:Dictionary={}
var active:Dictionary={}
var logical_steps:=0
var peak_active:=0
var peak_join_usec:=0
var visit:=0
var _clock:=0.0
var _player:Node3D
var _world:Node3D
var _lan:Node
var _visiting:=false

func configure(observer:Node3D,world:Node3D)->void:
	name="InfillHouseholds"
	_player=observer;_world=world
	for entry:Dictionary in Registry.HOUSEHOLDS:
		for row:Dictionary in entry.members:
			records[row.id]={"member":row,"household":entry.id,"home":entry.home_id,"position":null,
				"cursor":1,"yaw":0.0,"dwell":0.0,"dormant_for":0.0,"active":false}

func _find_lan()->void:
	if is_instance_valid(_lan) or not is_instance_valid(_player):return
	var scene:Node=_player.get_parent()
	if not is_instance_valid(scene):return
	var products:Variant=scene.get("products")
	if products is not Node:return
	var session:Variant=products.get("lan")
	if session is not Node or not session.has_signal("status_changed"):return
	_lan=session
	_lan.status_changed.connect(_session_changed)

func _is_offline()->bool:
	if not is_instance_valid(_lan) or _lan.get("state")!="offline":return false
	var peer:MultiplayerPeer=multiplayer.multiplayer_peer
	return peer==null or peer is OfflineMultiplayerPeer

func _session_changed(_state:String,_detail:String)->void:
	# Disable collision on the status signal itself, not a later stream tick.
	if not _is_offline():_retire_all()

func _home(house:Dictionary)->Node3D:
	if not is_instance_valid(_world):return null
	var site:Node3D=_world.sites.get("bogiston")
	if not is_instance_valid(site):return null
	var plots:Node3D=site.get_node_or_null("BogistonInfill")
	if not is_instance_valid(plots):return null
	var home:Node3D=plots.get_node_or_null(str(house.home_id))
	if is_instance_valid(home) and home.get_meta("household","")==house.id:return home
	return null

func _plot_lane(home:Node3D,lane:int)->Array[Vector3]:
	# Disjoint hall and porch lanes inside each verified property. Never
	# block the 1.82 m front doorway or occupy the shared village lane.
	var axis:=(-1.45 if home.name=="bog_infill_01" else 1.45)
	var across:float=-signf(axis)*1.92
	var local:Array[Vector3]
	if lane==0:
		# Keep the resident off the central player route between the sleeping
		# alcove and living bench. The mirrored wall-side strip has room for
		# a full capsule without entering the open doorway or cabinet.
		var hall_side:=signf(axis)*3.25
		local=[Vector3(hall_side,.066,-3.14),Vector3(hall_side,.066,-2.53),Vector3(hall_side,.066,-2.13)]
	else:
		local=[Vector3(across,.066,-6.67),Vector3(across-signf(axis)*.73,.066,-6.40),
			Vector3(across-signf(axis)*.73,.066,-5.74),Vector3(across,.066,-5.69)]
	var result:Array[Vector3]=[]
	for at in local:result.append(home.to_global(at))
	return result

func _retire(key:String)->void:
	var person:CharacterBody3D=active[key]
	if is_instance_valid(person):
		var record:Dictionary=records[person.actor_id]
		person.capture(record);record.active=false
		person.park();person.queue_free()
	active.erase(key)

func _retire_all()->void:
	for key:String in active.keys():_retire(key)

func _find_spawn(at:Vector3,home:Node3D,shape:CapsuleShape3D)->Variant:
	if not _world.is_ground_ready(at):return null
	var space:=get_world_3d().direct_space_state
	var floor_query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.30,at-Vector3.UP*.20,1)
	var floor_hit:=space.intersect_ray(floor_query)
	if floor_hit.is_empty() or not home.is_ancestor_of(floor_hit.collider):return null
	if absf(floor_hit.position.y-at.y)>.09 or floor_hit.normal.y<.86:return null
	var start:Vector3=floor_hit.position+Vector3.UP*.016
	var hull:=PhysicsShapeQueryParameters3D.new()
	hull.shape=shape
	hull.collision_mask=Actor.CAPSULE_MASK
	hull.transform=Transform3D(Basis.IDENTITY,start+Vector3.UP*shape.height*.5)
	if not space.intersect_shape(hull,1).is_empty():return null
	return start

func _install(house:Dictionary,home:Node3D,lane:int,key:String)->bool:
	if active.size()>=MAX_ACTIVE or not _is_offline():return false
	var cohort:Array=[]
	for i in house.members.size():
		if i%2==lane:cohort.append(house.members[i])
	var member:Dictionary=cohort[posmod(visit+lane,cohort.size())]
	var record:Dictionary=records[member.id]
	if record.active:return false
	var fit:Dictionary=Fit.describe(member)
	if fit.is_empty():return false
	var route:=_plot_lane(home,lane)
	var at:Vector3=record.position if record.position is Vector3 else route[0]
	var start:Variant=_find_spawn(at,home,Actor.capsule(fit))
	if start==null:return false
	var started:=Time.get_ticks_usec()
	var body:=Actor.new()
	body.configure(member,_player,route,lane,record)
	body.position=to_local(start)
	add_child(body)
	if not body.ready_for_visit:
		body.park();body.queue_free()
		return false
	active[key]=body
	peak_join_usec=maxi(peak_join_usec,Time.get_ticks_usec()-started)
	record.active=true
	record.dormant_for=0.0
	peak_active=maxi(peak_active,active.size())
	return true

func _physics_process(delta:float)->void:
	if not _is_offline() and not active.is_empty():_retire_all()
	_clock+=delta
	if _clock<STEP:return
	_clock=0
	logical_steps+=1
	for state:Dictionary in records.values():
		if not state.active:state.dormant_for=minf(600.0,float(state.dormant_for)+STEP)
	_find_lan()
	if not _is_offline() or not is_instance_valid(_player):return
	var inside:=false
	var created:=false
	for house:Dictionary in Registry.HOUSEHOLDS:
		var home:=_home(house)
		if is_instance_valid(home) and home.global_position.distance_squared_to(_player.global_position)<LEAVE_M*LEAVE_M:
			inside=true
		for lane in 2:
			var key:=str(house.id)+":"+str(lane)
			if not is_instance_valid(home) or home.global_position.distance_squared_to(_player.global_position)>LEAVE_M*LEAVE_M:
				if active.has(key):_retire(key)
			elif home.global_position.distance_squared_to(_player.global_position)<APPROACH_M*APPROACH_M \
				and not active.has(key) and not created:
				created=_install(house,home,lane,key) # At most one new native rig per step.
	if inside:_visiting=true
	elif _visiting and active.is_empty():
		_visiting=false
		visit+=1

func diagnostics()->Dictionary:
	return {"logical":records.size(),"physical":active.size(),"peak":peak_active,"visit":visit,
		"logical_steps":logical_steps,"offline":_is_offline(),"peak_join_usec":peak_join_usec}
