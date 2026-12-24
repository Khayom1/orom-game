extends SceneTree
## Minimal native render fixture. Original production tree models/materials and
## exact 18 authored West tree transforms, flat test ground; no full-world build.
## Old/fitted visibility envelopes are the ONLY per-view difference.
const F=preload("res://assets/yozgand_real/foliage.gd")
const D=preload("res://game/yozgand/district-landscape.json")
var foliage:F
var viewports:Array[SubViewport]=[]
var cams:Array[Camera3D]=[]
var fails:=0
var checks:=0
var target:=Vector3.ZERO
const SHIFT:=Vector3(-768.,0.,192.)
func _initialize()->void:run.call_deferred()
func create_view(rows:Array,fit:bool)->void:
	var vp:=SubViewport.new();vp.size=Vector2i(640,400);vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	viewports.append(vp)
	var scene:=Node3D.new();vp.add_child(scene)
	var world:=WorldEnvironment.new();scene.add_child(world)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#819aad")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color(.86,.89,.95);env.ambient_light_energy=.6
	world.environment=env
	var sun:=DirectionalLight3D.new();scene.add_child(sun)
	sun.rotation_degrees=Vector3(-36.,-82.,0.);sun.light_energy=1.1;sun.shadow_enabled=true
	sun.directional_shadow_max_distance=240.
	var ground:=MeshInstance3D.new();scene.add_child(ground)
	var plane:=PlaneMesh.new();plane.size=Vector2(520.,520.)
	var green:=StandardMaterial3D.new();green.albedo_color=Color("#788267");green.roughness=.93
	plane.material=green;ground.mesh=plane;ground.position=SHIFT+Vector3(48.,-.06,48.)
	for kind in 3:
		if rows[kind].is_empty():continue
		var pay:Dictionary=foliage._batch_payload(rows[kind],kind,SHIFT)
		for far:bool in [false,true]:
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
			mm.mesh=foliage._far[kind] if far else foliage._near[kind]
			mm.instance_count=rows[kind].size()
			for i in mm.instance_count:
				mm.set_instance_transform(i,pay.transforms[i]);mm.set_instance_color(i,rows[kind][i][1])
			var node:=MultiMeshInstance3D.new()
			node.multimesh=mm;node.position=SHIFT
			node.custom_aabb=pay.draw_bounds if fit else pay.stock_bounds
			node.visibility_range_begin=F.SWITCH if far else 0.
			node.visibility_range_end=F.FAR if far else F.SWITCH
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			scene.add_child(node)
	var cam:=Camera3D.new();scene.add_child(cam);cam.make_current();cam.near=.06;cam.far=650.;cam.fov=59.;cams.append(cam)
func compare(a:Image,b:Image,label:String)->bool:
	var changed:=0;var maxd:=0.;var n:=0;var visible:=0
	for y in a.get_height():
		for x in a.get_width():
			var p:=a.get_pixel(x,y);var q:=b.get_pixel(x,y)
			var d:=maxf(maxf(absf(p.r-q.r),absf(p.g-q.g)),absf(p.b-q.b))
			if d>.5/255.:changed+=1
			if p.r>p.b+.02 or p.g>p.b+.025:visible+=1
			maxd=maxf(maxd,d);n+=1
	var out:={"view":label,"pixels":n,"changed":changed,"max_channel_delta_8bit":maxd*255.,"ground_or_tree_colored_pixels":visible}
	print("TREE38_PIXEL ",JSON.stringify(out))
	return changed==0 and visible>100
func run()->void:
	root.size=Vector2i(640,400);root.set_meta(&"orom_ultra",true)
	foliage=F.new();root.add_child(foliage);foliage._make_meshes()
	var rows:=[[],[],[]];var count:=0
	for region in D.data.regions:
		if region.name!="west":continue
		for r in region.records:
			if floori(float(r[0])/96.)!=-8 or floori(float(r[1])/96.)!=2 or int(r[2])>=3:continue
			var k:int=r[2];var s:=float(r[3])*.01
			var tf:=Transform3D(Basis(Vector3.UP,float(r[5])*.01).scaled_local(Vector3(s,s*float(r[4])*.01,s)),Vector3(r[0],0.,r[1]))
			var tint:=float(r[6])*.001
			rows[k].append([tf,Color(.846+tint,.871+tint,.807+tint,1.)]);count+=1
			target+=tf.origin
	target/=maxi(count,1)
	create_view(rows,false);create_view(rows,true)
	var shots:=[["near",target+Vector3(0,2.,-18.),target+Vector3.UP*3.],["side",target+Vector3(-44.,3.,-10.),target+Vector3.UP*3.],["far",target+Vector3(0,5.,200.),target+Vector3.UP*5.]]
	for shot:Array in shots:
		for cam in cams:
			cam.position=shot[1];cam.look_at(shot[2],Vector3.UP)
		for i in 5:
			await process_frame;await RenderingServer.frame_post_draw
		var a:=viewports[0].get_texture().get_image()
		var b:=viewports[1].get_texture().get_image()
		var folder:=OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "/tmp"
		a.save_png(folder.path_join(shot[0]+"-old.png"));b.save_png(folder.path_join(shot[0]+"-fitted.png"))
		checks+=1
		if not compare(a,b,shot[0]):fails+=1
	print("TREE38_PIXEL_PROOF ",checks-fails,"/",checks," instances=",count," renderer=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name())
	quit(1 if fails else 0)
