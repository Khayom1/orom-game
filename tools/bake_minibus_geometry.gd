extends SceneTree
## Offline capture only: the original artist and material recipes are the source.
const Data=preload("res://game/minibus_geometry_data.gd")
const Coach=preload("res://game/minibus_art.gd")
const Minibus=preload("res://game/passenger_minibus.gd")

func _initialize()->void:_run.call_deferred()

func _run()->void:
	var out:=Data.FILE
	if "--comparison" in OS.get_cmdline_user_args():out="res://build/minibus_geometry_rebake/rohbalad_white.res"
	var host:=Minibus.new()
	var author:=Coach.new()
	author.build(host,Data.PAINT,true)
	var source:Dictionary=author.captured_meshes
	var parts:Dictionary={}
	var sizes:Array[Dictionary]=[]
	if source.size()!=Data.PARTS.size():
		host.free();_fail("Unexpected number of authored art batches");return
	for name:String in Data.PARTS:
		var mesh:=source.get(name) as ArrayMesh
		if mesh==null or mesh.get_blend_shape_count()!=0 or mesh.shadow_mesh!=null:
			host.free();_fail("Nonportable mesh in "+name);return
		var chunks:Array[PackedByteArray]=[]
		for i in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(i)!=Mesh.PRIMITIVE_TRIANGLES:
				host.free();_fail("Nontriangle mesh in "+name);return
			var arrays:Array=mesh.surface_get_arrays(i)
			var chunk:=var_to_bytes({"kind":mesh.surface_get_name(i),"arrays":arrays})
			var entry:={"part":name,"material":mesh.surface_get_name(i),"bytes":chunk.size(),
				"vertices":mesh.surface_get_array_len(i),"indices":mesh.surface_get_array_index_len(i),
				"tangents":arrays[Mesh.ARRAY_TANGENT].size() if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array else -1}
			if Data.decode(chunk).is_empty():
				host.free();_fail("Invalid original data "+JSON.stringify(entry));return
			sizes.append(entry)
			chunks.append(chunk)
		parts[name]=chunks
	host.free()
	var bundle:=Resource.new()
	bundle.resource_scene_unique_id="orom_rohbalad_white_cpu_geometry"
	bundle.set_meta("schema",Data.SCHEMA)
	bundle.set_meta("paint",Data.PAINT.to_html(false))
	bundle.set_meta("parts",parts)
	if Data.packet_index(bundle).is_empty():
		_fail("Plain geometry package bounds exceeded");return
	if DirAccess.make_dir_recursive_absolute(out.get_base_dir())!=OK \
			or ResourceSaver.save(bundle,out,ResourceSaver.FLAG_COMPRESS)!=OK:
		_fail("Cannot write isolated recipe");return
	var size:=FileAccess.get_size(out)
	if size<=0 or size>Data.MAX_FILE:
		DirAccess.remove_absolute(out);_fail("Compressed file exceeds the allowed 256 KiB budget");return
	print("OROM_MINIBUS_GEOMETRY_BAKE ",JSON.stringify({"parts":parts.size(),"bytes":size,
		"sha256":FileAccess.get_sha256(out),"engine":Engine.get_version_info().string,
		"generator":FileAccess.get_sha256("res://tools/bake_minibus_geometry.gd"),
		"art_source":FileAccess.get_sha256("res://game/minibus_art.gd"),
		"model_source":FileAccess.get_sha256("res://game/model.gd"),"surfaces":sizes}))
	quit(0)

func _fail(reason:String)->void:
	push_error(reason)
	quit(1)
