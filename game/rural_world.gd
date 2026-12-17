extends Node3D
## Physical content follows a bounded observer union; distant people live in
## RuralLife records. Buildings stage before their occupants can be visible.
signal site_loaded(id: String, site: Node3D)
signal site_unloading(id: String, site: Node3D)
signal service_requested(id: String, actor: Node3D)
signal door_sound(at: Vector3,opening: bool)
const Rural=preload("res://game/rural_layout.gd")
const Settlement=preload("res://game/settlement.gd")
const Service=preload("res://game/rural_service.gd")
const Nature=preload("res://game/nature.gd")
const Model=preload("res://game/model.gd")
const Bridge=preload("res://game/rural_bridge.gd")
const Ripple=preload("res://game/ripple.gd")
const OrchardLOD=preload("res://game/orchard_lod.gd")
const HighlandStop=preload("res://game/rural_highland_stop.gd")
const SchoolSite=preload("res://assets/school/school_site.gd")
const PublicReceptionSite=preload("res://assets/reception/reception_site.gd")
const SchoolApproach=preload("res://game/school_approach.gd")
const HospitalApproach=preload("res://game/hospital_approach.gd")
const HospitalForecourt=preload("res://game/hospital_forecourt.gd")
const HospitalSite=preload("res://assets/hospital/hospital_site.gd")
const BazaarSite=preload("res://assets/bazaar/bazaar_site.gd")
const StorefrontSite=preload("res://assets/storefronts/storefront_site.gd")
const ChashmasorTown=preload("res://game/chashmasor_town.gd")
const DECOR_SIZE:=64.0
const SITE_LOAD:=280.0
const SITE_UNLOAD:=340.0
const DECOR_LOAD:=150.0
const DECOR_UNLOAD:=212.0
const MAX_DECOR:=96
const DECOR_BUDGET_USEC:=2000
const DECOR_MAX_STEPS:=256
var sites: Dictionary={}
var stream: Node3D
var observers: Array[Vector3]=[]
var climate: RefCounted
var player: CharacterBody3D
var _pending: Dictionary={}
var _door_state: Dictionary={}
var _decor: Dictionary={}
var _tree_meshes: Array[ArrayMesh]=[]
var _tree_lods:Array=[]
var _grass_mesh: ArrayMesh
var _leaf: ShaderMaterial
var _grass: ShaderMaterial
var _bark: StandardMaterial3D
var _materials: Dictionary={}
var _clock:=0.0
var _decor_created:=0
var _decor_removed:=0
var _site_build_peak_usec:=0
var _decor_peak_usec:=0
var _decor_job:Dictionary={}
var _decor_samples:DecorSamples
var _decor_worker:Thread
var _decor_generation:=0
var _decor_workers_started:=0
var _decor_worker_fallbacks:=0
var _decor_worker_discarded:=0
var _decor_worker_peak_usec:=0
var _decor_worker_ran_on_main:=false
var _decor_cancelled:=0
var _decor_work_usec:=0
var _decor_step_peak_usec:=0
var _decor_reconcile_peak_usec:=0
var _decor_budget_overruns:=0
var _decor_frames:=0
var _decor_stage_peak_usec:Dictionary={}
var _replica:=false
var _stream_material: ShaderMaterial
var _stream_impulses:Array=[]
var _next_stream_impulse:=0
var _landmark_nodes: Dictionary={}
var _landmark_queue: Array[Dictionary]=[]
var _render_viewports:Array[Viewport]=[]
var school: Node3D
var public_reception: Node3D
var hospital: Node3D
var bazaar: Node3D
var pharmacy: Node3D
var shop: Node3D
var town: Node3D

func setup(observer: CharacterBody3D, climate_model: RefCounted, terrain_stream: Node3D) -> void:
	player=observer;climate=climate_model;stream=terrain_stream
	observers=[player.global_position]
	var generator:=Nature.new()
	generator._create_materials()
	generator.tree_leaf_width=2.3
	generator.tree_leaf_length=1.55
	_tree_meshes=generator._tree_mesh(41508)
	_tree_lods.append(_tree_meshes)
	for detail in [1,0]:
		generator.tree_detail=detail;_tree_lods.append(generator._tree_mesh(41508))
	_grass_mesh=generator._grass_mesh()
	_leaf=generator._leaf_material;_grass=generator._grass_material;_bark=generator._bark_material
	_leaf.set_shader_parameter("root_color",Color(.12,.24,.09))
	_leaf.set_shader_parameter("tip_color",Color(.32,.43,.17))
	generator.free()
	var model:=Model.new()
	for kind in ["cedar","slate","matte","metal","glow"]: _materials[kind]=model.material(kind)
	add_to_group("orom_map_provider")
	_build_stream()
	for definition in Rural.BRIDGES:
		var bridge:=Bridge.new();bridge.configure(definition);add_child(bridge)
	set_process(true)

func set_render_camera_sources(main_viewport:Viewport,phone_viewport:SubViewport=null)->void:
	_render_viewports.clear()
	if is_instance_valid(main_viewport):_render_viewports.append(main_viewport)
	if is_instance_valid(phone_viewport) and phone_viewport!=main_viewport:_render_viewports.append(phone_viewport)

func _render_cameras()->Array[Camera3D]:
	# Registered once after ProductWorld setup. Current cameras also follow
	# First Person, chase and Phone Focus changes without tree traversal.
	if _render_viewports.is_empty():set_render_camera_sources(get_viewport())
	var cameras:Array[Camera3D]=[]
	for viewport in _render_viewports:
		if not is_instance_valid(viewport):continue
		if viewport is SubViewport and (viewport as SubViewport).render_target_update_mode==SubViewport.UPDATE_DISABLED:continue
		var camera:=viewport.get_camera_3d()
		if is_instance_valid(camera) and camera not in cameras:cameras.append(camera)
	return cameras

func set_observers(values: Array[Vector3]) -> void:
	observers.clear()
	for at in values:
		if Rural.contains_position(at,6.0) and observers.size()<8: observers.append(at)
	if observers.is_empty() and player!=null: observers.append(player.global_position)
	if stream!=null: stream.set_observers(observers)

func _distance(at: Vector3) -> float:
	var result:=INF
	for observer in observers: result=minf(result,Vector2(at.x-observer.x,at.z-observer.z).length())
	return result

func _process(delta: float) -> void:
	if player==null: return
	_advance_stream(delta)
	_advance_decor()
	_clock+=delta
	for id in _pending.keys():
		var site: Node3D=_pending[id]
		if site.is_built:
			_site_build_peak_usec=maxi(_site_build_peak_usec,int(site.build_max_usec))
			_pending.erase(id);sites[id]=site
			_restore_doors(id,site)
			if id=="chashmasor":
				_mount_school(site)
				_mount_public_reception(site)
				_mount_hospital(site)
				_mount_town(site)
			var counter:=Service.new();counter.site_id=id;counter.service_kind=site.service_kind
			counter.position=site.service_counter;add_child(counter)
			counter.requested.connect(func(key:String,actor:Node3D):service_requested.emit(key,actor))
			site.set_meta("service_counter_node",counter)
			site_loaded.emit(id,site)
	if _clock<.25: return
	_clock=0
	var state: Dictionary=climate.conditions if climate!=null else {}
	for id in sites.keys():
		var site: Node3D=sites[id]
		if _distance(Vector3(site.site_center.x,site.site_level,site.site_center.y))>SITE_UNLOAD:
			site_unloading.emit(id,site)
			_store_doors(id,site)
			var counter: Node=site.get_meta("service_counter_node",null)
			if is_instance_valid(counter): counter.queue_free()
			if id=="chashmasor":
				school=null
				public_reception=null
				hospital=null
				bazaar=null
				pharmacy=null
				shop=null
				town=null
			site.queue_free();sites.erase(id)
		else:
			site.set_observer(player.global_position);site.update_climate(state)
	for definition in Rural.VILLAGES:
		var at:=Vector3(definition.center.x,definition.level,definition.center.y)
		if _distance(at)<SITE_LOAD and not sites.has(definition.id) and not _pending.has(definition.id):
			# At most one assembly is being staged per frame/window.
			if not _pending.is_empty(): break
			var site:=Settlement.new()
			site.configure(Rural.height,climate);site.configure_site(definition);site.incremental_build=true
			add_child(site);_pending[definition.id]=site
			site.door_sound.connect(func(p:Vector3,opened:bool):door_sound.emit(p,opened))
	if is_instance_valid(school) or is_instance_valid(public_reception) or is_instance_valid(hospital) or is_instance_valid(bazaar):
		var cameras := _render_cameras()
		if is_instance_valid(school):
			school.set_camera_sources(cameras)
			school.update_for_observer(player.global_position)
		if is_instance_valid(public_reception):
			public_reception.set_camera_sources(cameras)
			public_reception.update_for_observer(player.global_position)
		if is_instance_valid(hospital):
			hospital.set_camera_sources(cameras)
			hospital.update_for_observer(player.global_position)
		if is_instance_valid(bazaar):
			bazaar.set_camera_sources(cameras)
			bazaar.update_for_observer(player.global_position)
		for storefront in [pharmacy,shop]:
			if is_instance_valid(storefront):
				storefront.set_camera_sources(cameras)
				storefront.update_for_observer(player.global_position)
		if is_instance_valid(town):
			town.set_weather(state)
	_update_decor()
	_update_landmarks()
	var wind:=float(state.get("wind",.2))
	_leaf.set_shader_parameter("wind_strength",wind*1.7)
	_grass.set_shader_parameter("wind_strength",wind*1.7)
	_grass.set_shader_parameter("player_position",player.global_position)

func _mount_school(site: Node3D) -> void:
	# The permanent landmark belongs to the streamed Chashmasor settlement,
	# not to the service, traffic, NPC, or save-state tables.
	var definition := Rural.CHASHMASOR_SCHOOL
	var at: Vector3 = definition.position
	at.y = Rural.height(at.x,at.z)
	var building := SchoolSite.new()
	building.name = "ChashmasorSchool"
	building.position = site.to_local(at)
	building.rotation.y = float(definition.yaw)-site.global_rotation.y
	building.set_camera_sources(_render_cameras())
	site.add_child(building)
	building.update_for_observer(player.global_position)
	building.add_child(SchoolApproach.build())
	school=building

func _mount_public_reception(site: Node3D) -> void:
	# Visitor-facing building only. It does not introduce staffed services,
	# a law system, AI assignments, persistence, or networking authority.
	var definition := Rural.CHASHMASOR_PUBLIC_RECEPTION
	var at: Vector3 = definition.position
	at.y = Rural.height(at.x,at.z)
	var building := PublicReceptionSite.new()
	building.name = "ChashmasorPublicReception"
	building.position = site.to_local(at)
	building.rotation.y = float(definition.yaw)-site.global_rotation.y
	building.set_camera_sources(_render_cameras())
	site.add_child(building)
	building.update_for_observer(player.global_position)
	building.add_child(SchoolApproach.build(7.84,17.0,.98,"ReceptionFootpath"))
	public_reception=building

func _mount_hospital(site: Node3D) -> void:
	# Visitor-accessible architecture only. No staffing, medical mechanics,
	# NPC requests, appointments, remote authority, or save data is added.
	var definition := Rural.CHASHMASOR_HOSPITAL
	var at: Vector3 = definition.position
	at.y = Rural.height(at.x,at.z)
	var building := HospitalSite.new()
	building.name="ChashmasorHospital"
	building.position=site.to_local(at)
	building.rotation.y=float(definition.yaw)-site.global_rotation.y
	building.set_camera_sources(_render_cameras())
	site.add_child(building)
	building.update_for_observer(player.global_position)
	var route: Array[Vector3]=[definition.road_link,definition.approach_turn,definition.entrance]
	building.add_child(HospitalApproach.build(route,building,Rural.height))
	building.add_child(HospitalForecourt.build(building,Rural.height))
	hospital=building

# Shop and pharmacy are enterable buildings, not fake staffed counters.
# All city content shares the normal settlement stream and unloading boundary.
func _mount_town(site: Node3D) -> void:
	town=ChashmasorTown.new()
	town.name="ChashmasorTown"
	town.position=site.to_local(Vector3(280,92,1530))
	site.add_child(town)
	town.build(_tree_lods,_leaf,_bark)
	# Retain the real gravel approaches as light weathering on dressed stone.
	for path:MeshInstance3D in [school.get_node("SchoolFootpath"),public_reception.get_node("ReceptionFootpath"),hospital.get_node("HospitalFootpath")]:
		var finish:=path.mesh.surface_get_material(0) as StandardMaterial3D
		finish.albedo_color=Color(.97,.92,.84,.16)
	bazaar=BazaarSite.new()
	bazaar.name="ChashmasorBazaar"
	_place(site,bazaar,Rural.CHASHMASOR_BAZAAR)
	pharmacy=StorefrontSite.new("pharmacy")
	_place(site,pharmacy,Rural.CHASHMASOR_PHARMACY)
	shop=StorefrontSite.new("grocery")
	_place(site,shop,Rural.CHASHMASOR_SHOP)

func _place(site: Node3D,building: Node3D,definition: Dictionary) -> void:
	var at: Vector3=definition.position
	at.y=Rural.height(at.x,at.z)
	building.position=site.to_local(at)
	building.rotation.y=float(definition.yaw)-site.global_rotation.y
	building.set_camera_sources(_render_cameras())
	site.add_child(building)
	building.update_for_observer(player.global_position)

func set_water_phase(seconds:float,wind:float) -> void:
	if _stream_material!=null:
		_stream_material.set_shader_parameter("clock_seconds",seconds)
		_stream_material.set_shader_parameter("breeze",wind)

func _store_doors(id: String,site: Node3D) -> void:
	var value: Array=[]
	for door in site.doors: value.append(door.is_open)
	_door_state[id]=value

func _restore_doors(id: String,site: Node3D) -> void:
	if not _door_state.has(id): return
	var values: Array=_door_state[id]
	for index in mini(values.size(),site.doors.size()): site.doors[index]._set_open(bool(values[index]),1000.0)

func capture_state() -> Dictionary:
	for id in sites: _store_doors(id,sites[id])
	return {"version":1,"doors":_door_state.duplicate(true)}

func valid_state(value:Dictionary) -> bool:
	if int(value.get("version",0))!=1 or not value.get("doors") is Dictionary or value.doors.size()>Rural.VILLAGES.size():return false
	for key in value.doors:
		if key not in ["bogiston","chashmasor"]:return false
		var row:Variant=value.doors[key]
		if not row is Array or row.size() not in [0,10]:return false
		for opened in row:
			if not opened is bool:return false
	return true

func receive_state(value: Dictionary) -> void:
	if not valid_state(value): return
	var clean: Dictionary={}
	for definition in Rural.VILLAGES:
		var row: Variant=value.doors.get(definition.id,[])
		if not row is Array or row.size()>16: return
		for opened in row:
			if not opened is bool: return
		clean[definition.id]=row.duplicate()
	_door_state=clean
	for id in sites: _restore_doors(id,sites[id])

func door_address(door: Node3D) -> Vector2i:
	for i in Rural.VILLAGES.size():
		var id: String=Rural.VILLAGES[i].id
		if sites.has(id):
			var index: int=sites[id].doors.find(door)
			if index>=0: return Vector2i(i,index)
	return Vector2i(-1,-1)

func door_at(site_index: int,index: int) -> Node3D:
	if site_index<0 or site_index>=Rural.VILLAGES.size(): return null
	var id: String=Rural.VILLAGES[site_index].id
	if not sites.has(id) or index<0 or index>=sites[id].doors.size(): return null
	return sites[id].doors[index]

func ground_height(x: float,z: float) -> float:
	if is_instance_valid(school):
		var floor_y: float = school.floor_height_at(Vector3(x,school.global_position.y,z))
		if is_finite(floor_y): return floor_y
	if is_instance_valid(public_reception):
		var floor_y: float = public_reception.floor_height_at(Vector3(x,public_reception.global_position.y,z))
		if is_finite(floor_y): return floor_y
	if is_instance_valid(hospital):
		var floor_y: float = hospital.floor_height_at(Vector3(x,hospital.global_position.y,z))
		if is_finite(floor_y): return floor_y
	if is_instance_valid(shop):
		var floor_y: float=shop.floor_height_at(Vector3(x,shop.global_position.y,z))
		if is_finite(floor_y):return floor_y
	if is_instance_valid(pharmacy):
		var floor_y: float=pharmacy.floor_height_at(Vector3(x,pharmacy.global_position.y,z))
		if is_finite(floor_y):return floor_y
	for site in sites.values():
		if site.nav_region.has_point(Vector2i(roundi(x),roundi(z))): return site.ground_height(x,z)
	return Rural.walk_height(x,z)

func under_roof(at: Vector3) -> bool:
	if is_instance_valid(school) and school.under_roof(at): return true
	if is_instance_valid(public_reception) and public_reception.under_roof(at): return true
	if is_instance_valid(hospital) and hospital.under_roof(at): return true
	if is_instance_valid(bazaar) and bazaar.under_roof(at): return true
	if is_instance_valid(shop) and shop.under_roof(at): return true
	if is_instance_valid(pharmacy) and pharmacy.under_roof(at): return true
	for site in sites.values():
		if site.under_roof(at): return true
	return false

func passage(at: Vector3,next: Vector3) -> void:
	for site in sites.values(): site.passage(at,next)

func is_ground_ready(at: Vector3) -> bool:
	return stream==null or stream.is_ground_ready(at)

func map_points() -> Array[Dictionary]: return Rural.points()

# A worker owns only numerics and an independent RNG. Creating or attaching
# anything in the scene, physics or render servers remains on the main thread.
class DecorSamples:
	extends RefCounted
	const TREE_TRIALS := 18
	const BLADE_TRIALS := 360
	const TOTAL := TREE_TRIALS + BLADE_TRIALS
	var origin: Vector3
	var rng := RandomNumberGenerator.new()
	var cursor := 0
	var trees: Array[Transform3D] = []
	var blades: Array[Transform3D] = []

	func _init(key: Vector2i, at: Vector3) -> void:
		origin = at
		rng.seed = abs(key.x * 73856093 + key.y * 19349663) + 17031

	static func clear_plot(at: Vector3, check_slope: bool) -> bool:
		if Rural.LEGACY_BOUNDS.grow(5).has_point(Vector2(at.x,at.z)): return false
		# Existing plots retain their deterministic placements in all old cells;
		# only new pasture decor is arranged around the new footway.
		var road:=Rural.prior_road_sample(at.x,at.z) if at.z<=Rural.PREVIOUS_DISTRICT.end.y else Rural.road_sample(at.x,at.z)
		if road.x<road.z+3.5 or Rural.stream_sample(at.x,at.z).x<2.7: return false
		for definition in Rural.VILLAGES:
			if (Vector2(at.x,at.z)-definition.center).abs().x<50 and absf(at.z-definition.center.y)<53: return false
		if at.z>Rural.RIDGE_ENTRY_Z:
			for stop in Rural.RIDGE_STOPS:
				var center:Vector3=stop.position
				if Vector2(at.x,at.z).distance_squared_to(Vector2(center.x,center.z))<7.0*7.0:return false
		if at.z>Rural.PREVIOUS_DISTRICT.end.y:
			var rest:=Rural.HIGHLAND_STOP
			if Vector2(at.x-rest.x,at.z-rest.z).length_squared()<14.0*14.0:return false
		return not check_slope or Rural.normal(at.x,at.z).y>.84

	func advance() -> void:
		var i := cursor
		cursor += 1
		var x := origin.x + rng.randf_range(-31,31)
		var z := origin.z + rng.randf_range(-31,31)
		# Preserve the original Vector3 narrowing at the plot/slope tests.
		var plot := Vector3(x,0,z)
		if i < TREE_TRIALS:
			var biome := Rural.biome(x,z)
			if biome == &"meadow" and i > 3:return
			if biome == &"mountain" and i > 1:return
			if biome == &"pasture" and i > 4:return
			if not clear_plot(plot,true):return
			var at := Vector3(x,Rural.height(x,z),z)
			var scale_y := rng.randf_range(.65,1.10)
			var width := rng.randf_range(.55,.90)
			if biome == &"riparian":scale_y *= 1.22;width *= .62
			var basis := Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(width,scale_y,width))
			trees.append(Transform3D(basis,at-origin))
		else:
			if not clear_plot(plot,false):return
			var at := Vector3(x,Rural.height(x,z)-.015,z)
			var size := rng.randf_range(.8,2.4)
			blades.append(Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(size,size,size)),at-origin))

	func prepare(generation: int) -> Dictionary:
		var started := Time.get_ticks_usec()
		while cursor < TOTAL:
			advance()
		return {"usec":Time.get_ticks_usec()-started, "main":Thread.is_main_thread(), "generation":generation}

func _clear_plot(at: Vector3, check_slope:=true) -> bool:
	# Also used by the retained synchronous regression reference.
	return DecorSamples.clear_plot(at,check_slope)

func _update_decor() -> void:
	var started:=Time.get_ticks_usec()
	for key in _decor.keys():
		var node: Node3D=_decor[key]
		if _distance(node.position)>DECOR_UNLOAD:
			node.queue_free();_decor.erase(key);_decor_removed+=1
	if not _decor_job.is_empty() or _decor_worker!=null or _decor.size()>=MAX_DECOR:
		_decor_reconcile_peak_usec=maxi(_decor_reconcile_peak_usec,Time.get_ticks_usec()-started)
		return
	# Select one closest missing cell without sorting the full observer union.
	var seen:Dictionary={}
	var closest:=Vector2i.ZERO
	var best:=INF
	for observer in observers:
		var cell:=Vector2i(floori(observer.x/DECOR_SIZE),floori(observer.z/DECOR_SIZE))
		for z in range(cell.y-2,cell.y+3):
			for x in range(cell.x-2,cell.x+3):
				var key:=Vector2i(x,z)
				if _decor.has(key) or seen.has(key):continue
				seen[key]=true
				var at:=Vector3((x+.5)*DECOR_SIZE,0,(z+.5)*DECOR_SIZE)
				if Rural.LEGACY_BOUNDS.grow(32).has_point(Vector2(at.x,at.z)) or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)): continue
				var distance:=_distance(at)
				if distance<DECOR_LOAD and distance<best:closest=key;best=distance
	if is_finite(best):_build_decor(closest)
	_decor_reconcile_peak_usec=maxi(_decor_reconcile_peak_usec,Time.get_ticks_usec()-started)

func _instances(node: Node3D,mesh: Mesh,material: Material,positions: Array[Transform3D],distance: float,title: String,begin:=0.0,shadow_only:=false) -> void:
	if positions.is_empty(): return
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=positions.size()
	for i in positions.size(): mm.set_instance_transform(i,positions[i])
	var visual:=MultiMeshInstance3D.new();visual.name=title;visual.multimesh=mm;visual.material_override=material
	visual.visibility_range_end=distance;visual.visibility_range_end_margin=16
	visual.visibility_range_begin=begin
	if begin>0 or "TreeLOD" in title:visual.visibility_range_end_margin=0
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow_only else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(visual)

func _tree_instances(node:Node3D,positions:Array[Transform3D]) -> void:
	# Only the fixed30-tree orchard uses this path. Staged rural decor keeps
	# its separately verified layout, construction budget and batch semantics.
	var group:=OrchardLOD.new();group.name="OrchardLOD";node.add_child(group)
	group.configure(_tree_lods,_bark,_leaf,positions,_render_cameras)
	# The original broad canopy shape casts a cheap branch/leaf shadow. Do not
	# submit every folded close-up leaf again to both mobile shadow cascades.
	for layer in 2:
		_instances(node,_tree_lods[2][layer],_bark if layer==0 else _leaf,positions,64,"TreeShadow%d"%layer,0,true)

func _start_decor_worker(thread: Thread, action: Callable) -> Error:
	return thread.start(action,Thread.PRIORITY_LOW)

func _build_decor(key: Vector2i) -> void:
	if not _decor_job.is_empty() or _decor_worker!=null or _decor.has(key) or _decor.size()>=MAX_DECOR:return
	var node:=Node3D.new();node.name="RuralPlanting_%s_%s"%[key.x,key.y]
	node.position=Vector3((key.x+.5)*DECOR_SIZE,0,(key.y+.5)*DECOR_SIZE)
	var body:=StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	# Off-tree until all visuals and physics are ready. Never hand a Node to
	# the worker. Ownership of the sample arrays returns only after the join.
	_decor_generation+=1
	_decor_job={"key":key,"node":node,"body":body,"stage":"sampling","cursor":0,"batch":0,"generation":_decor_generation}
	_decor_samples=DecorSamples.new(key,node.position)
	var thread:=Thread.new()
	if _start_decor_worker(thread,_decor_samples.prepare.bind(_decor_generation))==OK:
		_decor_worker=thread;_decor_workers_started+=1
	else:
		# Same bounded steps in the existing soft budget if a thread is denied.
		_decor_worker_fallbacks+=1

func _accept_decor_samples() -> void:
	_decor_job.trees=_decor_samples.trees
	_decor_job.blades=_decor_samples.blades
	_decor_job.stage="colliders"
	_decor_samples=null

func _collect_decor_worker() -> void:
	if _decor_worker==null or _decor_worker.is_alive():return
	var report:Dictionary=_decor_worker.wait_to_finish()
	_decor_worker=null
	_decor_worker_peak_usec=maxi(_decor_worker_peak_usec,int(report.usec))
	_decor_worker_ran_on_main=_decor_worker_ran_on_main or report.main
	if _decor_job.is_empty() or int(report.generation)!=int(_decor_job.generation):
		_cancel_decor_job()
		_decor_samples=null;_decor_worker_discarded+=1
	else:
		_accept_decor_samples()

func _advance_decor() -> void:
	if _decor_job.is_empty() and _decor_worker==null:return
	var started:=Time.get_ticks_usec()
	if not _decor_job.is_empty() and _distance(_decor_job.node.position)>DECOR_UNLOAD:
		_cancel_decor_job()
	_collect_decor_worker()
	if _decor_worker==null:
		var steps:=0
		# Keep the same 2 ms soft budget and native-step ceiling.
		while not _decor_job.is_empty() and steps<DECOR_MAX_STEPS and Time.get_ticks_usec()-started<DECOR_BUDGET_USEC-200:
			var step_started:=Time.get_ticks_usec()
			var stage:String="attach" if int(_decor_job.batch)>=9 else str(_decor_job.stage)
			_decor_step()
			var step_elapsed:=Time.get_ticks_usec()-step_started
			_decor_step_peak_usec=maxi(_decor_step_peak_usec,step_elapsed)
			_decor_stage_peak_usec[stage]=maxi(int(_decor_stage_peak_usec.get(stage,0)),step_elapsed)
			steps+=1
	var elapsed:=Time.get_ticks_usec()-started
	_decor_frames+=1;_decor_work_usec+=elapsed
	_decor_peak_usec=maxi(_decor_peak_usec,elapsed)
	if elapsed>DECOR_BUDGET_USEC:_decor_budget_overruns+=1

func _decor_step() -> void:
	var node:Node3D=_decor_job.node
	if _decor_job.stage=="sampling":
		if _decor_worker!=null:return
		# Native worker results are collected before visiting the finalizer.
		if _decor_samples.cursor<DecorSamples.TOTAL:
			_decor_samples.advance()
		else:
			_accept_decor_samples()
		return
	var trees:Array[Transform3D]=_decor_job.trees
	var blades:Array[Transform3D]=_decor_job.blades
	var i:int=_decor_job.cursor
	if _decor_job.stage=="colliders":
		if i>=trees.size():_decor_job.stage="instances";_decor_job.cursor=0;return
		_decor_job.cursor=i+1
		Model.collider(_decor_job.body,trees[i].origin+Vector3.UP*1.5,Vector3(.30,3.0,.30))
		return
	var batch:int=_decor_job.batch
	if batch>=9:
		# Attachment cannot be preempted; its measured cost remains visible.
		add_child(node);_decor[_decor_job.key]=node;_decor_created+=1
		_decor_job.clear()
		return
	var positions:Array[Transform3D]=blades if batch==8 else trees
	if positions.is_empty():_decor_job.batch=batch+1;return
	if not _decor_job.has("multimesh"):
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_grass_mesh if batch==8 else _tree_lods[mini(batch/2,2)][batch%2]
		mm.instance_count=positions.size()
		_decor_job.multimesh=mm;_decor_job.cursor=0
		return
	var mm:MultiMesh=_decor_job.multimesh
	if i<positions.size():
		mm.set_instance_transform(i,positions[i]);_decor_job.cursor=i+1
		return
	var visual:=MultiMeshInstance3D.new();visual.multimesh=mm
	visual.material_override=_grass if batch==8 else (_bark if batch%2==0 else _leaf)
	if batch<6:
		var lod:=batch/2
		visual.name="TreeLOD%d_%d"%[lod,batch%2]
		visual.visibility_range_begin=[0.0,25.0,75.0][lod]
		visual.visibility_range_end=[25.0,75.0,190.0][lod]
		visual.visibility_range_end_margin=0
	else:
		visual.name="Groundcover" if batch==8 else "TreeShadow%d"%(batch%2)
		visual.visibility_range_end=48.0 if batch==8 else 64.0
		visual.visibility_range_end_margin=16
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if batch in [6,7] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(visual)
	_decor_job.erase("multimesh");_decor_job.batch=batch+1;_decor_job.cursor=0

func _cancel_decor_job() -> void:
	if _decor_job.is_empty():return
	var node:Node3D=_decor_job.node
	_decor_job.clear()
	if _decor_worker==null:_decor_samples=null
	if is_instance_valid(node):node.free()
	_decor_cancelled+=1

func _exit_tree() -> void:
	# A cancelled sample job retains only data until joined. No stale result
	# can attach to this world or publish under a later cell key.
	_cancel_decor_job()
	if _decor_worker!=null:
		_decor_worker.wait_to_finish()
		_decor_worker=null
	_decor_samples=null

func _build_stream() -> void:
	var mesh:=ArrayMesh.new();var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line:=PackedVector2Array()
	for at:Vector3 in Rural.STREAM:line.append(Vector2(at.x,at.z))
	var polygons:=Geometry2D.offset_polyline(line,Rural.STREAM_HALF_WIDTH,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND)
	var clipped:Array[PackedVector2Array]=[]
	var inland:=PackedVector2Array([Vector2(-1000,5),Vector2(1000,5),Vector2(1000,2300),Vector2(-1000,2300)])
	for polygon:PackedVector2Array in polygons:
		# The moving lake owns z<=5. Overlap caused alternating white polygons.
		for part:PackedVector2Array in Geometry2D.intersect_polygons(polygon,inland):clipped.append(part)
	for polygon:PackedVector2Array in clipped:
		var indices:=Geometry2D.triangulate_polygon(polygon)
		for index in range(0,indices.size(),3):
			var points:Array[Vector3]=[]
			for corner in 3:
				var p:=polygon[indices[index+corner]]
				points.append(Vector3(p.x,0.0 if p.y<=5.00001 else Rural.stream_sample(p.x,p.y).y,p.y))
			_stream_triangle(st,points[0],points[1],points[2],0)
	st.index();st.generate_tangents();st.commit(mesh)
	_stream_material=ShaderMaterial.new();_stream_material.shader=preload("res://shaders/rural_stream.gdshader")
	_stream_material.set_shader_parameter("bed_albedo",preload("res://assets/surfaces/coast_sand_02.jpg"))
	var water:=MeshInstance3D.new();water.name="MountainStream";water.mesh=mesh;water.material_override=_stream_material
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(water)
	for i in 6:_stream_impulses.append(Ripple.new())

func _stream_triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,depth:int) -> void:
	var lengths:=[a.distance_squared_to(b),b.distance_squared_to(c),c.distance_squared_to(a)]
	var edge:int=lengths.find(lengths.max())
	var points:=[a,b,c];var first:Vector3=points[edge];var second:Vector3=points[(edge+1)%3];var third:Vector3=points[(edge+2)%3]
	var midpoint:Vector3=(first+second)*.5
	var level:=Rural.stream_sample(midpoint.x,midpoint.z).y
	var center:Vector3=(a+b+c)/3.0
	var error:=maxf(absf(level-midpoint.y),absf(Rural.stream_sample(center.x,center.z).y-center.y))
	if depth<10 and (float(lengths[edge])>64.0 or error>.018):
		midpoint.y=level
		_stream_triangle(st,first,midpoint,third,depth+1)
		_stream_triangle(st,midpoint,second,third,depth+1)
		return
	for at:Vector3 in [a,b,c]:
		st.set_normal(Vector3.UP);st.set_uv(Vector2(at.x*.2,at.z*.2));st.add_vertex(at)

func add_stream_ripple(at:Vector2,power:float) -> bool:
	if _stream_impulses.is_empty() or not is_finite(Rural.water_height(at.x,at.y)) or at.y<=5.0:return false
	_stream_impulses[_next_stream_impulse].start(at,power)
	_next_stream_impulse=(_next_stream_impulse+1)%_stream_impulses.size()
	return true

func _advance_stream(delta:float) -> void:
	if _stream_material==null:return
	for i in _stream_impulses.size():
		_stream_impulses[i].advance(delta)
		_stream_material.set_shader_parameter("impulse_%d"%i,_stream_impulses[i].shader_data())

func _update_landmarks() -> void:
	for id in _landmark_nodes.keys():
		var node: Node3D=_landmark_nodes[id]
		if _distance(node.position)>260:
			node.queue_free();_landmark_nodes.erase(id)
	for place in Rural.LANDMARKS:
		if place.kind=="bridge":continue
		if not _landmark_nodes.has(place.id) and _distance(place.position)<205:
			_build_landmark(place);break

func _build_landmark(place: Dictionary) -> void:
	var node:=Node3D.new();node.name=place.id;node.position=place.position
	node.position.y=Rural.height(node.position.x,node.position.z);add_child(node);_landmark_nodes[place.id]=node
	var art:=Model.new();art.materials=_materials
	var body:=StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	if place.kind=="farm":
		# Open working shelter with a tiled roof, trough and accessible side bays.
		for x in [-5.0,0.0,5.0]:
			for z in [-3.0,3.0]:
				art.box(Vector3(x,1.6,z),Vector3(.22,3.2,.22),Color("66533b"),"cedar")
				Model.collider(body,Vector3(x,1.6,z),Vector3(.22,3.2,.22))
		for side in [-1,1]:
			art.quad(Vector3(-5.6,3.2,side*3.8),Vector3(-5.6,4.2,0),Vector3(5.6,4.2,0),Vector3(5.6,3.2,side*3.8),Color("917c62"),"slate")
		for x in [-3.5,3.5]:
			art.box(Vector3(x,.42,2.5),Vector3(2.4,.84,.72),Color("9c8e70"))
			art.box(Vector3(x,.85,2.5),Vector3(2.1,.04,.52),Color("645f37"))
			Model.collider(body,Vector3(x,.42,2.5),Vector3(2.4,.84,.72))
	elif place.kind=="orchard":
		var trees: Array[Transform3D]=[]
		for row in 5:
			for column in 6:
				var x:=node.position.x-20+column*8;var z:=node.position.z-16+row*8
				var at:=Vector3(x,Rural.height(x,z),z)-node.position
				trees.append(Transform3D(Basis(Vector3.UP,(row+column)*.7).scaled(Vector3(.76,.78,.76)),at))
				Model.collider(body,at+Vector3.UP,Vector3(.26,2,.26))
		_tree_instances(node,trees)
	elif place.kind=="spring":
		for ring in 16:
			var angle:=TAU*ring/16.0
			var at:=Vector3(cos(angle)*1.6,.28,sin(angle)*1.6)
			art.soft_box(at,Vector3(.65,.55,.48),.12,Color("8a8d7e"),"matte",Basis(Vector3.UP,-angle))
		Model.sign_text(node,Vector3(0,1.2,3.0),"ЧАШМАИ САФО",.34,Color("d8caa9"))
	elif place.kind=="highland_rest":
		HighlandStop.build(art,node,body)
		# This stop carries its sign on a physical path-side marker.
		art.finish(node,"RuralHighlandStop",190)
		return
	elif str(place.kind).begins_with("ridge_"):
		_build_ridge_stop(art,node,body,str(place.kind))
	else:
		# Rest points and bridge overlooks offer physical seating, never mission gates.
		for x in [-1.3,1.3]:
			art.box(Vector3(x,.22,0),Vector3(.22,.44,.80),Color("675439"),"cedar")
		art.soft_box(Vector3(0,.46,0),Vector3(3.2,.11,.82),.035,Color("a18a61"),"cedar")
		art.box(Vector3(0,.88,.35),Vector3(3.2,.68,.09),Color("a18a61"),"cedar")
		Model.collider(body,Vector3(0,.24,0),Vector3(3.2,.48,.82))
		for x in [-.7,.7]:
			var seat:=Node3D.new();seat.position=Vector3(x,.02,-.72);seat.set_meta("facing",0.0);seat.add_to_group("orom_seat");node.add_child(seat)
	Model.sign_text(node,Vector3(0,2.4,1.0),str(place.name),.3,Color("e0cf9c"))
	if not art.batches.is_empty(): art.finish(node,"RuralLandmark",190)

func _build_ridge_stop(art:Model,node:Node3D,body:StaticBody3D,kind:String) -> void:
	var stone:=Color("917f69")
	var cedar:=Color("705740")
	if kind=="ridge_shelter":
		# Open, four-post spring shelter. Nothing blocks the graded entry.
		for x in [-3.2,3.2]:
			for z in [-2.1,2.1]:
				var plinth:=Vector3(x,.2,z)
				art.box(plinth,Vector3(.6,.4,.6),stone)
				Model.collider(body,plinth,Vector3(.6,.4,.6))
				var post:=Vector3(x,1.7,z)
				art.box(post,Vector3(.20,2.6,.20),cedar,"cedar")
				Model.collider(body,post,Vector3(.20,2.6,.20))
		art.quad(Vector3(-3.7,2.85,-2.7),Vector3(-3.7,3.67,0),Vector3(3.7,3.67,0),Vector3(3.7,2.85,-2.7),Color("907759"),"slate")
		art.quad(Vector3(3.7,2.85,2.7),Vector3(3.7,3.67,0),Vector3(-3.7,3.67,0),Vector3(-3.7,2.85,2.7),Color("907759"),"slate")
		# Under-roof boards remain legible when the player sits beneath the
		# one-sided slate surface. Two beams visually carry the overhang.
		art.quad(Vector3(3.65,2.81,-2.65),Vector3(3.65,3.63,0),Vector3(-3.65,3.63,0),Vector3(-3.65,2.81,-2.65),cedar,"cedar")
		art.quad(Vector3(-3.65,2.81,2.65),Vector3(-3.65,3.63,0),Vector3(3.65,3.63,0),Vector3(3.65,2.81,2.65),cedar,"cedar")
		for z in [-2.1,2.1]:
			art.box(Vector3(0,2.91,z),Vector3(6.7,.18,.20),cedar,"cedar")
		_ridge_bench(art,node,body,Vector3(0,0,1.1),true)
	elif kind=="ridge_lookout":
		# Low dry-stone parapet on the valley side. Entry is from the north.
		for i in 7:
			for course in 2:
				var rock:=Vector3((i-3)*.72+(.12 if course==1 else 0),.21+course*.28,-3.75)
				var tint:=stone.lerp(Color("c4b699"),float((i+3*course)%5)*.09)
				art.soft_box(rock,Vector3(.75,.32,.52),.07,tint,"matte",Basis.IDENTITY)
		Model.collider(body,Vector3(0,.34,-3.75),Vector3(5.3,.68,.55))
		_ridge_bench(art,node,body,Vector3(0,0,1.1),false)
	else:
		# Trailhead marker and a single rest slab off the turn-around.
		for i in 3:
			var at:=Vector3(-2.1,.45+i*.44,.3)
			art.soft_box(at,Vector3(.85-i*.12,.47,.64-i*.08),.09,stone,"matte",Basis.IDENTITY)
		Model.collider(body,Vector3(-2.1,.83,.3),Vector3(.84,1.65,.65))
		_ridge_bench(art,node,body,Vector3(.8,0,1.05),false)

func _ridge_bench(art:Model,node:Node3D,body:StaticBody3D,at:Vector3,wood:bool) -> void:
	var finish:=Color("a7865f") if wood else Color("a59a86")
	for x in [-1.02,1.02]:
		art.box(at+Vector3(x,.2,0),Vector3(.36,.4,.63),Color("746551"))
	art.soft_box(at+Vector3(0,.46,0),Vector3(2.55,.12,.74),.04,finish,"cedar" if wood else "matte",Basis.IDENTITY)
	Model.collider(body,at+Vector3(0,.25,0),Vector3(2.55,.49,.74))
	for x in [-.55,.55]:
		var seat:=Node3D.new()
		seat.position=at+Vector3(x,.02,-.73)
		seat.set_meta("facing",0.0);seat.add_to_group("orom_seat");node.add_child(seat)

func diagnostics() -> Dictionary:
	var stages:Dictionary={}
	for stage in _decor_stage_peak_usec:stages[stage]=float(_decor_stage_peak_usec[stage])/1000.0
	return {"sites_loaded":sites.keys(),"sites_building":_pending.keys(),"decor_cells":_decor.size(),"decor_limit":MAX_DECOR,"decor_created":_decor_created,"decor_removed":_decor_removed,"decor_pending":not _decor_job.is_empty() or _decor_worker!=null,"decor_worker_active":_decor_worker!=null,"decor_workers_started":_decor_workers_started,"decor_worker_fallbacks":_decor_worker_fallbacks,"decor_worker_discarded":_decor_worker_discarded,"decor_worker_peak_ms":_decor_worker_peak_usec/1000.0,"decor_worker_ran_on_main":_decor_worker_ran_on_main,"decor_cancelled":_decor_cancelled,"decor_budget_ms":DECOR_BUDGET_USEC/1000.0,"decor_budget_is_soft":true,"decor_budget_overruns":_decor_budget_overruns,"decor_work_frames":_decor_frames,"decor_work_ms":_decor_work_usec/1000.0,"decor_step_peak_ms":_decor_step_peak_usec/1000.0,"decor_stage_peak_ms":stages,"decor_reconcile_peak_ms":_decor_reconcile_peak_usec/1000.0,"landmarks":_landmark_nodes.keys(),"site_build_peak_ms":_site_build_peak_usec/1000.0,"decor_build_peak_ms":_decor_peak_usec/1000.0,"stream":stream.diagnostics() if stream!=null else {}}
