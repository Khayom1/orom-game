extends StaticBody3D
## Read-only room contact for one host-published taxi/van; an observer's
## interpolation must never push a player or teleport a solid across one.
const Roster:=preload("road_vehicle_catalog.gd")
const CLEAR_MASK:=2|4|8|16
var hull:=CollisionShape3D.new()
var box:=BoxShape3D.new()
var probe:=PhysicsShapeQueryParameters3D.new()
var padded:=BoxShape3D.new()
func setup(spec:Dictionary)->void:
	collision_layer=0;collision_mask=0
	box.size=Vector3(1.73,1.29,4.14);hull.position=Vector3(0,.83,0)
	if spec.has("traffic_profile"):
		box.size=Roster.vector(spec.traffic_profile.hull)
		hull.position=Roster.vector(spec.traffic_profile.hull_center)
	hull.name="VehicleHull";hull.shape=box;add_child(hull)
	probe.shape=padded;probe.collision_mask=CLEAR_MASK;probe.exclude=[get_rid()]
	set_meta(&"impact_material",&"metal");set_meta(&"district_job",spec.role)
func _near(at:Transform3D,observer:Vector3)->bool:
	# A car with the visitor aboard has the visitor at its seat. Include
	# a long van and their nearest bumper before skipping far-away casts.
	return at.origin.distance_squared_to(observer)<16.*16.
func follow(target:Transform3D,observer:Vector3)->bool:
	var before:=global_transform
	var motion:=target.origin-before.origin
	var angle:=before.basis.get_rotation_quaternion().angle_to(target.basis.get_rotation_quaternion())
	if collision_layer!=0 and motion.length_squared()<1e-10 and angle<1e-6:return true
	if not _near(before,observer) and not _near(target,observer):
		collision_layer=0;global_transform=target;return true
	var space:=get_world_3d().direct_space_state
	if collision_layer==0:
		# No correction writes to the local walker or to driven cars. If a
		# fresh snapshot appears over an occupant, do not materialize a hull.
		padded.size=box.size+Vector3.ONE*.016
		probe.transform=target*hull.transform;probe.motion=Vector3.ZERO
		if not space.intersect_shape(probe,1).is_empty():return false
		global_transform=target;collision_layer=16;return true
	# A rotating corner can enter the local capsule even when both hull
	# origins are clear. The expanded box bounds every interpolated angle.
	var radius:=hull.position.length()+box.size.length()*.5
	var pad:=2.*radius*sin(angle*.5)+.006
	padded.size=box.size+Vector3.ONE*(2.*pad)
	probe.transform=before*hull.transform;probe.motion=Vector3.ZERO
	# Exact/near pre-existing contacts sometimes happen because the player
	# approached a parked hull. A conservative hold, not a player shove.
	if not space.intersect_shape(probe,1).is_empty():return false
	if motion.length_squared()>1e-10:
		probe.motion=motion
		var fractions:=space.cast_motion(probe)
		if fractions.size()!=2 or fractions[0]<.999:return false
	probe.transform=target*hull.transform;probe.motion=Vector3.ZERO
	if not space.intersect_shape(probe,1).is_empty():return false
	global_transform=target
	return true
