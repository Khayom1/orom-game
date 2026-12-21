extends SceneTree
## Real LOD rigs and material resources; no synthetic new resident or scenery.
const Art:=preload("res://game/people/people_art.gd")
const Schedule:=preload("res://game/people/district_schedule.gd")
const Actor:=preload("res://game/people/district_actor.gd")
const Fabric:=preload("res://game/people/school_fabric.gdshader")
const RoleRoster:={"shirin":"health_service","p015_n02":"health_service","p039_n02":"health_service","p016_n02":"clinic_admin","p037_n03":"clinic_admin"}
const DYE:=&"work_dye"
var passes:=0
var misses:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
	passes+=1
	if not ok:misses+=1;printerr("CLINIC_WEAR_FAIL ",label)
	return ok
func on(material:ShaderMaterial)->bool:
	if not material or material.shader!=Fabric:return false
	var value:Variant=material.get_shader_parameter(DYE)
	return value is Color and value.a>.99
func actual_tint(mesh:MeshInstance3D)->Dictionary:
	var ret:={"active":0,"correct_properties":true,"unaffected_features":true,"dye":Color.TRANSPARENT}
	for i in mesh.mesh.get_surface_count():
		var material:=mesh.mesh.surface_get_material(i) as BaseMaterial3D
		var instance:=mesh.get_surface_override_material(i) as ShaderMaterial
		if not material:continue
		if Art._clothes(material) and material.albedo_texture:
			ret.correct_properties=ret.correct_properties and instance!=null and instance.get_shader_parameter(&"cloth")==material.albedo_texture and is_equal_approx(float(instance.get_shader_parameter(&"roughness_value")),material.roughness)
			if instance and material.normal_enabled and material.normal_texture:
				ret.correct_properties=ret.correct_properties and instance.get_shader_parameter(&"normals")==material.normal_texture
			if instance and material.ao_enabled and material.ao_texture:
				ret.correct_properties=ret.correct_properties and instance.get_shader_parameter(&"occlusion")==material.ao_texture
			if on(instance):
				ret.active+=1;ret.dye=instance.get_shader_parameter(DYE)
		else:
			ret.unaffected_features=ret.unaffected_features and not on(instance) and (("hairstyle" in material.resource_name.to_lower()) or instance==null)
	return ret
func skin_matches(a:Skin,b:Skin)->bool:
	if a==b:return true
	if not a or not b or a.get_bind_count()!=b.get_bind_count():return false
	for i in a.get_bind_count():
		if a.get_bind_name(i)!=b.get_bind_name(i) or a.get_bind_bone(i)!=b.get_bind_bone(i) or a.get_bind_pose(i)!=b.get_bind_pose(i):return false
	return true
func run()->void:
	var pool:=Art.new()
	var signed_colors:={}
	var residents:=0;var tuned:=0;var assets_count:=0
	var world:=Node3D.new();root.add_child(world)
	for row:Dictionary in Schedule.PEOPLE.data:
		residents+=1
		var targeted:=RoleRoster.has(row.id)
		var styled:=Art.work_presentation(row,"panj_hospital",String(row.role))
		check(styled.has(Art.CLINIC_DYE_KEY)==targeted and styled.id==row.id and styled.art==row.art and not row.has(Art.CLINIC_DYE_KEY),"no extra identity or settings leaked "+row.id)
		if not targeted:continue
		tuned+=1
		var day:=1130 if row.id=="p015_n02" else 570
		var d:=Schedule.at(row,day)
		var expected:=Art.work_presentation(row,d.site,d.activity)
		check(d.site=="panj_hospital" and expected.has(Art.CLINIC_DYE_KEY) and row.role==RoleRoster[row.id],"named existing Panj assignment "+row.id)
		check(not Art.work_presentation(row,"panj_bazaar",row.role).has(Art.CLINIC_DYE_KEY) and not Art.work_presentation(row,"y_clinic",row.role).has(Art.CLINIC_DYE_KEY) and not Art.work_presentation(row,"panj_hospital","waiting").has(Art.CLINIC_DYE_KEY),"market, other village and patient excluded "+row.id)
		var tone:Color=expected[Art.CLINIC_DYE_KEY];signed_colors[tone]=true
		check(tone.b>tone.r if row.role=="health_service" else tone.r>tone.b,"cool care vs warm front desk "+row.id)
		var duplicate:=row.duplicate();duplicate.own_art=true
		check(not Art.work_presentation(duplicate,d.site,d.activity).has(Art.CLINIC_DYE_KEY),"original costume not replaced "+row.id)
		var a:=Actor.new();a.setup(expected,d.site,d.activity,PackedVector3Array(),pool);world.add_child(a);a.set_physics_process(false)
		var id:=a.get_instance_id()
		for near:bool in [false,true,false]:
			if not check(a.update_art(near),"load exact skinned native LOD "+row.id):continue
			var m:MeshInstance3D=a.mesh;var wardrobe:=actual_tint(m)
			check(wardrobe.active>=1 and wardrobe.dye==tone and wardrobe.correct_properties and wardrobe.unaffected_features,"cloth-only expected hue, original textures/skin near="+str(near)+" "+row.id)
			var source:Node3D=pool.get_scene(row.art,near).instantiate()
			var original:MeshInstance3D=source.find_children("*","MeshInstance3D",true,false)[0]
			check(a.get_instance_id()==id and m.mesh==original.mesh and skin_matches(m.skin,original.skin) and a.is_near==near,"identical geometry, skeleton skin and actor identity "+row.id)
			Art.detach_rig_mesh(source);source.free();assets_count+=1
			await process_frame
		a.queue_free();await process_frame
	check(residents==159 and tuned==5 and signed_colors.size()==5,"exact same resident roster, five existing job palettes")
	print("PANJ_CLINIC_WARDROBE ",passes-misses,"/",passes," rows=",residents," workers=",tuned," native_lod_mounts=",assets_count)
	world.queue_free();await process_frame;quit(0 if misses==0 else 1)
