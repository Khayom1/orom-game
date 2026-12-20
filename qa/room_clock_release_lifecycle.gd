extends SceneTree
## Uses real VisitLighting with the same detached-sun order as room teardown.
const Lighting = preload("res://game/yozgand/visit_lighting.gd")
const Clock = preload("res://game/yozgand/market_day.gd")
var checks := 0
var failures := 0

class Avatar extends Node3D:
	var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("ROOM_RELEASE_FAIL ", label)

func run() -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	var layer := WorldEnvironment.new()
	layer.environment = Environment.new()
	layer.environment.sky = Sky.new()
	layer.environment.sky.sky_material = ProceduralSkyMaterial.new()
	view.add_child(layer)
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	var avatar := Avatar.new()
	avatar.camera = Camera3D.new()
	avatar.add_child(avatar.camera)
	view.add_child(avatar)
	var ui := Control.new()
	root.add_child(ui)
	var lighting := Lighting.new()
	ui.add_child(lighting)
	check(lighting.setup(view,ui,avatar), "native environment and UI")
	var room := Clock.new()
	var other := Clock.new()
	lighting.bind_district_clock(room)
	check(lighting._clock == room and not lighting.mode_button.visible, "room calendar owns control")
	lighting.release_room_clock(other,2,true)
	check(lighting._clock == room and not lighting.mode_button.visible, "wrong owner cannot release")
	lighting.release_room_clock(room,1,true)
	check(lighting._clock == null and lighting.mode == 1 and lighting.mode_button.visible, "live manual dusk restored")
	lighting.bind_district_clock(room)
	var room_period: int = lighting.mode
	view.remove_child(sun)
	lighting.release_room_clock(room,2,true)
	check(lighting._clock == null and not lighting.is_physics_processing(), "detached sun releases calendar")
	check(lighting.mode == room_period and not lighting.mode_button.visible, "dead scene does not update manual controls")
	sun.free()
	lighting.release_room_clock(room,0,true)
	check(lighting.mode == room_period, "duplicate release is inert")
	print("ROOM_RELEASE ",checks-failures,"/",checks)
	quit(1 if failures else 0)
