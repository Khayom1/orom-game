extends Node3D
## Passive Friends-only representation. The host owns who, where, when and
## whether they walk. No path generation, CharacterBody, AI, input, audio or
## game clock; a client cannot invent arrival or grant an interaction.
const Calendar:=preload("res://game/people/district_schedule.gd")
const Art:=preload("res://game/people/people_art.gd")
const Gait:=preload("res://game/people/resident_gait.gd")
const MAX_PEOPLE:=5
const MAX_AGE:=2.40
const BLEND:=.16 # display only, stop at last actual authoritative anchor
class Figure extends Node3D:
	var person:Dictionary
	var body_art:Node3D
	var anim:AnimationPlayer
	var feet:=Vector3.ZERO
	var previous:=Vector3.ZERO
	var facing:=0.
	var old_face:=0.
	var blend:=1.
	var walking:=false
	var gait_speed:=1.
	var activity:=""
	var time_since_update:=0.
	var anim_tick:=0.
	var clip:=""
	var near_rig:=false
	var shoe_support:=preload("res://game/people/shoe_support.gd").new()
	func _exit_tree()->void:
		if is_instance_valid(body_art):Art.detach_rig_mesh(body_art)
	func sample(at:Vector3,yaw:float,moving:bool,job:String,initial:bool)->void:
		# The sender supplies positions and a walking flag, not a locomotion
		# command. Use consecutive authoritative anchors, not interpolant speed.
		if moving and not initial and time_since_update>.025 and time_since_update<MAX_AGE:
			var displacement:=Vector2(at.x-feet.x,at.z-feet.z).length()
			if displacement<4.:gait_speed=clampf(displacement/time_since_update,0.,2.4)
		previous=position;old_face=rotation.y;feet=at;facing=yaw;walking=moving;activity=job
		set_meta(&"activity",job);time_since_update=0.
		if initial or previous.distance_squared_to(at)>4.*4.:
			previous=at;old_face=yaw;position=at;rotation.y=yaw;blend=1.
		else:blend=0.
	func refresh(assets:RefCounted,eye:Vector3)->bool:
		var close_:bool=global_position.distance_squared_to(eye)<(13.*13. if near_rig else 8.*8.)
		if is_instance_valid(body_art) and close_==near_rig:return false
		var scene:PackedScene=assets.get_scene(person.art,close_ if body_art else false)
		if not scene:return false
		var phase_before:=Gait.phase_of(anim)
		if body_art:
			var old:=body_art;old.hide();Art.detach_rig_mesh(old);old.queue_free()
			near_rig=close_
		else:near_rig=false
		body_art=scene.instantiate();body_art.scale=Vector3.ONE*Art.adult_scale(person)
		var meshes:=body_art.find_children("*","MeshInstance3D",true,false)
		if not meshes.is_empty():Art.tint(meshes[0],person)
		add_child(body_art)
		anim=body_art.find_children("*","AnimationPlayer",true,false)[0]
		anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		clip="walk" if walking and time_since_update<MAX_AGE else "idle"
		var seed_phase:=float(posmod(String(person.id).hash(),557))/557.
		Gait.resume(anim,clip,phase_before if phase_before>=0. else seed_phase)
		animate(0.)
		return true
	func animate(dt:float)->void:
		if not is_instance_valid(anim):return
		var now:="walk" if walking and time_since_update<MAX_AGE else "idle"
		if now!=clip:
			var take:=anim.get_animation(now)
			if take:take.loop_mode=Animation.LOOP_LINEAR;anim.play(now,.15);clip=now
		anim.speed_scale=Gait.cadence(person.art,body_art.scale.y,gait_speed) if now=="walk" else 1.
		anim_tick+=dt
		if anim_tick>(.034 if near_rig else .067):anim.advance(anim_tick);anim_tick=0.
	func tick(dt:float)->void:
		time_since_update+=dt
		blend=minf(1.,blend+dt/BLEND);var k:=smoothstep(0.,1.,blend)
		position=previous.lerp(feet,k);rotation.y=lerp_angle(old_face,facing,k)
		if is_instance_valid(body_art):body_art.position.y=shoe_support.root_lift(self,dt,true)
		animate(dt)
var session:CanvasLayer
var artists:=Art.new()
var register:={}
var people:={}
var eye_tick:=0.
func setup(s:CanvasLayer)->void:
	session=s;register.clear()
	for p:Dictionary in Calendar.PEOPLE.data:register[p.id]=p
	register[Calendar.RECEPTION.id]=Calendar.RECEPTION
func apply_shared_residents(rows:Array)->void:
	var keep:={}
	for record in rows:
		if keep.size()>=MAX_PEOPLE:break
		if not record is Array or record.size()!=5:continue
		if not record[0] is String or not record[1] is Vector3 or (not record[2] is float and not record[2] is int) or not record[3] is bool or not record[4] is String:continue
		var id:String=record[0];var face:float=record[2];var point:Vector3=record[1]
		if record[4].length()>36 or keep.has(id) or not register.has(id) or id=="farhod" or not point.is_finite() or not is_finite(face):continue
		if register[id].category=="pre_school" or record[4] in ["class","class_break","study_elsewhere","sleep","indoors"]:continue
		keep[id]=true
		var created:bool=not people.has(id)
		if created:
			var f:=Figure.new();f.person=register[id];f.name=id.validate_node_name();f.set_meta(&"district_resident",id);f.set_meta(&"display_name",f.person.name)
			add_child(f);people[id]=f
		people[id].sample(to_local(point),face-global_rotation.y,record[3],record[4],created)
	for id:String in people.keys():
		if keep.has(id):continue
		var f:Figure=people[id];people.erase(id);f.hide();f.queue_free()
func visible_ids()->Array:
	var ids:=[]
	for id:String in people:
		if is_instance_valid(people[id].body_art):ids.append(id)
	ids.sort();return ids
func _process(dt:float)->void:
	if not is_instance_valid(session) or not is_instance_valid(session.get("visitor")):return
	var here:Vector3=session.visitor.global_position
	eye_tick-=dt;var changed:=false
	for f:Figure in people.values():f.tick(dt)
	if eye_tick<=0.:
		# First give every received identity its authored world rig. Near
		# transcodes cannot stall another visible person from materializing.
		for need_initial:bool in [true,false]:
			for f:Figure in people.values():
				if (not is_instance_valid(f.body_art))!=need_initial:continue
				if f.refresh(artists,here):changed=true;break
			if changed:break
		eye_tick=.10
