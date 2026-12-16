extends SceneTree
## Isolated synthetic physics comparison. No production vehicle/road loaded.
## Both native bodies remain under the same unmodified automatic physics.
const Condition = preload("res://game/lr070_vehicle_condition.gd")
const LANES := [Vector3.ZERO, Vector3(8,0,0)]
const CAPSULE_R := .38
const CAPSULE_L := 1.38
const HALF := Vector3(CAPSULE_R,CAPSULE_R,CAPSULE_L*.5)
const PULSE := Vector3(0.0,0.0,-3.4)
var checks: Array[Dictionary] = []
var recorded := {}

class ContactWitness extends RigidBody3D:
	const ConditionModel = preload("res://game/lr070_vehicle_condition.gd")
	var observation := ConditionModel.new()
	var half_extent := Vector3.ONE
	var record_only := false
	var watch: Array[Dictionary] = []
	var lane := Vector3.ZERO
	var wall: StaticBody3D
	var floor: StaticBody3D
	var shape_node: CollisionShape3D
	var preview: MeshInstance3D
	var preview_material: StandardMaterial3D
	var elapsed_ms := 0
	var last_velocity := Vector3.ZERO
	var wall_ticks := 0
	var floor_ticks := 0
	var wall_sum_peak := 0.0
	var motion_peak := 0.0
	var activation_ticks := 0
	var last_wall_ms := -1000
	var onset_ms := -1000
	var episode := 0

	func install_preview() -> void:
		preview = MeshInstance3D.new()
		preview.name = "QAOnlyFrontScuffPreview"
		var patch := BoxMesh.new()
		patch.size = Vector3(.36,.19,.006)
		preview.mesh = patch
		preview.position = Vector3(0,.0,-half_extent.z-.02)
		preview_material = StandardMaterial3D.new()
		preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		preview.material_override = preview_material
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(preview)
		show_preview()

	func show_preview() -> void:
		if preview == null:
			return
		var style: Dictionary = observation.overlay_style(&"front")
		preview.visible = bool(style.visible)
		preview_material.albedo_color = style.tint
		preview_material.roughness = style.roughness

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		# Observation only: no state setter, apply_force/impulse, or additional
		# collider. Godot's default solver still owns both paired rigid bodies.
		var body_transform := state.transform
		var world_basis := body_transform.basis.orthonormalized()
		elapsed_ms += maxi(1,roundi(state.step * 1000.0))
		var sum_impulse := 0.0
		var floor_impulse := 0.0
		var centroid := Vector3.ZERO
		var direction := Vector3.ZERO
		var floor_direction := Vector3.ZERO
		var wall_contacts := 0
		var floor_contacts := 0
		for i in state.get_contact_count():
			var other: Object = state.get_contact_collider_object(i)
			if other != wall and other != floor:
				continue
			var contact_point := state.get_contact_local_position(i)
			var point_in_body := body_transform.affine_inverse() * contact_point
			# The fixture uses a locked orientation so the native contact
			# normal can be normalized into one inward-sign convention.
			var n := state.get_contact_local_normal(i).normalized()
			if n.length_squared() < .5:
				continue
			if n.dot(-point_in_body) < 0.0:
				n = -n
			var impulse := absf(state.get_contact_impulse(i).dot(world_basis*n))
			if other == wall:
				wall_contacts += 1
				centroid += point_in_body
				direction += n
				sum_impulse += impulse
			else:
				floor_contacts += 1
				floor_direction += n
				floor_impulse += impulse
		var notices: Array[Dictionary] = []
		if floor_contacts > 0:
			floor_ticks += 1
			# Real support record. Must not become a paint-side mark.
			var support_n := floor_direction.normalized()
			notices.append({"other":1,"episode":1,"onset_ms":elapsed_ms,
				"face_point":Vector3(0,-1,0),"inward":support_n,
				"ground_axis":support_n.dot(Vector3.UP),
				"motion":clampf(absf(last_velocity.y)/4.0,0.0,1.0),
				"impulse":clampf(floor_impulse/(mass*4.0),0.0,1.0)})
		if wall_contacts > 0:
			if elapsed_ms-last_wall_ms > 90:
				episode += 1
				onset_ms = elapsed_ms
			last_wall_ms = elapsed_ms
			wall_ticks += 1
			wall_sum_peak = maxf(wall_sum_peak,sum_impulse)
			var wall_n := direction.normalized()
			var closing := maxf(0.0,-last_velocity.dot(world_basis * wall_n))
			motion_peak = maxf(motion_peak,closing)
			notices.append({"other":2,"episode":episode,"onset_ms":onset_ms,
				"face_point":centroid/(float(wall_contacts)*half_extent),"inward":wall_n,
				"ground_axis":wall_n.dot(Vector3.UP),
				"motion":clampf(closing/4.0,0.0,1.0),
				"impulse":clampf(sum_impulse/(mass*4.0),0.0,1.0)})
		if not record_only and not notices.is_empty():
			var result: Dictionary = observation.observe_batch(elapsed_ms,notices,true)
			if result.ok and int(result.changes) > 0:
				activation_ticks += 1
				# Material mutation is deferred out of the physics callback.
				show_preview.call_deferred()
		if watch.size() < 160:
			watch.append({"p":body_transform.origin-lane,"v":state.linear_velocity,
				"w":state.angular_velocity,"basis":world_basis,"floor":floor_contacts,
				"wall":wall_contacts,"wall_impulse":sum_impulse})
		last_velocity = state.linear_velocity

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> bool:
	checks.append({"label":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))
	return passed

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func sample(other: int = 2, episode: int = 1, onset: int = 0) -> Dictionary:
	return {"other":other,"episode":episode,"onset_ms":onset,
		"face_point":Vector3(0,0,-1),"inward":Vector3(0,0,1),
		"ground_axis":0.0,"motion":.78,"impulse":.78}

func altered(row: Dictionary, key: String, value: Variant) -> Dictionary:
	var copied: Dictionary = row.duplicate(true)
	copied[key] = value
	return copied

func pure_controls() -> void:
	var reducer := Condition.new()
	var initial: Dictionary = reducer.diagnostics()
	var candidate := sample()
	var denied: Dictionary = reducer.observe_batch(1,[candidate],false)
	var empty: Dictionary = reducer.observe_batch(2,[],true)
	check("Non-authority, missing contact and malformed/corrupt batches cannot mark or consume accepted identity",
		not denied.ok and empty.ok and empty.reason == "idle" and reducer.diagnostics()==initial
		and not reducer.observe_batch(3,[altered(candidate,"impulse",INF)],true).ok
		and not reducer.observe_batch(3,[altered(candidate,"motion",NAN)],true).ok
		and not reducer.observe_batch(3,[altered(candidate,"onset_ms",400)],true).ok
		and not reducer.observe_batch(3,[{},candidate],true).ok and reducer.diagnostics()==initial)
	var ground := altered(candidate,"ground_axis",.96)
	var wrong := altered(candidate,"inward",Vector3(1,0,0))
	var low_motion := altered(candidate,"motion",.12)
	var low_impulse := altered(candidate,"impulse",.21)
	var underbody := altered(candidate,"face_point",Vector3(0,-1.02,-1))
	check("Ground-axis/underbody/wrong-normal/low-motion/low-impulse events intrinsically produce no cosmetic state change",
		reducer.observe_batch(4,[ground,wrong,low_motion,low_impulse,underbody],true).ok
		and reducer.diagnostics() == initial)
	var first: Dictionary = reducer.observe_batch(5,[candidate,candidate,altered(candidate,"impulse",.42)],true)
	var front: Dictionary = reducer.overlay_style(&"front")
	var repeat: Dictionary = reducer.observe_batch(6,[candidate],true)
	var stale: Dictionary = reducer.observe_batch(5,[candidate],true)
	var old: Dictionary = reducer.observe_batch(500,[candidate],true)
	check("Qualifying contact marks the matching face once; duplicate manifold, repeated epoch and stale replay cannot stack",
		first.ok and first.qualified == 1 and first.changes == 1 and front.level > 0 and front.visible
		and not reducer.overlay_style(&"left").visible and repeat.ok and repeat.changes == 0
		and not stale.ok and old.ok and old.changes == 0 and reducer.overlay_style(&"front") == front)
	var left_at := Vector3(-1,0,0)
	var left := altered(altered(sample(4,1,501),"face_point",left_at),"inward",Vector3(1,0,0))
	var stronger := altered(left,"impulse",.95)
	var weaker := altered(left,"impulse",.40)
	var p := Condition.new()
	var q := Condition.new()
	var got_p: Dictionary = p.observe_batch(501,[weaker,stronger],true)
	var got_q: Dictionary = q.observe_batch(501,[stronger,weaker],true)
	check("Winning observed contact is order-independent and marks the actually corroborated side only",
		got_p.ok and got_q.ok and got_p.changes == 1 and got_q.changes == 1
		and p.overlay_style(&"left") == q.overlay_style(&"left") and p.overlay_style(&"left").visible
		and not p.overlay_style(&"right").visible)
	var bound := Condition.new()
	var oversized: Array[Dictionary] = []
	for i in Condition.MAX_CONTACTS + 1:
		oversized.append(sample(i + 11,1,0))
	var refused: Dictionary = bound.observe_batch(0,oversized,true)
	var merged := 0
	for tick in [1,2,3,4]:
		var many: Array[Dictionary] = []
		for i in Condition.MAX_CONTACTS:
			many.append(sample(tick*100+i,1,tick))
		var batch: Dictionary = bound.observe_batch(tick,many,true)
		if batch.ok:
			merged += int(batch.qualified)
	var capped: Dictionary = bound.diagnostics()
	check("Hard eight-sample ingress, twenty-four recent contacts and five-level cosmetic saturation; no unbounded history",
		not refused.ok and merged == Condition.MAX_RECENT and capped.active_recent == Condition.MAX_RECENT
		and bound.overlay_style(&"front").level == Condition.MAX_MARK_LEVEL)
	var elapsed: Dictionary = bound.observe_batch(Condition.RECENT_WINDOW_MS+5,[sample(999,1,Condition.RECENT_WINDOW_MS+5)],true)
	check("Old transient contact keys expire without persistence, and reset is authority-only",
		elapsed.ok and elapsed.qualified == 1 and bound.diagnostics().active_recent == 1
		and not bound.reset_preview(Condition.RECENT_WINDOW_MS+6,false)
		and bound.reset_preview(Condition.RECENT_WINDOW_MS+6,true)
		and bound.diagnostics().active_recent == 0 and not bound.overlay_style(&"front").visible)
	var past_reset: Dictionary = bound.observe_batch(Condition.RECENT_WINDOW_MS+7,[sample(3000,1,Condition.RECENT_WINDOW_MS+5)],true)
	var new_episode: Dictionary = bound.observe_batch(Condition.RECENT_WINDOW_MS+8,[sample(3001,1,Condition.RECENT_WINDOW_MS+8)],true)
	check("A clear stays clear through an old still-reported manifold; a later genuinely new contact may mark again",
		past_reset.ok and past_reset.changes == 0 and new_episode.ok and new_episode.changes == 1)

func barrier(parent: Node3D, label: String, at: Vector3, size_m: Vector3) -> StaticBody3D:
	var road := StaticBody3D.new()
	road.name = label
	road.position = at
	road.collision_layer = 1
	road.collision_mask = 2
	var m := PhysicsMaterial.new()
	m.friction = 0
	m.bounce = 0
	road.physics_material_override = m
	var shell := BoxShape3D.new()
	shell.size = size_m
	var collider := CollisionShape3D.new()
	collider.shape = shell
	road.add_child(collider)
	parent.add_child(road)
	return road

func body(parent: Node3D, offset: Vector3, speed: Vector3, passive: bool) -> ContactWitness:
	var actor := ContactWitness.new()
	actor.record_only = passive
	actor.half_extent = HALF
	actor.lane = offset
	actor.mass = 6.0
	actor.position = offset + Vector3(0,.41,0)
	actor.collision_layer = 2
	actor.collision_mask = 1
	actor.lock_rotation = true
	actor.can_sleep = false
	actor.continuous_cd = true
	actor.contact_monitor = true
	actor.max_contacts_reported = 8
	actor.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	actor.linear_damp = 0.0
	var material := PhysicsMaterial.new()
	material.friction = 0
	material.bounce = 0
	actor.physics_material_override = material
	var surface := CapsuleShape3D.new()
	surface.radius = CAPSULE_R
	surface.height = CAPSULE_L
	var geometry := CollisionShape3D.new()
	geometry.shape = surface
	geometry.rotation.x = PI*.5
	actor.shape_node = geometry
	actor.add_child(geometry)
	parent.add_child(actor)
	actor.linear_velocity = speed
	actor.install_preview()
	return actor

func comparisons(left: ContactWitness, right: ContactWitness) -> Dictionary:
	var errors := Vector3.ZERO
	var impulse_delta := 0.0
	var matches := left.watch.size() == right.watch.size() and not left.watch.is_empty()
	var rotations_match := true
	for i in mini(left.watch.size(),right.watch.size()):
		var a: Dictionary = left.watch[i]
		var b: Dictionary = right.watch[i]
		errors.x = maxf(errors.x,a.p.distance_to(b.p))
		errors.y = maxf(errors.y,a.v.distance_to(b.v))
		errors.z = maxf(errors.z,a.w.distance_to(b.w))
		impulse_delta = maxf(impulse_delta,absf(float(a.wall_impulse)-float(b.wall_impulse)))
		matches = matches and a.floor == b.floor and a.wall == b.wall
		rotations_match = rotations_match and (a.basis as Basis).is_equal_approx(b.basis)
	var good := matches and rotations_match and errors.x <= .0002 and errors.y <= .001 and errors.z <= .001 and impulse_delta <= .007
	return {"ok":good,"position_delta_m":errors.x,"linear_delta":errors.y,"angular_delta":errors.z,
		"impulse_delta":impulse_delta,"contacts_match":matches,"rotations_match":rotations_match,"samples":left.watch.size()}

func witnessed_case(speed: Vector3, duration: int, pair: bool = false) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var floors: Array[StaticBody3D] = []
	var walls: Array[StaticBody3D] = []
	for i in (2 if pair else 1):
		var offset: Vector3 = LANES[i]
		floors.append(barrier(world,"Ground%d" % i,offset+Vector3(0,-.12,-1),Vector3(3,.24,5)))
		walls.append(barrier(world,"Wall%d" % i,offset+Vector3(0,.90,-1.55),Vector3(2.4,1.8,.16)))
	await frames(4)
	var watched := body(world,LANES[0],speed,false)
	watched.floor = floors[0]
	watched.wall = walls[0]
	var passive: ContactWitness
	if pair:
		passive = body(world,LANES[1],speed,true)
		passive.floor = floors[1]
		passive.wall = walls[1]
	await frames(duration)
	await process_frame
	var style: Dictionary = watched.observation.overlay_style(&"front")
	var genuine := watched.preview.is_visible_in_tree() and watched.preview.mesh is BoxMesh \
		and watched.preview.material_override == watched.preview_material and watched.preview_material.albedo_color.a > .05 \
		and watched.preview_material.roughness > .64
	var samples: Dictionary = comparisons(watched,passive) if pair else {}
	var ordinary_collider_count := 0
	for node in watched.get_children():
		if node is CollisionShape3D:
			ordinary_collider_count += 1
	var native_capsule := watched.shape_node.shape as CapsuleShape3D
	var preserved := ordinary_collider_count == 1 and is_equal_approx(native_capsule.radius,CAPSULE_R) and is_equal_approx(native_capsule.height,CAPSULE_L)
	if pair:
		var control_capsule := passive.shape_node.shape as CapsuleShape3D
		preserved = preserved and is_equal_approx(native_capsule.radius,control_capsule.radius) and is_equal_approx(native_capsule.height,control_capsule.height)
	var before := watched.position
	var cleared := watched.observation.reset_preview(watched.elapsed_ms+1,true)
	watched.show_preview()
	var unclipped_reset := cleared and not watched.preview.visible and watched.preview_material.albedo_color.a == 0.0 \
		and watched.position == before and ordinary_collider_count == 1
	var result := {"speed_z":speed.z,"wall_ticks":watched.wall_ticks,"floor_ticks":watched.floor_ticks,
		"nearest_impulse":watched.wall_sum_peak,"closing_peak":watched.motion_peak,"appearance_changes":watched.activation_ticks,
		"level":style.level,"actual_preview_surface":genuine,"collision_unchanged":preserved,
		"clear_without_pose":unclipped_reset,"paired_physics":samples}
	world.queue_free()
	await frames(9)
	return result

func run() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 0
	pure_controls()
	var parked := await witnessed_case(Vector3.ZERO,65)
	var light := await witnessed_case(Vector3(0,0,-.57),130)
	var impact := await witnessed_case(PULSE,70,true)
	recorded = {"parked":parked,"low_tap":light,"actual_contact":impact}
	check("Actual resting floor contact and actual low-speed tap stay cosmetically pristine",
		parked.floor_ticks > 30 and parked.wall_ticks == 0 and parked.level == 0 and not parked.actual_preview_surface
		and light.floor_ticks > 30 and light.wall_ticks > 0 and light.closing_peak > .1 and light.level == 0
		and light.appearance_changes == 0 and not light.actual_preview_surface,[parked,light])
	check("Actual solver contact emits one front scuff on a real independent MeshInstance material, removable without moving the body",
		impact.wall_ticks > 0 and impact.nearest_impulse > 0.0 and impact.closing_peak > .96
		and impact.appearance_changes == 1 and impact.level > 0
		and impact.actual_preview_surface and impact.clear_without_pose,impact)
	check("The preview and passive-control physics trajectories, solver contacts and original hull agree",
		impact.collision_unchanged and impact.paired_physics.ok and impact.paired_physics.samples >= 60,impact.paired_physics)
	var failed := checks.filter(func(item: Dictionary): return not item.passed).size()
	var out := FileAccess.open("user://lr070-vehicle-condition.json",FileAccess.WRITE)
	if out == null:
		push_error("Cannot preserve assigned visual-only condition receipt")
		failed += 1
	else:
		out.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),
			"checks":checks,"records":recorded,"failed":failed,"rendered_capture":false},"  "))
		out.close()
	print("OROM_LR070_COSMETIC_CONDITION_" + ("OK" if failed == 0 else "REFUSED") + " checks=" + str(checks.size()) + " failed=" + str(failed))
	quit(0 if failed == 0 else 1)
