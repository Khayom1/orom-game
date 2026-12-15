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
const DECOR_SIZE:=64.0
const SITE_LOAD:=280.0
const SITE_UNLOAD:=340.0
const DECOR_LOAD:=150.0
const DECOR_UNLOAD:=212.0
const MAX_DECOR:=96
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
var _replica:=false
var _stream_material: ShaderMaterial
var _landmark_nodes: Dictionary={}
var _landmark_queue: Array[Dictionary]=[]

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
	add_child(Bridge.new())
	set_process(true)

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
	_clock+=delta
	for id in _pending.keys():
		var site: Node3D=_pending[id]
		if site.is_built:
			_site_build_peak_usec=maxi(_site_build_peak_usec,int(site.build_max_usec))
			_pending.erase(id);sites[id]=site
			_restore_doors(id,site)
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
	_update_decor()
	_update_landmarks()
	var wind:=float(state.get("wind",.2))
	_leaf.set_shader_parameter("wind_strength",wind*1.7)
	_grass.set_shader_parameter("wind_strength",wind*1.7)
	_grass.set_shader_parameter("player_position",player.global_position)
	if _stream_material!=null:
		_stream_material.set_shader_parameter("clock_seconds",climate.elapsed_seconds if climate!=null else 0.0)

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
	for site in sites.values():
		if site.nav_region.has_point(Vector2i(roundi(x),roundi(z))): return site.ground_height(x,z)
	return Rural.walk_height(x,z)

func under_roof(at: Vector3) -> bool:
	for site in sites.values():
		if site.under_roof(at): return true
	return false

func passage(at: Vector3,next: Vector3) -> void:
	for site in sites.values(): site.passage(at,next)

func is_ground_ready(at: Vector3) -> bool:
	return stream==null or stream.is_ground_ready(at)

func map_points() -> Array[Dictionary]: return Rural.points()

func _clear_plot(at: Vector3, check_slope:=true) -> bool:
	if Rural.LEGACY_BOUNDS.grow(5).has_point(Vector2(at.x,at.z)): return false
	var road:=Rural.road_sample(at.x,at.z)
	if road.x<road.z+3.5 or Rural.stream_sample(at.x,at.z).x<2.7: return false
	for definition in Rural.VILLAGES:
		if (Vector2(at.x,at.z)-definition.center).abs().x<50 and absf(at.z-definition.center.y)<53: return false
	return not check_slope or Rural.normal(at.x,at.z).y>.84

func _update_decor() -> void:
	for key in _decor.keys():
		var node: Node3D=_decor[key]
		if _distance(node.position)>DECOR_UNLOAD:
			node.queue_free();_decor.erase(key);_decor_removed+=1
	var candidates: Array[Vector2i]=[]
	for observer in observers:
		var cell:=Vector2i(floori(observer.x/DECOR_SIZE),floori(observer.z/DECOR_SIZE))
		for z in range(cell.y-2,cell.y+3):
			for x in range(cell.x-2,cell.x+3):
				var key:=Vector2i(x,z)
				var at:=Vector3((x+.5)*DECOR_SIZE,0,(z+.5)*DECOR_SIZE)
				if Rural.LEGACY_BOUNDS.grow(32).has_point(Vector2(at.x,at.z)) or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)): continue
				if not _decor.has(key) and key not in candidates and _distance(at)<DECOR_LOAD: candidates.append(key)
	candidates.sort_custom(func(a,b):return _distance(Vector3((a.x+.5)*DECOR_SIZE,0,(a.y+.5)*DECOR_SIZE))<_distance(Vector3((b.x+.5)*DECOR_SIZE,0,(b.y+.5)*DECOR_SIZE)))
	if not candidates.is_empty() and _decor.size()<MAX_DECOR:
		var start:=Time.get_ticks_usec()
		_build_decor(candidates[0])
		_decor_peak_usec=maxi(_decor_peak_usec,Time.get_ticks_usec()-start)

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
	for lod in 3:
		var begin:float=[0.0,25.0,75.0][lod]
		var end:float=[25.0,75.0,190.0][lod]
		for layer in 2:
			_instances(node,_tree_lods[lod][layer],_bark if layer==0 else _leaf,positions,end,"TreeLOD%d_%d"%[lod,layer],begin)
	# The original broad canopy shape casts a cheap branch/leaf shadow. Do not
	# submit every folded close-up leaf again to both mobile shadow cascades.
	for layer in 2:
		_instances(node,_tree_lods[2][layer],_bark if layer==0 else _leaf,positions,64,"TreeShadow%d"%layer,0,true)

func _build_decor(key: Vector2i) -> void:
	var node:=Node3D.new();node.name="RuralPlanting_%s_%s"%[key.x,key.y]
	node.position=Vector3((key.x+.5)*DECOR_SIZE,0,(key.y+.5)*DECOR_SIZE);add_child(node);_decor[key]=node
	var rng:=RandomNumberGenerator.new();rng.seed=abs(key.x*73856093+key.y*19349663)+17031
	var trees: Array[Transform3D]=[]
	var blades: Array[Transform3D]=[]
	var body:=StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	for i in 18:
		var x:=node.position.x+rng.randf_range(-31,31)
		var z:=node.position.z+rng.randf_range(-31,31)
		var at:=Vector3(x,Rural.height(x,z),z)
		var biome:=Rural.biome(x,z)
		if not _clear_plot(at): continue
		if biome==&"meadow" and i>3: continue
		if biome==&"mountain" and i>1: continue
		if biome==&"pasture" and i>4: continue
		var scale_y:=rng.randf_range(.65,1.10)
		var width:=rng.randf_range(.55,.90)
		if biome==&"riparian": scale_y*=1.22;width*=.62
		var basis:=Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(width,scale_y,width))
		trees.append(Transform3D(basis,at-node.position))
		Model.collider(body,at-node.position+Vector3.UP*1.5,Vector3(.30,3.0,.30))
	for i in 360:
		var x:=node.position.x+rng.randf_range(-31,31)
		var z:=node.position.z+rng.randf_range(-31,31)
		var at:=Vector3(x,Rural.height(x,z)-.015,z)
		if not _clear_plot(at,false): continue
		var size:=rng.randf_range(.8,2.4)
		blades.append(Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(size,size,size)),at-node.position))
	_tree_instances(node,trees)
	_instances(node,_grass_mesh,_grass,blades,48,"Groundcover")
	_decor_created+=1

func _build_stream() -> void:
	var mesh:=ArrayMesh.new();var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(Rural.STREAM.size()-1):
		var a: Vector3=Rural.STREAM[index];var b: Vector3=Rural.STREAM[index+1]
		var side: Vector3=(b-a).cross(Vector3.UP).normalized()*1.65
		for triangle in [[a-side,b-side,b+side],[a-side,b+side,a+side]]:
			for at: Vector3 in triangle:
				st.set_normal(Vector3.UP);st.set_uv(Vector2(at.x*.2,at.z*.2));st.add_vertex(at)
	st.index();st.commit(mesh)
	_stream_material=ShaderMaterial.new();_stream_material.shader=preload("res://shaders/rural_stream.gdshader")
	var water:=MeshInstance3D.new();water.name="MountainStream";water.mesh=mesh;water.material_override=_stream_material
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(water)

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

func diagnostics() -> Dictionary:
	return {"sites_loaded":sites.keys(),"sites_building":_pending.keys(),"decor_cells":_decor.size(),"decor_limit":MAX_DECOR,"decor_created":_decor_created,"decor_removed":_decor_removed,"landmarks":_landmark_nodes.keys(),"site_build_peak_ms":_site_build_peak_usec/1000.0,"decor_build_peak_ms":_decor_peak_usec/1000.0,"stream":stream.diagnostics() if stream!=null else {}}
