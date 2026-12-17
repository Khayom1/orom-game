extends Node
## Optional inspection controls, completely separate from repeatable captures.
var studio
var index := 0
var paint_index := 0
var targets := {}
var pose := {}
var seconds := 0.
var label: Label

func start(scene: Node3D) -> void:
	studio = scene
	label = Label.new()
	label.position = Vector2(18,16)
	label.add_theme_constant_override("outline_size",5)
	label.add_theme_font_size_override("font_size",16)
	add_child(label)
	select_view(0)

func select_view(step: int) -> void:
	var names := studio.VIEWS.keys() as Array
	index = wrapi(index + step, 0, names.size())
	var id: String = names[index]
	studio.view(id)
	paint_index = maxi(0,studio.Rig.PAINT.keys().find(id))
	for part in studio.Rig.PARTS.slice(0,6):
		var opened: bool = id == "open" or (id == "doors" and part.begins_with("Door"))
		pose[part] = float(opened)
		targets[part] = float(opened)
	label.text = "ASTRA G   /   " + id.to_upper() + "     ·     ← →  View     ·     Drag  Orbit     ·     Scroll  Zoom     ·     P  Paint     ·     1–6  Panels     ·     H  Hide"

func _process(delta: float) -> void:
	seconds += delta
	if studio.rain.visible:
		studio.rig.wipers(true,seconds)
		studio.rain.position.y = -fmod(seconds*4.,1.4)
	for part in targets:
		if pose[part] != targets[part]:
			pose[part] = move_toward(pose[part],targets[part],1.6*delta)
			studio.rig.panel(part,pose[part])

func _unhandled_input(event: InputEvent) -> void:
	var camera: Camera3D = studio.cam
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_RIGHT,KEY_SPACE: select_view(1)
			KEY_LEFT: select_view(-1)
			KEY_H: label.visible = not label.visible
			KEY_P:
				paint_index = (paint_index+1)%studio.Rig.PAINT.size()
				studio.rig.paint(studio.Rig.PAINT.keys()[paint_index])
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
				var part: String = studio.Rig.PARTS[event.keycode-KEY_1]
				targets[part] = 1.0-targets[part]
			KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.fov = maxf(6.,camera.fov*.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.fov = minf(90.,camera.fov/.9)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if studio.VIEWS.keys()[index] in ["cabin","driver"]:
			camera.rotation.y -= event.relative.x*.005
			camera.rotation.x = clampf(camera.rotation.x-event.relative.y*.005,-1.4,1.4)
		else:
			var offset: Vector3 = camera.position-studio.CENTER
			var azimuth: float = atan2(offset.x,offset.z)-event.relative.x*.007
			var elevation := clampf(asin(offset.normalized().y)+event.relative.y*.006,-.05,1.54)
			var direction := Vector3(sin(azimuth)*cos(elevation),sin(elevation),cos(azimuth)*cos(elevation))
			camera.look_at_from_position(studio.CENTER+direction*offset.length(),studio.CENTER)
