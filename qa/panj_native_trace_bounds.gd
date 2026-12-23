extends SceneTree
## Independent headless geometry/quality regression, no level load or GPU benchmark.
const Bounds := preload("res://game/yozgand/ground_trace_bounds.gd")
const Guard := preload("res://game/yozgand/android_frame_guard.gd")
const Trace := preload("res://game/yozgand/ground_trace_render.gd")
var failures := 0
var corners := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL ", label)

func run() -> void:
	# Both main-camera and separately oriented phone-camera billboards use the
	# two view axes, not the unrotated QuadMesh AABB. Include rolled and
	# near-vertical cameras and adversarial sizes at every part of the fade.
	var local:=Vector3(-38.62,.93,20.6)
	var drift:=Vector3(-.257,0.,.245)
	var all_inside:=true
	for size:float in [.84,1.0,1.1]:
		var box:=Bounds.dust_lifetime(local,drift,size)
		for yaw in 13:
			for pitch:float in [-1.568,-.7,0.,.27,1.568]:
				for roll:float in [0.,1.1]:
					var camera:=Basis.from_euler(Vector3(pitch,TAU*yaw/13.,roll))
					for j in 11:
						var t:=j*.1
						var r:=lerpf(.19,.75,t)*size
						var center:=local+drift*t+Vector3.UP*(r*.45+.22*t)
						for x:float in [-.5,.5]:
							for y:float in [-.5,.5]:
								all_inside=all_inside and box.has_point(center+camera.x*(x*1.5*r)+camera.y*(y*r))
								corners+=1
	check(all_inside,"both camera bases and full puff lifetimes protected")
	var quad:=QuadMesh.new()
	quad.orientation=PlaneMesh.FACE_Y;quad.size=Vector2.ONE
	var pack:=AABB()
	var sole_ok:=true
	for i in 36:
		var p:=Vector3(-8.,.1+.03*i,i*.36)
		var b:=Basis.from_euler(Vector3(.22,TAU*i/36.,-.18)).scaled_local(Vector3(.117,1.,.267))
		var tr:=Transform3D(b,p)
		var box:=Bounds.sole(tr,quad.get_aabb())
		pack=box if i==0 else pack.merge(box)
		for x:float in [-.5,.5]:
			for z:float in [-.5,.5]:
				sole_ok=sole_ok and box.has_point(tr*Vector3(x,0.,z));corners+=1
	check(sole_ok,"sloped footprints conservatively bounded")
	check(pack.size.length()<15.0,"36-shoe cluster no longer spans old 132m cube")

	# Use the production MeshInstances and the actual production upload path.
	var fx:=Trace.new();root.add_child(fx)
	fx.sole_batch=fx._batch("Soles",48,fx.SOLE,true)
	fx.dust_batch=fx._batch("Dust",24,fx.DUST,false)
	for i in 36:
		var tr:=Transform3D(Basis.IDENTITY, Vector3(-8.,0.,i*.36))
		fx.prints.append({"tr":tr,"life":20.,"age":0.,"side":1.,"opacity":.4,"damp":.2})
		fx._draw_prints(i,false)
	check(fx._print_transform_writes==36,"36 appends upload 36 transforms instead of 666")
	check(fx.sole_batch.multimesh.visible_instance_count==36 and not fx.sole_batch.sorting_use_aabb_center,"same 36 instances; alpha sorted from original batch origin")
	var before:=fx.sole_batch.multimesh.custom_aabb
	var writes:int=fx._print_transform_writes
	fx.prints[2].age=15.
	fx._draw_prints(fx.prints.size(),true)
	check(fx._print_transform_writes==writes and fx.sole_batch.multimesh.custom_aabb==before,"material fade never uploads transforms or changes bounds")
	fx.prints.remove_at(34);fx._draw_prints(34,false)
	check(fx._print_transform_writes==writes+1 and fx.sole_batch.multimesh.visible_instance_count==35,"one shifted slot for penultimate expiry")
	fx.prints.resize(2);fx._draw_prints(2,false)
	check(fx.sole_batch.multimesh.custom_aabb.size.z<2.,"removal of tail contracts render bounds")
	fx._anchor=Vector3.ZERO
	var puff:={"point":local,"drift":drift,"size":1.,"age":.1,"life":.8,"opacity":.3,"seed":.2,"bounds":Bounds.dust_lifetime(local,drift,1.)}
	fx.puffs.append(puff);fx._dust_bounds_dirty=true;fx._draw_puffs()
	check(fx.dust_batch.multimesh.custom_aabb==puff.bounds and fx.dust_batch.multimesh.visible_instance_count==1 and not fx.dust_batch.sorting_use_aabb_center,"actual airborne batch bounds applied preserving transparent origin")
	fx.puffs[0].age=.67;fx._draw_puffs()
	check(fx.dust_batch.multimesh.custom_aabb==puff.bounds,"puff motion does not change lifetime envelope")
	fx.puffs.clear();fx._dust_bounds_dirty=true;fx._draw_puffs()
	check(fx.dust_batch.multimesh.visible_instance_count==0,"empty dust batch releases draws")
	fx.free()
	var camera:=Camera3D.new();root.add_child(camera);camera.current=true
	root.size=Vector2i(480,300)
	await process_frame
	var old:=AABB(Vector3.ONE*-66.,Vector3.ONE*132.)
	var saved_work:=0
	for i in 24:
		camera.rotation=Vector3(-.08,i*TAU/24.,0.)
		var planes:=camera.get_frustum()
		if intersects(old,planes) and not intersects(pack,planes):saved_work+=1
	check(saved_work>0,"engine frustum can reject actual footprint cluster for some views")
	for ul in [true,false]:
		var v:=SubViewport.new();v.set_meta(&"orom_ultra",ul)
		v.set_meta(&"orom_ultra_target_aa",Viewport.MSAA_4X)
		v.size=Vector2i(2340,1080);v.scaling_3d_scale=1.
		v.mesh_lod_threshold=.65 if ul else 1.
		v.msaa_3d=Viewport.MSAA_4X if ul else Viewport.MSAA_DISABLED
		var light:=DirectionalLight3D.new();light.directional_shadow_max_distance=80.
		light.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		var g:=Guard.new();g.setup(v,light)
		for i in 500:g.observe(1_000_000+i*50_000)
		check(v.size==Vector2i(2340,1080) and is_equal_approx(v.scaling_3d_scale,1.),"native render under sustained pressure")
		if ul:
			check(g.level==0 and v.msaa_3d==Viewport.MSAA_4X and is_equal_approx(v.mesh_lod_threshold,.65),"selected Ultra keeps sample and mesh quality")
			check(is_equal_approx(light.directional_shadow_max_distance,80.) and light.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,"Ultra keeps directional shadow reach and cascades")
			v.set_meta(&"orom_ultra_target_aa",Viewport.MSAA_2X);g.apply_sample_budget()
			check(v.msaa_3d==Viewport.MSAA_2X,"resized surface keeps original pixel-count sample ceiling")
		else:
			check(g.level==2 and is_equal_approx(v.mesh_lod_threshold,2.25) and is_equal_approx(light.directional_shadow_max_distance,48.),"existing non-Ultra fallback unchanged")
		v.free();light.free()
	print("PANJ_TRACE_QUALITY failures=",failures," checked_corners=",corners," newly_excluded_views=",saved_work,"/24 model=",Engine.get_version_info().string)
	quit(0 if failures==0 else 1)

func intersects(box:AABB, planes:Array[Plane])->bool:
	for p:Plane in planes:
		if p.distance_to(box.get_center())>p.normal.abs().dot(box.size*.5):return false
	return true
