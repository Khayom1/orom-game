extends Node3D
## Behavior-independent visual library. No collision, ownership, animation
## ticking, save or network authority here. All poses are local bone rotations.
const Profiles = preload("res://game/fauna_art/cattle_profiles.gd")
const Geometry = preload("res://game/fauna_art/cattle_mesh.gd")
static var _surfaces := {}
var skeleton: Skeleton3D
var model: MeshInstance3D
var morph_id := ""
var cohort: StringName
var variant := -1
var near_detail := true
var _profile := {}

func configure(age: StringName, choice: int, near: bool=true) -> bool:
	if skeleton!=null: return false
	var anatomy: Dictionary = Profiles.get_profile(age,choice)
	if anatomy.is_empty(): return false
	_profile=anatomy
	morph_id=anatomy.id
	cohort=age
	variant=choice
	skeleton=Skeleton3D.new()
	skeleton.name="CattleSkeleton"
	add_child(skeleton)
	var joints: Array[Vector3] = Profiles.landmarks(anatomy)
	var skin := Skin.new()
	skin.resource_name=morph_id+" inverse rest transforms"
	for i in joints.size():
		var name_exact: String=Profiles.NAMES[i]
		var parent: int = Profiles.PARENTS[i]
		skeleton.add_bone(name_exact)
		skeleton.set_bone_parent(i,parent)
		var arm := joints[i]-(Vector3.ZERO if parent<0 else joints[parent])
		skeleton.set_bone_rest(i,Transform3D(Basis.IDENTITY,arm))
		skin.add_bind(i,Transform3D(Basis.IDENTITY,-joints[i]))
	skeleton.reset_bone_poses()
	model=MeshInstance3D.new()
	model.name="CattleSkinnedSurface"
	add_child(model)
	model.skeleton=NodePath("../CattleSkeleton")
	model.skin=skin
	model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	set_lod(near)
	return true

func set_lod(near: bool) -> void:
	if model==null: return
	near_detail=near
	var key := String(cohort)+":"+morph_id+(":near" if near else ":far")
	if not _surfaces.has(key):
		_surfaces[key]=Geometry.new().generate(_profile,near)
	model.mesh=_surfaces[key]
	# Conservative animated extent, not a collision proxy or a measured
	# resting envelope. Avoid premature culling of a downturned neck/leg.
	model.custom_aabb=model.mesh.get_aabb().grow(.32 if cohort==&"adult" else .23)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func apply_rotations(values: Dictionary) -> bool:
	if skeleton==null or values.size()>skeleton.get_bone_count(): return false
	var accepted := {}
	for key in values:
		if not (key is String or key is StringName): return false
		var id := skeleton.find_bone(String(key))
		var rotation: Variant = values[key]
		if id<0 or not rotation is Quaternion or not rotation.is_finite(): return false
		if not is_equal_approx(rotation.length_squared(),1): return false
		accepted[id]=rotation
	for id: int in accepted:
		skeleton.set_bone_pose_rotation(id,accepted[id])
	return true

func rest_pose() -> void:
	if skeleton!=null: skeleton.reset_bone_poses()

func visual_envelope() -> Dictionary:
	if model==null or model.mesh==null: return {}
	var limits: Dictionary = Profiles.envelope(_profile)
	limits.rest_bounds=model.mesh.get_aabb()
	limits.lod=0 if near_detail else 1
	limits.has_gameplay_collision=false
	return limits

func hoof_tips() -> Array[Vector3]:
	# The visual contact anchors, not physics contacts. Each is the authored
	# toe center under its hoof bone. Integration may use these for ground IK.
	var tips: Array[Vector3]=[]
	if skeleton==null:return tips
	var d: Vector3 = _profile.frame
	for index in Profiles.ANKLES:
		tips.append(skeleton.get_bone_global_pose(index)*Vector3(0,-d.y*.044+.003,-.014))
	return tips
