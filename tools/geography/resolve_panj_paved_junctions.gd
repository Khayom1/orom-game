extends SceneTree
## Update only existing baked Lane surfaces. Output is a staged file,
## never a blind overwrite of the live/collision-containing PackedScene.
const Resolver=preload("res://assets/yozgand_real/paved_intersections.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
 var output:=OS.get_environment("OROM_PAVED_OUTPUT")
 if output.is_empty():quit(2);return
 var input:=OS.get_environment("OROM_PAVED_INPUT")
 if input.is_empty():input="res://assets/panj_quarter/base.scn"
 var packed:=load(input) as PackedScene
 var before:=packed.instantiate() as Node3D
 var r:=Resolver.new()
 var from_:Dictionary=r.audit(before)
 var result:Dictionary=r.resolve(before)
 if result.failed or result.modified_lane_nodes==0:printerr("PAVED_PRIORITY no verified change");quit(1);return
 var after:=r.audit(before)
 var saved:=PackedScene.new()
 var err:=saved.pack(before)
 if err==OK:err=ResourceSaver.save(saved,output,ResourceSaver.FLAG_COMPRESS)
 print("PAVED_JUNCTION_BEFORE ",JSON.stringify(from_))
 print("PAVED_JUNCTION_EDIT ",JSON.stringify(result))
 print("PAVED_JUNCTION_AFTER ",JSON.stringify(after)," saved=",err)
 before.free();quit(0 if err==OK else 1)
