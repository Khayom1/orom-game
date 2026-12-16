extends SceneTree
## Compares against the exact #38 art script, not against a second code path
## from the candidate. File and unchanged Model hashes fail closed.
const Art=preload("res://game/minibus_art.gd")
const Minibus=preload("res://game/passenger_minibus.gd")
const REFERENCE:="res://build/lr070-reference-minibus-art.gd"
const ORIGINAL_SHA:="d1b2f5c8e7020767dd1f74806b29de2b6640334ca2a42ea64cbcd47842d76a9d"
const MODEL_SHA:="6e1f9fda918e070a8d2e5a662310bc82b5979238ae70bbe7b2c827e1cfa48dc2"
var pairs:Array[Dictionary]=[]
var failures:Array[String]=[]
var checks:=0

func _initialize()->void:_run.call_deferred()

func _expect(ok:bool,reason:String)->void:
	checks+=1
	if not ok:failures.append(reason)

func _material(m:Material)->Dictionary:
	var result:Dictionary={}
	if m==null:return result
	for prop in m.get_property_list():
		var key:String=prop.name
		if (int(prop.usage)&PROPERTY_USAGE_STORAGE)==0 or key in ["resource_path","resource_scene_unique_id"]:continue
		var value:Variant=m.get(key)
		result[key]=value.resource_path if value is Resource else value
	return result

func _signature(node:Node3D)->Array:
	var result:Array=[]
	for child:Node3D in node.get_children():
		var label:=str(child.name)
		if label.begins_with("@"):label="#"+str(child.get_index())
		var row:Array=[label,child.get_class(),child.transform,child.visible]
		if child is MeshInstance3D:
			row.append_array([child.cast_shadow,child.visibility_range_begin,child.visibility_range_end,
				child.visibility_range_begin_margin,child.visibility_range_end_margin,child.visibility_range_fade_mode])
			if child.mesh!=null:
				for j in child.mesh.get_surface_count():
					row.append([child.mesh.surface_get_name(j),child.mesh.surface_get_primitive_type(j),
						child.mesh.surface_get_format(j),var_to_bytes(child.mesh.surface_get_arrays(j)),
						_material(child.get_active_material(j))])
		row.append(_signature(child))
		result.append(row)
	return result

func _standalone(impl:Script,paint:Color)->Dictionary:
	var host:=Minibus.new()
	var t:=Time.get_ticks_usec()
	impl.new().build(host,paint)
	return {"body":host,"usec":Time.get_ticks_usec()-t}

func _compare(name:String,paint:Color,original:Script)->Node3D:
	var old:=_standalone(original,paint)
	var new:=_standalone(Art,paint)
	_expect(_signature(old.body)==_signature(new.body),"exact reference mesh/material/node difference: "+name)
	pairs.append({"scenario":name,"reference_usec":old.usec,"candidate_usec":new.usec})
	old.body.free()
	return new.body

func _native_payload_bytes(bodies:Array)->int:
	var seen:Dictionary={}
	var total:=0
	for body in bodies:
		for item in body.find_children("*","MeshInstance3D",true,false):
			var mesh:Mesh=item.mesh
			if mesh==null or seen.has(mesh):continue
			seen[mesh]=true
			for n in mesh.get_surface_count():
				var raw:=RenderingServer.mesh_get_surface(mesh.get_rid(),n)
				for key in ["vertex_data","attribute_data","skin_data","index_data"]:
					if raw.get(key) is PackedByteArray:total+=raw[key].size()
	return total

func _run()->void:
	if FileAccess.get_sha256(REFERENCE)!=ORIGINAL_SHA \
			or FileAccess.get_sha256("res://game/model.gd")!=MODEL_SHA:
		push_error("Missing exact #38 geometry reference or unchanged geometry builder")
		quit(2)
		return
	var original:=load(REFERENCE) as Script
	if original==null:
		quit(2)
		return
	_expect(Art.mesh_section_counts()=={"fixed":0,"white":0,"beige":0},"no construction at startup")
	var white1:=_compare("first_white",Color("e9e7df"),original)
	_expect(Art.mesh_section_counts()=={"fixed":8,"white":7,"beige":0},"first body builds only its fixed and one paint set")
	var beige:=_compare("first_beige_after_white",Color("b8a58c"),original)
	var white2:=_compare("second_white",Color("e9e7df"),original)
	var odd1:=_compare("custom_non_catalog_a",Color(.23,.737,.20),original)
	var odd2:=_compare("custom_non_catalog_b",Color(.23,.738,.20),original)
	var stats:=Art.mesh_section_counts()
	_expect(stats=={"fixed":8,"white":7,"beige":7},"exact ceiling; custom colors do not retain paint sets")
	var cabin_a:=white1.get_node("RohbaladArt/CoachCabin") as MeshInstance3D
	var cabin_b:=beige.get_node("RohbaladArt/CoachCabin") as MeshInstance3D
	_expect(cabin_a!=cabin_b and cabin_a.mesh==cabin_b.mesh,"same neutral immutable cabin across colors")
	var a:=white1.get_node("RohbaladArt/DoorRL/MovingDoor") as MeshInstance3D
	var b:=white2.get_node("RohbaladArt/DoorRL/MovingDoor") as MeshInstance3D
	var t:=b.transform
	a.position.z+=.23
	_expect(a!=b and a.mesh==b.mesh and b.transform==t,"door nodes are not reused or coupled")
	var body1:=odd1.get_node("RohbaladArt/MinibusShell") as MeshInstance3D
	var body2:=odd2.get_node("RohbaladArt/MinibusShell") as MeshInstance3D
	_expect(body1.mesh!=body2.mesh,"different arbitrary body paints do not share or populate fixed palette")
	var base_payload:=_native_payload_bytes([white2,beige])
	_expect(base_payload>0 and base_payload<2*1024*1024,"raw retained geometry buffers under scoped memory ceiling")
	var wheels1:Node3D=white1.wheels[0]
	var wheels2:Node3D=white2.wheels[0]
	var rotation:=wheels2.rotation
	wheels1.rotation.x+=.7
	_expect(wheels1!=wheels2 and wheels2.rotation==rotation,"wheel articulation is independent")
	for body in [white1,white2,beige,odd1,odd2]:body.free()
	_expect(Art.mesh_section_counts()==stats,"bounded immutable geometry survives vehicle retirement")
	print("OROM_LR070_MINIBUS_MESH_PARITY ",JSON.stringify({"checks":checks,"problems":failures,
		"cache":stats,"raw_mesh_payload_bytes":base_payload,"component_builds":pairs,
		"scope":"isolated author geometry, not rendered FPS or full route cost"}))
	quit(0 if failures.is_empty() else 1)
