extends SceneTree
## Merge only new FacadeNear meshes into the old lower-lane scene, so even
## differences between Godot bake versions cannot alter original physics,
## lane, shells, visibility metadata or the game-space anchors.
func _initialize()->void:call_deferred("run")
func run()->void:
 var before_path:=OS.get_environment("OROM_PANJ_LOWER_BASE")
 var after_path:=OS.get_environment("OROM_PANJ_LOWER_GENERATED")
 if before_path.is_empty() or after_path.is_empty():printerr("Supply both source scenes");quit(2);return
 var previous:=load(before_path) as PackedScene
 var revised:=load(after_path) as PackedScene
 if previous==null or revised==null:quit(2);return
 var scene:=previous.instantiate() as Node3D
 var source:=revised.instantiate() as Node3D
 var replaced:=0
 for zone:Node in scene.get_children():
  var old:=zone.get_node_or_null("FacadeNear") as MeshInstance3D
  if old==null:continue
  var new_zone:=source.get_node_or_null(NodePath(str(zone.name)))
  if new_zone==null:scene.free();source.free();quit(2);return
  var new:=new_zone.get_node_or_null("FacadeNear") as MeshInstance3D
  if new==null:scene.free();source.free();quit(2);return
  old.mesh=new.mesh
  var material:=new.mesh.surface_get_material(0)
  var low:=zone.get_node_or_null("Envelopes") as MeshInstance3D
  if low!=null:low.material_override=material
  replaced+=1
 if replaced!=4:printerr("Unexpected facade cells ",replaced);scene.free();source.free();quit(1);return
 var pack:=PackedScene.new()
 var ret:=pack.pack(scene)
 if ret==OK:
  ret=ResourceSaver.save(pack,"res://game/yozgand/panj_lower_homes.scn",ResourceSaver.FLAG_COMPRESS)
 scene.free();source.free()
 print("PANJ LOWER MERGE near cells:",replaced," result:",ret)
 quit(0 if ret==OK else 1)
