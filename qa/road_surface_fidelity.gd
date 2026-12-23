extends SceneTree
## Low-memory native smoke test: all 7 real traffic shells, 12 real human rigs.
const Catalog:=preload("res://game/yozgand/road_vehicle_catalog.gd")
const Stage:=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const RoadSkin:=preload("res://game/yozgand/panj_service_skin.gd")
const Finish:=preload("res://game/yozgand/traffic_surface_finish.gd")
const Art:=preload("res://game/people/people_art.gd")
const Player:=preload("res://game/people/player_texture_sampling.gd")
var errors:Array[String]=[]
var tests:=0
func check(ok:bool,label:String)->void:
	tests+=1
	if not ok:errors.append(label)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var source:=Stage.new()
	var base:Dictionary={"model":"opel_astra_g","tint":"#7e5356","label":"","driver_model":0,"driver_id":"checked","household_driver":{"art":"F01M03","id":"surface_test","own_art":false,"category":"adult","age":18}}
	var models:={}
	for i in 50:
		var spec:=Catalog.spec_for(base,1019000+i,1,"corridor")
		models[spec.model]=spec
	check(models.size()==7,"7 actual deterministic traffic choices")
	var export_manifest:=FileAccess.get_file_as_string("res://export_presets.cfg")
	for file:String in Finish.MAPS.values():
		check(file in export_manifest,"Android export includes "+file)
	var shell_count:=0
	for id:String in models:
		var spec:Dictionary=models[id]
		var body:=Node3D.new();root.add_child(body)
		var skin:=RoadSkin.new()
		if not skin.mount(body,source,&"regional_civilian",spec):
			check(false,"mount "+id);body.free();continue
		for near:bool in [false,true]:
			check(skin.set_detail(near),"detail "+id)
			var before:=skin.shell.get_child_count()
			var changed:=0
			var found_atlas:=false
			var shared:Dictionary={}
			for mesh:MeshInstance3D in skin.shell.find_children("*","MeshInstance3D",true,false):
				for slot in mesh.mesh.get_surface_count():
					var src:=mesh.mesh.surface_get_material(slot) as StandardMaterial3D
					var applied:=mesh.get_active_material(slot) as StandardMaterial3D
					if not src or not applied:continue
					if id=="lada_niva":check(applied==src,"preserve authored Niva PBR")
					if not applied.has_meta(&"road_surface_finish"):continue
					changed+=1
					if shared.has(src):check(applied==shared[src],"material reused by identical shell surfaces")
					shared[src]=applied
					check(applied!=src and not src.has_meta(&"road_surface_finish"),"no source mutation")
					check(applied.albedo_texture==src.albedo_texture and applied.normal_texture==src.normal_texture and applied.transparency==src.transparency and applied.next_pass==src.next_pass,"maps, coverage, passes preserved")
					if applied.roughness_texture and applied.roughness_texture!=src.roughness_texture:
						found_atlas=true
						var map:=applied.roughness_texture.get_image()
						check(map.get_size()==Vector2i(256,256) and map.has_mipmaps(),"correct atlas dimensions")
						if id=="mercedes_sprinter":check(map.get_pixel(10,10).r > map.get_pixel(100,10).r+.35,"tread vs hub separation")
					if id=="opel_astra_g" and src.resource_name=="Enamel":check(applied.albedo_color.is_equal_approx(Color(base.tint)),"Astra custom tint")
					var old:=applied
					Finish.apply(mesh,id)
					check(mesh.get_active_material(slot)==old,"idempotent")
			check((changed>0)==(id!="lada_niva"),"identified real surfaces "+id)
			check(found_atlas==(id in ["mercedes_sprinter","daewoo_nexia"]),"combined surface map "+id)
			check(before==skin.shell.get_child_count(),"no new surfaces/nodes")
			for w:String in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
				if near:check(skin.shell.find_child(w,true,false)!=null,"wheel hierarchy")
			if near:check(is_instance_valid(skin.driver),"existing driver survived")
			shell_count+=1
		skin.retire()
		body.free()
	var rigs:=0;var authored_hair:=0;var fabrics:=0
	for tier:String in ["LOD0","LOD1"]:
		for key:String in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04"]:
			var n:Node=load(Art.ROOT+key+"_"+tier+".scn").instantiate();rigs+=1
			var mesh:MeshInstance3D=n.find_children("*","MeshInstance3D",true,false)[0]
			Art.tint(mesh,{"own_art":false,"id":"near_mapped"})
			for slot in mesh.mesh.get_surface_count():
				var src:=mesh.mesh.surface_get_material(slot) as StandardMaterial3D
				var active:=mesh.get_active_material(slot)
				if src.resource_name=="Hairstyle" or Art._clothes(src):
					var a:=active as ShaderMaterial
					check(a!=null,"retained material variant")
					if a==null:continue
					if src.roughness_texture:
						check(a.get_shader_parameter("roughmap")==src.roughness_texture and a.get_shader_parameter("rough_channel")==Art.CHANNELS[src.roughness_texture_channel],"retain exact packed channel")
						if src.resource_name=="Hairstyle":authored_hair+=1
					if src.resource_name=="Tailoring":fabrics+=1
				else:check(src==active,"unchanged skin, shoes, eyes: "+src.resource_name)
			n.free()
	check(authored_hair>0 and fabrics>=12,"real near hair packed map and all outfits reached")
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=load("res://assets/traffic_fleet/daewoo_nexia_rough.res")
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var quad:=QuadMesh.new();quad.material=mat
	var cpu_cache:Dictionary={};var ma:=MeshInstance3D.new();var mb:=MeshInstance3D.new()
	ma.mesh=quad;mb.mesh=quad;Player.apply(ma,cpu_cache);Player.apply(mb,cpu_cache)
	var m:=ma.get_active_material(0) as StandardMaterial3D
	check(m==mb.get_active_material(0) and m!=mat and m.albedo_texture==mat.albedo_texture and m.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,"shared player material and identical texture")
	ma.free();mb.free()
	for e:String in errors:push_error(e)
	print("DYNAMIC_SURFACE_QA models=%d shells=%d resident_rigs=%d outfits=%d authored_hair_maps=%d checks=%d failures=%d"%[models.size(),shell_count,rigs,fabrics,authored_hair,tests,errors.size()])
	quit(int(not errors.is_empty()))
