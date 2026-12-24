extends SceneTree
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const CIVIC=preload("res://assets/yozgand_real/anatomical_trees/civic_bank.gd")
func _initialize():run.call_deferred()
func run():
 var view:=SubViewport.new();root.add_child(view)
 var b:=MultiMeshInstance3D.new();var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true
 mm.mesh=CIVIC.resources().meshes[0];mm.instance_count=5;mm.visible_instance_count=3;b.multimesh=mm;view.add_child(b)
 var a:=Transform3D(Basis.IDENTITY,Vector3(1,0,0));var d:=Transform3D(Basis.IDENTITY,Vector3(4,0,0));var f:=Transform3D(Basis.IDENTITY,Vector3(30,0,0))
 var orig:Array[Transform3D]=[a,d,f];var colors:=PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE])
 ART.register_close(b,2,orig,colors,CIVIC.resources().high)
 await process_frame;await process_frame
 var m:Node3D=view.get_meta(&"orom_tree_close_detail");m.set_process(false);m.update_at(Vector3(0,1.6,0))
 var ids:=[];for child in m.get_children():ids.append(child.get_instance_id())
 var before=m.diagnostics()
 var reordered:Array[Transform3D]=[f,a,d]
 ART.refresh_close(b,2,reordered,colors,CIVIC.resources().high)
 var next:=[];for child in m.get_children():next.append(child.get_instance_id())
 var okay=before.active==2 and m.diagnostics().active==2 and ids==next
 print("CIVIC_REBIND RETAINED ",ids==next," slots=",m.diagnostics())
 var fewer:Array[Transform3D]=[f]
 mm.visible_instance_count=1;ART.refresh_close(b,2,fewer,PackedColorArray([Color.WHITE]),CIVIC.resources().high)
 await process_frame;await process_frame
 okay=okay and m.diagnostics().active==0
 print("CIVIC_REBIND REMOVED ",m.diagnostics())
 view.queue_free();await process_frame;quit(0 if okay else 1)
