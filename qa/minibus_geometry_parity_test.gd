extends SceneTree
const Data=preload("res://game/minibus_geometry_data.gd")
const Coach=preload("res://game/minibus_art.gd")
const Warmup=preload("res://game/minibus_geometry_warmup.gd")
const Minibus=preload("res://game/passenger_minibus.gd")
var failure:Array[String]=[]
var checks:=0

func _initialize()->void:_run.call_deferred()

func _expect(ok:bool,detail:String)->void:
	checks+=1
	if not ok:failure.append(detail)

func _geometry(geo:MeshInstance3D)->Array:
	var result:Array=[]
	for j in geo.mesh.get_surface_count():
		var m:=geo.get_surface_override_material(j)
		if m==null:m=geo.mesh.surface_get_material(j)
		var material:Dictionary={}
		for prop in m.get_property_list():
			var name:String=prop.name
			if (int(prop.usage)&PROPERTY_USAGE_STORAGE)==0 or name in ["resource_path","resource_scene_unique_id"]:continue
			var value:Variant=m.get(name)
			material[name]=value.resource_path if value is Resource else value
		result.append([geo.mesh.surface_get_primitive_type(j),geo.mesh.surface_get_name(j),
			geo.mesh.surface_get_format(j),var_to_bytes(geo.mesh.surface_get_arrays(j)),material])
	return result

func _nodes(node:Node3D)->Array:
	var found:Array=[]
	for child:Node3D in node.get_children():
		var label:=str(child.name)
		if label.begins_with("@"):label="#"+str(child.get_index())
		var row:Array=[label,child.get_class(),child.transform,child.visible]
		if child is MeshInstance3D:
			row.append_array([child.cast_shadow,child.visibility_range_begin,child.visibility_range_end,
				child.visibility_range_begin_margin,child.visibility_range_end_margin,child.visibility_range_fade_mode,
				_geometry(child)])
		row.append(_nodes(child))
		found.append(row)
	return found

func _run()->void:
	_expect(Data.decode(var_to_bytes({"kind":"unlisted","arrays":[]})).is_empty(),"unlisted materials rejected")
	_expect(Data.decode(var_to_bytes({"kind":"paint","arrays":[]})).is_empty(),"malformed arrays rejected")
	var tri:Array=[]
	tri.resize(Mesh.ARRAY_MAX)
	tri[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.FORWARD])
	tri[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP])
	tri[Mesh.ARRAY_COLOR]=PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
	tri[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.UP])
	tri[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2])
	tri[Mesh.ARRAY_TANGENT]=PackedFloat32Array([1,0,0,-1,1,0,0,-1,1,0,0,-1])
	_expect(Data.decode(var_to_bytes({"kind":"paint","arrays":tri})).get("arrays",[])==tri,
		"official four-component tangent data preserved bit-for-bit")
	tri[Mesh.ARRAY_TANGENT]=PackedFloat32Array([1,0,0,-1])
	_expect(Data.decode(var_to_bytes({"kind":"paint","arrays":tri})).is_empty(),"truncated tangent array rejected")
	_expect(Data.packet_index(Resource.new()).is_empty(),"absent header rejected")
	var depot:=Warmup.new()
	_expect(depot.finished().is_empty(),"never expose partially prepared art")
	for frame in 150:
		depot.step(frame)
		var count_before:int=depot.diagnostic().steps
		depot.step(frame)
		_expect(depot.diagnostic().steps==count_before,"only one work unit per frame")
		if depot.diagnostic().state in ["ready","original"]:break
		_expect(depot.finished().is_empty(),"resource not published before fully prepared")
	_expect(depot.diagnostic().state=="ready","verified recipe must finish")
	var reference:=Minibus.new()
	var warmed:=Minibus.new()
	var second:=Minibus.new()
	var rejected:=Minibus.new()
	warmed.set_meta(Warmup.META,depot.finished())
	second.set_meta(Warmup.META,depot.finished())
	rejected.set_meta(Warmup.META,{"shell":depot.finished().get("shell")})
	Coach.new().build(reference,Data.PAINT)
	Coach.new().build(rejected,Data.PAINT)
	Coach.new().build(warmed,Data.PAINT)
	Coach.new().build(second,Data.PAINT)
	_expect(not rejected.has_meta("orom_rohbalad_white_used") and _nodes(rejected)==_nodes(reference),
		"incomplete cache falls back to exact original assembly")
	_expect(warmed.get_meta("orom_rohbalad_white_used",false) and _nodes(warmed)==_nodes(reference),
		"every indexed mesh array, effective material, assembly and transform stays exact")
	if warmed.get_meta("orom_rohbalad_white_used",false) and second.get_meta("orom_rohbalad_white_used",false):
		var a:=warmed.get_node("RohbaladArt/DoorFL/MovingDoor") as MeshInstance3D
		var b:=second.get_node("RohbaladArt/DoorFL/MovingDoor") as MeshInstance3D
		var original:=b.transform
		a.position.x+=.2
		_expect(a!=b and a.mesh==b.mesh and b.transform==original,"articulation isolated, mesh reused")
	for van in [reference,warmed,second,rejected]:van.free()
	print("OROM_MINIBUS_GEOMETRY_PARITY ",JSON.stringify({"checks":checks,"failure":failure,
		"bake_bytes":FileAccess.get_size(Data.FILE),"scheduler":depot.diagnostic()}))
	quit(0 if failure.is_empty() else 1)
