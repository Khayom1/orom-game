extends SceneTree
## Drives the actual Panj focus entry, with six probes recording source and observer work.
class Panj extends "res://game/yozgand/panj_civic_arrival.gd":
	var probes := 0
	var supplied: Array[Camera3D] = []
	func _current_cameras() -> Array[Camera3D]:
		probes += 1
		return supplied.duplicate()

class Site extends Node3D:
	var writes := 0
	var updates := 0
	var sources: Array[Camera3D] = []
	var observer := Vector3.INF
	func set_camera_sources(cameras: Array) -> void:
		writes += 1
		sources.assign(cameras)
	func update_for_observer(at: Vector3) -> void:
		updates += 1
		observer = at

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var panj := Panj.new()
	root.add_child(panj)
	assert(panj.prepare(Vector3(280, 92, 1572), Vector3(280, 92, 1562)))
	panj.built = true
	var first := Camera3D.new()
	var lens := Camera3D.new()
	root.add_child(first)
	root.add_child(lens)
	for i in 6:
		var site := Site.new()
		panj.add_child(site)
		panj.art[i] = site
	var fidelity := true
	for i in 240:
		match i:
			0: panj.supplied.assign([first])
			80: panj.supplied.assign([first, lens])
			120: lens.free(); panj.supplied.assign([first])
			200: panj.supplied.clear()
		var at := panj.approach_origin + Vector3(float(i % 13),0,-22)
		panj.update_focus(at)
		for site: Site in panj.art.values():
			fidelity = fidelity and site.sources == panj.supplied and site.observer == at
	var inside_probes := panj.probes
	panj.update_focus(panj.approach_origin + Vector3.LEFT * 300)
	var writes := 0
	var visits := 0
	for site: Site in panj.art.values():
		writes += site.writes
		visits += site.updates
	var ok := fidelity and inside_probes == 240 and panj.probes == 240 and writes == 24 and visits == 1440
	print("PANJ_NEAR_WORK: discoveries=",panj.probes," source_writes=",writes," observer_updates=",visits," camera_and_observer_parity=",fidelity)
	quit(0 if ok else 1)
