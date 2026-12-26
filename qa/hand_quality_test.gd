extends SceneTree
## Actual imported-skin comparison against source16's original thumb pole.
## Mathematical assertions complement, and do not replace, the close Mobile views.
const Visual=preload("res://game/character_visual.gd")
const Model=preload("res://game/phone_model.gd")
const HandSkin=preload("res://qa/hand_skin.gd")
const SOURCES := ["game/character_visual.gd","game/phone_model.gd","qa/hand_skin.gd","qa/hand_quality_test.gd"]
const ASSETS := ["assets/characters/player.glb","assets/characters/player_arms.glb"]

class OriginalPole:
	extends "res://game/character_visual.gd"
	func _phone_thumb_pole(_rig:Skeleton3D,_cache:Dictionary)->Vector3:
		return _phone_basis.x-_phone_basis.z*.45

var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]

func _initialize()->void:run.call_deferred()
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func hashes(paths:Array)->Dictionary:
	var result:Dictionary={}
	for path in paths:result[path]=FileAccess.get_sha256("res://"+path)
	return result

func state(avatar:Node3D,handset:Transform3D)->Dictionary:
	var rig:Skeleton3D=avatar.skeleton
	var vertices:Array[Dictionary]=HandSkin.points(avatar,"R")
	var wrist:int=rig.find_bone("Bip01 R Hand")
	var thumb:int=rig.find_bone("Bip01 R Finger0")
	var relative:Basis=rig.get_bone_rest(thumb).basis.inverse()*rig.get_bone_global_pose(wrist).basis.inverse()*rig.get_bone_global_pose(thumb).basis
	var angle:float=relative.orthonormalized().get_rotation_quaternion().get_angle()
	angle=minf(angle,TAU-angle)
	var volumes:Array[float]=[]
	for point:Dictionary in vertices:
		var thumb_weight:=0.0;var palm_weight:=0.0
		var posed:=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
		var rest:=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
		for influence:Dictionary in point.influences:
			var index:int=influence.bone;var weight:float=influence.weight
			var name:=rig.get_bone_name(index)
			if name=="Bip01 R Hand":palm_weight+=weight
			if name.begins_with("Bip01 R Finger0"):thumb_weight+=weight
			var current:Basis=rig.get_bone_global_pose(index).basis*(influence.bind as Transform3D).basis
			var original:Basis=rig.get_bone_global_rest(index).basis*(influence.bind as Transform3D).basis
			for axis in 3:
				posed[axis]+=current[axis]*weight
				rest[axis]+=original[axis]*weight
		if thumb_weight>.05 and palm_weight>.05:
			var change:=Basis(posed[0],posed[1],posed[2])*Basis(rest[0],rest[1],rest[2]).inverse()
			volumes.append(change.determinant())
	var minimum:=INF;var mean:=0.0
	for value:float in volumes:minimum=minf(minimum,value);mean+=value
	mean/=maxi(volumes.size(),1)
	var joints:Array[Vector3]=[]
	var local_positions:Array[Vector3]=[]
	for suffix in ["","1","2"]:
		var index:=rig.find_bone("Bip01 R Finger0"+suffix)
		joints.append(rig.global_transform*rig.get_bone_global_pose(index).origin)
		local_positions.append(rig.get_bone_pose_position(index))
	var lengths:=[joints[0].distance_to(joints[1]),joints[1].distance_to(joints[2])]
	return {"skin":HandSkin.phone_contacts(avatar,handset,vertices),"thumb_root_degrees":rad_to_deg(angle),
		"thenar_vertices":volumes.size(),"thenar_min_volume":minimum,"thenar_mean_volume":mean,
		"segments":lengths,"local_positions":local_positions,"tip_handset":handset.affine_inverse()*joints[2],
		"contact_ready":avatar.phone_contact_ready(handset*Model.GRIP_OFFSET,handset)}

func run()->void:
	DirAccess.make_dir_recursive_absolute("res://build")
	var sources:=hashes(SOURCES);var assets:=hashes(ASSETS)
	var world:=Node3D.new();root.add_child(world)
	var before:=OriginalPole.new();var after:=Visual.new()
	world.add_child(before);world.add_child(after)
	for yaw:float in [0.0,1.2,-2.1]:
		var heading:=Basis(Vector3.UP,yaw)
		var handset:=Transform3D(heading*Basis(Vector3.RIGHT,.12)*Basis(Vector3.FORWARD,.025),heading*Vector3(.16,1.34,-.33))
		for frame in 65:
			for avatar:Node3D in [before,after]:
				avatar.set_phone_pose(handset*Model.GRIP_OFFSET,1.0,handset.basis)
				avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,yaw,true)
		var old:=state(before,handset);var current:=state(after,handset)
		observations.append({"yaw":yaw,"original":old,"candidate":current})
		check("thumb root relaxes without changing the physical contact at yaw %.1f"%yaw,
			old.thumb_root_degrees>100.0 and current.thumb_root_degrees<30.0
			and (current.tip_handset as Vector3).distance_to(Vector3(.044,-.018,-.012))<.0003,current)
		check("actual thenar blended skin retains more volume at yaw %.1f"%yaw,
			old.thenar_vertices==22 and current.thenar_vertices==22
			and current.thenar_mean_volume>.90 and current.thenar_min_volume>.50
			and current.thenar_mean_volume>old.thenar_mean_volume+.35)
		check("all five actual digit surfaces stay outside glass and case at yaw %.1f"%yaw,
			current.contact_ready and current.skin.vertices==459 and current.skin.digits.size()==5
			and current.skin.screen_intrusions==0 and current.skin.deep_case_intrusions==0
			and current.skin.digits.values().all(func(distance):return distance<.008),current.skin)
		var translations_unchanged:=true
		for joint in 3:
			translations_unchanged=translations_unchanged and (current.local_positions[joint] as Vector3).distance_to(old.local_positions[joint])<.000001
		check("authored thumb segment lengths remain unchanged at yaw %.1f"%yaw,
			absf(current.segments[0]-.0282776)<.0002 and absf(current.segments[1]-.0310047)<.0002
			and translations_unchanged)
		var unchanged:=true;var first_person_matches:=true
		var rig:Skeleton3D=after.skeleton;var original_rig:Skeleton3D=before.skeleton;var arms:Skeleton3D=after.arms_skeleton
		for bone in rig.get_bone_count():
			var name:=rig.get_bone_name(bone)
			if not name.begins_with("Bip01 R Finger0"):
				unchanged=unchanged and rig.get_bone_global_pose(bone).is_equal_approx(original_rig.get_bone_global_pose(bone))
			var arm_bone:=arms.find_bone(name)
			if arm_bone>=0:first_person_matches=first_person_matches and rig.get_bone_global_pose(bone).is_equal_approx(arms.get_bone_global_pose(arm_bone))
		check("wrist/four fingers/other body bones retain their evaluated transforms at yaw %.1f"%yaw,unchanged)
		check("first-person skin copies the exact improved body pose at yaw %.1f"%yaw,first_person_matches)
	for frame in 40:
		for avatar:Node3D in [before,after]:
			avatar.set_phone_pose(Vector3.ZERO,0.0)
			avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,0.0,false)
	check("pocketing releases the procedural grip",after._phone_weight==0.0 and not after._first_person)
	var unchanged:=hashes(SOURCES)==sources and hashes(ASSETS)==assets
	check("original assets and source remain unchanged during the gate",unchanged)
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/hand-quality-native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"observations":observations,"source_hashes":sources,"asset_hashes":assets,"source_unchanged":unchanged,"engine":Engine.get_version_info().string,"scope":"Actual imported skin compared with source16 original pole, same tip targets and original assets. A mathematical native gate does not approve close-view realism."},"\t"))
	# Renderer instances must release their override RIDs before the last
	# Resource references are released. Preserve all imported-skin checks.
	var retained:Array[Material]=[]
	for mesh:MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
		if mesh.material_override!=null:retained.append(mesh.material_override)
		if mesh.material_overlay!=null:retained.append(mesh.material_overlay)
		if mesh.mesh!=null:
			for slot:int in mesh.mesh.get_surface_count():
				var override:=mesh.get_surface_override_material(slot)
				if override!=null:
					retained.append(override)
					print("HAND_TEARDOWN retained=",mesh.get_path()," slot=",slot," material=",override.resource_name)
					mesh.set_surface_override_material(slot,null)
		mesh.material_override=null;mesh.material_overlay=null
	for i in 4:await process_frame
	world.queue_free()
	for i in 4:await process_frame
	retained.clear()
	for i in 2:await process_frame
	print("OROM_HAND_QUALITY_OK" if passed else "OROM_HAND_QUALITY_FAILED")
	quit(0 if passed else 1)
