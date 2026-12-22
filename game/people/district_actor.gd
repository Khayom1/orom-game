extends CharacterBody3D
## Visible civilian locomotion. Targets are checked against the real game
## surfaces at the site, and motion goes through the same solid layer as players.
const Art:=preload("res://game/people/people_art.gd")
const Gait:=preload("res://game/people/resident_gait.gd")
var person:Dictionary
var site:=""
var activity:=""
var road:=PackedVector3Array()
var foot_index:=0
var _shoe_support:=preload("res://game/people/shoe_support.gd").new()
var direction:=1
var reached:=0
var y_face:=0.
var standing:=0.
var hold:=0.
var speaking:=0.
var listener_point:=Vector3.INF
var mouth_level:=0.
var phase:=0.
var distance_walked:=0.
var last_at:=Vector3.ZERO
var art_pool:RefCounted
var body_art:Node3D
var mesh:MeshInstance3D
var anim:AnimationPlayer
var current_clip:=""
var gait_speed:=0.
var is_near:=false
var capsule:CollisionShape3D
var speed:=1.05
var retiring:=false
var shape_clear:=true
var step_count:=0
var lod_time:=0.
var wait_time:=0.
var blocked_ticks:=0
var rest_look:=Vector3.INF
var guided:=false
var guided_arrived:=false
var transit_seconds:=0.
var departure_vector:=Vector3.ZERO
var chair_yaw:=0.
var fold:=0.
var seated_transit:=false
var sitting_down:=false
func setup(row:Dictionary,which:String,action:String,route:PackedVector3Array,owner_art:RefCounted)->void:
	person=row;site=which;activity=action;art_pool=owner_art;road=route
	name=String(row.id).validate_node_name()
	set_meta(&"district_resident",row.id);set_meta(&"display_name",row.name);set_meta(&"address",row.address)
	set_meta(&"activity",action);set_meta(&"site",which)
	floor_snap_length=.43;floor_max_angle=deg_to_rad(46.);floor_stop_on_slope=true
	collision_layer=4;collision_mask=1|2|4|16;motion_mode=CharacterBody3D.MOTION_MODE_GROUNDED
	var height:=1.7
	if row.category=="student":height=1.22+(int(row.age)-7)*.045
	if row.category=="elder":height=1.59
	var form:=CapsuleShape3D.new();form.radius=.255 if row.category=="student" else .285;form.height=height
	capsule=CollisionShape3D.new();capsule.shape=form;capsule.position.y=height*.5;add_child(capsule)
	phase=float(posmod(String(row.id).hash(),997))/997.
	speed=(.80 if row.category=="elder" else 1.12)+phase*.14
	standing=phase*1.3
func update_art(near:bool)->bool:
	if is_instance_valid(body_art) and near==is_near:return true
	var sc:PackedScene=art_pool.get_scene(person.art,near)
	if sc==null:return false
	var phase_before:=Gait.phase_of(anim)
	var clip_before:=current_clip
	var next:=sc.instantiate() as Node3D
	var mesh0:MeshInstance3D=next.find_children("*","MeshInstance3D",true,false)[0]
	var ap:AnimationPlayer=next.find_children("*","AnimationPlayer",true,false)[0]
	if body_art:
		var old:=body_art;old.hide();Art.detach_rig_mesh(old);old.queue_free()
	body_art=next;mesh=mesh0;anim=ap;is_near=near;current_clip=""
	Art.tint(mesh,person)
	var s:=Art.adult_scale(person);body_art.scale=Vector3.ONE*s;body_art.rotation.y=y_face
	add_child(body_art)
	var modifier:=preload("res://game/people/context_pose.gd").new()
	modifier.name="CivicGesture"
	var rig:Skeleton3D=next.find_children("*","Skeleton3D",true,false)[0]
	modifier.bind(self,rig)
	if near:preload("res://game/people/sole_floor_pose.gd").new().bind(self,rig,person.art)
	ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	current_clip=clip_before if clip_before in ["walk","idle"] else "idle"
	Gait.resume(ap,current_clip,phase_before if phase_before>=0. else phase)
	ap.speed_scale=Gait.cadence(person.art,s,gait_speed) if current_clip=="walk" else 1.
	return true
func _exit_tree()->void:
	if is_instance_valid(body_art):Art.detach_rig_mesh(body_art)
func _play(speed_now:float,dt:float)->void:
	if not anim:return
	# Distance travelled after collision, not requested velocity: a resident
	# against a wall settles, and a slow first frame cannot lock their gait.
	gait_speed=lerpf(gait_speed,speed_now,1.-exp(-18.*dt))
	var walking:=speed_now>(.075 if current_clip=="walk" else .16)
	var clip:="walk" if walking else "idle"
	if clip!=current_clip:
		anim.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
		anim.play(clip,.17 if walking else .23)
		current_clip=clip
	anim.speed_scale=Gait.cadence(person.art,body_art.scale.y,gait_speed) if walking else 1.
func reassign(next_activity:String,new_path:PackedVector3Array)->void:
	if road==new_path and activity==next_activity:return
	guided=false;guided_arrived=false
	activity=next_activity;set_meta(&"activity",activity)
	road=new_path;var best:=INF;foot_index=0
	for n in road.size():
		var d:=global_position.distance_squared_to(road[n]);if d<best:best=d;foot_index=n
	direction=1;standing=0.;wait_time=0.
func follow_once(path:PackedVector3Array)->void:
	guided=true;guided_arrived=false;road=path;foot_index=0;direction=1;standing=0.;wait_time=0.
func release_chair(chair:Vector3,yaw:float)->void:
	sitting_down=false;seated_transit=true;transit_seconds=.7;fold=1.;chair_yaw=yaw
	departure_vector=chair-global_position
	if is_instance_valid(body_art):body_art.rotation.y=chair_yaw
func return_to_chair(chair:Vector3,yaw:float)->void:
	sitting_down=true;seated_transit=true;transit_seconds=.7;fold=0.;chair_yaw=yaw
	departure_vector=chair-global_position;velocity=Vector3.ZERO
func face_listener(listener:Vector3)->void:
	listener_point=listener
	speaking=2.5
func set_voice_level(value:float)->void:mouth_level=clampf(value,0.,1.)
func _physics_process(dt:float)->void:
	if not body_art:return
	var old:=global_position
	if sitting_down and transit_seconds<=0.:return
	if transit_seconds>0.:
		transit_seconds=maxf(transit_seconds-dt,0.);fold=smoothstep(0.,1.,transit_seconds/.70)
		if sitting_down:fold=1.-fold
		body_art.position=departure_vector*fold
		body_art.rotation.y=chair_yaw
		if anim:anim.advance(dt)
		if transit_seconds<=0. and not sitting_down:body_art.position=Vector3.ZERO;seated_transit=false
		return
	standing=maxf(standing-dt,0.);speaking=maxf(speaking-dt,0.);lod_time+=dt
	var hv:=Vector2.ZERO
	if not road.is_empty() and not guided_arrived and standing<=0. and speaking<=0.:
		var dest:=road[foot_index];var d:=Vector2(dest.x-old.x,dest.z-old.z)
		if d.length()<=.20:
			reached+=1
			if guided:
				if foot_index<road.size()-1:foot_index+=1
				else:guided_arrived=true
			elif road.size()>1:
				if foot_index<=0:direction=1
				elif foot_index>=road.size()-1:direction=-1
				foot_index=clampi(foot_index+direction,0,road.size()-1)
			standing=0. if guided else (1.6+phase*1.8) if foot_index>0 and foot_index<road.size()-1 else (2.8+phase*2.9)
		else:
			hv=d.normalized()*minf(speed,d.length()/maxf(dt,.001))
			y_face=lerp_angle(y_face,atan2(hv.x,hv.y),1.-exp(-5.8*dt))
	velocity.x=move_toward(velocity.x,hv.x,3.7*dt);velocity.z=move_toward(velocity.z,hv.y,3.7*dt)
	velocity.y=-.08 if is_on_floor() else maxf(-12.,velocity.y-12.*dt)
	move_and_slide()
	body_art.position.y=_shoe_support.root_lift(self,dt,is_on_floor())
	var traveled:=Vector2(global_position.x-old.x,global_position.z-old.z).length()
	distance_walked+=traveled
	if hv.length_squared()>.25 and traveled<.006 and is_on_floor():wait_time+=dt
	else:wait_time=0.
	if wait_time>1.6:
		# People do not push through a jam or slide forever toward a wall.
		if not guided:
			direction=-direction;foot_index=clampi(foot_index+direction,0,road.size()-1)
		standing=.7+phase*.7;wait_time=0.;blocked_ticks+=1
	if speaking>0. and listener_point.is_finite():
		# A conversation starts by looking toward the partner, not by
		# teleporting the whole body's heading between rendered frames.
		var offset:=listener_point-global_position
		if Vector2(offset.x,offset.z).length_squared()>.01:
			var error:=angle_difference(y_face,atan2(offset.x,offset.z))
			y_face+=clampf(error*(1.-exp(-5.2*dt)),-2.8*dt,2.8*dt)
	elif speaking<=0.:
		listener_point=Vector3.INF
	if speaking<=0. and standing>0. and rest_look.is_finite():
		var gaze:=rest_look-global_position
		if gaze.length_squared()>.01:y_face=lerp_angle(y_face,atan2(gaze.x,gaze.z),1.-exp(-4.5*dt))
	body_art.rotation.y=y_face
	step_count+=1
	_play(traveled/maxf(dt,.0001),dt)
	var interval:=1./30. if is_near else 1./15.
	if lod_time>=interval:anim.advance(lod_time);lod_time=0.
