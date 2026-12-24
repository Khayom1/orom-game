extends SceneTree
## Native structural regression of the shipped, shared vehicle solar silhouettes.
const FleetSkin := preload("res://game/yozgand/panj_service_skin.gd")
const MODELS := ["clinic_transport","daewoo_nexia","lada_niva","market_supply",
	"mercedes_c_class_w202","mercedes_sprinter","opel_astra_g","toyota_corolla_s_2012","vaz_2107"]
var checks := 0
var failures := 0

func check(result:bool, detail:String)->void:
	checks += 1
	if not result:
		failures += 1
		printerr("FAIL ", detail)

func _initialize()->void:
	check(FleetSkin.SOLAR_HULLS.get_item_list().size()==MODELS.size(),"nine distinct body shapes")
	for model:String in MODELS:
		var a:=Node3D.new();var b:=Node3D.new()
		FleetSkin.attach_grounding(a,.016,model)
		FleetSkin.attach_grounding(b,.047,model)
		var caster:=a.get_node_or_null("TrafficShadowShape") as MeshInstance3D
		check(caster!=null,model+" has a model-specific hull")
		if caster!=null:
			check(caster.mesh==b.get_node("TrafficShadowShape").mesh,model+" shares mesh")
			check(caster.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,model+" is invisible in ordinary view")
			check(caster.gi_mode==GeometryInstance3D.GI_MODE_DISABLED,model+" no GI injection")
			check(caster.mesh.get_surface_count()==1,model+" one surface")
			check(caster.mesh.get_faces().size()/3<=520,model+" bounded triangle budget")
			check(caster.mesh.get_aabb().size.y>.85 and caster.mesh.get_aabb().size.z>3.4,model+" physical silhouette rather than a flat plane")
			check(caster.visibility_range_end<=88.0 and caster.visibility_range_end_margin>=2.0,model+" stable distance retirement")
			check(not caster.is_processing() and not caster.is_physics_processing(),model+" no per-frame script")
		check(a.get_child_count()==2 and a.find_children("*","CollisionObject3D",true,false).is_empty(),model+" lighting nodes only")
		check(is_equal_approx(a.get_node("GroundContactShade").position.y,.016),model+" existing contact plane unchanged")
		a.free();b.free()
	var unknown:=Node3D.new();FleetSkin.attach_grounding(unknown,.016,"nonexistent")
	check(unknown.get_child_count()==1 and unknown.has_node("GroundContactShade"),"unlisted models keep previous grounding only")
	unknown.free()
	print("traffic solar hulls ",checks-failures,"/",checks)
	quit(1 if failures else 0)
