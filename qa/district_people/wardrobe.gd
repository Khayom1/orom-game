extends SceneTree
const Pool:=preload("res://game/people/people_art.gd")
const Schedule:=preload("res://game/people/district_schedule.gd")
var hit:=0
var miss:=0
func expect(p:bool,msg:String)->void:
	if p:hit+=1
	else:miss+=1;printerr("WARDROBE_FAIL ",msg)
func _initialize()->void:main.call_deferred()
func main()->void:
	var p:=Pool.new();var dyes:={};var traits:={};var original:=0;var skin_tests:=0;var clothes_tests:=0;var hair_tests:=0
	for person:Dictionary in Schedule.PEOPLE.data:
		var c:=Pool.style(person);var c2:=Pool.style(person)
		expect(c==c2,"stable wardrobe "+String(person.id))
		if person.own_art:original+=1;expect(c==Color(0,0,0,0),"original identity leaves fabric/melanin untouched")
		elif person.school==Schedule.PANJ_SCHOOL:dyes[roundi(c.r*10.)]=true;traits[c]=true
	expect(original==6 and dyes.size()>=7 and traits.size()>=40,"recognizable variations of all 48 visited pupils: dyes="+str(dyes.size()))
	for tag:String in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04"]:
		for near:bool in [false,true]:
			var scene:PackedScene=p.get_scene(tag,near)
			for i in 800:
				if scene:break
				await process_frame;scene=p.get_scene(tag,near)
			if not scene:expect(false,"missing "+tag);continue
			var inst:=scene.instantiate()
			var m:MeshInstance3D=inst.find_children("*","MeshInstance3D",true,false)[0]
			var person:Dictionary={}
			for row:Dictionary in Schedule.PEOPLE.data:
				if row.art==tag and not row.own_art:person=row;break
			if not person.is_empty():
				Pool.tint(m,person)
				for j in m.get_surface_override_material_count():
					var old:=m.mesh.surface_get_material(j) as BaseMaterial3D;var now:=m.get_surface_override_material(j) as ShaderMaterial
					if not old:continue
					if "hairstyle" in old.resource_name.to_lower() and old.albedo_texture:
						hair_tests+=1;expect(now and now.get_shader_parameter(&"fibres")==old.albedo_texture,"authored hair alpha "+tag)
					elif Pool._clothes(old) and old.albedo_texture:
						clothes_tests+=1;expect(now and now.get_shader_parameter(&"cloth")==old.albedo_texture,"authored cloth high-frequency texture "+tag)
						if old.normal_enabled and old.normal_texture:expect(now.get_shader_parameter(&"normals")==old.normal_texture,"retain tangent-space normals")
					else:skin_tests+=1;expect(now==null,"original non-costume source face/eyes/footwear untouched")
			Pool.detach_rig_mesh(inst);inst.free()
	expect(skin_tests>=12 and clothes_tests>=6 and hair_tests>=3,"checked actual 6x2 assets")
	print("WARDROBE_NATIVE ",hit,"/",hit+miss," cloth=",clothes_tests," hair=",hair_tests," non_costume=",skin_tests," dyes=",dyes.size()," personal=",traits.size());quit(1 if miss else 0)
