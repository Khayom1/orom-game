extends SceneTree
## Prove all registered resources are exact original art-only snapshots.
const Bake=preload("res://tools/bake_fleet_parking_art.gd")
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Templates=preload("res://game/fleet_art_templates.gd")
var problems:Array[String]=[]

func _initialize()->void:_run.call_deferred()

func _node_signatures(owner:Node3D,node:Node3D)->Array:
	# Compare anonymous engine mounts by sibling index and preserve every
	# authored name, its actual position in the tree, and local transform.
	var labels:Array[String]=[]
	var cursor:Node=node
	while cursor!=owner:
		var label:=str(cursor.name)
		labels.push_front("<auto>:"+str(cursor.get_index()) if label.begins_with("@") else label)
		cursor=cursor.get_parent()
	var description:Array=["/".join(labels),node.get_class(),node.transform,node.visible]
	if node.get_script()!=null:problems.append("unexpected script in template")
	if node is MeshInstance3D:
		var item:=node as MeshInstance3D
		description.append_array([item.cast_shadow,item.visibility_range_begin,item.visibility_range_end,
			item.visibility_range_begin_margin,item.visibility_range_end_margin,item.visibility_range_fade_mode])
		if item.mesh!=null:
			for surface in item.mesh.get_surface_count():
				var mesh:ArrayMesh=item.mesh as ArrayMesh
				var material:Material=mesh.surface_get_material(surface)
				var properties:Dictionary={}
				for prop in material.get_property_list():
					var name:String=prop.name
					if (int(prop.usage)&PROPERTY_USAGE_STORAGE)==0 or name in ["resource_path","resource_scene_unique_id"]:
						continue
					var value:Variant=material.get(name)
					properties[name]=value.resource_path if value is Resource else value
				var digest:=HashingContext.new()
				digest.start(HashingContext.HASH_SHA256)
				digest.update(var_to_bytes(mesh.surface_get_arrays(surface)))
				description.append([mesh.surface_get_primitive_type(surface),mesh.surface_get_name(surface),
					digest.finish().hex_encode(),properties])
	var list: Array=[description]
	for child in node.get_children():
		list.append_array(_node_signatures(owner,child as Node3D))
	return list

func _run()->void:
	var base:=Templates.DIRECTORY
	var chosen:Dictionary={}
	for bay in Catalog.BAYS:
		var recipe:=Templates.key(bay.kind,bay.paint)
		if not recipe.is_empty():chosen[recipe]=bay
	var objects:Variant=JSON.parse_string(FileAccess.get_file_as_string(base+"manifest.json"))
	if not objects is Dictionary:
		push_error("Missing exact factory art manifest")
		quit(2)
		return
	for path in Bake.SOURCES:
		if objects.source_hashes.get(path,"")!=FileAccess.get_sha256("res://"+path):
			problems.append("stale source "+path)
	var recipes:Dictionary={}
	for record in objects.recipes:recipes[record.recipe]=record
	if recipes.size()!=chosen.size() or recipes.size()!=objects.recipes.size():
		problems.append("missing or duplicated manifest variants")
	var size_bytes:=0
	for recipe:String in chosen:
		var path:=Templates.resource_path(recipe)
		var sizes:Dictionary=recipes.get(recipe,{})
		var size:=FileAccess.get_size(path)
		if size<1 or sizes.get("bytes",0)!=size or sizes.get("sha256","")!=FileAccess.get_sha256(path):
			problems.append(recipe+" provenance mismatch")
			continue
		size_bytes+=size
		var packed:=ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if packed==null:
			problems.append(recipe+" invalid packed scene")
			continue
		var baseline:Node3D=Bake.Original.capture(chosen[recipe])
		var actual:=packed.instantiate() as Node3D
		if not Templates.valid_template_header(actual,recipe,chosen[recipe].kind) \
				or actual.get_meta("source_palette")!=baseline.get_meta("source_palette") \
				or _node_signatures(baseline,baseline)!=_node_signatures(actual,actual):
			problems.append(recipe+" mesh/material or node assembly differs")
		# Mutable articulation is isolated while immutable ArrayMeshes are shared.
		var pair:=packed.instantiate() as Node3D
		var probe:=actual.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var duplicate:=pair.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var old:=duplicate.transform
		probe.position+=Vector3.RIGHT
		if probe==duplicate or probe.mesh!=duplicate.mesh or duplicate.transform!=old:
			problems.append(recipe+" template shares mutable articulation or duplicates mesh")
		actual.free();baseline.free();pair.free()
	var depot:=Templates.new()
	depot.pump(["missing_qa_art"])
	if depot.state("missing_qa_art")!="original" or depot.diagnostic().requests!=0:
		problems.append("absent package art did not allow the original builder")
	if size_bytes>3*1024*1024:problems.append("compiled art exceeds the 3 MiB review budget")
	print("OROM_FLEET_ART_PARITY ",JSON.stringify({"recipes":recipes.size(),"packed_payload_bytes":size_bytes,
		"problems":problems,"passed":problems.is_empty()}))
	quit(0 if problems.is_empty() else 1)
