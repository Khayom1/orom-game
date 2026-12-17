extends SceneTree
## Stress the loader with 24 instances of this one asset, with no physics.
const Fleet := preload("res://fleet.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var fleet := Fleet.new()
	var mounts := []
	for i in 24:
		var mount := Node3D.new()
		root.add_child(mount)
		mount.position = Vector3((i%4)*3.,0,(i/4)*5.)
		mounts.append(mount)
	var colors := Fleet.Rig.PAINT.keys()
	for eye in [Vector3.ZERO,Vector3(6,1,26),Vector3(0,0,90),Vector3.ZERO]:
		if not fleet.refresh(mounts,eye) or fleet.levels.values().count(0)>2:
			quit(1)
			return
		var shared := {}
		for i in mounts.size():
			var mount: Node3D = mounts[i]
			var rig = fleet.bindings[mount]
			if not mount.has_meta("paint"):
				mount.set_meta("paint",colors[i%3])
				rig.paint(mount.get_meta("paint"))
			var expected: Color = Fleet.Rig.PAINT[mount.get_meta("paint")]
			if mount.get_child_count()!=1 or not rig.finishes.Enamel.albedo_color.is_equal_approx(expected):
				quit(1)
				return
			var level: int = fleet.levels[mount]
			var meshes := []
			for part in rig.chassis.find_children("*","MeshInstance3D",true,false):
				meshes.append(part.mesh.get_instance_id())
			if meshes.is_empty() or (shared.has(level) and shared[level] != meshes):
				push_error("Mesh sharing failed")
				quit(1)
				return
			shared[level] = meshes
		print("LOD counts ",fleet.levels.values().count(0)," / ",fleet.levels.values().count(1)," / ",fleet.levels.values().count(2))
	if not fleet.refresh([],Vector3.ZERO) or not fleet.bindings.is_empty() or fleet.templates.size()!=3:
		quit(1)
		return
	for mount in mounts:
		if mount.get_child_count()!=0:
			quit(1)
			return
	print("24 mounts released, three shared templates")
	quit(0)
