extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
 var q=load("res://game/yozgand/panj_quarter.gd").new()
 root.add_child(q);var m:=StandardMaterial3D.new();q.setup(m,m,null,null)
 q.update_focus(Vector3(q.center.x,0,q.center.y))
 var pending:bool=q.pending
 var seen_async:=false
 for i in 600:
  await process_frame
  if is_instance_valid(q.cells) and q.cells.read_index>=0:seen_async=true
  if is_instance_valid(q.cells) and q.cells.loads>0:break
 var active:int=q.cells.active.size() if is_instance_valid(q.cells) else 0
 var graphical:bool=DisplayServer.get_name()!="headless" and q.serial_reads==false and is_instance_valid(q.cells) and q.cells.serial_reads==false
 q.update_focus(Vector3(0,0,0))
 var free_on_leave:bool=q.cells==null and q.unloads==1
 q.queue_free();await process_frame;await process_frame
 var ok:=graphical and pending and seen_async and active>0 and free_on_leave
 print("REAL_GL_PAGER display=",DisplayServer.get_name()," async_drivers=",graphical," pending=",pending," observed_inflight_page=",seen_async," visible_pages=",active," released=",free_on_leave," ok=",ok)
 quit(0 if ok else 1)
