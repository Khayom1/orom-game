extends Node3D
## Background along the actual mapped route. Source candidate roofs, crops
## and historical canopy are representational and not verified properties.
const EXTERIORS := preload("res://assets/yozgand_real/exterior_kit.gd")
const STREETS := preload("res://assets/yozgand_real/streets.gd")
const LANDSCAPE := preload("res://game/yozgand/corridor_landscape.gd")
const CELL := 240.0
const LOAD := 280.0
const UNLOAD := 390.0
const CAP := 6
var route: Node3D
var bins: Dictionary = {}
var active: Dictionary = {}
# At most two fully detached native background bins. Existing physical
# shell children leave the PhysicsServer world when the bin is detached.
const BIN_REUSE_LIMIT:=2
var bin_reuse:Dictionary={}
var bin_builds:=0
var bin_reused:=0
var admitted := 0
var crops := 0
var groves := 0
var _tree_mesh: Mesh
var _last := Vector3.INF
var _ground_layer: Node3D
var landscape: Node3D
var country_verges:Node3D
var dressed := true
const WOOD := preload("res://game/yozgand/solid_landscape.gd")
var _wood_enabled := false
var _wood: Node3D
var _wood_registered := {}
var _wood_last := Vector2i(2147483647,2147483647)

func install_solo_road_wood() -> void:
	_wood_enabled = true
	if not dressed or is_instance_valid(_wood): return
	_wood = WOOD.new()
	_wood.name = "NearRoadTreeCores"
	add_child(_wood)
	_wood_registered.clear()
	_wood_last = Vector2i(2147483647,2147483647)
	if _last.is_finite(): _update_road_wood(_last)

func _update_road_wood(at: Vector3) -> void:
	if not is_instance_valid(_wood): return
	var k := Vector2i(floori(at.x/WOOD.TILE),floori(at.z/WOOD.TILE))
	if _wood_last == k: return
	_wood_last = k
	# The stem index streams a 3×3 neighbourhood of 32 m tiles. Art uses
	# 82 m cells. Expand their search by a metre for the offset bark centres.
	var lo := (Vector2(k)-Vector2.ONE)*WOOD.TILE-Vector2.ONE
	var hi := (Vector2(k)+Vector2.ONE*2.)*WOOD.TILE+Vector2.ONE
	for layer_id in 2:
		var layer:Node3D=landscape if layer_id==0 else country_verges
		if not is_instance_valid(layer):continue
		for x in range(floori(lo.x/LANDSCAPE.CELL),floori(hi.x/LANDSCAPE.CELL)+1):
			for z in range(floori(lo.y/LANDSCAPE.CELL),floori(hi.y/LANDSCAPE.CELL)+1):
				var src := Vector2i(x,z)
				var key:=Vector3i(src.x,src.y,layer_id)
				if _wood_registered.has(key) or not layer.spots.has(src): continue
				_wood_registered[key] = true
				var center: Vector2 = layer._center(src)
				for kind in 2: # orchard or upright poplar; never grass, scrub or crop rows
					var records: Array = layer.spots[src][kind]
					if records.is_empty(): continue
					var authored: Dictionary = layer._instance_payload(src,kind,records)
					for pose: Transform3D in authored.transforms:
						pose.origin += Vector3(center.x,0.,center.y)
						# Lower fork and root follow the same source mesh as the
						# near tree; leave tapered branchlets and the crown passable.
						_wood.record_tree(pose,2 if kind==0 else 0,.14 if kind==0 else .10)
	_wood.update_focus(at)


func setup(data: Dictionary, corridor: Node3D) -> void:
	route = corridor
	var fields: Array = []
	for row in data["building_candidates"]:
		var p := Vector2(row.center[0], row.center[1])
		var drift: Vector3 = route.nearest(p)
		if not drift.is_finite() or drift.z > 85.3:
			continue
		var id := str(row.id)
		var k := floori(drift.x / CELL)
		_bin(k)["buildings"].append({
			"id": id, "footprint": row.footprint, "kind": "outbuilding" if float(row.area_m2) < 50.0 else "dwelling",
			"floors": 2 if float(row.area_m2) > 110.0 and posmod(id.hash(),13)==0 else 1, "seed":id.hash()
		})
		admitted += 1
	for row in data["polygon_features"]:
		if row.rings.is_empty():
			continue
		if row.kind == "farmland":
			fields.append({"id": row.id, "kind": row.kind, "polygon": row.rings[0]})
			crops += 1
		elif "tree" in str(row.kind):
			_tree_area(row.rings, str(row.id))
			groves += 1
	if not fields.is_empty(): _build_mapped_fields(fields)
	landscape=LANDSCAPE.new();landscape.name="SourceBoundCorridorLandscape"
	add_child(landscape);landscape.setup(route)
	# Historical silhouettes used an opaque pointed solid, even at road
	# distance. Keep all original stems, scale to their old 6.4m height,
	# but use the same real leaf cards/branch geometry as authored poplars.
	_tree_mesh=landscape.near_mesh[1]
	route.set_meadow_shrub(landscape.shrub_mesh)
	if not route.scenic_verges.is_empty():
		country_verges=LANDSCAPE.new()
		country_verges.name="ExtendedCountryRoadVerge"
		country_verges.resident_cap=20
		add_child(country_verges)
		country_verges.setup(route,route.scenic_verges,landscape)
 
# One input record may have several neighbouring pieces. Keep every piece of
# each original record together. Only split two disjoint envelopes: if future
# data can overlap, keep the original single draw and its depth ordering.
func _field_groups(fields: Array) -> Array:
	var records := {}
	var extents := {}
	for row: Dictionary in fields:
		var id := String(row.id)
		var boundary := id.rfind(":")
		if boundary < 1 or row.polygon.is_empty(): return [fields]
		var source := id.left(boundary)
		if not records.has(source):
			records[source] = []
			if records.size()>2: return [fields]
		records[source].append(row)
		for point: Array in row.polygon:
			var p := Vector2(float(point[0]),float(point[1]))
			if not p.is_finite(): return [fields]
			extents[source] = extents[source].expand(p) if extents.has(source) else Rect2(p,Vector2.ZERO)
	var boxes := extents.values()
	# The half-millimetre guard covers the inherited field clipping precision;
	# no shared edge from two batches is allowed to change render ordering.
	if boxes.size()!=2 or boxes[0].grow(.001).intersects(boxes[1],true): return [fields]
	return records.values()

func _build_mapped_fields(fields: Array) -> void:
	var groups := _field_groups(fields)
	if groups.size()!=2:
		_ground_layer = STREETS.new()
		_ground_layer.name = "MappedFieldsOnly"
		add_child(_ground_layer)
		_ground_layer.build([],fields,_ground_y)
		return
	# Preserve identity transforms: actual shading uses native VERTEX/UV in
	# this space. Godot can cull each opaque field mesh in each active camera
	# independently. No update callback, visible flag or collider is added.
	_ground_layer=Node3D.new()
	_ground_layer.name="MappedFieldsOnly"
	add_child(_ground_layer)
	var mat: ShaderMaterial
	for i in groups.size():
		var batch:=STREETS.new()
		batch.name="FieldEnvelope%d"%i
		_ground_layer.add_child(batch)
		batch.build([],groups[i],_ground_y,{"shared_field_material":mat})
		if mat==null:
			var surface:=batch.get_node_or_null("RoadFieldSurface") as MeshInstance3D
			if surface!=null: mat=surface.mesh.surface_get_material(0) as ShaderMaterial

func _bin(k: int) -> Dictionary:
	if not bins.has(k):
		bins[k] = {"buildings":[], "trees":[]}
	return bins[k]

func _ground_y(x: float, z: float) -> float:
	return route.base_height(Vector2(x,z))

func update_focus(at: Vector3) -> void:
	if not is_instance_valid(route) or not at.is_finite() or at.distance_squared_to(_last)<64.0:
		return
	_last=at
	landscape.update_focus(at)
	if is_instance_valid(country_verges):country_verges.update_focus(at)
	_update_road_wood(at)
	var p := Vector2(at.x,at.z)
	var station: Vector3=route.nearest(p)
	if not station.is_finite() or station.z>160.0:
		_drop_all()
		return
	for key in active.keys():
		var s := (int(key)+.5)*CELL
		if absf(s-station.x)>UNLOAD:
			var n: Node3D = active[key]
			active.erase(key);_stash_bin(key,n)
	var wanted: Array = []
	for key in bins.keys():
		var s := (int(key)+.5)*CELL
		var gap := absf(s-station.x)
		if gap<=LOAD and not active.has(key):
			wanted.append([gap,key])
	wanted.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	for row in wanted:
		if active.size()>=CAP:
			break
		_mount(row[1])

func set_landscape_dressed(value:bool,at:Vector3)->void:
	if dressed==value:return
	dressed=value
	if _wood_enabled:
		if dressed:install_solo_road_wood()
		elif is_instance_valid(_wood):
			remove_child(_wood)
			_wood.queue_free()
			_wood=null
	_drop_all(false);_clear_bin_cache()
	landscape.set_enabled(dressed,at)
	if is_instance_valid(country_verges):country_verges.set_enabled(dressed,at)
	_last=Vector3.INF;update_focus(at)

func _stash_bin(k:int,n:Node3D)->void:
	remove_child(n);bin_reuse[k]=n
	while bin_reuse.size()>BIN_REUSE_LIMIT:
		var first:int=bin_reuse.keys()[0]
		var old:Node3D=bin_reuse[first]
		bin_reuse.erase(first);old.free()

func _clear_bin_cache()->void:
	for n:Node3D in bin_reuse.values():
		if is_instance_valid(n):n.free()
	bin_reuse.clear()

func _exit_tree()->void:
	_clear_bin_cache()

func _drop_all(remember:bool=true) -> void:
	for k:int in active.keys():
		var n:Node3D=active[k]
		if remember:_stash_bin(k,n)
		else:
			remove_child(n);n.queue_free()
	active.clear()

func _mount(k: int) -> void:
	if bin_reuse.has(k):
		var existing:Node3D=bin_reuse[k]
		bin_reuse.erase(k);add_child(existing);active[k]=existing;bin_reused+=1;return
	bin_builds+=1
	var parent := Node3D.new()
	parent.name="NearbyBackground%03d"%k
	add_child(parent)
	active[k]=parent
	var b: Dictionary=bins[k]
	if not b.buildings.is_empty():
		var ext: Node3D=EXTERIORS.new()
		ext.regional_architecture=true
		parent.add_child(ext)
		ext.build(b.buildings,_ground_y)
	var tree_spots:Array=[]
	for p:Vector2 in b.trees:
		if dressed and landscape.replaces_stock(route.nearest(p).x):continue
		tree_spots.append(p)
	if tree_spots.is_empty():return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=_tree_mesh
	mm.use_colors=true
	mm.instance_count=tree_spots.size()
	var stock_poses:Array[Transform3D]=[];var stock_colors:Array[Color]=[]
	for i in mm.instance_count:
		var p:Vector2=tree_spots[i]
		var seed:=posmod(roundi(p.x*79.+p.y*91.),31)
		var s:=(.72+float(seed)*.018)*(6.4/10.1)
		var basis:=Basis(Vector3.UP,float(seed)*.45).scaled(Vector3(s,s*1.06,s))
		var pose:=Transform3D(basis,Vector3(p.x,_ground_y(p.x,p.y),p.y))
		var tint:=Color(.73+seed*.008,.78+seed*.006,.73+seed*.006)
		mm.set_instance_transform(i,pose);mm.set_instance_color(i,tint)
		stock_poses.append(pose);stock_colors.append(tint)
	var canopy:=MultiMeshInstance3D.new()
	canopy.name="HistoricalCanopyStyle"
	canopy.multimesh=mm
	canopy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	canopy.visibility_range_end=100.0
	parent.add_child(canopy)
	var far_mesh:=MultiMesh.new()
	far_mesh.transform_format=MultiMesh.TRANSFORM_3D
	far_mesh.mesh=landscape.far_mesh[1];far_mesh.use_colors=true
	far_mesh.instance_count=mm.instance_count
	for i in mm.instance_count:
		far_mesh.set_instance_transform(i,stock_poses[i])
		far_mesh.set_instance_color(i,stock_colors[i])
	var distant:=MultiMeshInstance3D.new()
	distant.name="HistoricalLeafPortraits";distant.multimesh=far_mesh
	distant.visibility_range_begin=100.;distant.visibility_range_end=355.
	distant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(distant)

func _tree_area(rings: Array, id: String) -> void:
	var region:=PackedVector2Array()
	var bounds:=Rect2()
	for q in rings[0]:
		var p:=Vector2(q[0],q[1])
		bounds=Rect2(p,Vector2.ZERO) if region.is_empty() else bounds.expand(p)
		region.append(p)
	var rng:=RandomNumberGenerator.new()
	rng.seed=id.hash()
	var added:=0
	for z in range(ceili(bounds.position.y/8.5),floori(bounds.end.y/8.5)+1):
		for x in range(ceili(bounds.position.x/8.5),floori(bounds.end.x/8.5)+1):
			var p:=Vector2(x,z)*8.5+Vector2(rng.randf_range(-2.,2.),rng.randf_range(-2.,2.))
			if not Geometry2D.is_point_in_polygon(p,region):
				continue
			var hole:=false
			for i in range(1,rings.size()):
				var h:=PackedVector2Array()
				for q in rings[i]:h.append(Vector2(q[0],q[1]))
				if Geometry2D.is_point_in_polygon(p,h): hole=true;break
			var station: Vector3=route.nearest(p)
			if hole or not station.is_finite() or station.z<9.5:continue
			var trees:Array=_bin(floori(station.x/CELL))["trees"]
			if trees.size()>=76:continue
			trees.append(p)
			added+=1
			if added>=28:return
