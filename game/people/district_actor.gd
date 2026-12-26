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
var _gait_timing:=preload("res://game/people/locomotion_timing.gd").new()
var is_near:=false
var capsule:CollisionShape3D
var speed:=1.05
var retiring:=false
var shape_clear:=true
var step_count:=0
var lod_time:=0.
# Ordinary resident walk/idle loops have only bone transform tracks. Their
# sample times may share a display frame when physics catches up. Collect
# their scaled timeline distance and evaluate the *last* visible pose once.
# Timetables, root motion and hull sweeps still execute every physics step.
var _pose_dt:=0.
var _pose_blend:=0.
var _clock_safe:Dictionary={}
var pose_requests:=0
var pose_advances:=0
func _bone_only(clip:String)->bool:
	if not _clock_safe.has(clip):
		var a:=anim.get_animation(clip);var ok:=a!=null
		if a:
			for i in a.get_track_count():
				if a.track_get_type(i) not in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D,Animation.TYPE_SCALE_3D]:ok=false;break
		_clock_safe[clip]=ok
	return _clock_safe[clip]
func _flush_samples()->void:
	if _pose_dt==0. or not is_instance_valid(anim):return
	var scale_before:=anim.speed_scale
	anim.speed_scale=1.
	anim.advance(_pose_dt)
	anim.speed_scale=scale_before
	pose_advances+=1;_pose_dt=0.
func _sample(dt:float)->void:
	pose_requests+=1
	if _pose_blend>0. or not _bone_only(current_clip):
		_flush_samples()
		anim.advance(dt);pose_advances+=1;_pose_blend=maxf(0.,_pose_blend-dt*absf(anim.speed_scale));return
	_pose_dt+=dt*anim.speed_scale
func _process(_dt:float)->void:
	_flush_samples()

var wait_time:=0.
var blocked_ticks:=0
var rest_look:=Vector3.INF
var guided:=false
var guided_arrived:=false
var clearance:=preload("res://game/people/street_clearance.gd").new()
var _stall_goal:=Vector3.INF
var _stall_before:=INF
var _stall_peak:=INF
var _stall_window:=0.
var _goal_foot:=Vector3.INF
var _goal_raw:=Vector3.INF
var _goal_retry:=0.
var transit_seconds:=0.
var departure_vector:=Vector3.ZERO
var chair_yaw:=0.
var fold:=0.
var seated_transit:=false
var sitting_down:=false
func _fresh_leg()->void:
	_stall_goal=Vector3.INF;_goal_raw=Vector3.INF;_goal_retry=0.;_stall_window=0.;wait_time=0.
	clearance.reset()

func _floor_matches(dest:Vector3,dt:float)->bool:
	if not is_on_floor():return false
	# Taxi tables store 2D x/z with y=0; a resident cannot arrive on an
	# unrelated upper floor just because their map icon overlaps the post.
	if bool(get_meta(&"planar_trip",false)):
		_goal_retry-=dt
		if dest!=_goal_raw or (not _goal_foot.is_finite() and _goal_retry<=0.):
			_goal_raw=dest;_goal_retry=.45
			var district:=get_parent()
			_goal_foot=district.foot(dest,false) if district and district.has_method("foot") else Vector3.INF
		return _goal_foot.is_finite() and absf(global_position.y-_goal_foot.y)<=.44
	return dest.is_finite() and absf(global_position.y-dest.y)<=.48

func _no_progress(target:Vector3,dt:float,requested:bool)->bool:
	if target!=_stall_goal or not requested or not is_on_floor():
		_stall_goal=target;_stall_window=0.;wait_time=0.
		_stall_before=global_position.slide(Vector3.UP).distance_to(target.slide(Vector3.UP))
		_stall_peak=_stall_before
		return false
	var gap:=global_position.slide(Vector3.UP).distance_to(target.slide(Vector3.UP))
	_stall_peak=minf(_stall_peak,gap);_stall_window+=dt
	if _stall_window<.33:return false
	# Measure forward progress over time, not raw movement per frame: sliding
	# sideways against a wall is not success, and 120 Hz isn't a false jam.
	wait_time=wait_time+_stall_window if _stall_before-_stall_peak<.16*_stall_window else 0.
	_stall_window=0.;_stall_before=gap;_stall_peak=gap
	return wait_time>1.0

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
	_flush_samples()
	_clock_safe.clear()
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
	var walking:=_gait_timing.resident_walk(speed_now,current_clip=="walk",dt)
	var clip:="walk" if walking else "idle"
	if clip!=current_clip:
		_flush_samples()
		_pose_blend=.17 if walking else .23
		anim.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
		anim.play(clip,.17 if walking else .23)
		current_clip=clip
	anim.speed_scale=(Gait.cadence(person.art,body_art.scale.y,gait_speed) if speed_now>.075 else 0.) if walking else 1.
func reassign(next_activity:String,new_path:PackedVector3Array)->void:
	if not guided and road==new_path and activity==next_activity:return
	guided=false;guided_arrived=false;_fresh_leg()
	activity=next_activity;set_meta(&"activity",activity)
	road=new_path;var best:=INF;foot_index=0
	for n in road.size():
		var d:=global_position.distance_squared_to(road[n]);if d<best:best=d;foot_index=n
	direction=1;standing=0.;wait_time=0.
func follow_once(path:PackedVector3Array)->void:
	guided=true;guided_arrived=false;_fresh_leg();road=path;foot_index=0;direction=1;standing=0.;wait_time=0.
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
		_flush_samples()
		transit_seconds=maxf(transit_seconds-dt,0.);fold=smoothstep(0.,1.,transit_seconds/.70)
		if sitting_down:fold=1.-fold
		body_art.position=departure_vector*fold
		body_art.rotation.y=chair_yaw
		if anim:anim.advance(dt)
		if transit_seconds<=0. and not sitting_down:body_art.position=Vector3.ZERO;seated_transit=false
		return
	standing=maxf(standing-dt,0.);speaking=maxf(speaking-dt,0.);lod_time+=dt
	var hv:=Vector2.ZERO
	var move_target:=old
	var seeking:=false
	if not road.is_empty() and not guided_arrived and standing<=0. and speaking<=0.:
		var dest:=road[foot_index];var d:=Vector2(dest.x-old.x,dest.z-old.z)
		if d.length()<=.20 and _floor_matches(dest,dt):
			reached+=1;_fresh_leg()
			if guided:
				if foot_index<road.size()-1:foot_index+=1
				else:guided_arrived=true
			elif road.size()>1:
				if foot_index<=0:direction=1
				elif foot_index>=road.size()-1:direction=-1
				foot_index=clampi(foot_index+direction,0,road.size()-1)
			# Pause at a real local work station, never at every point making
			# up a walk along a street.
			standing=0. if guided or bool(get_meta(&"street_trip",false)) else (1.6+phase*1.8) if foot_index>0 and foot_index<road.size()-1 else (2.8+phase*2.9)
		else:
			if not clearance.pending.is_empty():clearance.poll(self)
			move_target=clearance.point(old,dest)
			d=Vector2(move_target.x-old.x,move_target.z-old.z)
			seeking=clearance.pending.is_empty()
			if seeking and d.length_squared()>.00001:
				hv=d.normalized()*minf(speed,d.length()/maxf(dt,.001))
				y_face=lerp_angle(y_face,atan2(hv.x,hv.y),1.-exp(-5.8*dt))
	velocity.x=move_toward(velocity.x,hv.x,3.7*dt);velocity.z=move_toward(velocity.z,hv.y,3.7*dt)
	if guided and bool(get_meta(&"street_trip",false)) and not clearance.can_step(self,velocity,dt,bool(get_meta(&"planar_trip",false))):
		velocity.x=0.;velocity.z=0.
	velocity.y=-.08 if is_on_floor() else maxf(-12.,velocity.y-12.*dt)
	move_and_slide()
	body_art.position.y=_shoe_support.root_lift(self,dt,is_on_floor())
	var traveled:=Vector2(global_position.x-old.x,global_position.z-old.z).length()
	distance_walked+=traveled
	if _no_progress(move_target,dt,seeking):
		# Don't swap endpoints or abandon the actual shift when a neighbour,
		# passing car or closed doorway blocks one step. If no safe bypass
		# exists, hold here and retry the same destination.
		blocked_ticks+=1;wait_time=0.
		if guided and bool(get_meta(&"street_trip",false)) and not site.begins_with("facade_") and not road.is_empty():
			clearance.begin(self,road[foot_index])
		standing=.24+phase*.28 if not clearance.pending.is_empty() else .58+phase*.52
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
	if lod_time>=interval:_sample(lod_time);lod_time=0.
