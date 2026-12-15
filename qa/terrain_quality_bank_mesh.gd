extends SceneTree
## Additive native mesh contract. The original rural_banks_test stays unchanged.
## This does not establish shader execution, appearance, gameplay or phone cost.
const Meshes=preload("res://game/terrain_quality_bank_meshes.gd")
var checks:Array[Dictionary]=[]
var observations:Dictionary={}

func _initialize() -> void:run.call_deferred()

func check(ok:bool,label:String,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))

func inspect_mesh(label:String,mesh:ArrayMesh,expected_triangles:int) -> void:
	var single:=mesh!=null and mesh.get_surface_count()==1
	check(single,label+" remains one native mesh surface")
	if not single:return
	var arrays:Array=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var payload_ok:=vertices.size()==expected_triangles*3 and normals.size()==vertices.size() and colors.size()==vertices.size() and uv.size()==vertices.size()
	check(payload_ok,label+" retains original triangle and attribute counts",{"vertices":vertices.size(),"triangles":vertices.size()/3,"normals":normals.size(),"colors":colors.size(),"uv":uv.size()})
	if not payload_ok:return
	check(arrays[Mesh.ARRAY_INDEX]==null or arrays[Mesh.ARRAY_INDEX].is_empty(),label+" does not add an index buffer")
	var finite:=true;var unit_normals:=true;var valid_color:=true;var valid_uv:=true
	for i in vertices.size():
		finite=finite and vertices[i].is_finite() and normals[i].is_finite() and uv[i].is_finite()
		unit_normals=unit_normals and absf(normals[i].length()-1.0)<.002
		for component in [colors[i].r,colors[i].g,colors[i].b,colors[i].a]:valid_color=valid_color and is_finite(component) and component>=0 and component<=1
		valid_uv=valid_uv and uv[i].x>=0 and uv[i].x<=1
	check(finite and unit_normals and valid_color and valid_uv,label+" contains finite bounded attributes and unit normals")
	var minimum_area:=INF;var winding_ok:=true
	for face in expected_triangles:
		var i:=face*3
		var cross:Vector3=(vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i])
		minimum_area=minf(minimum_area,cross.length()*.5)
		winding_ok=winding_ok and cross.normalized().dot(normals[i])>.998
	check(minimum_area>1e-10 and winding_ok,label+" has nondegenerate clockwise faces",{"minimum_triangle_area_m2":minimum_area})
	var bounds:=mesh.get_aabb()
	observations[label]={"vertices":vertices.size(),"triangles":expected_triangles,"surfaces":mesh.get_surface_count(),"format":mesh.surface_get_format(0),"aabb_position":str(bounds.position),"aabb_size":str(bounds.size),"minimum_triangle_area_m2":minimum_area}
	if label=="rushes":
		var roots:=0;var heads:=0;var root_pin:=true;var head_tag:=true;var semantic_range:=true
		for i in vertices.size():
			if absf(vertices[i].y)<.000001:
				roots+=1;root_pin=root_pin and uv[i].y==0.0
			if uv[i].y>1.5:
				heads+=1;head_tag=head_tag and uv[i].y==3.0 and vertices[i].y>.70
			semantic_range=semantic_range and ((uv[i].y>=0 and uv[i].y<=1) or uv[i].y==3.0)
		check(roots==39 and root_pin,"Every leaf and stem root carries exact zero displacement weight",roots)
		check(heads==60 and head_tag,"All twenty seed-head triangles carry one rigid, color-independent UV tag",heads)
		check(semantic_range,"No intermediate tag can interpolate between a blade and seed head")
		check(bounds.position.y>=-.000001 and bounds.end.y<=.921 and maxf(absf(bounds.position.x),absf(bounds.end.x))<.40 and maxf(absf(bounds.position.z),absf(bounds.end.z))<.40,"Rushes retain the original local height and bounded cluster footprint",str(bounds))
	else:
		check(bounds.position.y<-.02 and bounds.end.y<.12 and bounds.position.x>-.30 and bounds.end.x<.36 and bounds.position.z>-.18 and bounds.end.z<.24,"Cobbles retain embedded bases and a small local footprint",str(bounds))
	var replay:ArrayMesh=Meshes.reeds() if label=="rushes" else Meshes.pebbles()
	check(var_to_bytes(arrays)==var_to_bytes(replay.surface_get_arrays(0)),label+" regenerates identical native geometry without a random generator")

func run() -> void:
	inspect_mesh("rushes",Meshes.reeds(),82)
	inspect_mesh("pebbles",Meshes.pebbles(),96)
	var output:=""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):output=argument.trim_prefix("--output=")
	if output.is_empty() or FileAccess.file_exists(output):
		push_error("A fresh --output absolute report path is required; existing evidence is preserved")
		quit(2);return
	var passed:=checks.all(func(row):return row.passed)
	var report:={"passed":passed,"checks":checks,"meshes":observations,"engine":Engine.get_version_info().string,"physical_A35":false,"shader_executed":false,"scope":"Actual generated mesh arrays, semantics, bounds and deterministic payload only. Native/render/gameplay/cost acceptance is separate."}
	var file:=FileAccess.open(output,FileAccess.WRITE)
	if file==null:push_error("Cannot create evidence report: "+output);quit(2);return
	file.store_string(JSON.stringify(report,"\t"));file.flush();file.close()
	print("OROM_TERRAIN_QUALITY_BANK_MESH_"+("OK " if passed else "FAILED ")+str(checks.size()))
	quit(0 if passed else 1)
