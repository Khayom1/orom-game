extends RefCounted
## Fixed CPU geometry schema for one factory finish. No node, material,
## mesh, scene or script is accepted as payload.
const FILE:="res://assets/rural_vehicle/minibus_geometry/rohbalad_white.res"
const SCHEMA:=1
const PAINT:=Color("e9e7df")
const MAX_FILE:=256*1024
const MAX_SURFACE:=384*1024
const MAX_RAW:=2304*1024
const MAX_VERTS:=8192
const MAX_INDICES:=24576
const MAX_SURFACES_PER_PART:=4
const PARTS:=["shell","glass","cabin","steering","wiper_l","wiper_r","front_lamps","rear_lamps",
	"door_fl","door_fr","door_rl","door_rr","hood","tailgate","wheel"]
const KINDS:=["matte","paint","glass","reflector","stop"]
const DOORS:=["door_fl","door_fr","door_rl","door_rr"]

static func decode(bytes:PackedByteArray)->Dictionary:
	if bytes.is_empty() or bytes.size()>MAX_SURFACE:return {}
	# bytes_to_var does not decode objects. Validate only the known schema
	# before any decoded value may reach the rendering server.
	var value:Variant=bytes_to_var(bytes)
	if not value is Dictionary or value.size()!=2:return {}
	if not value.get("kind") is String or value.kind not in KINDS:return {}
	if not value.get("arrays") is Array:return {}
	var arrays:Array=value.arrays
	if arrays.size()!=Mesh.ARRAY_MAX:return {}
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or \
			not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array or \
			not arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array or \
			not arrays[Mesh.ARRAY_COLOR] is PackedColorArray or \
			not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array or \
			not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:return {}
	var n:int=arrays[Mesh.ARRAY_VERTEX].size()
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	if n<3 or n>MAX_VERTS or arrays[Mesh.ARRAY_NORMAL].size()!=n \
			or arrays[Mesh.ARRAY_TANGENT].size()!=4*n or arrays[Mesh.ARRAY_COLOR].size()!=n \
			or arrays[Mesh.ARRAY_TEX_UV].size()!=n \
			or indices.size()<3 or indices.size()>MAX_INDICES or indices.size()%3!=0:return {}
	for i in Mesh.ARRAY_MAX:
		if i not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX] \
				and arrays[i]!=null:return {}
	for point:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if not point.is_finite() or point.length_squared()>64.0:return {}
	for normal:Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		if not normal.is_finite():return {}
	for tangent:float in arrays[Mesh.ARRAY_TANGENT]:
		if not is_finite(tangent):return {}
	for v:int in indices:
		if v<0 or v>=n:return {}
	return value

static func packet_index(resource:Resource)->Dictionary:
	if resource==null or resource.get_class()!="Resource" or resource.get_script()!=null \
			or resource.get_meta("schema",0)!=SCHEMA or resource.get_meta("paint","")!=PAINT.to_html(false):return {}
	var parts:Variant=resource.get_meta("parts",null)
	if not parts is Dictionary or parts.size()!=PARTS.size():return {}
	var size:=0
	for part:String in PARTS:
		var batches:Variant=parts.get(part)
		if not batches is Array or batches.is_empty() or batches.size()>MAX_SURFACES_PER_PART:return {}
		for bytes in batches:
			if not bytes is PackedByteArray or bytes.is_empty() or bytes.size()>MAX_SURFACE:return {}
			size+=bytes.size()
			if size>MAX_RAW:return {}
	return parts
