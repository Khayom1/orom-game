extends SceneTree
## Exercises the real streamed road, real Yozgand houses and near-static
## capture masks, not a showcase model isolated from the project.
const WORLD=preload("res://game/yozgand/yozgand_real.tscn")
const BANK=preload("res://game/yozgand/district_reflection_bank.gd")
const ATMOS=preload("res://game/yozgand/region_atmosphere.gd")
var ok:=0;var failed:=0
func _initialize():work.call_deferred()
func check(q:bool,message:String):
	if q:ok+=1
	else:failed+=1;printerr("REFLECT_FAIL ",message)
func dwell(w:Node3D,bank:Node3D,p:Vector3,label:String)->void:
	w.set_visit_focus(p)
	for i in 250:
		await physics_frame
		bank.tick(p,0)
		if is_instance_valid(bank.probe) and bank._region==label:break
	check(bank._region==label and is_instance_valid(bank.probe),"native stationary probe "+label)
	check(bank._geometry_count>1,"actual resident scenery "+label)
	if not is_instance_valid(bank.probe):return
	check(bank.probe.update_mode==ReflectionProbe.UPDATE_ONCE and bank.get_child_count()==1 and bank.probe.cull_mask==BANK.STATIC_CAPTURE_MASK and bank.probe.reflection_mask==1 and bank.probe.box_projection and bank.probe.enable_shadows,"one unchanging native capture")
	check(bank.probe.global_position.distance_to(p)<52.,"probe volume contains actual actor")
	var real_meshes:=0;var house_meshes:=0
	for ref:WeakRef in bank._tagged:
		var obj:=ref.get_ref() as GeometryInstance3D
		if is_instance_valid(obj):
			if (obj.layers&BANK.STATIC_CAPTURE_MASK)!=0:
				real_meshes+=1
				if w.dehbaland_homes.is_ancestor_of(obj):house_meshes+=1
	check(real_meshes==bank._geometry_count,"actual authored layers tagged")
	if label=="dehbaland":check(house_meshes>0,"actual streamed home geometry present in capture set")
	print("REFLECT_NATIVE_ANCHOR ",label," ",bank.probe.global_position," meshes=",real_meshes)
func work():
	var world:=WORLD.instantiate() as Node3D;root.add_child(world)
	var bank:=BANK.new();world.add_child(bank);bank.setup(world)
	for i in 8:await physics_frame
	if not world.build_ok:check(false,"real map failed");quit(1);return
	await dwell(world,bank,world.arrival_marker(),"village")
	var r:Node3D=world.corridor;var cap:=bank.captures
	# Travel at 90 km/h (~25m/s) through a non-hub section; no camera-following
	# reflection cube or repeated six-face updates while driving.
	for i in 131:
		var pos:Vector3=r.point_at(r.length_m*.32+float(i)*.42)
		world.set_visit_focus(pos);await physics_frame;bank.tick(pos,0)
	check(bank.captures==cap and bank.probe==null,"90 km/h uses global radiance rather than repeated cube snapshots")
	for fraction:float in [.21,.52,.84]:
		var p:Vector3=r.point_at(r.length_m*fraction)
		await dwell(world,bank,p,"road")
		var count:=bank.captures
		for i in 16:bank.tick(p+Vector3(1.,0.,.2),0)
		check(count==bank.captures,"no recapture while idling")
	var edge:Array=BANK.HILL_SITES.data.sites[2].road_edge_xz
	var p:=Vector3(edge[0],world.height_local(edge[0],edge[1]),edge[1])
	await dwell(world,bank,p,"dehbaland")
	bank.tick(p,-1)
	check(bank.probe==null,"transition releases stale day cube")
	var light:=DirectionalLight3D.new();root.add_child(light)
	var env:=Environment.new();env.sky=Sky.new();var colors:=ProceduralSkyMaterial.new();env.sky.sky_material=colors
	var atmosphere=ATMOS.new();atmosphere.ultra_daylight=true;atmosphere.apply(env,colors,light,0)
	var m:=env.sky.sky_material as ShaderMaterial
	var texture:=m.get_shader_parameter("regional_cloud_optics") as Texture2D
	check(texture!=null and texture.get_size()==Vector2(3072,768) and texture.get_image().has_mipmaps(),"mipmapped linear optical-depth atlas")
	check(bool(m.get_shader_parameter("regional_clouds")) and bool(m.get_shader_parameter("clear_day")) and env.sky.radiance_size==Sky.RADIANCE_SIZE_256,"visible actual day and 256px reflective sky")
	atmosphere.apply(env,colors,light,2)
	check(not bool(m.get_shader_parameter("clear_day")) and float(m.get_shader_parameter("sun_strength"))==0.,"no daylight leak at night")
	# The stock mobile/non-Ultra route must see the new cloud structure too,
	# without taking ownership of the Ultra reflection/cubemap budget.
	var mobile_env:=Environment.new();mobile_env.sky=Sky.new();mobile_env.sky.sky_material=colors
	var ordinary=ATMOS.new();ordinary.apply(mobile_env,colors,light,0)
	var mobile_sky:=mobile_env.sky.sky_material as ShaderMaterial
	check(bool(mobile_sky.get_shader_parameter("regional_clouds")) and mobile_env.sky.radiance_size==Sky.RADIANCE_SIZE_64,"normal mobile day: single sky lookup; unchanged small cube")
	var skyimg:=texture.get_image()
	check(skyimg.get_pixel(20,0).r==0. and skyimg.get_pixel(20,0).b==0.,"no source horizon or solar disk")
	check(skyimg.get_pixel(0,skyimg.get_height()-1)==skyimg.get_pixel(skyimg.get_width()/2,skyimg.get_height()-1),"continuous zenith")
	var pavement:Texture2D=preload("res://game/yozgand/frontage_walks.png")
	check(pavement.get_size()==Vector2(2048,1024) and pavement.get_image().has_mipmaps(),"world-space walk atlas and filtered distance")
	print("DISTRICT_REFLECT_SECTIONS ",ok,"/",ok+failed," engine=",Engine.get_version_info().string)
	world.queue_free();light.queue_free();await process_frame;await process_frame;quit(1 if failed else 0)
