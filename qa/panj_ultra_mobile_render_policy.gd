extends SceneTree
## Native deterministic policy and camera/mask tests. No GPU or FPS claim.
const Frusta:=preload("res://game/yozgand/view_frustum_snapshot.gd")
const Policy:=preload("res://game/yozgand/ultra_visual_policy.gd")
const Bank:=preload("res://game/yozgand/district_reflection_bank.gd")
var checks:=0
var fails:=0

class Site extends Node3D:
	var built:=true

class SiteWorld extends Node3D:
	var panj:Site
	func arrival_marker()->Vector3:return Vector3.ZERO

func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if ok:print("ULTRA_NATIVE_PASS ",label)
	else:fails+=1;printerr("ULTRA_NATIVE_FAIL ",label)

func mesh(parent:Node3D,p:Vector3)->MeshInstance3D:
	var m:=MeshInstance3D.new();m.mesh=BoxMesh.new();m.position=p;parent.add_child(m)
	return m

func run()->void:
	var sun:=DirectionalLight3D.new();root.add_child(sun)
	var view:=SubViewport.new();view.size=Vector2i(2340,1080);root.add_child(view)
	var native:=Policy.new()
	view.set_meta(&"orom_ultra",true);view.msaa_3d=Viewport.MSAA_4X;view.scaling_3d_scale=1.
	var near_shadow:=sun.directional_shadow_max_distance
	native.setup(view,sun)
	ck(native.atlas_pixels==4096 and sun.directional_shadow_blend_splits and sun.directional_shadow_max_distance==near_shadow,"Ultra native four-split shadow atlas; authored range unchanged")
	ck(view.use_debanding and view.msaa_3d==Viewport.MSAA_4X and view.screen_space_aa==Viewport.SCREEN_SPACE_AA_DISABLED and view.scaling_3d_scale==1.,"native 1080p four samples, no unnecessary fullscreen post-AA")
	view.size=Vector2i(3840,2160);view.msaa_3d=Viewport.MSAA_DISABLED
	native.apply_antialias(view)
	ck(view.screen_space_aa==Viewport.SCREEN_SPACE_AA_SMAA and view.size==Vector2i(3840,2160) and view.scaling_3d_scale==1.,"oversized native surface receives SMAA, never downscaled")
	ck(ProjectSettings.has_setting(Policy.SHADOW_DEPTH_16) and ProjectSettings.has_setting(Policy.SHADOW_FILTER),"restore normal renderer settings available")
	native.release()
	ck(native.atlas_pixels==0 and Policy._leases==0,"release restores normal global atlas lease")
	view.set_meta(&"orom_ultra",false);view.use_debanding=false
	var low:=Policy.new();low.setup(view,sun)
	ck(low.atlas_pixels==0 and not view.use_debanding,"intentional lower tier untouched")

	var c:=Camera3D.new();view.add_child(c);c.current=true
	var phone:=Camera3D.new();view.add_child(phone)
	phone.fov=43.;phone.position=Vector3(2,1,3)
	await process_frame
	var computed0:=Frusta.computed;var reused0:=Frusta.reused
	var exact:=true
	for i in 24:
		c.rotation.y=TAU*i/24.
		for j in 40:exact=exact and Frusta.planes(c)==c.get_frustum()
		for j in 20:exact=exact and Frusta.planes(phone)==phone.get_frustum()
	ck(exact,"cached native planes exactly equal direct camera/phone queries")
	ck(Frusta.computed-computed0==25 and Frusta.reused-reused0==1415,"1,440 calls: 25 native builds, 1,415 snapshot reuses in same frame")
	c.fov=53.;phone.position+=Vector3.UP
	ck(Frusta.planes(c)==c.get_frustum() and Frusta.planes(phone)==phone.get_frustum(),"same-frame FOV and position changes invalidate cached planes")
	await process_frame
	var next:=Frusta.computed
	Frusta.planes(c)
	ck(Frusta.computed==next+1,"next frame invalidates cache")
	# Real native ReflectionProbe and geometry-layer contracts in a minimal
	# world. The production candidate selects actual authored anchors.
	var land:=SiteWorld.new();root.add_child(land)
	var path:=Node3D.new();path.name="RoadsFieldsAndRills";land.add_child(path)
	var static_mesh:=mesh(path,Vector3(5,0,0));var outside:=mesh(path,Vector3(290,0,290))
	for i in 140:mesh(path,Vector3(6.+i*.01,0,2.))
	var people:=Node3D.new();people.name="DynamicTraffic";land.add_child(people)
	var dynamic:=mesh(people,Vector3(4,0,0))
	land.panj=Site.new();land.panj.name="PanjCivicArrival";land.panj.position=Vector3(3000,0,5000);land.add_child(land.panj)
	var realm:=Node3D.new();realm.name="PanjPublicRealm";land.panj.add_child(realm)
	var panj_mesh:=mesh(realm,Vector3(29.25,0,-87.))
	var bank:=Bank.new();land.add_child(bank);bank.setup(land)
	bank.tick(Vector3.ZERO,0)
	ck(bank.probe==null,"partial static traversal cannot begin reflection capture")
	for i in 12:bank.tick(Vector3.ZERO,0)
	ck(bank.probe!=null and bank.captures==1 and bank.probe.update_mode==ReflectionProbe.UPDATE_ONCE and bank.probe.enable_shadows and bank.probe.box_projection,"stationary actual local cube; no update-every-frame probe")
	ck(static_mesh.layers==1|Bank.STATIC_CAPTURE_MASK and outside.layers==1 and dynamic.layers==1,"only nearby authored static objects included; main-camera layers unchanged")
	ck(bank.probe.cull_mask==Bank.STATIC_CAPTURE_MASK and bank.probe.reflection_mask==1,"moving traffic receives but never ghosts into cubemap")
	for i in 40:bank.tick(Vector3(2.,0.,1.),0)
	ck(bank.captures==1,"camera turns/moves do not recapture")
	bank.tick(Vector3.ZERO,-1)
	ck(bank.probe==null and static_mesh.layers==1 and dynamic.layers==1,"day/night interpolation removes stale probe and restores original layers")
	var panj_at:=land.panj.to_global(Vector3(29.25,0.,-86.2))
	for i in 12:bank.tick(panj_at,2)
	ck(bank.captures==2 and bank.probe!=null and panj_mesh.layers==1|Bank.STATIC_CAPTURE_MASK and static_mesh.layers==1 and bank.get_child_count()==1,"single replacement captures Panj actual parking context, not old village")
	for i in 12:bank.tick(panj_at,2,.9)
	ck(bank.captures==3 and bank.probe!=null,"one recapture after sustained wetness")
	for i in 30:bank.tick(panj_at,2,.8-.01*i)
	ck(bank.captures==3,"gradual drying cannot recapture every tick")
	for i in 12:bank.tick(panj_at,2,0.)
	ck(bank.captures==4 and bank.probe!=null,"one refresh after dry surface returns")
	bank.tick(panj_at+Vector3(300,0,0),2)
	ck(bank.probe==null and panj_mesh.layers==1,"far off-camera region retires reflection only, no geometry removed")
	ck(land.get_node("DynamicTraffic")!=null and path.get_child_count()==142,"world objects are all still present")
	print("PANJ_ULTRA_NATIVE ",checks-fails,"/",checks," engine=",Engine.get_version_info().string)
	land.queue_free();view.queue_free();sun.queue_free();await process_frame
	quit(1 if fails else 0)
