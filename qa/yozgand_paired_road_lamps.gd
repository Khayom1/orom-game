extends SceneTree
## Direct title/HUD/physics run. Looks at BOTH sides in the loaded car, and
## samples coverage of the actual light cones. Not a screenshot/GPU benchmark.
var ok_count:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func ck(result:bool,text:String)->void:
	if result:ok_count+=1
	else:failures+=1;printerr("LAMP_FAIL ",text)
func touch(p:Vector2,pressed:bool)->void:
	var e:=InputEventScreenTouch.new();e.index=18;e.position=root.get_final_transform()*p;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
	await ticks(3)
func tap(p:Vector2)->void:
	await touch(p,true);await touch(p,false)
func energy_support(s:SpotLight3D,p:Vector3)->bool:
	var rel:Vector3=s.to_local(p)
	return s.is_visible_in_tree() and rel.length()<s.spot_range and Vector3.FORWARD.angle_to(rel)<deg_to_rad(s.spot_angle) and s.light_energy>0.
func optics(car:RigidBody3D,mode:int,braking:bool)->void:
	var row_count:=0;var red_count:=0
	var front_sides:Dictionary={};var red_sides:Dictionary={}
	var active_sides:Dictionary={};var bad_emitting_vertices:=0
	var slots:Array=car._art.get("near_lamps",car._art.get("far_lamps",[]))
	for row:Array in slots:
		var mesh:=row[0] as MeshInstance3D
		var m:=mesh.get_surface_override_material(row[1])
		var front:bool=row[3]
		var mat_ok:=false
		if front:
			row_count+=1
			mat_ok=(m==null) if mode==0 else (m is ShaderMaterial and is_equal_approx(float(m.get_shader_parameter("level")),float(mode)))
		else:
			red_count+=1
			mat_ok=(m==null) if mode==0 and not braking else (m is StandardMaterial3D and m.emission_enabled and m.emission.r>m.emission.g*2. and is_equal_approx(m.emission_energy_multiplier,3.1 if braking else .25))
		ck(mat_ok,"material state "+str(car.model_key)+"/"+str(mode)+"/"+str(braking))
		var vertices:PackedVector3Array=mesh.mesh.surface_get_arrays(row[1])[Mesh.ARRAY_VERTEX]
		var side_set:Dictionary=front_sides if front else red_sides
		for v:Vector3 in vertices:
			var at:Vector3=car.to_local(mesh.to_global(v))-car.get_visual_datum_local_m()
			if front and mode>0:
				var toyota:bool=car.model_key=="toyota_corolla_s_2012"
				var ok_z:bool=v.z<=-1.65 if toyota else absf(v.z)>=1.65
				var side_glow:=1.-smoothstep(.08,.15,absf(absf(v.x)-(.74 if toyota else .63)))
				var high_glow:=1.-smoothstep(.05,.11,absf(absf(v.x)-(.60 if toyota else .49)))
				var emission:=float(ok_z)*smoothstep(.51,.57,v.y)*(2.9*side_glow+(4.*high_glow if mode==2 else 0.))
				if (row[2] as StandardMaterial3D).resource_name=="EXT | Textured black bumper polymer":
					var low_r:=((Vector2(absf(v.x),v.y)-Vector2(.716,.690))/Vector2(.067,.038)).length()
					var high_r:=((Vector2(absf(v.x),v.y)-Vector2(.633,.683))/Vector2(.048,.032)).length()
					emission=float(v.z<=-1.92)*(2.9*(1.-smoothstep(.72,1.,low_r))+(4.*(1.-smoothstep(.70,1.,high_r)) if mode==2 else 0.))
				if emission>.2:
					active_sides[signi(int(signf(at.x)))]=true
					if at.z>-1.5 or at.y<.49:bad_emitting_vertices+=1
			if absf(at.x)>.32 and ((front and at.z<-1.55 and at.y>.55) or (not front and at.z>1.4 and at.y>.48)):
				side_set[signi(int(signf(at.x)))]=true
	if mode>0:ck(active_sides.size()==2 and bad_emitting_vertices==0,"masked low/high reaches both fronts, no fog/rear contamination")
	ck(row_count>0 and red_count>0 and front_sides.size()==2 and red_sides.size()==2,"both sides actual authored lens vertices "+str(car.model_key)+" "+str(front_sides)+str(red_sides))
func run()->void:
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(3);return
	await ticks(8);var game:=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	if solo==null:quit(3);return
	await tap(solo.get_global_rect().get_center())
	for i in 2200:
		if is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.fleet.parking_ready:break
		await physics_frame
	if not is_instance_valid(game.session) or not game.session.fleet.parking_ready:quit(4);return
	var f:Node3D=game.session.fleet;var c:Control=game.session.visit_controls;var actor:CharacterBody3D=game.session.visitor
	ck(f.cars.size()==4,"four original cars")
	for car:RigidBody3D in f.cars:
		ck(car.get_node_or_null("DistrictBeamLeft")==null and car.get_node_or_null("DistrictBeamRight")==null,"no idle light allocation")
	for index in [0,3]:
		var car:RigidBody3D=f.cars[index]
		var at:Vector3=f.door_position(car,0)
		actor.global_position=at+Vector3.UP*.04;actor.last_safe_position=actor.global_position;actor.velocity=Vector3.ZERO
		await ticks(10)
		ck(c.context_action==&"district_vehicle_enter","driver door")
		await tap(c.action_centers()[&"context"]);await ticks(10)
		ck(f.is_driver() and f.current==car,"real HUD board "+str(car.model_key))
		if not f.is_driver():quit(5);return
		var buttons:Dictionary=c.action_centers()
		for mode:int in [0,1,2,0]:
			if mode!=0 or is_instance_valid(car.get_node_or_null("DistrictBeamLeft")):await tap(buttons[&"lights"])
			var left:=car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			ck(int(car.get_meta(&"beam_mode",0))==mode,"one touch per mode")
			if mode!=0 and left!=null and right!=null:
				ck(left.position.x<-.50 and right.position.x>.50 and absf(left.position.x+right.position.x)<.001,"paired aperture spacing")
				ck(not left.shadow_enabled and not right.shadow_enabled and left.visible and right.visible and car.find_children("*","SpotLight3D",false,false).size()==2,"two unshadowed and no extra high lights")
				var datum:Vector3=car.get_visual_datum_local_m()
				var near_point:=car.to_global(datum+Vector3(0.,.01,-11.))
				var far_point:=car.to_global(datum+Vector3(0.,.01,-54.))
				var far_l:=energy_support(left,far_point);var far_r:=energy_support(right,far_point)
				ck(energy_support(left,near_point) and energy_support(right,near_point) and far_l==(mode==2) and far_r==(mode==2),"two actual cones support near sample; only high reaches 52m")
				print("LAMP_WORLD ",car.model_key," mode=",mode," spacing=",left.position.distance_to(right.position),"m range_m=",left.spot_range," near/road_52m=",energy_support(left,near_point),"/",far_l)
			elif mode==0:ck((left==null or not left.visible) and (right==null or not right.visible),"both off")
			else:ck(false,"physical light pair absent")
			await ticks(4);optics(car,mode,false)
			await touch(buttons[&"brake"],true)
			ck(c.drive_input().z>.9 and car.service_brake_applied(),"genuine service brake input")
			optics(car,mode,true)
			await touch(buttons[&"brake"],false);await ticks(3)
			ck(c.drive_input().z==0. and not car.service_brake_applied(),"released pedal / no automatic stop at rest")
			optics(car,mode,false)
			if mode==2:
				car.far_visual(true);optics(car,mode,false);car.far_visual(false);optics(car,mode,false)
				var sibling:RigidBody3D=f.cars[1 if index==0 else 2]
				ck(not f._headlights_on(sibling) and not sibling.get_meta(&"service_stops_lit",false),"parked same art independent")
		await tap(buttons[&"reverse"])
		ck(c.reverse_selected and not car.get_meta(&"service_stops_lit",false),"select reverse is not brake")
		await tap(buttons[&"reverse"]);await tap(buttons[&"lights"]);await tap(buttons[&"exit_vehicle"]);await ticks(5)
		ck(not f.aboard and not f._headlights_on(car) and not car.get_meta(&"service_stops_lit",false),"driver exit releases lights")
	print("PAIRED_LAMPS_RESULT ",ok_count,"/",ok_count+failures)
	quit(1 if failures else 0)
