extends SceneTree
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
var n:=0
var fails:=0
func _initialize()->void:
	run.call_deferred()
func test(pass_:bool,title:String)->void:
	n+=1
	if not pass_:fails+=1
	print("PASS " if pass_ else "FAIL ",title)
func paints(car:RigidBody3D)->Array[Material]:
	var out:Array[Material]=[]
	for mesh:MeshInstance3D in car.get_node("FleetVisual").find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null:continue
		for i in mesh.mesh.get_surface_count():
			var stock:=mesh.mesh.surface_get_material(i)
			if stock!=null and stock.resource_name=="Enamel":
				out.append(mesh.get_active_material(i))
	return out
func run()->void:
	for allow:bool in [true,false]:
		var visual:=Visual.new()
		visual.allow_lane_coat=allow
		var cond:=Condition.new(true)
		var car:=Stage.new()
		test(car.init_stage(Orders.new()._row_for("opel_astra_g"),visual,cond),"real Opel family "+str(allow))
		root.add_child(car)
		var original:=paints(car)
		test(not original.is_empty(),"far populated")
		car.far_visual(false)
		var near:=paints(car)
		test(car.has_near_visual() and not near.is_empty(),"near populated")
		if not original.is_empty() and not near.is_empty():
			if allow:
				test(original[0]==near[0] and near[0] is ShaderMaterial,"far/near exact shared native shader material")
				test(visual._coat_cache.size()==1 and visual._coat_atlas.get_size()==Vector2(264,132),"one shader/material and existing atlas")
				var mat:=near[0] as ShaderMaterial
				visual.set_lane_day(false)
				test(mat!=null and not bool(mat.get_shader_parameter("local_day")),"day mode propagates shared material")
				car.far_visual(true)
				test(paints(car)[0]==mat,"swap back same material instance")
				var marks:=PackedVector4Array([Vector4(.48,.56,-2.,.7),Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
				visual.set_finish_impacts(car._art,marks)
				var far_damage:=paints(car)[0] as ShaderMaterial
				car.far_visual(false)
				var near_damage:=paints(car)[0] as ShaderMaterial
				test(far_damage!=null and near_damage!=null and far_damage.shader==near_damage.shader,"same shader code on damaged far and near")
				for p in ["use_lane","enamel","metallic","roughness","specular","coat","parking_environment","impact_front"]:
					test(far_damage!=null and near_damage!=null and far_damage.get_shader_parameter(p)==near_damage.get_shader_parameter(p),"damaged far/near equal "+p)
			else:
				test(original[0] is StandardMaterial3D and near[0] is StandardMaterial3D and visual._coat_atlas==null,"Low retains StandardMaterial and no atlas")
		car.queue_free();await process_frame
	print("OPEL_LOD_SHADER ",n-fails,"/",n)
	quit(int(fails>0))
