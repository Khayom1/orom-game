extends SceneTree
## Source-bound views of the shipped main scene. Every staged placement,
## need/goal fixture and climate cut is disclosed, while motion/contact and
## arrival use the ordinary fauna controller and actual streamed collision.
## Run through tools/fauna_quality_render.py capture --run <unique-tag>.
## MovieMaker timing is an encoding choice, never a real FPS measurement.
## Godot4.6 APIs: https://docs.godotengine.org/en/4.6/tutorials/animation/creating_movies.html
const Scene=preload("res://game/main.tscn")
const Layout=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
const EvidenceJson=preload("res://qa/fauna_quality_json.gd")
const IDS:=["pasture_01","pasture_02","pasture_03","pasture_04"]
const FPS:=15
const ENGINE_SHA256:="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
const BEARING_ASSET_SHA256S:=["eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3","d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036"]
const BEARING_KEYS:=["front_L","rear_L","front_R","rear_R"]
const BEARING_SOLES:=[Vector3(-.185,.003,-.413),Vector3(-.185,.003,.407),Vector3(.185,.003,-.413),Vector3(.185,.003,.407)]
const BEARING_OUTLINE:=[Vector2(-.62,-1),Vector2(.62,-1),Vector2(1,-.68),Vector2(1,.58),Vector2(.64,1),Vector2(-.64,1),Vector2(-1,.58),Vector2(-1,-.68)]
var game:Node3D
var fauna:Node3D
var lens:Camera3D
var title:Label
var caption:Label
var frames_written:=0
var content_start_frame:=0
var first_engine_frame:=0
var before_mode:=false
var label:="after"
var segment:="all"
var run_tag:=""
var output_prefix:=""
var started_usec:=0
var phase:="loading"
var recording:=false
var checks:Array[Dictionary]=[]
var samples:Array[Dictionary]=[]
var stages:Array[Dictionary]=[]
var pictures:Array[Dictionary]=[]
var waits:Array[Dictionary]=[]
var source_before:Dictionary={}
var engine_before:=""
var retiring:Array[WeakRef]=[]
var following_id:=""
var camera_offset:=Vector3.ZERO
var camera_height:=.65
var launch_proof:Dictionary={}
var launch_path:=""
var launch_sha:=""
var process_deltas:Array[float]=[]
var watch_reentry:=false
var first_reentry:Dictionary={}
var native_mix:AudioEffectCapture
var latest_audio_frame:Dictionary={}
var audio_event_history:Array[Dictionary]=[]
var seen_audio_events:Dictionary={}
var native_voice_samples:=0
var mixed_pcm_frames:=0
var mixed_peak:=0.0
var mixed_energy:=0.0
var evidence_write_errors:Array[Dictionary]=[]
var progress_writes:=0

func _initialize()->void:_run.call_deferred()

func valid_tag(value:String)->bool:
	if value.is_empty() or value.length()>48:return false
	for i in value.length():
		var code:=value.unicode_at(i)
		if not (code>=48 and code<=57) and not (code>=65 and code<=90) and not (code>=97 and code<=122) and code!=45 and code!=95:return false
	return true

func validate_launch()->bool:
	# OS.get_cmdline_args omits consumed flags in Godot4.6. Verify the strict
	# launcher's immutable argv/source manifest and the actual engine movie.
	launch_path=OS.get_environment("OROM_FAUNA_LAUNCH_MANIFEST");launch_sha=OS.get_environment("OROM_FAUNA_LAUNCH_SHA256")
	if launch_path.is_empty() or not FileAccess.file_exists(launch_path) or FileAccess.get_sha256(launch_path)!=launch_sha:return false
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(launch_path))
	if not parsed is Dictionary:return false
	launch_proof=parsed
	if launch_proof.get("schema")!=1 or launch_proof.get("mode")!="capture" or launch_proof.get("label")!=label or launch_proof.get("run")!=run_tag or launch_proof.get("segment")!=segment:return false
	if launch_proof.get("fixed_fps")!=FPS or launch_proof.get("engine_sha256")!=ENGINE_SHA256:return false
	if launch_proof.get("output_prefix")!=ProjectSettings.globalize_path(output_prefix).simplify_path():return false
	var args:Variant=launch_proof.get("native_argv")
	if not args is Array or args.count("--fixed-fps")!=1 or args.count("--write-movie")!=1:return false
	var at:int=args.find("--fixed-fps");var movie_at:int=args.find("--write-movie")
	if at+1>=args.size() or str(args[at+1])!=str(FPS) or movie_at+1>=args.size():return false
	var actual_movie:=Engine.get_write_movie_path()
	if actual_movie.is_empty() or str(args[movie_at+1]).simplify_path()!=actual_movie.simplify_path() or launch_proof.get("movie")!=actual_movie:return false
	if not launch_proof.get("source_hashes") is Dictionary:return false
	for file in launch_proof.source_hashes:
		if FileAccess.get_sha256("res://"+str(file))!=launch_proof.source_hashes[file]:return false
	return true

func timing_ok()->bool:
	if process_deltas.size()<8 or not is_equal_approx(Engine.time_scale,1.0):return false
	# Godot's normal physics jitter correction can redistribute process time.
	# Keep it active. Bound both each step and accumulated drift by one actual
	# physics tick; exact movie FPS is separately checked by argv/log/ffprobe.
	var tick:=1.0/float(Engine.physics_ticks_per_second);var total:=0.0
	for delta in process_deltas:
		if not is_finite(delta) or absf(delta-1.0/FPS)>tick+.00001:return false
		total+=delta
	return absf(total-float(process_deltas.size())/FPS)<=tick+.00001

func timing_preflight()->void:
	await frames(8)
	var okay:=check("eight actual process deltas track 15 fps within one physics tick",timing_ok(),process_deltas)
	var file:=FileAccess.open(output_prefix+".json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"passed":okay,"preflight_only":true,"scope":"Launcher and eight native timing frames only; no gameplay acceptance.","process_deltas":process_deltas,"movie":Engine.get_write_movie_path(),"launch":launch_proof,"launch_sha256":launch_sha},"\t"));file.close()
	else:okay=false
	print("OROM_FAUNA_QUALITY_PREFLIGHT_OK" if okay else "OROM_FAUNA_QUALITY_PREFLIGHT_FAILED")
	quit(0 if okay else 1)

func progress()->void:
	if output_prefix.is_empty():return
	var result:Dictionary=EvidenceJson.write_atomic(output_prefix+"-progress.json",{"complete":false,"label":label,"segment":segment,"run":run_tag,"phase":phase,"frames":frames_written,"engine_render_frame":Engine.get_frames_drawn(),"wall_seconds":float(Time.get_ticks_usec()-started_usec)/1000000.0,"checks":checks,"stages":stages,"waits":waits,"pictures":pictures,"source_hashes":source_before,"engine_sha256":engine_before})
	if result.ok:progress_writes+=1
	else:
		evidence_write_errors.append(result)
		push_error("Cannot write atomic Fauna progress evidence: "+str(result))

func check(name:String,ok:bool,detail:Variant="")->bool:
	checks.append({"test":name,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name+" "+str(detail))
	return ok

func hashes()->Dictionary:
	var files:Array[String]=["qa/fauna_quality_capture.gd","qa/fauna_quality_json.gd","game/main.gd","game/rural_goat.gd","game/rural_fauna.gd","game/rural_layout.gd","game/world_stream.gd","game/climate.gd","game/audio_manager.gd","project.godot","assets/rural_fauna/goat.glb","assets/rural_fauna/manifest.json","assets/rural_fauna/provenance.json","assets/rural_fauna/LICENSE.txt","shaders/goat_coat.gdshader","shaders/goat_details.gdshader"]
	for folder in ["game","shaders"]:
		for name in DirAccess.get_files_at("res://"+folder):
			if name.begins_with("fauna_quality_") and not name.ends_with(".uid"):files.append(folder+"/"+name)
	if DirAccess.dir_exists_absolute("res://assets/audio/fauna"):
		for name in DirAccess.get_files_at("res://assets/audio/fauna"):
			if not name.ends_with(".import"):files.append("assets/audio/fauna/"+name)
	var result:Dictionary={}
	for file in files:
		if FileAccess.file_exists("res://"+file):result[file]=FileAccess.get_sha256("res://"+file)
	return result

func audio_node()->Node:
	if not is_instance_valid(fauna):return null
	for child in fauna.get_children():
		var script:Script=child.get_script()
		if script!=null and script.resource_path=="res://game/fauna_quality_audio.gd":return child
	return null

func manager_audio_retired()->bool:
	if fauna.has_method("audio_retired"):return fauna.audio_retired()
	var sound:=audio_node()
	return sound==null or sound.playbacks_retired()

func sample_audio()->void:
	if native_mix==null:return
	var available:=native_mix.get_frames_available();var peak:=0.0;var energy:=0.0
	if available>0:
		var pcm:=native_mix.get_buffer(available)
		for point:Vector2 in pcm:
			energy+=point.length_squared()*.5;peak=maxf(peak,maxf(absf(point.x),absf(point.y)))
		mixed_pcm_frames+=pcm.size();mixed_energy+=energy;mixed_peak=maxf(mixed_peak,peak)
	var sound:=audio_node();var voices:Array[Dictionary]=[]
	if sound!=null:
		for output:AudioStreamPlayer3D in sound.players:
			if not output.playing and not output.has_stream_playback():continue
			var playback_seconds:=output.get_playback_position()
			if output.playing and not output.stream_paused and output.has_stream_playback() and playback_seconds>0.0:native_voice_samples+=1
			voices.append({"node":output.name,"playing":output.playing,"paused":output.stream_paused,"has_native_playback":output.has_stream_playback(),"playback_seconds":playback_seconds,"stream":output.stream.resource_path if output.stream!=null else "","bus":output.bus,"volume_db":output.volume_db,"position":output.global_position})
		for event:Dictionary in sound.events:
			var key:="%s|%s|%s|%s"%[event.id,event.kind,event.clock,event.sample]
			if not seen_audio_events.has(key) and audio_event_history.size()<512:
				seen_audio_events[key]=true
				var item:=event.duplicate(true);item.capture_frame=frames_written;item.phase=phase;audio_event_history.append(item)
	var buses:Dictionary={}
	for name in ["Master","Nature","Effects"]:
		var index:=AudioServer.get_bus_index(name)
		if index>=0:buses[name]={"muted":AudioServer.is_bus_mute(index),"volume_db":AudioServer.get_bus_volume_db(index)}
	latest_audio_frame={"fauna_enabled":sound!=null and bool(sound.enabled),"ambience_enabled":bool(game.soundscape.enabled),"voices":voices,"bus_controls":buses,"master_pcm_frames":available,"master_pcm_rms":sqrt(energy/maxi(available,1)),"master_pcm_peak":peak,"master_discarded_frames":native_mix.get_discarded_frames()}

func remove_audio_probe()->void:
	if native_mix==null:return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i)==native_mix:AudioServer.remove_bus_effect(0,i);break
	native_mix=null

func observation()->Dictionary:
	var rows:Array[Dictionary]=[]
	var navigation:Dictionary=fauna.diagnostics().get("navigation",{}) if fauna.has_method("diagnostics") else {}
	for row:Dictionary in fauna.records:
		var item:={"id":row.id,"position":row.position,"goal":row.goal,"velocity":row.velocity,"state":row.state,"arrived":row.arrived,"thirst":row.thirst,"hunger":row.hunger,"fatigue":row.fatigue,"phase":row.phase}
		var body:CharacterBody3D=fauna.bodies.get(row.id)
		if body!=null:
			item.body_position=body.global_position;item.on_floor=body.is_on_floor()
			item.navigation={"available":navigation.has(row.id),"diagnostics":navigation.get(row.id,{})}
			item.muzzle=body.muzzle_position();item.water_y=Layout.water_height(item.muzzle.x,item.muzzle.z)
			if body.has_method("gait_diagnostics"):item.gait=body.gait_diagnostics()
			if body.has_method("foot_positions"):item.feet=body.foot_positions()
		rows.append(item)
	var sound:=audio_node()
	return {"frame":frames_written,"engine_render_frame":Engine.get_frames_drawn(),"physics_frame":Engine.get_physics_frames(),"encoded_seconds":float(frames_written)/FPS,"phase":phase,"clock":fauna.clock,"goats":rows,"physical":fauna.bodies.size(),"camera":lens.global_position,"camera_basis":[lens.global_basis.x,lens.global_basis.y,lens.global_basis.z],"conditions":fauna.conditions,"audio":sound.diagnostics() if sound!=null else {},"native_audio_sample":latest_audio_frame,"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}

func update_camera()->void:
	if not following_id.is_empty() and fauna.bodies.has(following_id):
		var body:Node3D=fauna.bodies[following_id]
		lens.global_position=body.global_position+camera_offset
		lens.look_at(body.global_position+Vector3.UP*camera_height)
	lens.make_current()

func frames(count:int)->void:
	for i in count:
		if is_instance_valid(lens):update_camera()
		await process_frame
		await RenderingServer.frame_post_draw
		frames_written+=1
		process_deltas.append(root.get_process_delta_time())
		if native_mix!=null:sample_audio()
		if watch_reentry and is_instance_valid(fauna):
			for row:Dictionary in fauna.records:
				if fauna.bodies.has(row.id) and not first_reentry.has(row.id):
					first_reentry[row.id]={"clock":fauna.clock,"position":fauna.bodies[row.id].global_position,"hunger":row.hunger,"thirst":row.thirst,"fatigue":row.fatigue}
		if recording and is_instance_valid(fauna):samples.append(observation())

func stage(name:String,note:String,fixture:Dictionary={})->void:
	if not stages.is_empty():
		stages[-1].end_frame=frames_written;stages[-1].end_wall_usec=Time.get_ticks_usec();stages[-1].end_fauna_clock=fauna.clock
	phase=name;title.text=note
	stages.append({"phase":name,"frame":frames_written,"engine_render_frame":Engine.get_frames_drawn(),"wall_usec":Time.get_ticks_usec(),"fauna_clock":fauna.clock,"encoded_seconds":float(frames_written)/FPS,"note":note,"disclosed_fixture":fixture})
	print("FAUNA_CAPTURE_STAGE ",name," frame=",frames_written)
	progress()

func view(at:Vector3,target:Vector3,fov:=48.0)->void:
	following_id="";lens.fov=fov;lens.global_position=at;lens.look_at(target);lens.make_current()

func follow(id:String,offset:Vector3,height:=.65,fov:=48.0)->void:
	following_id=id;camera_offset=offset;camera_height=height;lens.fov=fov;update_camera()

func anatomy_corners(node:Node,points:Array[Vector3])->void:
	if node is MeshInstance3D and node.mesh!=null:
		# Resource/rest bounds plus a pose allowance, not evaluated skin bounds.
		# https://docs.godotengine.org/en/4.6/classes/class_aabb.html
		var box:AABB=node.get_aabb().grow(.15)
		for corner in 8:points.append(node.global_transform*box.get_endpoint(corner))
	for child in node.get_children():anatomy_corners(child,points)

func anatomy_framing(body:Node3D)->Dictionary:
	var corners:Array[Vector3]=[];anatomy_corners(body,corners)
	# At 1280x720 this leaves 24px below the title and 26px above the caption.
	var safe:=Rect2(Vector2(48,96),Vector2(root.size)-Vector2(96,160))
	var projected:Array[Vector2]=[];var behind:=0;var inside:=not corners.is_empty()
	for corner in corners:
		var point:=lens.unproject_position(corner);projected.append(point)
		var in_front:=not lens.is_position_behind(corner)
		behind+=int(not in_front)
		inside=inside and in_front and is_finite(point.x) and is_finite(point.y) and safe.has_point(point)
	return {"passed":inside,"mesh_count":int(corners.size()/8.0),"pose_padding_m":.15,"safe_min_px":safe.position,"safe_max_px":safe.end,"projected_corners_px":projected,"corners_behind_camera":behind,"camera_offset":camera_offset,"camera_target_height_m":camera_height,"camera_fov_degrees":lens.fov,"limit":"Each mesh resource AABB is expanded and transformed by its current node transform. It does not evaluate bone-skinned vertices or occlusion; padding is a conservative rest-view allowance, and original PNGs still require visual review."}

func retreat_anatomy_camera(body:Node3D,remaining:int)->int:
	var retreats:=0
	while retreats<remaining and not anatomy_framing(body).passed:
		# Retreat on the existing sightline; only the camera changes. Six 10%
		# steps are a finite fit budget, and failure remains a failed check.
		var target_offset:=Vector3.UP*camera_height
		camera_offset=target_offset+(camera_offset-target_offset)*1.10
		update_camera();retreats+=1
	return retreats

func bearing_projection(point:Vector3)->Dictionary:
	return {"world":point,"screen_px":lens.unproject_position(point),"behind_camera":lens.is_position_behind(point)}

func picture_bearing_geometry(observed:Dictionary,target_id:String)->Dictionary:
	# Picture-only QA: reuse turn_test.prepare_sole_markers' exact authored
	# octagonal toe recipe and the imported rig's actual rest/pose transforms.
	# These are not decoded mesh arrays or a renderer readback of skinned vertices.
	var asset_sha:String=source_before.get("assets/rural_fauna/goat.glb","")
	var result:={"frame":observed.frame,"engine_render_frame":observed.engine_render_frame,"physics_frame":observed.physics_frame,"target_id":target_id,"goats":[],"qa_support_ray_queries":0,"available":not before_mode and BEARING_ASSET_SHA256S.has(asset_sha),"asset_sha256":asset_sha,
		"recipe_source":"qa/fauna_quality_turn_test.gd:prepare_sole_markers / tools/build_rural_goat.py:cloven_hoof",
		"recipe_source_sha256":FileAccess.get_sha256("res://qa/fauna_quality_turn_test.gd") if FileAccess.file_exists("res://qa/fauna_quality_turn_test.gd") else "",
		"generator_sha256":FileAccess.get_sha256("res://tools/build_rural_goat.py"),
		"scope":"16 authored bottom-ring vertices per rigid lower-bone hoof, evaluated through the imported Skeleton3D global rest inverse and current global bone pose. One short mask-1 native support ray per foot, only at original PNG observations. These QA queries are additional capture cost, excluded from runtime gait counters and focused profile budgets.",
		"limit":"The matching authored asset hash binds this recipe to the imported model. It does not decode imported mesh/skin arrays or inspect rendered skin/shadow pixels. A single hit defines a local collider plane, not terrain samples beneath every vertex. Clearance and screen projections must be compared with the original PNG; they do not establish a shadow-only cause for a visible gap."}
	if not result.available:
		result.unavailable_reason="Baseline has a different hoof shape, or the authored asset hash does not match this bearing recipe."
		return result
	for row:Dictionary in observed.goats:
		var body:CharacterBody3D=fauna.bodies.get(row.id)
		if body==null:continue
		var rig:Skeleton3D=body.get("skeleton") as Skeleton3D
		var geometry:={"id":row.id,"target":str(row.id)==target_id,"body_position":body.global_position,"available":rig!=null,"gait_pose_calls":row.get("gait",{}).get("pose_calls",null),"feet":[]}
		if rig==null:
			geometry.unavailable_reason="No imported Skeleton3D on this physical body."
			result.goats.append(geometry);continue
		for i in BEARING_KEYS.size():
			var key:String=BEARING_KEYS[i]
			var bone:int=rig.find_bone(key+"_lower")
			var runtime_foot:Dictionary={}
			for foot:Dictionary in row.get("feet",[]):
				if str(foot.key)==key:runtime_foot=foot;break
			var foot_geometry:={"key":key,"lower_bone":bone,"available":bone>=0,"runtime_stance":runtime_foot.get("stance",null),"runtime_supported":runtime_foot.get("supported",null),"runtime_sole_center":runtime_foot.get("position",null),"vertices":[]}
			if bone<0:
				geometry.feet.append(foot_geometry);continue
			var inverse:Transform3D=rig.get_bone_global_rest(bone).affine_inverse()
			var pose:Transform3D=rig.global_transform*rig.get_bone_global_pose(bone)
			var center:Vector3=pose*(inverse*BEARING_SOLES[i])
			var vertices:Array[Vector3]=[];var finite:=center.is_finite()
			for split in [-1,1]:
				for point:Vector2 in BEARING_OUTLINE:
					var rest:Vector3=BEARING_SOLES[i]+Vector3(float(split)*.027+point.x*.023*.88,0,point.y*(.074 if point.y<0 else .064))
					var world:Vector3=pose*(inverse*rest)
					vertices.append(world);finite=finite and world.is_finite()
			foot_geometry.finite=finite;foot_geometry.vertex_count=vertices.size()
			if not finite:
				foot_geometry.available=false;foot_geometry.unavailable_reason="Nonfinite evaluated bearing geometry; no support ray issued."
				geometry.feet.append(foot_geometry);continue
			var ray_from:=center+Vector3.UP*.62;var ray_to:=center-Vector3.UP*.95
			var query:=PhysicsRayQueryParameters3D.create(ray_from,ray_to,1)
			var hit:Dictionary=body.get_world_3d().direct_space_state.intersect_ray(query)
			result.qa_support_ray_queries+=1
			foot_geometry.center=bearing_projection(center)
			foot_geometry.support_ray={"from":ray_from,"to":ray_to,"collision_mask":1,"hit":not hit.is_empty(),"qa_only":true}
			var minimum:=INF;var maximum:=-INF;var closest:=INF
			var low_point:=Vector3.ZERO;var close_point:=Vector3.ZERO
			for index in vertices.size():
				var point:Vector3=vertices[index]
				var vertex:=bearing_projection(point);vertex.index=index
				vertex.toe_split=-1 if index<8 else 1;vertex.outline_index=index%8
				if not hit.is_empty():
					var clearance:float=(point-(hit.position as Vector3)).dot(hit.normal)
					vertex.signed_plane_clearance_m=clearance
					if clearance<minimum:minimum=clearance;low_point=point
					maximum=maxf(maximum,clearance)
					if absf(clearance)<closest:closest=absf(clearance);close_point=point
				foot_geometry.vertices.append(vertex)
			if not hit.is_empty():
				var collider:Object=hit.get("collider")
				foot_geometry.support_plane={"position":hit.position,"normal":hit.normal,"ground_facing":(hit.normal as Vector3).dot(Vector3.UP)>=.64,"collider_path":str((collider as Node).get_path()) if collider is Node else "","collider_class":collider.get_class() if collider!=null else "","shape":hit.get("shape",-1)}
				foot_geometry.minimum_clearance_m=minimum;foot_geometry.maximum_clearance_m=maximum
				foot_geometry.lowest_bearing_point=bearing_projection(low_point)
				foot_geometry.closest_bearing_point=bearing_projection(close_point)
				foot_geometry.closest_absolute_clearance_m=closest
				var plane_point:Vector3=close_point-(hit.normal as Vector3)*(close_point-(hit.position as Vector3)).dot(hit.normal)
				foot_geometry.closest_point_on_plane=bearing_projection(plane_point)
			geometry.feet.append(foot_geometry)
		result.goats.append(geometry)
	result.sampled_engine_render_frame=Engine.get_frames_drawn();result.sampled_physics_frame=Engine.get_physics_frames()
	result.same_observed_frame=frames_written==int(observed.frame) and Engine.get_frames_drawn()==int(observed.engine_render_frame) and Engine.get_physics_frames()==int(observed.physics_frame)
	return result

func picture(name:String,anatomy_body:Node3D=null,retreats:=0)->void:
	# Count the still's native draw in the same evidence timeline as the movie.
	await frames(1)
	var framing:Dictionary={}
	if anatomy_body!=null:
		framing=anatomy_framing(anatomy_body);framing.retreat_steps=retreats
		check(name+" conservative mesh bounds clear title and caption",framing.passed,framing)
	var observed:=observation()
	var target_id:String=str(anatomy_body.get("record").get("id","")) if anatomy_body!=null else following_id
	var bearing_geometry:=picture_bearing_geometry(observed,target_id)
	var image:=root.get_texture().get_image()
	var path:=output_prefix+"-"+name+".png"
	var saved:bool=image!=null and not image.is_empty() and image.save_png(path)==OK
	check(name+" native image saved",saved)
	var entry:={"name":name,"path":path,"sha256":FileAccess.get_sha256(path) if saved else "","frame":frames_written,"observation":observed,"bearing_geometry":bearing_geometry}
	if not framing.is_empty():entry.anatomy_framing=framing
	pictures.append(entry)
	progress()

func wait_for(predicate:Callable,wall_seconds:=35.0,max_frames:=525)->bool:
	var begin_usec:=Time.get_ticks_usec();var begin_frame:=frames_written;var begin_clock:float=fauna.clock
	var deadline:=Time.get_ticks_msec()+int(wall_seconds*1000)
	for i in max_frames:
		if predicate.call():break
		if Time.get_ticks_msec()>=deadline:break
		await frames(1)
	var satisfied:bool=predicate.call()
	waits.append({"phase":phase,"satisfied":satisfied,"wall_limit_seconds":wall_seconds,"frame_limit":max_frames,"wall_seconds":float(Time.get_ticks_usec()-begin_usec)/1000000.0,"rendered_frames":frames_written-begin_frame,"simulation_seconds":float(fauna.clock)-begin_clock})
	progress()
	return satisfied

func overlay()->void:
	var canvas:=CanvasLayer.new();canvas.layer=110;root.add_child(canvas)
	var panel:=ColorRect.new();panel.position=Vector2(16,16);panel.size=Vector2(1080,56)
	panel.color=Color(.025,.055,.06,.80);panel.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(panel)
	title=Label.new();title.position=Vector2(28,25);title.size=Vector2(1056,40)
	title.add_theme_font_size_override("font_size",22);title.text="Омодасозии замини воқеии чарогоҳ"
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(title)
	caption=Label.new();caption.position=Vector2(22,682);caption.size=Vector2(1236,30)
	caption.add_theme_font_size_override("font_size",16);caption.add_theme_color_override("font_shadow_color",Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x",1);caption.add_theme_constant_override("shadow_offset_y",2)
	caption.text="OROM Fauna · саҳнаҳои санҷишии ошкоро · сабти 15 кадр/с, на FPS-и телефон"
	caption.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(caption)

func set_climate(hours:float)->void:
	game.climate.elapsed_seconds=(hours-Climate.START_HOUR)*Climate.SECONDS_PER_HOUR
	game.clock_seconds=hours*60.0;game._update_climate(0.0)
	game.atmosphere.apply(game.climate.conditions,lens.global_position,0.0,false)

func place_observer(at:Vector3,need_bodies:=true)->bool:
	game.player.set_physics_process(false);game.controls.reset_input()
	game.player.global_position=fauna.ground(at)+Vector3.UP*.04
	game.player.reset_motion();game._update_rural_observers()
	var started:=Time.get_ticks_msec()
	var ready:=await wait_for(func():return game.world_stream.is_area_ready(game.player.global_position,4) and (not need_bodies or fauna.bodies.size()==4),35.0)
	check("staged observer waits for actual streamed collision",ready,{"at":at,"wall_ms":Time.get_ticks_msec()-started,"physical":fauna.bodies.size()})
	if ready:
		game.player.last_safe_position=game.player.global_position
		game.player.set_physics_process(true)
	return ready

func restore_fixture(state:Dictionary,name:String)->bool:
	var valid:bool=fauna.valid_state(state) and fauna.restore_state(state)
	if not check(name+" preserves validated four identities/version",valid):return false
	var ready:=await wait_for(func():return fauna.bodies.size()==4 and fauna.bodies.values().all(func(body):return body.is_on_floor()),15.0,90)
	return check(name+" has four physically supported bodies",ready)

func anatomy()->void:
	var state:Dictionary=fauna.default_state();state.clock=fauna.clock
	for row:Dictionary in state.goats:
		row.state="rest";row.until=float(state.clock)+60.0;row.yaw=0.0
	stage("anatomy","Чор шахсият — назар аз пеш, паҳлу ва қафо",{"starting_herd":state,"animal_pose_override":false,"camera_cuts":true,"camera_framing":"Fixed 50 degree FOV and 0.84m target; at most six 10 percent camera retreats to fit padded resource bounds. Actual framing and its skin-bound limitation are recorded with each original still."})
	if not await restore_fixture(state,"anatomy rest fixture"):return
	for id in IDS:
		if not fauna.bodies.has(id):check(id+" exists for close views",false);continue
		var body:Node3D=fauna.bodies[id]
		for angle in [{"name":"front","offset":Vector3(-.7,1.4,-3.5)},{"name":"side","offset":Vector3(-3.1,1.4,-.05)},{"name":"rear","offset":Vector3(.65,1.4,3.2)}]:
			follow(id,body.global_basis*angle.offset,.84,50.0)
			var retreats:=retreat_anatomy_camera(body,6)
			await frames(3)
			retreats+=retreat_anatomy_camera(body,6-retreats)
			var projected:=lens.unproject_position(body.global_position+Vector3.UP*.65)
			check(id+" "+angle.name+" inside native view",not lens.is_position_behind(body.global_position) and Rect2(Vector2.ZERO,Vector2(root.size)).has_point(projected),projected)
			await picture(id+"-"+angle.name,body,retreats)
	stage("graze","Чаридан — сар ва гардани ҳаракаткунанда",{"goal_at_current_supported_position":true,"pose_override":false})
	for row:Dictionary in fauna.records:fauna._set_goal(row,"graze",row.position,30.0)
	follow("pasture_01",Vector3(-2.5,1.0,-1.1),.55,45.0)
	await frames(12)
	check("grazing uses actually arrived supported bodies",fauna.bodies.values().all(func(body):return body.is_on_floor() and body.record.arrived and body.record.state=="graze"))
	await picture("native-grazing")

func select_walk(sloped:bool)->Dictionary:
	# Both revisions use the same unchanged Layout and deterministic search.
	# All path endpoints are real pasture coordinates, not invented test planes.
	var best:Dictionary={};var score:=-INF
	for x in range(362,383,4):
		for z in range(1376,1397,4):
			for direction in [Vector3.RIGHT,Vector3.FORWARD]:
				var at:Vector3=fauna.ground(Vector3(x,0,z));var end:Vector3=fauna.ground(at+direction*2.0)
				if is_finite(Layout.water_height(at.x,at.z)) or is_finite(Layout.water_height(end.x,end.z)):continue
				var grade:=absf(end.y-at.y)/2.0
				if grade>.30:continue
				var value:float=grade if sloped else -grade
				if value>score:score=value;best={"start":at,"goal":end,"grade":grade,"direction":direction}
	return best

func walk_route(sloped:bool)->void:
	var name:="slope" if sloped else "flat"
	var route:=select_walk(sloped)
	if not check(name+" route exists on actual Layout",not route.is_empty(),route):return
	set_climate(34.15)
	stage(name,"Нишебӣ — қадами воқеӣ" if sloped else "Қитъаи ҳамвор — қадами воқеӣ",{"animal_start_and_goal":route,"pose_override":false,"arrival_forced":false})
	if not await place_observer(route.start+Vector3(-7,0,7)):return
	var state:Dictionary=fauna.default_state();state.clock=fauna.clock
	for row:Dictionary in state.goats:
		row.until=float(state.clock)+60.0;row.state="rest";row.yaw=0.0
		if row.index==0:
			row.position=route.start;row.goal=route.goal;row.velocity=Vector3.ZERO;row.state="walk";row.arrived=false
			row.yaw=atan2(-route.direction.x,-route.direction.z)
			row.thirst=.20;row.hunger=.35;row.fatigue=.20
	if not await restore_fixture(state,name):return
	follow("pasture_01",Vector3(-2.65,1.18,-1.75),.62,45.0)
	var first:CharacterBody3D=fauna.bodies.pasture_01
	var start:=first.global_position;var maximum_step:=0.0;var previous:=start
	for frame in 47:
		await frames(1)
		maximum_step=maxf(maximum_step,first.global_position.distance_to(previous));previous=first.global_position
		if frame in [7,18,30]:await picture(name+"-%02d"%frame)
	check(name+" actual capsule travels and arrives without a visible jump",first.record.arrived and first.global_position.distance_to(start)>1.5 and maximum_step<.22,{"start":start,"end":first.global_position,"goal":route.goal,"maximum_render_step_m":maximum_step,"grade":route.grade,"encoded_fps":FPS})
	if not before_mode:check(name+" exposes evaluated ground contact diagnostics",first.has_method("gait_diagnostics") and first.has_method("foot_positions"))
	await picture(name+"-arrived")

func drink()->void:
	set_climate(34.15)
	var state:Dictionary=fauna.default_state();state.clock=fauna.clock
	for row:Dictionary in state.goats:
		row.goal=fauna.drink_point(int(row.index));row.position=fauna.ground(row.goal+Vector3(-1.2,0,0))
		row.velocity=Vector3.ZERO;row.state="drink";row.arrived=false;row.thirst=.92;row.hunger=.35;row.fatigue=.20;row.yaw=-PI*.5;row.until=float(state.clock)+60.0
	stage("drink","Ҷӯйи воқеӣ — расидан ва обнӯшӣ",{"starting_herd":state,"pose_override":false,"arrival_forced":false})
	if not await place_observer(Vector3(387,0,1360)):return
	if not await restore_fixture(state,"bank approach"):return
	follow("pasture_01",Vector3(-2.1,1.3,2.3),.52,47.0)
	await frames(66)
	var contact:=true;var rows:Array[Dictionary]=[]
	for row:Dictionary in fauna.records:
		var body:CharacterBody3D=fauna.bodies.get(row.id)
		var touching:bool=body!=null and body.is_on_floor() and row.arrived and fauna._water_contact(row)
		contact=contact and touching and float(row.thirst)<.86
		rows.append({"id":row.id,"arrived":row.arrived,"contact":touching,"thirst":row.thirst,"muzzle":body.muzzle_position() if body!=null else null})
	check("all four physically arrive and drink at actual bank contact",contact,rows)
	await picture("bank-drinking")

func refuge()->void:
	set_climate(34.15)
	var state:Dictionary=fauna.default_state();state.clock=fauna.clock
	for row:Dictionary in state.goats:
		var goal:Vector3=fauna.shelter_point(int(row.index))
		# Separate the two approach rows; the back-goal goats enter first.
		# No two capsules are restored into the same starting location.
		row.position=fauna.ground(Vector3(goal.x,0,fauna.REFUGE.y+2.8+(1.3 if row.index>=2 else 0.0)))
		row.goal=row.position;row.velocity=Vector3.ZERO;row.state="rest";row.arrived=true
		row.thirst=.25;row.hunger=.25;row.fatigue=.80;row.until=float(state.clock)+60.0
	stage("refuge","Борон ва шамол — рафтан ба паноҳгоҳи воқеӣ",{"starting_herd":state,"climate_total_hours":12.5,"shelter_goals_assigned_by_production_AI":true})
	if not await place_observer(Vector3(350,0,1375)):return
	if not await restore_fixture(state,"outside refuge"):return
	var centre:Vector3=fauna.ground(Vector3(fauna.REFUGE.x,0,fauna.REFUGE.y))
	view(centre+Vector3(5.9,2.7,5.9),centre+Vector3(0,.75,.45),51)
	set_climate(12.5)
	check("selected production weather is actual rain and shelter weather",game.climate.conditions.shelter and game.climate.conditions.rain>.4,game.climate.conditions)
	await frames(80)
	var sheltered:=true;var details:Array[Dictionary]=[]
	for row:Dictionary in fauna.records:
		var covered:bool=fauna.has_physical_roof(row.position)
		sheltered=sheltered and row.arrived and row.state=="shelter" and covered
		details.append({"id":row.id,"position":row.position,"state":row.state,"arrived":row.arrived,"physical_roof":covered})
	check("storm AI physically reaches four supported covered places",sheltered,details)
	await picture("rain-refuge")
	stage("night","Шаб — истироҳати ором дар паноҳгоҳ",{"climate_total_hours":23.0,"animal_state_override":false})
	var fatigue_before:float=fauna.records[0].fatigue
	set_climate(23.0);await frames(19)
	check("night retains sheltered identities and restores fatigue",fauna.records.all(func(row):return row.state=="shelter" and row.arrived) and fauna.records[0].fatigue<fatigue_before,observation())
	await picture("night-rest")

func streaming()->void:
	set_climate(34.15)
	var state:Dictionary=fauna.default_state();state.clock=fauna.clock
	for row:Dictionary in state.goats:
		row.goal=fauna.ground(row.position+Vector3(0,0,-4));row.state="walk";row.arrived=false;row.yaw=0.0;row.until=float(state.clock)+60.0
	stage("streaming-setup","Ҳолати наздик — чаҳор шахсият пеш аз дуршавӣ",{"starting_herd":state,"pose_override":false,"subsequent_far_reentry_herd_overrides":false})
	if not await place_observer(Vector3(360,0,1375)):return
	if not await restore_fixture(state,"streaming near fixture"):return
	view(state.goats[0].position+Vector3(-2.8,1.4,2.4),state.goats[0].position+Vector3.UP*.65,48.0)
	await frames(3);await picture("near-before-departure")
	stage("far","Дуршавии мушоҳид — ҳамин чор шахсият бе бадани физикӣ",{"human_observer_cut":Vector3(490,0,1380),"herd_override":false})
	var before:Dictionary=fauna.capture_state();var departure_frame:=frames_written
	game.player.set_physics_process(false);game.player.global_position=fauna.ground(Vector3(490,0,1380))+Vector3.UP*.04
	game.player.reset_motion();game._update_rural_observers()
	following_id=""
	var gone:=await wait_for(func():return fauna.bodies.is_empty() and fauna._refuge==null,8.0,30)
	await frames(5)
	var far:Dictionary=fauna.capture_state()
	check("far observer removes all bodies but preserves four valid records",gone and fauna.records.size()==4 and fauna.valid_state(far),fauna.diagnostics())
	var max_travel:=0.0
	for i in 4:max_travel=maxf(max_travel,before.goats[i].position.distance_to(far.goats[i].position))
	check("logical travel remains bounded while identity and clock continue",far.clock>=before.clock and max_travel<=2.2*maxf(.1,float(far.clock)-float(before.clock))+.35,{"distance_m":max_travel,"clock_delta":float(far.clock)-float(before.clock),"frames":frames_written-departure_frame})
	await picture("far-logical")
	var return_checkpoint:Dictionary=fauna.capture_state()
	first_reentry.clear();watch_reentry=true
	stage("reenter","Баргаштан — ҳамон ҳолат ва ҳамон чор шахсият",{"human_observer_cut":Vector3(350,0,1375),"herd_override":false})
	if not await place_observer(Vector3(350,0,1375)):return
	watch_reentry=false
	var continuous:bool=first_reentry.size()==4;var continuity:Array[Dictionary]=[]
	for row:Dictionary in return_checkpoint.goats:
		if not first_reentry.has(row.id):continuous=false;continue
		var entry:Dictionary=first_reentry[row.id];var elapsed:float=float(entry.clock)-float(return_checkpoint.clock)
		var displacement:float=row.position.distance_to(entry.position)
		var needs_ok:bool=absf(float(row.hunger)-float(entry.hunger))<=.07*maxf(elapsed,0.0)+.01 and absf(float(row.thirst)-float(entry.thirst))<=.07*maxf(elapsed,0.0)+.01 and absf(float(row.fatigue)-float(entry.fatigue))<=.07*maxf(elapsed,0.0)+.01
		continuous=continuous and elapsed>=0.0 and displacement<=2.2*elapsed+.35 and needs_ok
		continuity.append({"id":row.id,"elapsed_seconds":elapsed,"displacement_m":displacement,"needs_continuous":needs_ok,"far_record":row,"first_body":entry})
	check("first re-entered bodies preserve far identity, needs and bounded physical continuity",continuous,continuity)
	await frames(7)
	var stable:bool=fauna.bodies.size()==4 and get_nodes_in_group("orom_rural_goat").size()==4
	var largest:=0.0
	for row:Dictionary in fauna.records:
		stable=stable and IDS.has(row.id) and fauna.bodies.has(row.id)
		if fauna.bodies.has(row.id):largest=maxf(largest,fauna.bodies[row.id].global_position.distance_to(row.position))
	check("re-entry materializes each identity once without stale placement",stable and largest<.12,{"bodies":fauna.bodies.size(),"largest_body_record_gap_m":largest,"records":fauna.capture_state()})
	if fauna.bodies.has("pasture_01"):follow("pasture_01",Vector3(-2.8,1.4,2.4),.65,48)
	await frames(8);await picture("reentered")

func _run()->void:
	if RenderingServer.get_current_rendering_method()!="mobile" or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		push_error("Fauna capture requires actual Mobile/Vulkan; a fallback backend is not accepted")
		quit(2);return
	started_usec=Time.get_ticks_usec()
	if DisplayServer.get_name()=="headless":push_error("Fauna capture requires actual native rendering");quit(2);return
	before_mode=OS.get_cmdline_user_args().has("--fauna-quality-before")
	label="before" if before_mode else "after"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-segment="):segment=argument.get_slice("=",1)
		elif argument.begins_with("--fauna-quality-run="):run_tag=argument.get_slice("=",1)
	if not ["all","anatomy","flat","slope","drink","refuge","streaming"].has(segment):push_error("Unknown Fauna capture segment");quit(2);return
	if run_tag.is_empty():run_tag=str(int(Time.get_unix_time_from_system()*1000.0))
	if not valid_tag(run_tag):push_error("Fauna run tag must contain 1-48 ASCII letters, digits, dashes or underscores");quit(2);return
	var output_directory:=OS.get_environment("OROM_FAUNA_OUTPUT_DIR")
	if output_directory.is_empty():output_directory=ProjectSettings.globalize_path("res://build")
	if not output_directory.is_absolute_path():push_error("Fauna output directory must be absolute");quit(2);return
	output_prefix=output_directory.path_join("fauna-quality-"+label+"-"+segment+"-"+run_tag)
	if FileAccess.file_exists(output_prefix+".json") or FileAccess.file_exists(output_prefix+"-progress.json"):
		push_error("This Fauna run already has evidence; choose a new --fauna-quality-run tag");quit(2);return
	if DirAccess.make_dir_recursive_absolute(output_directory)!=OK:push_error("Cannot create Fauna evidence directory");quit(2);return
	if not check("strict launcher proves exact capture argv and unchanged sources",validate_launch()):
		push_error("Use python3 tools/fauna_quality_render.py capture --run <new-tag>; consumed engine flags cannot be validated through OS.get_cmdline_args")
		quit(2);return
	if OS.get_cmdline_user_args().has("--fauna-quality-preflight"):await timing_preflight();return
	source_before=hashes();engine_before=FileAccess.get_sha256(OS.get_executable_path())
	first_engine_frame=Engine.get_frames_drawn();root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	fauna=game.rural_fauna
	game.frame_sampling_active=false;game.settings.adaptive=false;game.settings.diagnostics=false
	game.settings.quality=1;game.settings.fps=0;game._apply_settings()
	game.controls.hud_visible=false;game.controls.queue_redraw();game.life.save_enabled=false
	game.soundscape.enabled=true
	for vehicle in game.products.fleet:vehicle.audio_enabled=true
	var sound:=audio_node()
	if sound!=null:sound.enabled=true
	check("inspection enables ordinary ambience and the existing fauna audio layer",bool(game.soundscape.enabled) and (before_mode or (sound!=null and bool(sound.enabled))),{"ambience":game.soundscape.enabled,"fauna_available":sound!=null,"fauna_enabled":sound!=null and bool(sound.enabled)})
	# Observe the existing Master mix. This copies PCM; no cue, gain, bus
	# routing, call deadline, radius or cooldown is changed for the capture.
	native_mix=AudioEffectCapture.new();native_mix.buffer_length=.5;AudioServer.add_bus_effect(0,native_mix)
	Engine.max_fps=FPS
	lens=Camera3D.new();lens.name="FaunaQualityCamera";lens.near=.06;game.add_child(lens);game.camera=lens
	view(Vector3(360,Layout.walk_height(360,1375)+3.2,1375),Vector3(367,Layout.walk_height(367,1382)+.7,1382),54)
	overlay();set_climate(34.15);stage("loading","Омодасозии замини воқеии чарогоҳ",{"human_observer_cut":Vector3(360,0,1375),"inspection_audio_enabled":true,"native_camera_selected":true})
	check("capture uses the pinned official engine",engine_before==ENGINE_SHA256,engine_before)
	if not await place_observer(Vector3(360,0,1375)):await finish();return
	await frames(8)
	content_start_frame=frames_written;recording=true
	check("production main contains exactly the original four identities",fauna.records.size()==4 and fauna.valid_state(fauna.capture_state()) and fauna.bodies.size()==4,fauna.capture_state())
	if segment in ["all","anatomy"]:await anatomy()
	if segment in ["all","flat"]:await walk_route(false)
	if segment in ["all","slope"]:await walk_route(true)
	if segment in ["all","drink"]:await drink()
	if segment in ["all","refuge"]:await refuge()
	if segment in ["all","streaming"]:await streaming()
	await finish()

func audit_contacts()->Dictionary:
	var last_poses:Dictionary={};var evaluated:=0;var planted:=0
	var maximum_reach:=0.0;var maximum_slide:=0.0;var worst:Dictionary={};var finite:=true
	for sample:Dictionary in samples:
		for row:Dictionary in sample.goats:
			if not row.has("gait") or not row.get("on_floor",false) or not row.gait.get("contacts",false):continue
			var poses:=int(row.gait.get("pose_calls",0))
			if poses<=2 or last_poses.get(row.id,-1)==poses:continue
			last_poses[row.id]=poses
			for foot:Dictionary in row.get("feet",[]):
				if not foot.supported:continue
				var point:Vector3=foot.position;var target:Vector3=foot.target;var anchor:Vector3=foot.anchor
				finite=finite and point.is_finite() and target.is_finite() and anchor.is_finite()
				var error:=point.distance_to(target);evaluated+=1
				if error>maximum_reach:
					maximum_reach=error;worst={"phase":sample.phase,"frame":sample.frame,"id":row.id,"foot":foot.key,"error_m":error}
				if foot.stance:
					planted+=1;maximum_slide=maxf(maximum_slide,Vector2(point.x-anchor.x,point.z-anchor.z).length())
	var result:={"evaluated_supported_feet":evaluated,"planted_feet":planted,"max_target_error_m":maximum_reach,"max_stance_xz_error_m":maximum_slide,"worst":worst,"scope":"Actual evaluated sole-centre markers on fresh supported poses in the complete main sequence, including refuge turns. These are not every skinned bearing vertex; the separate turn gate evaluates authored sole vertices and each callback."}
	check("main sequence keeps fresh supported leg targets within retained reach bound",finite and evaluated>0 and maximum_reach<.14,result)
	check("main sequence retains planted sole positions through actual turns",finite and planted>0 and maximum_slide<.055,result)
	return result

func finish()->void:
	recording=false;following_id=""
	if not stages.is_empty():
		stages[-1].end_frame=frames_written;stages[-1].end_wall_usec=Time.get_ticks_usec();stages[-1].end_fauna_clock=fauna.clock
	var final_sound:=audio_node()
	var contacts_audit:Dictionary=audit_contacts() if not before_mode else {"available":false,"reason":"baseline has no evaluated contact diagnostics"}
	var audio_summary:Dictionary=final_sound.diagnostics() if final_sound!=null else {}
	var audio_events:Array=final_sound.events.duplicate(true) if final_sound!=null else []
	if not before_mode:check("candidate exposes bounded in-engine fauna audio",final_sound!=null and int(audio_summary.get("peak_active",0))<=4,audio_summary)
	var audio_audit:={"observed_native_playback_samples":native_voice_samples,"observed_events":audio_event_history.size(),"master_pcm_frames":mixed_pcm_frames,"master_pcm_peak":mixed_peak,"master_pcm_rms":sqrt(mixed_energy/maxi(mixed_pcm_frames,1)),"master_discarded_frames":native_mix.get_discarded_frames() if native_mix!=null else 0,"scope":"Native fauna player/playback state and natural emitted events beside copied Master PCM. Master includes ordinary ambience; this is not an isolated-fauna waveform or subjective listening verdict."}
	if not before_mode and segment=="all":
		check("full capture observes natural fauna events, native playback and nonzero existing mixer PCM",native_voice_samples>0 and not audio_event_history.is_empty() and mixed_pcm_frames>0 and mixed_peak>.0000001,audio_audit)
	game.controls.reset_input()
	for vehicle in game.products.fleet:vehicle.audio_enabled=false
	# Let each owner retain and retire its actual playbacks before the final
	# generic cleanup handles other main-scene players such as phone/music.
	for node in game.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer") or node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer2D"):
			if node.has_stream_playback():retiring.append(weakref(node.get_stream_playback()))
	game.soundscape.shutdown()
	var fauna_retiring:=0
	if fauna.has_method("shutdown_audio"):fauna_retiring=fauna.shutdown_audio()
	elif final_sound!=null:fauna_retiring=final_sound.shutdown()
	for node in game.find_children("*","",true,false):
		if node.is_class("AudioStreamPlayer") or node.is_class("AudioStreamPlayer3D") or node.is_class("AudioStreamPlayer2D"):
			node.stream_paused=false;node.stop();node.stream=null
	var retire_started:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-retire_started<1000 and (not retiring.all(func(value):return value.get_ref()==null) or not game.soundscape.playbacks_retired() or not manager_audio_retired()):
		await frames(1)
	check("all actual audio playbacks retire before freeing main",retiring.all(func(value):return value.get_ref()==null) and game.soundscape.playbacks_retired() and manager_audio_retired(),{"observed_playbacks":retiring.size(),"fauna_owner_retiring":fauna_retiring,"manager_audio_retired":manager_audio_retired(),"wall_ms":Time.get_ticks_msec()-retire_started})
	remove_audio_probe()
	check("captured source and assets stayed unchanged",source_before==hashes())
	check("official executable stayed unchanged",engine_before==FileAccess.get_sha256(OS.get_executable_path()))
	check("actual process timing tracks 15 fps within one physics tick of cumulative drift",timing_ok(),{"samples":process_deltas.size(),"minimum":process_deltas.min() if not process_deltas.is_empty() else null,"maximum":process_deltas.max() if not process_deltas.is_empty() else null,"physics_tick_seconds":1.0/float(Engine.physics_ticks_per_second)})
	check("strict launch manifest stayed unchanged",FileAccess.get_sha256(launch_path)==launch_sha)
	var report:={"passed":checks.all(func(row):return row.passed),"label":label,"segment":segment,"source_commit_supplied_by_runner":OS.get_environment("OROM_FAUNA_SOURCE_COMMIT"),"engine":Engine.get_version_info(),"engine_sha256":engine_before,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"adapter_api":RenderingServer.get_video_adapter_api_version(),"platform":OS.get_name(),"resolution":[1280,720],"render_scale":root.scaling_3d_scale,"encoded_fps":FPS,"movie_path":Engine.get_write_movie_path(),"frames":frames_written,"first_engine_frame":first_engine_frame,"last_observed_engine_frame":Engine.get_frames_drawn(),"content_start_frame":content_start_frame,"encoded_seconds":float(frames_written)/FPS,"frame_accounting":"Observed draws while this script ran. Startup and final engine teardown can add movie frames; verify container frame count externally.","source_hashes":source_before,"checks":checks,"stages":stages,"samples":samples,"pictures":pictures,"audio_summary":audio_summary,"recent_audio_events":audio_events,"scope":"Actual main, original four IDs, real streamed collision and controller. Labelled state/observer/camera and climate fixtures. Inspection disables autosave; ambient, vehicle and fauna audio enabled. Weather wall clock held for MovieMaker; animal physics runs normally. Original engine mix only. No physical-device or subjective audio acceptance.","subjective_listening":"pending","physical_A35":false}
	report.run=run_tag;report.complete=true;report.wall_seconds=float(Time.get_ticks_usec()-started_usec)/1000000.0;report.waits=waits
	report.launch=launch_proof;report.launch_sha256=launch_sha;report.actual_process_deltas_seconds=process_deltas
	report.audio_audit=audio_audit;report.observed_audio_events=audio_event_history
	report.contacts_audit=contacts_audit
	report.segment_contract={"anatomy":"12 rest views plus native graze","flat":"one actual level route","slope":"one actual sloped route","drink":"four actual bank approaches and contacts","refuge":"storm approach then night rest","streaming":"near fixture then far and re-entry with no further herd writes","all":"the six preceding segments in that order; each begins from its own disclosed fixture"}
	report.retry_scope="A segment is diagnostic evidence for its named scope only, never a substitute for a successful all run or the unchanged product capture. Fixed simulation fixtures are repeated; readiness latency, physics, AI, gaze, audio and render work remain measured differences."
	# The complete observation snapshot contains values, never live scene nodes.
	# Retain the existing six cleanup frames, but release the large main world
	# before serialization. No gameplay scenario, sample, wait or contact gate
	# is shortened. This avoids an unnecessary memory peak; it does not establish
	# why the earlier process was terminated during final report serialization.
	var world_ref:WeakRef=weakref(game)
	var cleanup:={"static_memory_before":Performance.get_monitor(Performance.MEMORY_STATIC),"process_frames":6,"engine_render_frame_before":Engine.get_frames_drawn()}
	game.queue_free()
	for i in 6:await process_frame
	cleanup.world_freed=world_ref.get_ref()==null
	cleanup.static_memory_after=Performance.get_monitor(Performance.MEMORY_STATIC)
	cleanup.engine_render_frame_after=Engine.get_frames_drawn()
	cleanup.scope="Original six process-frame cleanup, after all gameplay/audio/source/timing checks and before bounded evidence writing. Performance memory is Godot static allocation, not process/GPU/host RSS. Cleanup draws are not gameplay samples."
	check("main world is freed before evidence serialization",cleanup.world_freed,cleanup)
	check("all incremental evidence checkpoints were written atomically",evidence_write_errors.is_empty() and progress_writes>0,{"completed_writes":progress_writes,"errors":evidence_write_errors})
	report.cleanup=cleanup;report.passed=checks.all(func(row):return row.passed)
	report.evidence_serialization={"writer":"qa/fauna_quality_json.gd","method":"Recursive direct traversal with bounded text buffer, flushed same-directory .part rename; no complete normalized copy or report-sized string.","checkpoint_writes":progress_writes,"cleanup_before_serialization":true}
	var write_started:=Time.get_ticks_usec()
	var written:Dictionary=EvidenceJson.write_atomic(output_prefix+".json",report)
	written.wall_usec=Time.get_ticks_usec()-write_started
	if not written.ok:report.passed=false;push_error("Cannot write fauna capture report: "+str(written))
	if written.ok:
		var checkpoint:Dictionary=EvidenceJson.write_atomic(output_prefix+"-progress.json",{"complete":true,"passed":report.passed,"report":output_prefix+".json","sha256":FileAccess.get_sha256(output_prefix+".json"),"writer":written})
		if not checkpoint.ok:
			report.passed=false;push_error("Cannot finalize fauna capture progress evidence: "+str(checkpoint))
			EvidenceJson.write_atomic(output_prefix+"-writer-error.json",{"stage":"final-checkpoint","checkpoint":checkpoint,"report_sha256":FileAccess.get_sha256(output_prefix+".json"),"accepted":false,"scope":"The completed report alone is not capture acceptance; final checkpoint, clean native exit and finalized movie are required."})
		print("FAUNA_CAPTURE_REPORT ",output_prefix+".json")
	else:
		# Preserve the last large valid progress snapshot on final-write failure.
		EvidenceJson.write_atomic(output_prefix+"-writer-error.json",written)
	print("FAUNA_CAPTURE_WRITER ",JSON.stringify(written))
	print("OROM_FAUNA_QUALITY_CAPTURE_OK" if report.passed else "OROM_FAUNA_QUALITY_CAPTURE_FAILED")
	quit(0 if report.passed else 1)
