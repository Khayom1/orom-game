extends Node3D
## Visual evidence, not a second simulation: cadence from the local walker and
## read-only wheel contact points from the real chassis. Two small instanced
## batches; no collider, particle scene, noise texture, trail mesh or save data.
const Contact=preload("res://game/yozgand/world_contact.gd")
const SOLE=preload("res://game/yozgand/sole_print.gdshader")
const DUST=preload("res://game/yozgand/tire_dust.gdshader")
const MAX_PRINTS:=48
const MAX_PUFFS:=24
const TICK:=1./24.
const ANCHOR_RANGE:=60.
const RAIN_DUST_LIMIT:=.09
const WET_DUST_LIMIT:=.16
var visit:CanvasLayer
var actor:CharacterBody3D
var fleet:Node3D
var land:Node3D
var ground:Contact.Context
var sole_batch:MultiMeshInstance3D
var dust_batch:MultiMeshInstance3D
var prints:Array[Dictionary]=[]
var puffs:Array[Dictionary]=[]
var total_prints:=0
var total_puffs:=0
var _side:=-1.
var _elapsed:=0.
var _mark_time:=0.
var _wheel_phase:=PackedFloat32Array([0.,0.,0.,0.])
var _tracked_car:RigidBody3D
var _last_car:=Vector3.INF
var _last_actor:=Vector3.INF
var _anchor:=Vector3.INF
var _print_transform_writes:=0 # diagnostic only, tied to the actual MultiMesh setter

func setup(session:CanvasLayer)->void:
	visit=session;actor=session.visitor;land=session.world;fleet=session.fleet
	ground=Contact.for_world(land)
	sole_batch=_batch("SoleImpressions",MAX_PRINTS,SOLE,true)
	dust_batch=_batch("WheelDust",MAX_PUFFS,DUST,false)
	actor.stepped.connect(_step)
	fleet.occupant_changed.connect(_occupancy_changed)
	process_physics_priority=20

func _batch(label:String,capacity:int,effect:Shader,flat:bool)->MultiMeshInstance3D:
	var inst:=MultiMeshInstance3D.new()
	inst.name=label
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=ShaderMaterial.new();material.shader=effect
	var mesh:=QuadMesh.new()
	if flat:mesh.orientation=PlaneMesh.FACE_Y
	mesh.size=Vector2.ONE;mesh.material=material
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=mesh;mm.instance_count=capacity;mm.visible_instance_count=0
	# Batches are always rebased/cleared after leaving this finite local region.
	mm.custom_aabb=AABB(Vector3.ONE*-66.,Vector3.ONE*132.)
	inst.multimesh=mm
	add_child(inst)
	return inst

func _blocked()->bool:
	return not is_instance_valid(visit) or not visit.visible or visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open

func _exit_tree()->void:
	if is_instance_valid(_tracked_car):_tracked_car.ground_trace_capture=false

func _occupancy_changed(aboard:bool)->void:
	if is_instance_valid(_tracked_car):_tracked_car.ground_trace_capture=false
	_tracked_car=fleet.current if aboard and fleet.is_driver() else null
	if is_instance_valid(_tracked_car):_tracked_car.ground_trace_capture=true
	_last_actor=Vector3.INF;_last_car=Vector3.INF;_wheel_phase.fill(0.)

func _clear(at:Vector3)->void:
	prints.clear();puffs.clear();_wheel_phase.fill(0.)
	sole_batch.multimesh.visible_instance_count=0;dust_batch.multimesh.visible_instance_count=0
	_anchor=at;global_position=at

func _support(body:Object)->bool:
	if not is_instance_valid(body) or not body is StaticBody3D:return false
	if body.name==&"SoilBody":return is_instance_valid(land.terrain) and land.terrain.is_ancestor_of(body)
	if body.name==&"Support":return is_instance_valid(land.corridor) and land.corridor.is_ancestor_of(body)
	if body.name==&"PadSupport":return is_instance_valid(land.panj) and land.panj.is_ancestor_of(body)
	return false

func _pose_anchor(at:Vector3)->void:
	if not _anchor.is_finite() or at.distance_squared_to(_anchor)>ANCHOR_RANGE*ANCHOR_RANGE:_clear(at)

func _step(at:Vector3,kind:StringName,_intensity:float)->void:
	if _blocked() or kind!=&"ground" or fleet.aboard or not actor.enabled or not actor.is_on_floor() or actor.swimming or actor.in_water or actor.sitting:return
	var fwd:=Vector3(actor.velocity.x,0.,actor.velocity.z)
	if fwd.length_squared()<.065:return # no marks for idle, idle landing, or sliding a parked actor
	if _last_actor.is_finite() and at.distance_squared_to(_last_actor)>9.:
		_clear(at);_last_actor=at;return
	_pose_anchor(at)
	fwd=fwd.normalized()
	var pos:=at+fwd.cross(Vector3.UP)*.101*_side
	# One short query only on cadence, from the staggered sole, never four rays/tick.
	var query:=PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.22,pos-Vector3.UP*.29,1,[actor.get_rid()])
	var hit:=actor.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not _support(hit.collider):return
	var support:Vector3=hit.position
	var n:Vector3=hit.normal
	if n.y<.67 or actor.water_surface_at(support.x,support.z)>support.y+.01:return
	var mat:=ground.material_at(support)
	if mat!=&"earth" and mat!=&"damp_earth":return
	var damp:=ground.damp_ground_weight(support)
	var exposed:=ground.shelter_material_at(support).is_empty()
	if exposed:
		# The authored wetness fraction fades after a shower. It is presentation
		# state only here: don't contaminate tire traction or shallow-water tests.
		damp=maxf(damp,clampf(float(land.district_pavement_wetness)*.65,0.,1.))
	var forward:=fwd.slide(n).normalized()
	var right:=forward.cross(n)
	var basis:=Basis(right*.117,n,-forward*.267)
	var visual:=support+n*.010+Vector3.UP*ground.earth_art_lift_at(support,damp)
	var tr:=Transform3D(basis,visual-_anchor)
	var item:Dictionary={"tr":tr,"point":support,"side":_side,"damp":damp,"exposed":exposed,"age":0.,"life":lerpf(21.,37.,damp),"opacity":lerpf(.40,.70,damp)}
	_side=-_side;total_prints+=1
	if prints.size()>=MAX_PRINTS:prints.pop_front()
	prints.append(item)
	_draw_prints()

func _draw_prints(positions_changed:=true)->void:
	var mm:=sole_batch.multimesh
	for i in prints.size():
		var m:=prints[i]
		var fade:=1.-smoothstep(float(m.life)*.66,float(m.life),float(m.age))
		if positions_changed:
			mm.set_instance_transform(i,m.tr)
			_print_transform_writes+=1
		mm.set_instance_custom_data(i,Color(float(m.opacity)*fade,m.damp,1. if m.side>0. else 0.,1.))
	if mm.visible_instance_count!=prints.size():mm.visible_instance_count=prints.size()

func _physics_process(dt:float)->void:
	if not is_instance_valid(actor) or _blocked():return
	var pos:=actor.global_position
	_pose_anchor(pos)
	if _last_actor.is_finite() and pos.distance_squared_to(_last_actor)>25.:_clear(pos)
	_last_actor=pos
	_elapsed+=dt
	if _elapsed<TICK:return
	var d:=_elapsed;_elapsed=0.
	_mark_time+=d
	var rain:=clampf(float(land.district_rain_amount),0.,1.)
	if _mark_time>=.20 and not prints.is_empty():
		var old_size:=prints.size()
		var fade_started:=false
		for i in range(prints.size()-1,-1,-1):
			var stamp:=prints[i]
			var exposed:bool=rain>RAIN_DUST_LIMIT and stamp.exposed
			stamp.age+=_mark_time*(1.+rain*2.5 if exposed else 1.)
			if stamp.age>=stamp.life:prints.remove_at(i)
			elif stamp.age>=stamp.life*.66:fade_started=true
		# On a steady layer neither geometry nor material data should be uploaded
		# every 0.2 s. Age-only fade updates custom data without moving old marks.
		if old_size!=prints.size() or fade_started:_draw_prints(old_size!=prints.size())
	if _mark_time>=.20:_mark_time=0.
	for i in range(puffs.size()-1,-1,-1):
		puffs[i].age+=d*(1.+rain*2.)
		if puffs[i].age>=puffs[i].life:puffs.remove_at(i)
	if fleet.is_driver() and is_instance_valid(fleet.current):_drive(fleet.current,minf(d,.10))
	if puffs.is_empty() and dust_batch.multimesh.visible_instance_count==0:return
	var mm:=dust_batch.multimesh
	for i in puffs.size():
		var v:=puffs[i]
		var t:float=clampf(float(v.age)/float(v.life),0.,1.)
		var r:float=lerpf(.19,.75,t)*float(v.size)
		var p:Vector3=v.point-_anchor+v.drift*t+Vector3.UP*(r*.45+.22*t)
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(r*1.5,r,1.)),p))
		mm.set_instance_custom_data(i,Color(float(v.opacity)*(1.-smoothstep(.08,1.,t)),v.seed,0.,1.))
	mm.visible_instance_count=puffs.size()

func _drive(car:RigidBody3D,dt:float)->void:
	var at:=car.global_position
	if not _last_car.is_finite() or _last_car.distance_squared_to(at)>12.25:
		_wheel_phase.fill(0.);_last_car=at;return
	_last_car=at
	if float(land.district_rain_amount)>RAIN_DUST_LIMIT or float(land.district_pavement_wetness)>WET_DUST_LIMIT:
		_wheel_phase.fill(0.)
		return # No restart burst or old wheel phase while rain/damp persists.
	var v:=car.linear_velocity.slide(Vector3.UP)
	var speed:=v.length()
	if speed<.80:_wheel_phase.fill(0.);return
	var wheels:Array=car.ground_trace_wheels()
	if wheels.is_empty():_wheel_phase.fill(0.);return
	for i in mini(4,wheels.size()):
		var w:Dictionary=wheels[i]
		var material:String=w.get("surface_id","")
		if not w.get("grounded",false) or material not in ["packed_dirt","gravel"]:
			_wheel_phase[i]=0.;continue
		var scale:=1. if material=="packed_dirt" else .42
		var slip:=clampf(absf(float(w.get("slip_ratio",0.))),0.,1.)
		_wheel_phase[i]+=dt*minf(5.5,(speed*.68+slip*1.6))*scale
		if _wheel_phase[i]<1.:continue
		_wheel_phase[i]=fmod(_wheel_phase[i],1.)
		var pt:Vector3=w.get("support_at",Vector3.INF)
		var normal:Vector3=w.get("support_normal",Vector3.ZERO)
		if not pt.is_finite() or normal.y<.6 or not _support(instance_from_id(w.get("support_object_id",0))):continue
		if ground.damp_ground_weight(pt)>.08 or not ground.shelter_material_at(pt).is_empty() or actor.water_surface_at(pt.x,pt.z)>pt.y+.01:continue
		# Resolve the exact point on emission too: the tire solver intentionally
		# caches material up to 3 moving ticks; no stale puff on a split seam.
		if str(ground.tire_surface_at(pt))!=material:continue
		var seed:=fmod((total_puffs+1)*.618033989,1.)
		if puffs.size()>=MAX_PUFFS:puffs.pop_front()
		puffs.append({"point":pt,"normal":normal,"wheel":i,"material":material,"age":0.,
			"life":lerpf(.52,.82,seed),"size":lerpf(.84,1.1,seed),
			"drift":-v.normalized()*.20+Vector3((seed-.5)*.12,0.,(.5-seed)*.09),
			"opacity":lerpf(.23,.33,slip)*(.79 if material=="gravel" else 1.),"seed":seed})
		total_puffs+=1
