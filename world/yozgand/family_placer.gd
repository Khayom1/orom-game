extends Node3D
## Data-driven intact family houses. Inputs are game adaptation, not real-world resident records.
## Local X = east, Z = south, Y = metres relative to terrain datum. Manifest is prevalidated
## atomically: unknown addresses, missing files and repeated footprint IDs cannot half-mount.
const CATALOG := preload("res://world/yozgand/family_catalog.json")
const HOUSE_PLASTER := preload("res://assets/yozgand_real/materials/native_house_plaster.gd")
var houses: Dictionary = {}
var replaced_ids: Dictionary = {}
var gates: Dictionary = {}
var last_error: String = ""

const BATCH_HOUSES := 4
const BATCH_SOFT_LIMIT_USEC := 55_000

func build(placements: Array, terrain_height: Callable, stagger_initial_mount := false) -> bool:
	last_error = ""
	if not houses.is_empty(): return _fail("Already mounted")
	if not terrain_height.is_valid(): return _fail("Missing terrain sampler")
	if placements.size() != 20: return _fail("Expected exactly twenty planned households")
	var by_address := {}
	for item in CATALOG.data.households:
		by_address[int(item.address)] = item
	var pending := []
	var seen := {}
	var footprints := {}
	var batch := 0
	var batch_started := Time.get_ticks_usec() if stagger_initial_mount else 0
	for entry in placements:
		if not entry is Dictionary or not entry.has_all(["address","source_id","origin_xz","yaw_deg"]):
			return _fail("Incomplete placement")
		var address := int(entry.address)
		var source := str(entry.source_id)
		if not by_address.has(address) or seen.has(address) or source.is_empty() or footprints.has(source):
			return _fail("Unknown or duplicate household / source")
		var xz:Variant = entry.origin_xz
		if not xz is Array or xz.size()!=2: return _fail("Invalid origin")
		var x := float(xz[0]); var z := float(xz[1]); var yaw := deg_to_rad(float(entry.yaw_deg))
		if not is_finite(x) or not is_finite(z) or not is_finite(yaw): return _fail("Nonfinite position")
		var ground := float(terrain_height.call(x,z))
		if not is_finite(ground): return _fail("Missing local elevation")
		var record:Dictionary = by_address[address]
		var scene := load(record.scene) as PackedScene
		if scene==null: return _fail("Unable to load " + str(record.scene))
		pending.append([address,source,record,Vector3(x,ground,z),yaw,scene])
		seen[address]=true
		footprints[source]=true
		# Finish every preflight before the first visible house attaches.
		if stagger_initial_mount:
			batch += 1
			if pending.size() < placements.size() and (batch >= BATCH_HOUSES or Time.get_ticks_usec() - batch_started >= BATCH_SOFT_LIMIT_USEC):
				await get_tree().process_frame
				if not is_inside_tree() or is_queued_for_deletion(): return false
				batch = 0
				batch_started = Time.get_ticks_usec()
	batch = 0
	if stagger_initial_mount:
		await get_tree().process_frame
		if not is_inside_tree() or is_queued_for_deletion(): return false
		batch_started = Time.get_ticks_usec()
	for row in pending:
		var house:Node3D = row[5].instantiate()
		var r:Dictionary = row[2]
		house.name="Family_%d_%s" % [row[0],r.house_id]
		house.set_meta("orom_address",row[0]);house.set_meta("orom_authored_household",r.household_id)
		house.set_meta("orom_replaced_footprint",row[1]);house.set_meta("orom_floors",int(r.storeys))
		house.rotation.y=row[4]; house.position=row[3]; add_child(house)
		HOUSE_PLASTER.apply(house)
		preload("res://assets/yozgand_real/materials/regional_exterior_finish.gd").apply(house)
		var g: Array=r.gate_local_xyz
		gates[row[0]]=house.transform*Vector3(g[0],g[1],g[2])
		houses[row[0]]=house
		replaced_ids[row[1]]=true
		if stagger_initial_mount:
			batch += 1
			if houses.size() < pending.size() and (batch >= BATCH_HOUSES or Time.get_ticks_usec() - batch_started >= BATCH_SOFT_LIMIT_USEC):
				await get_tree().process_frame
				if not is_inside_tree() or is_queued_for_deletion(): return false
				batch = 0
				batch_started = Time.get_ticks_usec()
	return true

func _fail(message:String)->bool:
	last_error=message
	return false

## A single rendered and collidable compacted-earth mesh, joining realigned gates to public lanes.
## Terrain sampler must already include the graded pads used to place the 20 native scenes.
func make_approaches(placements:Array, height_at:Callable)->bool:
	if houses.size()!=20 or get_node_or_null("StreetGateWalks")!=null or not height_at.is_valid(): return false
	var vertices := PackedVector3Array()
	var coords := PackedVector2Array()
	var widths := PackedVector2Array()
	for site in placements:
		if not site.has("gate_xz") or not site.has("road_join_xz"): return false
		var address:=int(site.address);var entry:Vector3=gates[address]
		var start:=Vector2(site.road_join_xz[0],site.road_join_xz[1])
		var gate:=Vector2(entry.x,entry.z)
		var dir:Vector2=(gate-start).normalized()
		var len:float=start.distance_to(gate)
		if len < .48 or len>22: return false
		var side:Vector2=dir.orthogonal()*.69
		var end:Vector2=gate+dir*.10
		# Start 30cm inside road; endpoint is a native threshold, not a whole-yard flat overlay.
		start-=dir*.30
		var sections:=maxi(2,ceili(start.distance_to(end)/.45))
		var prev:Array=[]
		for seg in range(sections+1):
			var u:=float(seg)/sections;var mid:=start.lerp(end,u);var band:Array=[]
			var mix_w:=smoothstep(0.,1.,1.-minf(1.,mid.distance_to(end)/minf(1.6,len)))
			for signum in [-1.,1.]:
				var p:Vector2=mid+side*float(signum)
				var y:=lerpf(float(height_at.call(p.x,p.y))+.022,entry.y+.011,mix_w)
				band.append(Vector3(p.x,y,p.y))
			if not prev.is_empty():
				# Godot clockwise winding viewed from +Y. Physics also collides on backfaces.
				vertices.append_array(PackedVector3Array([prev[0],prev[1],band[1],prev[0],band[1],band[0]]))
				# Geometry and collider are untouched. Lateral coordinates stay in metres
				# so the lanes and compacted walks can share one mipmapped material.
				var y0:=start.distance_to(end)*float(seg-1)/sections
				var y1:=start.distance_to(end)*float(seg)/sections
				coords.append_array(PackedVector2Array([Vector2(-.69,y0),Vector2(.69,y0),Vector2(.69,y1),Vector2(-.69,y0),Vector2(.69,y1),Vector2(-.69,y1)]))
			prev=band
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices
	var ns:=PackedVector3Array();ns.resize(vertices.size());ns.fill(Vector3.UP);arrays[Mesh.ARRAY_NORMAL]=ns
	widths.resize(vertices.size());widths.fill(Vector2(.36,.69));arrays[Mesh.ARRAY_TEX_UV]=coords;arrays[Mesh.ARRAY_TEX_UV2]=widths
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=ShaderMaterial.new();mat.shader=preload("res://assets/yozgand_real/streets_surface.gdshader");mat.set_shader_parameter("aggregate_tile",preload("res://assets/yozgand_real/road_aggregate.webp"))
	mat.set_shader_parameter("dirt_study",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
	mat.set_shader_parameter("dirt_study_ready",true)
	mesh.surface_set_material(0,mat)
	var renderer:=MeshInstance3D.new();renderer.name="StreetGateWalks";renderer.mesh=mesh;add_child(renderer)
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(vertices)
	var col:=CollisionShape3D.new();col.shape=shape;var body:=StaticBody3D.new();body.name="GateWalkCollision";renderer.add_child(body);body.add_child(col)
	return true

## Optional local-player optimization: keep distant art visible while removing family physics
## via native CollisionObject3D.DISABLE_MODE_REMOVE. Hysteresis avoids gate-boundary churn.
## Call on player spawn and after each ~8m of walking; not inside a physics query callback.
var _sleeping:Dictionary={}
# At most two remote players, limited to the four houses with shared moving geometry.
var room_opening_focus:Array[Vector2]=[]
func set_collision_focus(x:float,z:float,wake_radius_m:float=86.0,sleep_radius_m:float=104.0)->int:
	var wake:=maxf(wake_radius_m,35.0)
	var sleep:=maxf(sleep_radius_m,wake+4.0)
	var focus:=Vector2(x,z)
	for address in houses:
		var n:Node3D=houses[address]
		var span:=focus.distance_to(Vector2(n.position.x,n.position.z))
		if address in [121,122,123,130]:
			for at:Vector2 in room_opening_focus:
				span=minf(span,at.distance_to(Vector2(n.position.x,n.position.z)))
		if _sleeping.has(address):
			if span < wake:
				n.process_mode = Node.PROCESS_MODE_INHERIT
				_sleeping.erase(address)
		elif span > sleep:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			_sleeping[address]=true
	return houses.size()-_sleeping.size()

func clear_collision_focus()->void:
	for address in _sleeping:
		houses[address].process_mode=Node.PROCESS_MODE_INHERIT
	_sleeping.clear()
