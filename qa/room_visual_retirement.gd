extends SceneTree
const Retire:=preload("res://game/yozgand/transit_visual_retire.gd")
var done:=0
var fail:=0
func _initialize()->void:run.call_deferred()
func test(ok:bool,label:String)->void:
	done+=1
	if not ok:fail+=1;printerr("RETIRE_FAIL ",label)
func run()->void:
	var mount:=Node3D.new()
	root.add_child(mount)
	for i in 32:
		var body:=Node3D.new()
		var geometry:=MeshInstance3D.new()
		geometry.mesh=BoxMesh.new()
		geometry.skin=Skin.new()
		geometry.material_override=StandardMaterial3D.new()
		geometry.material_overlay=StandardMaterial3D.new()
		geometry.set_surface_override_material(0,StandardMaterial3D.new())
		body.add_child(geometry);mount.add_child(body)
		var old_mesh:WeakRef=weakref(geometry.mesh)
		Retire.detach(body)
		test(not body.visible and body.process_mode==Node.PROCESS_MODE_DISABLED,"retired as local presentation")
		test(geometry.mesh==null and geometry.get_meta("_transit_retiring_dependencies",[]).size()==5,"native mesh cleared after all four associated resources retained")
		test(old_mesh.get_ref()!=null,"mesh stays alive while queued")
		body.queue_free();await process_frame;await process_frame
		test(old_mesh.get_ref()==null and mount.get_child_count()==0,"resource released after owning tree is gone")
	mount.queue_free();await process_frame
	print("ROOM_VISUAL_RETIRE ",done-fail,"/",done);quit(1 if fail else 0)
