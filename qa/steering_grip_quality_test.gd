extends SceneTree
## Independent actual weighted skin against the unchanged imported rim triangles.
## Does not substitute wrist success for palm/finger contact or visual approval.
const Visual=preload("res://game/character_visual.gd")
const Vehicle=preload("res://game/vehicle.gd")
const HandSkin=preload("res://qa/hand_skin.gd")
const SOURCES := ["game/character_visual.gd", "game/vehicle.gd", "game/product_world.gd", "game/rural_driver.gd", "game/main.gd", "game/player.gd", "qa/hand_skin.gd", "qa/steering_quality_contacts.gd", "qa/cabin_quality_capture.gd", "qa/steering_grip_quality_test.gd", "assets/vehicles/sarband_4x4.glb", "assets/rural_vehicle/rural_pickup.glb", "assets/characters/player.glb", "assets/characters/player_arms.glb", "assets/characters/visitor.glb", "assets/characters/firuz.glb"]
var checks:Array[Dictionary]=[]
var rows:Array[Dictionary]=[]
var triangles:Array[Dictionary]=[]
var sources:Dictionary={}
var before_phase:=false
func _initialize()->void:_run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var result:Dictionary={}
	for path:String in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func v3(point:Vector3)->Array:return [point.x,point.y,point.z]
func closest_triangle(p:Vector3,a:Vector3,b:Vector3,c:Vector3)->Vector3:
	# Voronoi regions of the actual triangle, independently of driving targets.
	var ab:=b-a;var ac:=c-a;var ap:=p-a
	var d1:=ab.dot(ap);var d2:=ac.dot(ap)
	if d1<=0 and d2<=0:return a
	var bp:=p-b;var d3:=ab.dot(bp);var d4:=ac.dot(bp)
	if d3>=0 and d4<=d3:return b
	var vc:=d1*d4-d3*d2
	if vc<=0 and d1>=0 and d3<=0:return a+ab*(d1/(d1-d3))
	var cp:=p-c;var d5:=ab.dot(cp);var d6:=ac.dot(cp)
	if d6>=0 and d5<=d6:return c
	var vb:=d5*d2-d1*d6
	if vb<=0 and d2>=0 and d6<=0:return a+ac*(d2/(d2-d6))
	var va:=d3*d6-d5*d4
	if va<=0 and d4-d3>=0 and d5-d6>=0:return b+(c-b)*((d4-d3)/((d4-d3)+(d5-d6)))
	var inverse:=1.0/(va+vb+vc)
	return a+ab*(vb*inverse)+ac*(vc*inverse)
func rim_mesh(car:Node3D)->bool:
	triangles.clear()
	var mesh:=car.steering_wheel as MeshInstance3D
	if mesh==null or mesh.mesh==null:return false
	for surface:int in mesh.mesh.get_surface_count():
		var material:=mesh.mesh.surface_get_material(surface)
		if material==null or material.resource_name!="Dark leather":continue
		var arrays:=mesh.mesh.surface_get_arrays(surface)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for index:int in range(0,indices.size(),3):
			var a:Vector3=vertices[indices[index]];var b:Vector3=vertices[indices[index+1]];var c:Vector3=vertices[indices[index+2]]
			var normal:Vector3=(b-a).cross(c-a).normalized()
			if normal.dot(normals[indices[index]]+normals[indices[index+1]]+normals[indices[index+2]])<0:normal=-normal
			triangles.append({"a":a,"b":b,"c":c,"normal":normal,"min":a.min(b).min(c),"max":a.max(b).max(c)})
	return triangles.size()>100
func nearest(point:Vector3)->Dictionary:
	var best:=INF;var contact:=Vector3.ZERO;var normal:=Vector3.ZERO
	for triangle:Dictionary in triangles:
		var low:Vector3=triangle.min;var high:Vector3=triangle.max
		var bounds:=Vector3(clampf(point.x,low.x,high.x),clampf(point.y,low.y,high.y),clampf(point.z,low.z,high.z))
		if point.distance_squared_to(bounds)>best:continue
		var candidate:=closest_triangle(point,triangle.a,triangle.b,triangle.c)
		var distance:=point.distance_squared_to(candidate)
		if distance<best:best=distance;contact=candidate;normal=triangle.normal
	var magnitude:=sqrt(best)
	return {"distance":magnitude,"signed":-magnitude if (point-contact).dot(normal)<0 else magnitude,"point":contact,"normal":normal}
func finger_lengths(avatar:Node3D,side:String)->float:
	var rig:Skeleton3D=avatar.skeleton;var error:=0.0
	for digit:int in 5:
		var prior:=-1
		for joint:int in 3:
			var index:=rig.find_bone("Bip01 %s Finger%d%s"%[side,digit,"" if joint==0 else str(joint)])
			if index<0:return INF
			if prior>=0:
				var rest:float=(rig.global_transform*rig.get_bone_global_rest(index)).origin.distance_to((rig.global_transform*rig.get_bone_global_rest(prior)).origin)
				var now:float=(rig.global_transform*rig.get_bone_global_pose(index)).origin.distance_to((rig.global_transform*rig.get_bone_global_pose(prior)).origin)
				error=maxf(error,absf(rest-now))
			prior=index
	return error
func contact_metrics(avatar:Node3D,car:Node3D,side:String,vertices:Array[Dictionary])->Dictionary:
	var rig:Skeleton3D=avatar.skeleton
	var index:=rig.find_bone("Bip01 "+side+" Hand")
	var rest:Transform3D=rig.global_transform*rig.get_bone_global_rest(index)
	var inverse:Transform3D=car.steering_wheel.global_transform.affine_inverse()
	var measured:Dictionary=HandSkin.palm_surface(avatar,side,vertices)
	var curl:Vector3=measured.curl_local
	var result:Dictionary={"vertices":vertices.size(),"inside_2mm":0,"maximum_penetration_m":0.0,"palm_vertices":0,"palm_near_6mm":0,"palm_minimum_m":INF,"palm_opposition":-1.0,"digits":{}}
	for vertex:Dictionary in vertices:
		var world:Vector3=HandSkin.world_point(rig,vertex)
		var local:Vector3=inverse*world
		var contact:=nearest(local)
		result.maximum_penetration_m=maxf(result.maximum_penetration_m,-float(contact.signed))
		if float(contact.signed)<-.002:result.inside_2mm+=1
		for digit:int in 5:
			if str(vertex.label).begins_with("Bip01 %s Finger%d"%[side,digit]):
				var key:=str(digit)
				if not result.digits.has(key) or float(contact.distance)<float(result.digits[key].distance_m):
					result.digits[key]={"distance_m":contact.distance,"skin":v3(local),"rim":v3(contact.point)}
		if not vertex.palm:continue
		var before:Vector3=rest.affine_inverse()*HandSkin.world_point(rig,vertex,true)
		if before.x<.015 or before.x>.085:continue
		var rest_normal:=Vector3.ZERO;var current_normal:=Vector3.ZERO
		for influence:Dictionary in vertex.influences:
			var rest_matrix:Basis=rig.global_basis*rig.get_bone_global_rest(influence.bone).basis*influence.bind.basis
			var current_matrix:Basis=rig.global_basis*rig.get_bone_global_pose(influence.bone).basis*influence.bind.basis
			rest_normal+=(rest_matrix.inverse().transposed()*influence.normal)*influence.weight
			current_normal+=(current_matrix.inverse().transposed()*influence.normal)*influence.weight
		rest_normal=(rest.basis.inverse()*rest_normal).normalized()
		if rest_normal.dot(curl)<.7:continue
		result.palm_vertices+=1
		result.palm_minimum_m=minf(result.palm_minimum_m,contact.distance)
		if float(contact.distance)<.006:
			result.palm_near_6mm+=1
			var actual:Vector3=(inverse.basis*current_normal).normalized()
			result.palm_opposition=maxf(result.palm_opposition,actual.dot(-(contact.normal as Vector3)))
	return result
func _run()->void:
	before_phase="--before" in OS.get_cmdline_user_args()
	sources=hashes()
	# Distinct triangle Voronoi cases make the surface oracle independently testable.
	var a:=Vector3.ZERO;var b:=Vector3.RIGHT;var c:=Vector3.UP
	check("triangle oracle face and both edge/vertex regions",closest_triangle(Vector3(.2,.3,2),a,b,c).distance_to(Vector3(.2,.3,0))<.000001 and closest_triangle(Vector3(2,-1,0),a,b,c)==b and closest_triangle(Vector3(.7,.7,0),a,b,c).distance_to(Vector3(.5,.5,0))<.000001)
	var world:=Node3D.new();root.add_child(world)
	var car:=Vehicle.new();car.audio_enabled=false;car.freeze=true;world.add_child(car)
	car.set_process(false);car.set_physics_process(false)
	check("actual unchanged imported leather rim has closed triangle geometry",rim_mesh(car),{"triangles":triangles.size()})
	if triangles.is_empty():world.queue_free();await process_frame;finish();return
	for model:int in [0,2,6]:
		var avatar:=Visual.new();avatar.model_index=model;world.add_child(avatar)
		avatar.global_position=car.seat_transform(0).origin+car.global_basis*Vehicle.SEAT_ANIMATION_OFFSET
		var skins:Dictionary={"R":HandSkin.points(avatar,"R"),"L":HandSkin.points(avatar,"L")}
		var angles:Array[float]=[-.51,0.0,.51]
		if model!=0:angles.assign([0.0,.51])
		for angle:float in angles:
			car.steering_angle=angle;car._update_visuals(0.0)
			var targets:Array[Vector3]=car.steering_hand_targets()
			for frame:int in 100:
				if car.has_method("steering_hand_bases"):
					avatar.call("set_driving_pose",targets[0],targets[1],1.0,.72,car.call("steering_hand_bases"),true,car.call("steering_grip_frame"))
				else:
					# Observe the original production call on the frozen before source;
					# its failing palm/digit results are retained rather than bypassed.
					avatar.call("set_driving_pose",targets[0],targets[1],1.0)
				avatar.update_motion(1.0/60.0,Vector3.ZERO,true,false,true,0.0,model==0)
			for side:String in ["R","L"]:
				var metric:=contact_metrics(avatar,car,side,skins[side])
				var label:="model%d %s angle%.2f"%[model,side,angle]
				var hand:int=avatar.skeleton.find_bone("Bip01 "+side+" Hand")
				var wrist:Vector3=(avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(hand)).origin
				var error:float=wrist.distance_to(targets[0 if side=="R" else 1])
				metric["model"]=model;metric["side"]=side;metric["angle"]=angle;metric["wrist_error_m"]=error;rows.append(metric)
				check("wrist remains at its production target "+label,error<.035,error)
				check("real weighted hand does not penetrate the imported rim "+label,metric.vertices>100 and metric.inside_2mm==0,{"vertices":metric.vertices,"inside_2mm":metric.inside_2mm,"maximum_m":metric.maximum_penetration_m})
				check("palmar skin has supported contact "+label,metric.palm_vertices>=3 and metric.palm_near_6mm>=3 and metric.palm_minimum_m<.004,{"palmar_vertices":metric.palm_vertices,"near":metric.palm_near_6mm,"minimum_m":metric.palm_minimum_m})
				check("palmar normal faces the actual rim "+label,metric.palm_opposition>.5,metric.palm_opposition)
				var digits_ok:bool=metric.digits.size()==5
				var wraps:bool=digits_ok
				for key:String in metric.digits:
					digits_ok=digits_ok and float(metric.digits[key].distance_m)<.008
					var point:Array=metric.digits[key].rim
					wraps=wraps and (float(point[2])>.005 if key=="0" else float(point[2])<-.005)
				check("all five actual digit surfaces contact the rim "+label,digits_ok,metric.digits)
				check("thumb and four fingers oppose across the rim "+label,wraps,metric.digits)
				var length_error:=finger_lengths(avatar,side)
				check("imported phalanx lengths are unchanged "+label,length_error<.0001,length_error)
		avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		for frame:int in 90:avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,0.0,false)
		check("steering contact releases without a remaining pose model%d"%model,avatar._drive_weight==0.0 and avatar._drive_spine_lean==0.0)
		avatar.queue_free();await process_frame
	world.queue_free();await process_frame
	check("all source and actual model bytes remain unchanged",sources==hashes())
	finish()
func finish()->void:
	var passed:bool=checks.all(func(row:Dictionary)->bool:return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/steering-grip-quality-before.json" if before_phase else "res://build/steering-grip-quality.json",FileAccess.WRITE)
	if file==null:push_error("Cannot persist steering grip proof");quit(2);return
	file.store_string(JSON.stringify({"phase":"before" if before_phase else "after","passed":passed,"checks":checks,"samples":rows,"source_hashes":sources,"source_unchanged":sources==hashes(),"engine":Engine.get_version_info().string,"scope":"Actual imported player/resident weighted hand skin versus unchanged imported rim triangles; independent palm/digit opposition and penetration, not a replacement for the original wrist/seat/limb gate or actual cabin visual inspection."},"\t"));file.close()
	if passed:print("OROM_STEERING_GRIP_QUALITY_OK")
	quit(0 if passed else 1)
