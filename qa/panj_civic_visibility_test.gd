extends SceneTree
## Godot source or isolated Android-preset PCK; this script never enters export.
const Policy = preload("res://game/yozgand/civic_near_policy.gd")
const School = preload("res://assets/school/school_site.gd")
const Hospital = preload("res://assets/hospital/hospital_site.gd")
const Reception = preload("res://assets/reception/reception_site.gd")
const Bazaar = preload("res://assets/bazaar/bazaar_site.gd")
const Shop = preload("res://assets/storefronts/storefront_site.gd")
var _rows: Array[Dictionary] = []
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, key: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PANJ_CIVIC_VISIBILITY: " + key)

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _collision(site: Node3D) -> Array:
	var result: Array = []
	for n: CollisionShape3D in site.find_children("*", "CollisionShape3D", true, false):
		result.append([site.get_path_to(n), n.get_instance_id(), n.shape.get_rid(), n.global_transform, n.disabled])
	return result

func _render_box(site: Node3D, model: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var items := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: items.push_front(model)
	for mesh: MeshInstance3D in items:
		if mesh.mesh == null: continue
		var b: AABB = site.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		result = b if first else result.merge(b)
		first = false
	return result

func _resident(row: Dictionary) -> bool:
	return is_instance_valid(row.site.get("_near"))

func _turn(row: Dictionary, inward: bool) -> void:
	var c: Camera3D = row.camera
	var at: Vector3 = row.site.global_position + Vector3.UP * 2.5
	c.look_at(at if inward else c.global_position + Vector3.BACK * 20.)

func _ensure_near() -> void:
	for _tick in 100:
		if _rows.all(_resident): return
		await _wait(.04)

func _run() -> void:
	var lawn := Node3D.new()
	root.add_child(lawn)
	var legacy = Hospital.new()
	legacy.position.x = -200.
	lawn.add_child(legacy)
	legacy.update_for_observer(legacy.global_position + Vector3.BACK * 27.)
	var i := 0
	for site: Node3D in [School.new(), Hospital.new(), Reception.new(), Bazaar.new(), Shop.new("grocery"), Shop.new("pharmacy")]:
		var title := ["school","hospital","reception","bazaar","grocery","pharmacy"][i] as String
		site.name = title
		site.position.x = float(i) * 130.
		i += 1
		var camera := Camera3D.new()
		camera.position = site.position + Vector3(0, 2.5, 29.)
		lawn.add_child(camera)
		camera.look_at(camera.global_position + Vector3.BACK * 20.)
		var row := {"site":site, "camera":camera, "sources":[camera], "viewer":Vector3.INF}
		site.near_policy = Policy.new(func(): return row.sources, func(): return row.viewer)
		lawn.add_child(site)
		_turn(row,false)
		site.update_for_observer(camera.global_position)
		row.collision = _collision(site)
		_rows.append(row)
	await _wait(.5)
	_check(is_instance_valid(legacy.get("_near")), "legacy observer radius remains")
	for row in _rows:
		_check(not _resident(row) and row.site.get("_far").visible and not row.site.get("_loading"), "cold look-away " + str(row.site.name))
		_check(not row.collision.is_empty(), "initial physical hulls " + str(row.site.name))
		_turn(row,true)
	await _ensure_near()
	for row in _rows:
		_check(_resident(row), "rotation alone streams " + str(row.site.name))
		if not _resident(row): continue
		var near: Node3D = row.site.get("_near")
		_check(not row.site.get("_far").visible, "near draws without a second facade")
		var bounds: AABB = row.site.near_policy.local_envelope
		var near_box := _render_box(row.site, near)
		_check(bounds.encloses(near_box), "conservative authentic AABB " + str(row.site.name) + " far envelope:" + str(bounds) + " near box:" + str(near_box))
		row.weak_near = weakref(near)
		var mesh_array := near.find_children("*", "MeshInstance3D", true, false)
		if near is MeshInstance3D: mesh_array.push_front(near)
		if not mesh_array.is_empty(): row.weak_mesh = weakref(mesh_array[0].mesh)
		_turn(row,false)
	await _wait(.35)
	for row in _rows:
		_check(_resident(row), "short swipe keeps model " + str(row.site.name))
	# Only one site has a live viewer in an occupied door; another is seen
	# through a second viewport's camera in the same World3D.
	_rows[0].viewer = _rows[0].site.global_position + Vector3(0, 1.2, 9.3)
	var preview := SubViewport.new()
	preview.world_3d = lawn.get_world_3d()
	root.add_child(preview)
	var preview_camera := Camera3D.new()
	preview.add_child(preview_camera)
	preview_camera.global_position = _rows[1].camera.global_position
	preview_camera.look_at(_rows[1].site.global_position + Vector3.UP * 2.5)
	(_rows[1].sources as Array).append(preview_camera)
	await _wait(2.45)
	_check(_resident(_rows[0]), "occupied entrance remains detailed")
	_check(_resident(_rows[1]), "second camera remains detailed")
	for j in range(2, _rows.size()):
		var row: Dictionary = _rows[j]
		_check(not _resident(row) and row.site.get("_far").visible, "long look-away restores far " + str(row.site.name))
		_check(row.has("weak_near") and row.weak_near.get_ref() == null, "near node physically freed")
		_check(not row.has("weak_mesh") or row.weak_mesh.get_ref() == null, "near mesh resource released")
	_rows[0].viewer = Vector3.INF
	(_rows[1].sources as Array).erase(preview_camera)
	await _wait(2.45)
	for row in _rows:
		_check(not _resident(row) and _collision(row.site) == row.collision, "identical physics across eviction " + str(row.site.name))
		_turn(row,true)
	await _ensure_near()
	for row in _rows:
		_check(_resident(row) and _collision(row.site) == row.collision, "re-admission preserves collision " + str(row.site.name))
	preview.queue_free()
	lawn.queue_free()
	_rows.clear()
	await _wait(.25)
	print("PANJ_CIVIC_VISIBILITY checks=",checks," failures=",failures," sites=6")
	quit(1 if failures else 0)
