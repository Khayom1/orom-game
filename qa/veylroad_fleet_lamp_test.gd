extends SceneTree
## Actual source-derived surface meshes and local driver control logic.
## No live network, no visual renderer or physical Android claim.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Lamp=preload("res://game/yozgand/district_traffic_lamps.gd")
var checked:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->void:
	checked+=1;if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func ticks(n:int)->void:
	for i in n:await physics_frame
func in_box(p:Vector3,a:Vector3,b:Vector3)->bool:
	return p.x>=a.x and p.x<=b.x and p.y>=a.y and p.y<=b.y and p.z>=a.z and p.z<=b.z
func in_uv(p:Vector2,box:Vector4)->bool:
	return p.x>=box.x and p.x<=box.z and p.y>=box.y and p.y<=box.w
# Re-evaluate a sample of the actual source-derived shader input triangles
# and original atlas colors. Verify masks are populated, not just nodes.
func sample_roles(nodes:Array)->Vector2i:
	var count:=Vector2i.ZERO
	for node:MeshInstance3D in nodes:
		var m:ShaderMaterial=node.material_override
		var a:Array=node.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var col:PackedColorArray=a[Mesh.ARRAY_COLOR]
		var fmin:Vector3=m.get_shader_parameter("front_min");var fmax:Vector3=m.get_shader_parameter("front_max")
		var rmin:Vector3=m.get_shader_parameter("rear_min");var rmax:Vector3=m.get_shader_parameter("rear_max")
		var fuv:Vector4=m.get_shader_parameter("front_uv");var ruv:Vector4=m.get_shader_parameter("rear_uv")
		var texture:Texture2D=m.get_shader_parameter("albedo_map")
		var im:Image=texture.get_image() if texture!=null else null
		if im!=null and im.is_compressed():im.decompress()
		var base:Color=m.get_shader_parameter("base_tint")
		var has_col:bool=m.get_shader_parameter("use_vertex_color")
		var pure:bool=m.get_shader_parameter("far_spatial_only")
		for j in range(0,v.size()-2,3):
			for w:Vector3 in [Vector3(.333,.333,.334),Vector3(.6,.2,.2),Vector3(.2,.6,.2),Vector3(.2,.2,.6)]:
				var p:Vector3=v[j]*w.x+v[j+1]*w.y+v[j+2]*w.z;p.x=absf(p.x)
				var t:Vector2=uv[j]*w.x+uv[j+1]*w.y+uv[j+2]*w.z
				var c:=base.srgb_to_linear()
				if im!=null and not im.is_empty():
					var ix:=clampi(floori(t.x*im.get_width()),0,im.get_width()-1);var iy:=clampi(floori(t.y*im.get_height()),0,im.get_height()-1)
					c*=im.get_pixel(ix,iy).srgb_to_linear()
				if has_col:c*=col[j]*w.x+col[j+1]*w.y+col[j+2]*w.z
				var neutral:=maxf(c.r,maxf(c.g,c.b))>=.04 and c.b>=.47*c.r and c.g>=.60*c.r
				var red:=c.r>=.07 and c.r>=1.65*c.g+.015 and c.r>=1.45*c.b+.015
				if in_box(p,fmin,fmax) and in_uv(t,fuv) and (pure or neutral):count.x+=1
				if in_box(p,rmin,rmax) and in_uv(t,ruv) and (pure or red):count.y+=1
	return count
func check_traffic(car:RigidBody3D,far:bool)->void:
	var k:="traffic_far_lamps" if far else "traffic_near_lamps"
	var nodes:Array=car._art.get(k,[])
	ck(not nodes.is_empty(),car.model_key+" "+k+" actual source overlay exists")
	if nodes.is_empty():return
	var count:=sample_roles(nodes)
	print("OPTIC_MASK ",car.model_key," far=",far," front_samples=",count.x," tail_samples=",count.y)
	ck(count.x>0 and count.y>0,car.model_key+" "+k+" real front and rear source samples")
	var tris:=0
	for n:MeshInstance3D in nodes:tris+=n.mesh.surface_get_array_len(0)/3
	ck(tris>0 and tris<4500,car.model_key+" "+k+" small source-triangle subset "+str(tris))
func run()->void:
	var art:=Visual.new();var store:=Store.new(true);var f:=Fleet.new();root.add_child(f)
	for row:Dictionary in Orders.new().rows():
		var car:=Stage.new()
		if not car.init_stage(row,art,store):ck(false,str(row.model_key)+" native car staged");car.free();continue
		root.add_child(car);car.freeze=true
		var is_traffic:=Lamp.REGIONS.has(car.model_key)
		for far:bool in [true,false]:
			car.far_visual(far)
			if is_traffic:check_traffic(car,far)
			f._set_beam_mode(car,1)
			var left:=car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			ck(left!=null and right!=null and left.visible and right.visible and left.spot_range==43.,car.model_key+" low beam actual paired spots")
			if is_traffic:
				var source:Vector3=Lamp.optic(car.model_key)
				ck((left.position-car.get_visual_datum_local_m()).distance_to(Vector3(-source.x,source.y,source.z))<.001,car.model_key+" source-specific headlamp anchor")
			f._set_beam_mode(car,2)
			ck(left.visible and left.spot_range==82. and not left.shadow_enabled,car.model_key+" high beam enabled")
			f._set_beam_mode(car,0);f._set_stop_lamps(car,true)
			if is_traffic:
				var k:="traffic_far_lamps" if far else "traffic_near_lamps"
				var nodes:Array=car._art.get(k,[])
				ck(not nodes.is_empty() and nodes.all(func(n:MeshInstance3D)->bool:return n.visible and n.material_override.get_shader_parameter("beam_strength")==0. and n.material_override.get_shader_parameter("rear_strength")>1.),car.model_key+" brake only active with headlights off")
			f._set_stop_lamps(car,false)
			ck(not left.visible and not right.visible and not bool(car.get_meta("service_stops_lit",false)),car.model_key+" all lamps off")
		ck(car.has_near_visual(),car.model_key+" near tier remains valid")
		car.queue_free();await ticks(2)
	print("VEYLROAD_ALL_FLEET_LAMP ",checked-failed,"/",checked)
	quit(1 if failed else 0)
