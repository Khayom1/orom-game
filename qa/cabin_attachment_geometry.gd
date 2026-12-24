extends SceneTree
## Native, real skin and car triangles (not head bones or vehicle AABBs).
## The inverted/speed cases impose repeatable trajectories on a frozen
## chassis rather than confusing this render attachment test with handling QA.
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const TrafficSkin=preload("res://game/yozgand/panj_service_skin.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
const Avatar=preload("res://game/character_visual.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Conditions=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
class Visitor extends CharacterBody3D:
	var avatar:Node3D
	var yaw:=0.
var failed:=0
var cases:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,msg:String)->void:
	cases+=1
	if not ok:failed+=1;printerr("FAIL ",msg)

# CPU skin the actual vertices in the current animated pose, including
# headwear/hair and mixed weights; bin only the top 9cm for fast roof tests.
func crest(car:Node3D,model:Node3D)->PackedVector3Array:
	var points:=PackedVector3Array();var high:=-INF
	for n:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not n.skin or not n.mesh:continue
		var sk:=n.get_node_or_null(n.skeleton) as Skeleton3D
		if not sk:continue
		var binds:Array[Transform3D]=[];var rig:=car.global_transform.affine_inverse()*sk.global_transform
		for j in n.skin.get_bind_count():
			var idx:=sk.find_bone(n.skin.get_bind_name(j)) if n.skin.get_bind_name(j)!=&"" else n.skin.get_bind_bone(j)
			binds.append(rig*sk.get_bone_global_pose(idx)*n.skin.get_bind_pose(j) if idx>=0 else Transform3D.IDENTITY)
		for s in n.mesh.get_surface_count():
			var a:=n.mesh.surface_get_arrays(s);var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			if verts.is_empty() or w.is_empty():continue
			@warning_ignore("integer_division")
			var stride:=int(w.size()/verts.size())
			for i in verts.size():
				var p:=Vector3.ZERO
				for k in stride:
					var b:=i*stride+k
					if w[b]>.00001:p+=(binds[bones[b]]*verts[i])*w[b]
				high=maxf(high,p.y);points.append(p)
	var bins:={}
	for p:Vector3 in points:
		if p.y<high-.09:continue
		var key:=Vector2i(floori(p.x/.025),floori(p.z/.025))
		if not bins.has(key) or p.y>bins[key].y:bins[key]=p
	return PackedVector3Array(bins.values())

func gap(car:Node3D,shell:Node3D,points:PackedVector3Array)->float:
	if points.is_empty():return -INF
	var bounds:=AABB(points[0],Vector3.ZERO)
	for p in points:bounds=bounds.expand(p)
	var tops:=PackedFloat32Array();tops.resize(points.size());tops.fill(-INF)
	var meshes:=shell.find_children("*","MeshInstance3D",true,false)
	if shell is MeshInstance3D:meshes.append(shell)
	for n:MeshInstance3D in meshes:
		if not n.is_visible_in_tree() or not n.mesh:continue
		var t:=car.global_transform.affine_inverse()*n.global_transform
		var b:=t*n.get_aabb()
		if b.end.x<bounds.position.x or b.position.x>bounds.end.x or b.end.z<bounds.position.z or b.position.z>bounds.end.z or b.end.y<bounds.position.y-.12:continue
		var faces:=n.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var a:=t*faces[i];var c:=t*faces[i+1];var d:=t*faces[i+2]
			if maxf(a.y,maxf(c.y,d.y))<bounds.position.y-.15:continue
			var x0:=minf(a.x,minf(c.x,d.x));var x1:=maxf(a.x,maxf(c.x,d.x))
			var z0:=minf(a.z,minf(c.z,d.z));var z1:=maxf(a.z,maxf(c.z,d.z))
			if x1<bounds.position.x or x0>bounds.end.x or z1<bounds.position.z or z0>bounds.end.z:continue
			var u:=c-a;var v:=d-a;var det:=u.x*v.z-v.x*u.z
			if absf(det)<.00000001:continue
			for j in points.size():
				var p:=points[j]
				if p.x<x0 or p.x>x1 or p.z<z0 or p.z>z1:continue
				var w:=p-a;var s:=(w.x*v.z-v.x*w.z)/det;var h:=(u.x*w.z-w.x*u.z)/det
				if s>=0. and h>=0. and s+h<=1.:tops[j]=maxf(tops[j],a.y+u.y*s+v.y*h)
	var out:=INF
	for j in points.size():out=minf(out,tops[j]-points[j].y)
	return out

func run()->void:
	var f:=Fleet.new();var art:=Visual.new();var store:=Conditions.new(true);var link:=Seat.new()
	var a:=Visitor.new();root.add_child(a);a.avatar=Avatar.new();a.add_child(a.avatar)
	for row:Dictionary in [f.Roster.data.vehicles[0],f.Roster.data.vehicles[2],f.BMW.ROW]:
		var car:=Vehicle.new();car.freeze=true
		if not car.init_stage(row,art,store):check(false,"missing "+str(row.model_key));car.free();continue
		root.add_child(car);car.far_visual(false);f._register_cabin(car)
		for seat in 4:
			var local:Transform3D=f.seat_local_visual_frame(car,seat)
			link.attach(a,car,f._seat_local(car,seat),local)
			a.avatar.set_instant_vehicle_pose(true,seat!=0)
			var pts:=crest(car,a.avatar.body)
			if seat==0:
				# Include breathing/head motion throughout the actual chair clip.
				var length:float=a.avatar.animator.get_animation("sit_chair_idle").length
				for phase in [.125,.25,.375,.50,.625,.75,.875]:
					a.avatar.animator.seek(float(phase)*length,true)
					a.avatar.update_motion(.016,Vector3.ZERO,true,false,true,0.,false)
					pts.append_array(crest(car,a.avatar.body))
			var clearance:=gap(car,car.get_node("FleetVisual"),pts)
			check(clearance>=.014,"roof "+str(row.model_key)+" seat "+str(seat)+" gap "+str(clearance))
			var worst:=0.;var tilt:=0.
			for i in 24:
				var ifl:=float(i)
				car.global_transform=Transform3D(Basis.from_euler(Vector3(.25*sin(ifl*.26),.33+ifl*.02,PI*ifl/23.)),Vector3(ifl*1.5,3.+cos(ifl*.23),ifl*-.25))
				await process_frame
				if seat==0:a.avatar.update_motion(1./60.,Vector3.ZERO,true,false,true,0.,false)
				var actual:Transform3D=car.global_transform.affine_inverse()*a.avatar.global_transform
				worst=maxf(worst,actual.origin.distance_to(local.origin))
				tilt=maxf(tilt,maxf(actual.basis.y.distance_to(local.basis.y),actual.basis.z.distance_to(local.basis.z)))
			check(worst<.0001 and tilt<.0001,"fast/inversion mismatch "+str([worst,tilt]))
			print("CABIN private ",row.model_key," seat=",seat," crown_samples=",pts.size()," roof_gap_m=",clearance," max_local_m=",worst," max_axis_error=",tilt)
			link.release(a);a.avatar.set_instant_vehicle_pose(false);check(a.global_basis.y.dot(Vector3.UP)>.999,"exit restores up")
			car.global_transform=Transform3D.IDENTITY
		# Also release the actual shipped physics chassis, rather than only
		# inspecting deterministic transforms. No forces, recovery or velocity
		# writes after launch. Check rider after each solver/presentation frame.
		var launch:=Vector3(0,18,0);car.global_position=launch
		var frame:Transform3D=f.seat_local_visual_frame(car,0)
		link.attach(a,car,f._seat_local(car,0),frame);a.avatar.set_instant_vehicle_pose(true)
		car.freeze=false;car.sleeping=false;car.linear_velocity=Vector3(0,1,-67);car.angular_velocity=Vector3(.2,.1,4)
		var miss:=0.;var axis:=0.;var spd:=0.
		for i in 18:
			await physics_frame
			await process_frame
			spd=maxf(spd,car.linear_velocity.length())
			var rel:Transform3D=car.global_transform.affine_inverse()*a.avatar.global_transform
			miss=maxf(miss,rel.origin.distance_to(frame.origin));axis=maxf(axis,rel.basis.y.distance_to(frame.basis.y))
		var moved:=car.global_position.distance_to(launch)
		check(moved>8. and spd>58. and miss<.0001 and axis<.0001,"native moving rigid body "+str(row.model_key))
		print("CABIN dynamic ",row.model_key," speed_mps=",spd," moved_m=",moved," seat_miss_m=",miss," axis_err=",axis)
		link.release(a);a.avatar.set_instant_vehicle_pose(false);car.queue_free();await process_frame
	await npcs(art)
	a.queue_free();f.free();await process_frame
	print("CABIN_ATTACHMENT ",cases-failed,"/",cases," native ",Engine.get_version_info().string)
	quit(1 if failed else 0)

func npcs(art:RefCounted)->void:
	var models:Array=[{"model":"opel_astra_g"},{"model":"toyota_corolla_s_2012"}]
	for profile:Dictionary in preload("res://assets/traffic_fleet/roster.json").data.models:models.append({"model":profile.model,"traffic_profile":profile})
	# The dedicated clinic and supply vans author their own cab poses.
	models.append({"model":"clinic_transport","test_role":&"clinic_transport"})
	models.append({"model":"market_supply","test_role":&"market_supply"})
	for input:Dictionary in models:
		for variant in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04","0","4"]:
			var owner:bool=not String(variant).is_valid_int()
			if input.has("test_role") and (owner or int(variant)!=(0 if input.model=="clinic_transport" else 4)):continue
			var car:=Node3D.new();root.add_child(car)
			var skin:=TrafficSkin.new();var spec:=input.duplicate(true)
			spec.merge({"label":"","driver_model":int(variant) if not owner else 0,"driver_id":"native","tint":"#777777"})
			if owner:spec.household_driver={"id":"seat-check","own_art":true,"art":variant,"category":"adult"}
			if not skin.mount(car,art,input.get("test_role",&"regional_native"),spec) or not skin.set_detail(true) or not is_instance_valid(skin.driver):
				check(false,"missing NPC or shell "+str(spec.model));car.queue_free();continue
			await process_frame
			var pts:=crest(car,skin.driver.visual if owner else skin.driver.body)
			var clearance:=gap(car,skin.shell,pts)
			check(clearance>=.014,"NPC roof "+str(spec.model)+" owner="+str(owner)+" gap "+str(clearance))
			print("CABIN npc ",spec.model," rig=",variant," crown_samples=",pts.size()," roof_gap_m=",clearance)
			if owner and input.model=="opel_astra_g":
				for i in 4:
					skin.driver.position=preload("res://game/yozgand/school_taxi_register.gd").SEATS[i]
					var pg:=gap(car,skin.shell,crest(car,skin.driver.visual))
					check(pg>=.014,"school taxi seat="+str(i)+" rig="+str(variant)+" gap="+str(pg))
					print("CABIN taxi rider=",i," rig=",variant," roof_gap_m=",pg)
			skin.retire();car.queue_free();await process_frame
