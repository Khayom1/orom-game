extends SceneTree
## No display or handset required. Test actual mesh and actual imported shop blockers.
var ok:=true
func check(value:bool,label:String)->void:
	if not value:ok=false;push_error(label)
	else:print("PASS ",label)
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var scene:PackedScene=load("res://assets/panj_yozgand/shop/shop.tscn")
	for ultra in [false,true]:
		var view:=SubViewport.new()
		view.set_meta("orom_ultra",ultra)
		root.add_child(view)
		var shop:Node3D=scene.instantiate()
		view.add_child(shop)
		var shade:=shop.get_node_or_null("VerandaProduceSunshades") as MeshInstance3D
		check(shop.find_children("*","CollisionShape3D",true,false).size()==44,"44 original shop colliders")
		check(is_instance_valid(shade)==ultra,"art mount matches tier")
		if is_instance_valid(shade):
			check(shade.mesh.get_surface_count()==1 and shade.mesh.get_faces().size()/3==672,"one opaque mesh; 672 triangles")
			var mat:=shade.mesh.surface_get_material(0) as StandardMaterial3D
			check(mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and shade.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no alpha pass or shadow caster")
			check(shade.visibility_range_end<=38. and shade.get_script()==null,"38 m range and no tick")
			var left_over_goods:=true
			var right_clear:=true
			for vertex in shade.mesh.get_faces():
				if vertex.x<0:
					left_over_goods=left_over_goods and vertex.x>=-5.07 and vertex.x<=-1.78 and absf(vertex.z-3.06)<=.395
				else:
					right_clear=right_clear and vertex.x>=2.65 and vertex.y>=2.14
			check(left_over_goods,"dropped left screen over produce stands, outside door and aisle")
			check(right_clear,"furled right screen clear of doorway and head height")
		view.free()
	quit(0 if ok else 2)
