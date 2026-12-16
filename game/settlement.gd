extends Node3D
## Original inhabitable inland neighbourhood. Layout and all activity anchors use
## metres in the existing world; no beach/cottage placement is modified here.
const Layout = preload("res://game/village_layout.gd")
const Model = preload("res://game/model.gd")
const Door = preload("res://game/settlement_door.gd")
const OwnedCar = preload("res://game/village_vehicle.gd")
const Nature = preload("res://game/nature.gd")
const WOOD := Color("96704d")
const DARK := Color("45372c")
const PLASTER := Color("dfd7bc")
const LINEN := Color("eee5cf")
const ACCENTS := [Color("346d65"),Color("446981"),Color("a16344")]
signal door_sound(at: Vector3, opening: bool)
var homes: Array[Dictionary] = []
var community_seats: Array[Dictionary] = []
var walk_points: Array[Vector3] = []
var vehicles: Array[Node3D] = []
var doors: Array[Node3D] = []
var nav_region: Rect2i = Layout.NAV_REGION
var site_level := Layout.LEVEL
var site_center := Layout.CENTER
var home_definitions: Array = Layout.HOMES
var community_center := Layout.COMMUNITY
var parking_definitions: Array = Layout.PARKING
var site_id := "sarband"
var site_name := "Деҳаи Сарбанд"
var service_kind := "tea"
var service_name := "ЧОЙХОНАИ ДЕҲА"
var service_counter := Vector3.ZERO
var service_staff := Vector3.ZERO
var lights: Array[OmniLight3D] = []
var buildings: Array[Node3D] = []
var _roof_bounds: Array[AABB] = []
var _floor_bounds: Array[AABB] = []
var _height: Callable
var _climate: RefCounted
var _observer := Vector3.ZERO
var _materials := {}
var _leaf_material: ShaderMaterial
var _grass_material: ShaderMaterial
var _bark_material: StandardMaterial3D
var _tree_meshes: Array[ArrayMesh] = []
var _grass_mesh: ArrayMesh
var _light_level := 0.0
var _light_clock := 0.0
var quality := 1
var bake_meshes := false
var _art_serial := 0
var incremental_build := false
var is_built := false
var _build_cursor := 0
var build_max_usec := 0

func configure(terrain_height: Callable, climate_model: RefCounted = null) -> void:
	_height = terrain_height
	_climate = climate_model

func configure_site(definition: Dictionary) -> void:
	site_id=str(definition.id)
	site_name=str(definition.name)
	site_level=float(definition.level)
	site_center=definition.center
	home_definitions=definition.homes
	community_center=definition.community
	parking_definitions=definition.get("parking",[])
	nav_region=definition.region
	service_kind=str(definition.get("service","tea"))
	service_name=str(definition.get("service_name","Чойхона"))

func _ready() -> void:
	name = site_id.capitalize()+"Village"
	_materials_setup()
	if not incremental_build:
		while not is_built: _build_next()
	set_process(true)

func _build_next() -> void:
	var started:=Time.get_ticks_usec()
	if _build_cursor<home_definitions.size():
		_build_home(_build_cursor)
	elif _build_cursor==home_definitions.size():
		_build_teahouse()
	else:
		for data in parking_definitions:
			var car:=OwnedCar.new()
			car.configure_owned(data,ground_height,_climate)
			car.position=Vector3(data.at.x,site_level+.68,data.at.y)
			car.rotation.y=data.yaw
			add_child(car);vehicles.append(car)
		for z in [site_center.y-39.0,site_center.y-10.0,site_center.y+10.0,site_center.y+40.0]:
			walk_points.append(Vector3(site_center.x-6.1,site_level+.02,z))
			walk_points.append(Vector3(site_center.x+6.1,site_level+.02,z))
		is_built=true
	_build_cursor+=1
	build_max_usec=maxi(build_max_usec,Time.get_ticks_usec()-started)

func _materials_setup() -> void:
	var art := Model.new()
	for kind in ["matte","cedar","deck","slate","glass","metal","glow"]:
		_materials[kind] = art.material(kind)
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.albedo_texture = preload("res://assets/surfaces/dry_river_pebbles.jpg")
	stone.normal_enabled = true
	stone.normal_texture = preload("res://assets/surfaces/dry_river_pebbles_normal.jpg")
	stone.normal_scale = 0.38
	stone.roughness = 0.94
	stone.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials["stone"] = stone
	# Reuse the existing original branched-tree/leaf and grass builders once.
	# Every plot instances those same meshes; it does not add Nature's beach map.
	var generator := Nature.new()
	generator._create_materials()
	if site_id!="sarband":
		generator.tree_leaf_width=2.2;generator.tree_leaf_length=1.55
	_tree_meshes = generator._tree_mesh(18043)
	_grass_mesh = generator._grass_mesh()
	_leaf_material = generator._leaf_material
	if site_id!="sarband":
		_leaf_material.set_shader_parameter("root_color",Color(.12,.24,.09))
		_leaf_material.set_shader_parameter("tip_color",Color(.32,.43,.17))
	_grass_material = generator._grass_material
	_bark_material = generator._bark_material
	generator.free()

func _art() -> RefCounted:
	var result := Model.new()
	result.materials = _materials
	var cache_path:="res://assets/rural/baked/%s_%02d.res"%[site_id,_art_serial]
	_art_serial+=1
	if bake_meshes: result.bake_path=cache_path
	elif ResourceLoader.exists(cache_path): result.cached_mesh=load(cache_path)
	return result

func ground_height(x: float, z: float) -> float:
	for box in _floor_bounds:
		if x>=box.position.x and x<=box.end.x and z>=box.position.z and z<=box.end.z:
			return site_level
	return float(_height.call(x,z)) if _height.is_valid() else site_level

func under_roof(at: Vector3) -> bool:
	for box in _roof_bounds:
		if box.has_point(at): return true
	return false

func passage(at: Vector3, next: Vector3) -> void:
	for door in doors:
		var a: Vector3 = door.to_local(at)
		var b: Vector3 = door.to_local(next)
		if absf(a.x)>door.width*0.5+0.5 or absf(a.z)>1.7 or absf(a.y)>0.7: continue
		if absf(b.x)<door.width*0.5+0.45 and (absf(b.z)<absf(a.z) or a.z*b.z<=0):
			door.request_passage()

func vehicle_for_owner(actor_id: String) -> Node3D:
	for car in vehicles:
		if car.owner_id == actor_id: return car
	return null

func map_points() -> Array[Dictionary]:
	if site_id=="sarband": return Layout.points()
	var result: Array[Dictionary]=[{"id":site_id,"name":site_name,"position":Vector3(site_center.x,site_level,site_center.y)}]
	for home in home_definitions: result.append({"id":home.id,"name":home.name,"position":Vector3(home.center.x,site_level,home.center.y)})
	return result

func set_observer(at: Vector3) -> void:
	_observer = at
	for car in vehicles: car.set_observer(at)
	if _grass_material != null: _grass_material.set_shader_parameter("player_position",at)

func update_climate(state: Dictionary) -> void:
	_light_level = clampf(maxf(1.0-float(state.get("daylight",1.0)),float(state.get("cloud",0.0))*0.52),0,1)
	_materials["glow"].emission_energy_multiplier = 0.12+_light_level*1.9
	_leaf_material.set_shader_parameter("wind_strength",float(state.get("wind",0.2))*1.7)
	_grass_material.set_shader_parameter("wind_strength",float(state.get("wind",0.2))*1.7)
	for car in vehicles: car.set_weather(float(state.get("wetness",0.0)),float(state.get("rain",0.0)))

func _process(delta: float) -> void:
	if not is_built:
		_build_next()
		return
	_light_clock += delta
	if _light_clock<0.25: return
	_light_clock = 0
	for light in lights:
		var inside: bool = light.get_meta("inside",true)
		var limit := 15.0 if inside else 24.0
		light.visible = light.global_position.distance_squared_to(_observer)<limit*limit and (inside or _light_level>0.34)
		if quality==0 and light.global_position.distance_to(_observer)>9.0: light.visible=false
		if light.visible: light.light_energy=(0.32+_light_level*1.35) if inside else _light_level*1.65

func _root(title: String, center: Vector2) -> Node3D:
	var node := Node3D.new()
	node.name = title
	node.position = Vector3(center.x,site_level,center.y)
	node.rotation.y = -PI/2 if center.x<site_center.x else PI/2
	add_child(node)
	buildings.append(node)
	return node

func _solid(art: RefCounted, body: StaticBody3D, at: Vector3, size: Vector3, color: Color, kind := "matte") -> void:
	art.box(at,size,color,"plaster" if kind=="matte" and color==PLASTER else kind)
	Model.collider(body,at,size)

func _bounds(node: Node3D, local: AABB) -> AABB:
	return node.global_transform * local

func _seat(node: Node3D, id: String, at: Vector3, yaw: float, inside: bool) -> Dictionary:
	var marker := Node3D.new()
	marker.name = id
	marker.position = at
	marker.set_meta("facing",node.rotation.y+yaw)
	marker.set_meta("settlement_seat",true)
	marker.add_to_group("orom_seat")
	node.add_child(marker)
	return {"id":id,"feet":marker.global_position,"yaw":node.rotation.y+yaw,"inside":inside}

func _door(node: Node3D, at: Vector3, accent: Color, slide_side := 1.0) -> void:
	var door := Door.new()
	door.position = at
	node.add_child(door)
	door.setup(1.7,slide_side,accent)
	door.moved.connect(func(p:Vector3,opening:bool):door_sound.emit(p,opening))
	doors.append(door)

func _lamp(node: Node3D, art: RefCounted, at: Vector3, inside := true) -> void:
	art.rod(at-Vector3.UP*0.12,at+Vector3.UP*0.12,0.10,Color("f4d8a3"),"glow",8)
	for y in [-0.15,0.15]:art.rod(at+Vector3.UP*y,at+Vector3.UP*(y+0.035),0.15,DARK,"metal",8)
	if inside and at.y>2.0:
		art.rod(at+Vector3.UP*.17,Vector3(at.x,2.86,at.z),.018,DARK,"metal",6)
	elif inside:
		art.rod(Vector3(at.x,.70,at.z),at-Vector3.UP*.15,.022,DARK,"metal",8)
		art.rod(Vector3(at.x,.69,at.z),Vector3(at.x,.73,at.z),.15,DARK,"metal",10)
	else:
		art.beam(at+Vector3(0,.16,0),at+Vector3(0,.16,.24),.045,.045,DARK,"metal")
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = Color("ffce92")
	lamp.omni_range = 4.4
	lamp.light_energy = 0.65
	lamp.shadow_enabled = false
	lamp.visible = false
	lamp.set_meta("inside",inside)
	node.add_child(lamp)
	lights.append(lamp)

func _wall(art: RefCounted, glass: RefCounted, body: StaticBody3D, z: float, openings: Array, accent: Color) -> void:
	var last := -6.0
	for window in openings:
		var x: float = window[0]
		var width: float = window[1]
		var sill: float = window[2]
		var top: float = window[3]
		var left := x-width*0.5
		if left>last:
			_solid(art,body,Vector3((left+last)*0.5,1.45,z),Vector3(left-last,2.9,0.20),PLASTER)
		if sill>0:
			_solid(art,body,Vector3(x,sill*0.5,z),Vector3(width,sill,0.20),PLASTER)
			Model.collider(body,Vector3(x,(sill+top)*0.5,z),Vector3(width,top-sill,0.075))
			glass.panel(Vector3(x,(sill+top)*0.5,z),Vector3.RIGHT*(width*.5-0.05),Vector3.UP*(top-sill)*.5,Color(0.39,0.57,0.61,0.24),"glass")
			for edge in [-1,0,1]:art.box(Vector3(x+edge*(width*.5-0.04),(sill+top)*.5,z),Vector3(.065,top-sill+.08,.25),accent)
			for h in [sill,top,(sill+top)*.5]:art.box(Vector3(x,h,z),Vector3(width+.08,.065,.25),accent)
			art.box(Vector3(x,sill-.055,z-0.10),Vector3(width+.24,.09,.36),WOOD,"cedar")
			var inner_z := z+(.18 if z<0 else -.18)
			art.rod(Vector3(x-width*.5-.1,top+.10,inner_z),Vector3(x+width*.5+.1,top+.10,inner_z),.018,DARK,"metal",6)
			for edge in [-1,1]:
				for fold in 4:
					art.box(Vector3(x+edge*(width*.5-.06-fold*.075),(sill+top)*.5,inner_z+sin(fold*PI*.5)*.025),Vector3(.08,top-sill,.027),Color("d4ccb8"))
		_solid(art,body,Vector3(x,(2.9+top)*.5,z),Vector3(width,2.9-top,.20),PLASTER)
		last = x+width*.5
	if last<6:
		_solid(art,body,Vector3((last+6)*.5,1.45,z),Vector3(6-last,2.9,.20),PLASTER)

func _shell(node: Node3D, art: RefCounted, glass: RefCounted, body: StaticBody3D, accent: Color) -> void:
	_solid(art,body,Vector3(0,-.15,-.9),Vector3(12.5,.30,12.7),Color("c6bc9e"),"stone")
	# The physical grade stays flush. A 16 mm finish prevents the terrain's
	# coplanar surface from showing through the interior and covered porch.
	art.box(Vector3(0,.008,0),Vector3(11.9,.016,10.35),Color("b3a68d"),"deck")
	art.box(Vector3(0,.008,-6.22),Vector3(12.3,.016,2.05),Color("b6b2a3"),"stone")
	_floor_bounds.append(_bounds(node,AABB(Vector3(-6.25,-.2,-7.25),Vector3(12.5,.4,12.7))))
	_roof_bounds.append(_bounds(node,AABB(Vector3(-6.45,-.25,-7.4),Vector3(12.9,3.2,13.2))))
	_wall(art,glass,body,-5.2,[[-3.6,1.7,0.0,2.25],[0.0,2.2,.88,2.22],[3.75,1.9,.88,2.22]],accent)
	_wall(art,glass,body,5.2,[[-3.0,2.0,.96,2.22],[3.0,2.0,.96,2.22]],accent)
	for side in [-1,1]:
		_solid(art,body,Vector3(side*6.0,1.45,0),Vector3(.20,2.9,10.4),PLASTER)
		art.box(Vector3(side*6.08,.34,0),Vector3(.08,.66,10.4),Color("bfb59c"),"stone")
		art.box(Vector3(side*6.10,2.78,0),Vector3(.09,.19,10.48),accent,"cedar")
		var tilt := Basis(Vector3.BACK,-side*.24)
		art.box(Vector3(side*3.24,3.72,-.96),Vector3(6.7,.17,13.2),Color("717570"),"slate",tilt)
		for edge in [-7.60,5.67]:art.box(Vector3(side*3.24,3.68,edge),Vector3(6.7,.23,.17),DARK,"cedar",tilt)
		for z in [-7.1,-5.25,0,5.2]:
			art.beam(Vector3(side*6.0,2.87,z),Vector3(0,4.46,z),.14,.15,WOOD,"cedar")
		for z in [-7.10,-5.25]:
			_solid(art,body,Vector3(side*5.8,1.43,z),Vector3(.20,2.86,.20),DARK,"cedar")
			art.beam(Vector3(side*5.8,2.18,z),Vector3(side*5.22,2.87,z),.11,.12,WOOD,"cedar")
	art.box(Vector3(0,4.52,-.96),Vector3(.18,.13,13.32),DARK,"cedar")
	art.triangle(Vector3(-6,2.9,5.2),Vector3(0,4.45,5.2),Vector3(6,2.9,5.2),PLASTER,"plaster")
	art.triangle(Vector3(6,2.9,-5.2),Vector3(0,4.45,-5.2),Vector3(-6,2.9,-5.2),PLASTER,"plaster")
	_solid(art,body,Vector3(0,2.92,0),Vector3(11.9,.14,10.35),LINEN,"cedar")
	art.box(Vector3(0,2.86,-7.13),Vector3(11.7,.18,.20),DARK,"cedar")
	# A shallow carved porch frieze is batched with the timber, never per motif.
	for i in 26:
		art.box(Vector3(-5.6+i*.44,2.66,-7.14),Vector3(.17,.27,.07),accent,"matte",Basis(Vector3.BACK,PI/4))
	_door(node,Vector3(-3.6,0,-5.36),accent)
	_lamp(node,art,Vector3(-4.82,2.02,-5.40),false)
	# Rain chain and small stone drain terminate outside the clear doorway.
	for y in 15:art.rod(Vector3(5.7,.20+y*.18,-7.1),Vector3(5.7,.33+y*.18,-7.1),.025,Color("8b826d"),"metal",6)
	art.soft_box(Vector3(5.7,.035,-7.1),Vector3(.42,.07,.42),.03,Color("736d61"),"stone")

func _bench(art: RefCounted, body: StaticBody3D, p: Vector3, yaw: float, accent: Color, length := 1.9) -> void:
	var basis := Basis(Vector3.UP,yaw)
	art.soft_box(p+Vector3.UP*.40,Vector3(length,.12,.52),.035,WOOD,"cedar",basis)
	Model.collider(body,p+Vector3.UP*.32,Vector3(length,.64,.54),basis)
	for side in [-1,1]:
		art.box(p+basis*Vector3(side*(length*.5-.15),.21,0),Vector3(.11,.42,.44),DARK,"cedar",basis)
		art.box(p+basis*Vector3(side*(length*.5-.12),.70,.22),Vector3(.10,.76,.09),DARK,"cedar",basis)
	art.box(p+basis*Vector3(0,.81,.25),Vector3(length,.27,.08),accent,"cedar",basis)
	art.soft_box(p+Vector3.UP*.49,Vector3(length-.08,.08,.48),.03,LINEN,"matte",basis)

func _table(art: RefCounted, body: StaticBody3D, p: Vector3, size: Vector3) -> void:
	# Lightweight legged furniture; the invisible envelope intentionally keeps
	# standing capsules out of the top, while the view sees open space below it.
	Model.collider(body,p+Vector3.UP*size.y*.5,size)
	art.soft_box(p+Vector3.UP*(size.y-.04),Vector3(size.x+.08,.08,size.z+.06),.025,WOOD,"deck")
	for side in [-1,1]:
		var x: float = side*(size.x*.5-.12)
		for end in [-1,1]:
			var z: float = end*(size.z*.5-.10)
			art.box(p+Vector3(x,(size.y-.08)*.5,z),Vector3(.105,size.y-.08,.105),DARK,"cedar")
		art.box(p+Vector3(x,size.y-.13,0),Vector3(.07,.12,size.z-.18),WOOD,"cedar")
		art.box(p+Vector3(0,size.y-.13,side*(size.z*.5-.10)),Vector3(size.x-.20,.12,.07),WOOD,"cedar")
	art.box(p+Vector3(0,size.y*.3,0),Vector3(size.x-.20,.065,.065),DARK,"cedar")

func _bed(art: RefCounted, body: StaticBody3D, x: float, accent: Color) -> void:
	_solid(art,body,Vector3(x,.25,3.55),Vector3(1.60,.40,2.10),DARK,"cedar")
	art.soft_box(Vector3(x,.49,3.55),Vector3(1.56,.20,2.08),.075,LINEN)
	art.soft_box(Vector3(x,.61,3.27),Vector3(1.58,.06,1.55),.028,accent)
	art.soft_box(Vector3(x,.66,4.22),Vector3(1.13,.16,.43),.07,LINEN)
	art.box(Vector3(x,.76,4.62),Vector3(1.70,1.32,.12),WOOD,"cedar")
	for stripe in 5:art.box(Vector3(x,.648,2.62+stripe*.12),Vector3(1.53,.008,.03),Color("d7b776"))
	_solid(art,body,Vector3(x-1.25,.34,4.10),Vector3(.65,.68,.72),WOOD,"cedar")
	art.box(Vector3(x-1.25,.35,3.727),Vector3(.55,.22,.03),accent)
	art.rod(Vector3(x-1.37,.37,3.69),Vector3(x-1.13,.37,3.69),.016,Color("b59a65"),"metal",6)

func _build_home(index: int) -> void:
	var data: Dictionary = home_definitions[index]
	var node := _root(str(data.id),data.center)
	var body := StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	var structure := _art();var furniture := _art();var glass := _art()
	var accent: Color = ACCENTS[index]
	_shell(node,structure,glass,body,accent)
	# Two real private bedrooms, connected by the open living-room corridor.
	for segment in [[-4.925,2.15],[0.0,4.30],[4.925,2.15]]:
		_solid(structure,body,Vector3(segment[0],1.45,.7),Vector3(segment[1],2.9,.16),PLASTER)
	_solid(structure,body,Vector3(0,1.45,2.98),Vector3(.16,2.9,4.40),PLASTER)
	var beds: Array[Dictionary] = []
	for room in 2:
		var x := -3.0 if room==0 else 3.0
		_solid(structure,body,Vector3(x,2.575,.7),Vector3(1.7,.65,.16),PLASTER)
		_door(node,Vector3(x,0,.55),accent,-1 if room==0 else 1)
		_bed(furniture,body,x,accent)
		var approach := node.to_global(Vector3(x,.02,2.05))
		beds.append({"id":str(data.id)+"_bed_"+str(room+1),"approach":approach,"yaw":node.rotation.y,"pose":node.global_transform*Transform3D(Basis.IDENTITY,Vector3(x,.59,3.55))})
		_lamp(node,furniture,Vector3(x-1.25,1.24,4.1))
		_solid(furniture,body,Vector3(x+1.8,1.0,3.8),Vector3(.87,2.0,1.38),WOOD,"cedar")
		for z in [3.55,4.05]:furniture.box(Vector3(x+1.345,1.05,z),Vector3(.03,.17,.035),Color("bc9e61"),"metal")
	var seats: Array[Dictionary] = []
	var guest_room := site_id=="sarband" and str(data.id)=="home_02"
	if guest_room:
		_guest_room(node,furniture,body,data,accent,seats)
	else:
		_bench(furniture,body,Vector3(1.0,0,-.32),0,accent,2.45)
		seats.append(_seat(node,str(data.id)+"_sofa_a",Vector3(.38,.02,-1.03),0,true))
		seats.append(_seat(node,str(data.id)+"_sofa_b",Vector3(1.62,.02,-1.03),0,true))
		_table(furniture,body,Vector3(1.0,0,-2.24),Vector3(1.64,.62,.70))
		# Runner, stitched geometric textile, shelf, cups and a practical kitchen.
		furniture.box(Vector3(.9,.018,-2.16),Vector3(3.6,.014,3.1),accent)
		for i in range(-2,3):furniture.box(Vector3(.9+i*.55,.030,-2.2),Vector3(.34,.008,.34),LINEN,"matte",Basis(Vector3.UP,PI/4))
	_solid(furniture,body,Vector3(5.30,.45,-2.4),Vector3(1.12,.90,3.80),WOOD,"cedar")
	furniture.box(Vector3(5.30,.93,-2.4),Vector3(1.20,.09,3.92),Color("c2c3b2"),"stone")
	furniture.soft_box(Vector3(5.28,.985,-3.45),Vector3(.76,.025,.60),.08,Color("465a59"),"metal")
	furniture.rod(Vector3(5.66,.97,-3.45),Vector3(5.66,1.24,-3.45),.025,Color("b8c3c3"),"metal")
	furniture.rod(Vector3(5.66,1.24,-3.45),Vector3(5.36,1.24,-3.45),.025,Color("b8c3c3"),"metal")
	furniture.box(Vector3(5.24,1.63,-1.3),Vector3(1.1,.09,1.3),DARK,"cedar")
	for cup in 4:furniture.rod(Vector3(5.12,.98,-2.0+cup*.24),Vector3(5.12,1.10,-2.0+cup*.24),.055,LINEN,"matte",10,.08)
	if not guest_room:_lamp(node,furniture,Vector3(-.6,2.55,-2.0))
	_bench(furniture,body,Vector3(2.45,0,-5.70),0,accent,2.5)
	seats.append(_seat(node,str(data.id)+"_porch_a",Vector3(1.82,.02,-6.43),0,false))
	seats.append(_seat(node,str(data.id)+"_porch_b",Vector3(3.08,.02,-6.43),0,false))
	_add_courtyard(node,structure,furniture,body,str(data.id))
	Model.sign_text(node,Vector3(-3.6,2.56,-5.33),str(data.name),.22,DARK)
	structure.finish(node,"Пойдевор девор айвон ва бом",182.0)
	furniture.finish(node,"Мебел ва ҷиҳози хона",28.0)
	glass.finish(node,"Тирезаҳои шишагӣ",58.0,false)
	_garden(node,body,accent,index)
	var entry := node.to_global(Vector3(-3.6,.02,-6.0))
	var yard := node.to_global(Vector3(-3.6,.02,-9.0))
	homes.append({"id":str(data.id),"name":str(data.name),"household":str(data.household),"entry":entry,"yard":yard,"indoor_bounds":_bounds(node,AABB(Vector3(-5.88,-.15,-5.08),Vector3(11.76,3,10.16))),"seats":seats,"beds":beds})
	walk_points.append(yard)
	walk_points.append(node.to_global(Vector3(-6.9,.02,-8.8)))

func _add_courtyard(node:Node3D, structure:RefCounted, furniture:RefCounted, body:StaticBody3D,
		home_id:String) -> void:
	# Two public-facing, usable house wings. Their straight left-hand entry
	# is separate from the original doorway at x=-3.6. No new site/path anchors.
	# These are player context seats; the NPC roster may use them only after
	# RuralAnchors owns the corresponding validated route and save markers.
	var covered := site_id=="bogiston" and home_id=="bog_home_02"
	if not covered and not (site_id=="chashmasor" and home_id=="cha_home_02"):return
	var stone := Color("a79980") if covered else Color("968974")
	var timber := Color("745440")
	var pigment := Color("397069") if covered else Color("a05f45")
	var floor_kind := "deck" if covered else "stone"
	var slab_y := .018
	_solid(structure,body,Vector3(2.25,slab_y-.12,-8.96),Vector3(6.0,.24,3.38),stone,floor_kind)
	_floor_bounds.append(_bounds(node,AABB(Vector3(-.75,-.12,-10.65),Vector3(6.0,.30,3.38))))
	# Ground and steps remain flush. Thin, original inlay lies above the slab
	# but intentionally adds no micro-collision or separate material instance.
	for i in 13:
		var x := -0.51+float(i)*.44
		structure.box(Vector3(x,slab_y+.004,-10.48),Vector3(.22,.008,.18),pigment,"matte",
			Basis(Vector3.UP,PI/4.0))
	if covered:
		# Open, timber-post ayvan. The far sides carry the roof so the entire
		# middle bay works as a shaded reception space (not a façade).
		var canopy := Vector3(2.25,2.94,-9.04)
		var tilt := Basis(Vector3.RIGHT,-.062)
		var roof_size := Vector3(6.30,.20,3.75)
		structure.box(canopy,roof_size,Color("9e8268"),"slate",tilt)
		Model.collider(body,canopy,roof_size,tilt)
		structure.box(canopy+tilt*Vector3(0,-.11,0),Vector3(6.18,.065,3.64),timber,"cedar",tilt)
		_roof_bounds.append(_bounds(node,AABB(Vector3(-.9,-.18,-10.89),Vector3(6.3,2.88,3.64))))
		for z:float in [-10.54,-7.45]:
			var beam_y := 2.74 if z<-9.0 else 2.93
			structure.box(Vector3(2.25,beam_y,z),Vector3(6.25,.17,.20),timber,"cedar")
			for x:float in [-.56,5.06]:
				_solid(structure,body,Vector3(x,.14,z),Vector3(.43,.27,.43),stone,"stone")
				var h:=beam_y-.25
				_solid(structure,body,Vector3(x,.26+h*.5,z),Vector3(.19,h,.19),timber,"cedar")
				structure.beam(Vector3(x,beam_y-.60,z),Vector3(x+(.49 if x<0 else -.49),beam_y,z),
					.105,.13,timber,"cedar")
				for y:float in [.37,2.36]:structure.box(Vector3(x,y,z),Vector3(.23,.09,.23),pigment,"cedar")
		# Incised patterns read as a continuous cut-wood beam from the approach.
		for i in 22:
			var x := -.40+float(i)*.25
			structure.box(Vector3(x,2.75,-10.647),Vector3(.13,.11,.015),Color("d4af7c"),
				"matte",Basis(Vector3.BACK,PI/4))
		# Bench faces the yard entrance without crossing the circulation aisle.
		_bench(furniture,body,Vector3(2.24,slab_y,-7.81),0,pigment,2.76)
		for q:int in 2:
			_seat(node,home_id+"_ayvan_"+str(q+1),Vector3(1.57+q*1.32,slab_y+.02,-8.56),0,false)
	else:
		# Open stone/plaster court, with a low windbreak and an inward-looking
		# seating alcove. The opposing and left sides stay physically open.
		_solid(structure,body,Vector3(2.25,.40,-10.40),Vector3(5.72,.80,.39),stone,"stone")
		_solid(structure,body,Vector3(5.00,.40,-9.36),Vector3(.44,.80,2.09),stone,"stone")
		for i in 9:
			var x := -.24+float(i)*.62
			structure.soft_box(Vector3(x,.835,-10.41),Vector3(.63,.13,.52),.036,
				stone.lightened(float(i%3+1)*.065),"stone")
		for z:float in [-9.98,-9.36,-8.74]:
			structure.soft_box(Vector3(5.00,.835,z),Vector3(.54,.13,.65),.036,
				stone.lightened(.12),"stone")
		# Accent material refers to ceramic inlay; original geometry, no photo
		# copied. Floor seating remains accessible, with no object to pick up.
		for i in 7:
			var x:=.0+float(i)*.70
			structure.box(Vector3(x,.66,-10.195),Vector3(.29,.10,.017),pigment,"matte")
			structure.box(Vector3(x,.66,-10.184),Vector3(.067,.061,.009),LINEN,"matte",Basis(Vector3.BACK,PI/4))
		_bench(furniture,body,Vector3(4.36,slab_y,-8.83),PI/2.0,pigment,2.46)
		for q:int in 2:
			_seat(node,home_id+"_court_"+str(q+1),Vector3(3.63,slab_y+.02,-9.43+q*1.20),PI/2.0,false)

func _guest_room(node: Node3D, furniture: RefCounted, body: StaticBody3D, data: Dictionary, accent: Color, seats: Array[Dictionary]) -> void:
	# This household hosts tea around two inward-facing benches instead of the
	# stock sofa. Leave a straight passage between the kitchen and east bedroom.
	var blue := accent.darkened(.18)
	var rust := Color("a55a42")
	var ochre := Color("d8b27d")
	_bench(furniture,body,Vector3(.10,0,-.48),0.0,blue,2.22)
	_bench(furniture,body,Vector3(2.61,0,-2.44),PI/2.0,blue,1.78)
	seats.append(_seat(node,str(data.id)+"_sofa_a",Vector3(.10,.02,-1.16),0.0,true))
	seats.append(_seat(node,str(data.id)+"_sofa_b",Vector3(1.90,.02,-2.44),PI/2.0,true))
	_table(furniture,body,Vector3(.42,0,-2.80),Vector3(1.20,.61,.90))
	# A narrow fitted storage chest under the glazed front wall, outside the
	# doorway-to-rooms path. Shelving and decorative crockery aren't pickups.
	_solid(furniture,body,Vector3(-.13,.38,-4.84),Vector3(1.67,.76,.54),WOOD,"cedar")
	furniture.box(Vector3(-.13,.742,-4.84),Vector3(1.71,.036,.58),DARK,"deck")
	for x: float in [-.51,.26]:
		furniture.box(Vector3(x,.40,-4.565),Vector3(.66,.49,.024),blue,"cedar")
		furniture.rod(Vector3(x-.075,.46,-4.535),Vector3(x+.075,.46,-4.535),.017,ochre,"metal",6)
	for z in [-2.56,-3.03]:
		furniture.rod(Vector3(.50,.613,z),Vector3(.50,.664,z),.089,LINEN,"matte",10,.058)
		furniture.rod(Vector3(.50,.664,z),Vector3(.50,.669,z),.065,accent,"matte",10)
	var kettle := Vector3(.18,.613,-2.80)
	furniture.rod(kettle,kettle+Vector3.UP*.19,.12,blue,"matte",14,.08)
	furniture.rod(kettle+Vector3.UP*.19,kettle+Vector3.UP*.24,.08,ochre,"matte",12,.038)
	furniture.beam(kettle+Vector3(-.09,.095,0),kettle+Vector3(-.23,.21,0),.048,.05,blue)
	# Original woven geometry, batched by existing materials: not an imported
	# rug image. Cool cloth, warm edging and a low lamp mark the reception zone.
	furniture.box(Vector3(.76,.020,-2.26),Vector3(3.93,.018,3.62),blue)
	for end in [-1,1]:
		furniture.box(Vector3(.76,.032,-2.26+end*1.69),Vector3(3.78,.007,.10),ochre)
		furniture.box(Vector3(.76+end*1.84,.032,-2.26),Vector3(.10,.007,3.36),ochre)
	for x in [-.58,.08,.74,1.40,2.06]:
		for z in [-3.40,-2.29,-1.18]:
			var weave := Basis(Vector3.UP,PI/4.0)
			furniture.box(Vector3(x,.034,z),Vector3(.34,.007,.34),rust,"matte",weave)
			furniture.box(Vector3(x,.039,z),Vector3(.14,.007,.14),LINEN,"matte",weave)
	_lamp(node,furniture,Vector3(.62,2.52,-2.35))

func _fence(art: RefCounted, body: StaticBody3D, a: Vector3, b: Vector3) -> void:
	var direction := (b-a).normalized()
	var yaw := atan2(-direction.z,direction.x)
	var axis := Basis(Vector3.UP,yaw)
	var length := a.distance_to(b)
	for level in [.25,.72]:art.beam(a+Vector3.UP*level,b+Vector3.UP*level,.07,.08,WOOD,"cedar")
	for i in int(ceil(length/.36))+1:
		var at := a.lerp(b,float(i)/float(ceili(length/.36)))
		art.box(at+Vector3.UP*.47,Vector3(.095,.94,.065),WOOD,"cedar",axis)
		art.soft_box(at+Vector3.UP*.95,Vector3(.115,.08,.10),.025,DARK,"cedar",axis)
	Model.collider(body,(a+b)*.5+Vector3.UP*.48,Vector3(length,.96,.12),axis)

func _garden(node: Node3D, body: StaticBody3D, accent: Color, seed_index: int) -> void:
	var art := _art()
	var rear:=7.6 if site_id=="sarband" else 11.2
	for side in [-1,1]:
		_fence(art,body,Vector3(side*8.35,0,-11.7),Vector3(side*8.35,0,rear))
		_fence(art,body,Vector3(side*8.35,0,-11.7),Vector3(side*6.0,0,-11.7))
	_fence(art,body,Vector3(-8.35,0,rear),Vector3(8.35,0,rear))
	# A wide front opening leaves enough clearance for the owned SUV and people.
	for side in [-1,1]:
		for z in [-8.7,-3.3]:
			var x: float = side*7.0
			_solid(art,body,Vector3(x,.15,z),Vector3(1.35,.30,3.4),Color("ad9b7a"),"stone")
			art.box(Vector3(x,.31,z),Vector3(1.18,.025,3.20),Color("514531"))
			for plant in 10:
				var p := Vector3(x+sin(plant*4.1)*.38,.32,z-1.4+float(plant)*.29)
				for leaf in 4:
					var heading := Vector3(cos(leaf*1.7+plant),.5,sin(leaf*1.7+plant))
					art.beam(p,p+heading*.34,.06,.035,Color("4c6c38"))
				if plant%3==0:art.rod(p+Vector3.UP*.20,p+Vector3.UP*.27,.058,accent,"matte",7,.04)
	# Pedestrian route is flush, with irregular paving joints around the porch.
	art.box(Vector3(-3.6,.010,-9.48),Vector3(2.2,.018,4.6),Color("b8b49e"),"stone")
	for k in 6:art.box(Vector3(-3.6,.021,-7.5-k*.68),Vector3(2.2,.004,.014),Color("8e8b79"))
	art.finish(node,"Боғча деворча ва сангфарш",62.0)
	# Keep the full branch envelope beyond the rear wall/roof, not just the trunk.
	var tree_z:=5.8 if site_id=="sarband" else 9.5
	var placements := [Transform3D(Basis(Vector3.UP,seed_index)*(.60 if site_id=="sarband" else .90),Vector3(-7.0,0,tree_z)),Transform3D(Basis(Vector3.UP,1.7+seed_index)*(.58 if site_id=="sarband" else .86),Vector3(7.0,0,tree_z))]
	for layer in 2:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _tree_meshes[layer]
		instances.instance_count = placements.size()
		for i in placements.size():instances.set_instance_transform(i,placements[i])
		var visual := MultiMeshInstance3D.new()
		visual.name = "VillageTreeBark" if layer==0 else "VillageTreeLeaves"
		visual.multimesh = instances
		visual.material_override = _bark_material if layer==0 else _leaf_material
		visual.visibility_range_end = 76
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if layer==1 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(visual)
	for p in placements:Model.collider(body,p.origin+Vector3.UP*1.1,Vector3(.28,2.2,.28))
	var grass := MultiMesh.new();grass.transform_format=MultiMesh.TRANSFORM_3D;grass.use_custom_data=true;grass.mesh=_grass_mesh;grass.instance_count=64
	for i in 64:
		var side := -1.0 if i<32 else 1.0
		var p := Vector3(side*(7.65+sin(i*1.7)*.19),.01,-10.5+float(i%32)*.53)
		grass.set_instance_transform(i,Transform3D(Basis(Vector3.UP,i*2.39)*.72,p))
		grass.set_instance_custom_data(i,Color(float(i%7)/7,.35,0,1))
	var patch := MultiMeshInstance3D.new();patch.name="GardenGroundcover";patch.multimesh=grass;patch.material_override=_grass_material;patch.visibility_range_end=36
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.add_child(patch)

func _build_teahouse() -> void:
	var node := _root("VillageTeahouse",community_center)
	var body := StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	var shell := _art();var furniture := _art();var glass := _art()
	var accent := Color("47726c")
	_shell(node,shell,glass,body,accent)
	Model.sign_text(node,Vector3(0,2.55,-5.34),service_name,.27,DARK)
	# Several accessible tables share a central1.6m aisle and the same entrance.
	for table in 3:
		var z := -3.1+table*3.0
		_table(furniture,body,Vector3(2.3,0,z),Vector3(2.1,.60,.78))
		_bench(furniture,body,Vector3(2.3,0,z+1.49),0,accent,2.5)
		for seat in 2:community_seats.append(_seat(node,("" if site_id=="sarband" else site_id+"_")+"tea_%d_%d"%[table,seat],Vector3(1.68+seat*1.24,.02,z+.78),0,true))
		for cup in 3:furniture.rod(Vector3(1.8+cup*.38,.61,z),Vector3(1.8+cup*.38,.72,z),.055,LINEN,"matte",10,.075)
		furniture.rod(Vector3(2.8,.61,z),Vector3(2.8,.87,z),.12,accent,"matte",12,.075)
		_lamp(node,furniture,Vector3(2.3,2.45,z))
	_bench(furniture,body,Vector3(2.1,0,-5.75),0,accent,3.8)
	for i in 3:community_seats.append(_seat(node,("" if site_id=="sarband" else site_id+"_")+"tea_porch_%d"%i,Vector3(.85+i*1.25,.02,-6.48),0,false))
	_solid(furniture,body,Vector3(-4.9,.52,2.8),Vector3(1.20,1.04,3.3),WOOD,"cedar")
	furniture.box(Vector3(-4.9,1.08,2.8),Vector3(1.3,.08,3.4),Color("c5bea7"),"stone")
	for shelf in 3:
		furniture.box(Vector3(-5.75,1.25+shelf*.42,2.8),Vector3(.25,.06,3.0),DARK,"cedar")
		for cup in 8:furniture.rod(Vector3(-5.65,1.28+shelf*.42,1.55+cup*.33),Vector3(-5.65,1.40+shelf*.42,1.55+cup*.33),.055,LINEN,"matte",8,.075)
	# Outdoor courtyard benches face the common path, outside the parking plots.
	for index in 2:
		var x := -2.0+index*4.2
		_bench(furniture,body,Vector3(x,0,-10.1),PI,accent,2.6)
		for j in 2:community_seats.append(_seat(node,("" if site_id=="sarband" else site_id+"_")+"tea_yard_%d_%d"%[index,j],Vector3(x-.62+j*1.24,.02,-9.38),PI,false))
	service_counter=node.to_global(Vector3(-3.8,.02,2.8))
	service_staff=node.to_global(Vector3(-4.0,.02,4.55))
	_service_details(node,furniture,body)
	shell.finish(node,"Чойхона айвон ва бом",182)
	furniture.finish(node,"Мизу курсӣ ва чойник",28)
	glass.finish(node,"Шишаи чойхона",58,false)
	_garden(node,body,accent,3)
	walk_points.append(node.to_global(Vector3(-3.6,.02,-8.9)))
	walk_points.append(node.to_global(Vector3(-1.0,.02,-3.0)))

func _service_details(node: Node3D, art: RefCounted, body: StaticBody3D) -> void:
	if service_kind=="bakery":
		# A clay tandoor with a recessed mouth, stand, kneading board and bread rack.
		Model.collider(body,Vector3(-4.8,.55,-2.0),Vector3(1.45,1.10,1.45))
		art.rod(Vector3(-4.8,.12,-2.0),Vector3(-4.8,.98,-2.0),.73,Color("a96d45"),"matte",20,.59)
		art.rod(Vector3(-4.8,.985,-2.0),Vector3(-4.8,1.01,-2.0),.43,Color("39261e"),"matte",20)
		art.rod(Vector3(-4.8,1.012,-2.0),Vector3(-4.8,1.025,-2.0),.29,Color("191713"),"matte",20)
		for shelf in 3:
			art.box(Vector3(-5.15,.65+shelf*.43,0),Vector3(1.22,.06,1.25),WOOD,"cedar")
			for bread in 3:
				var at:=Vector3(-5.15,.72+shelf*.43,-.42+float(bread)*.42)
				art.rod(at,at+Vector3.UP*.06,.18,Color("c78e48"),"matte",18,.16)
				art.rod(at+Vector3.UP*.061,at+Vector3.UP*.068,.07,Color("976634"),"matte",12)
		art.rod(Vector3(-5.0,1.13,2.8),Vector3(-4.3,1.13,2.8),.04,Color("b28c55"),"cedar",10)
	elif service_kind=="workshop":
		# A useful village maintenance counter; tools are fixed scenery, never advertised pickups.
		for row in 3:
			for i in 5:
				var p:=Vector3(-5.76,1.25+row*.32,-2.3+i*.38)
				art.rod(p,p+Vector3.UP*.21,.026,Color("89999b"),"metal",8)
				art.box(p+Vector3.UP*.23,Vector3(.035,.06,.12),Color("b0b9b5"),"metal")
		for i in 3:
			var p:=Vector3(-4.95,.18+float(i)*.20,-3.25)
			art.rod(p,p+Vector3.UP*.18,.46,Color("22282a"),"rubber",20)
			art.rod(p+Vector3.UP*.181,p+Vector3.UP*.185,.23,Color("484d4a"),"metal",16)
		Model.collider(body,Vector3(-4.95,.40,-3.25),Vector3(.95,.80,.95))
		art.box(Vector3(-4.9,1.15,2.6),Vector3(.55,.17,.32),Color("41646b"),"metal")

func diagnostics() -> Dictionary:
	var meshes := find_children("*","MeshInstance3D",true,false)
	var surfaces := 0
	for mesh in meshes:
		if mesh.mesh != null:surfaces += mesh.mesh.get_surface_count()
	return {"homes":homes.size(),"beds":homes.reduce(func(total,home):return total+home.beds.size(),0),"community_seats":community_seats.size(),"doors":doors.size(),"owned_vehicles":vehicles.size(),"lights":lights.size(),"active_lights":lights.filter(func(light):return light.visible).size(),"mesh_instances_including_cars":meshes.size(),"material_surfaces_including_cars":surfaces,"tree_instances":8,"grass_instances":256,"nav_region":str(nav_region)}
