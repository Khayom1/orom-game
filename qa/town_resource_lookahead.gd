extends SceneTree
## Graphical renderer only: truly asynchronous ResourceLoader path, actual
## western neighbourhood envelopes + cell manifest. Do not mount a single
## extra visual page by looking ahead.
const Pages=preload("res://game/yozgand/district_shell_pages.gd")
const Base=preload("res://assets/yozgand_west/base.scn")
const Manifest=preload("res://assets/yozgand_west/cells.json")
var page:Node3D
var count:=0
var bad:=0
func _initialize():run.call_deferred()
func ck(v:bool,msg:String):
 count+=1
 if not v:bad+=1
 print("TOWN_PREFETCH ",v," ",msg)
func to3(p:Vector2)->Vector3:return Vector3(p.x,0.,p.y)
func drain(required_only:bool)->void:
 # Exercise the real async path without letting software rendering dictate
 # wall time. The chosen .016 simulates a normal eligible idle frame, NOT
 # measured frame time or a physical device performance claim.
 page.set_process(false)
 for _i in 2000:
  page._process(.016)
  if required_only:
   if page.required_pending_count()==0 and page.read_index<0:break
  elif page.read_index<0 and page.queued.is_empty() and page.ahead.is_empty():break
  await create_timer(.006,true,false,true).timeout
 page.set_process(false)
func run():
 if DisplayServer.get_name()=="headless":printerr("Needs graphical ResourceLoader path");quit(2);return
 RenderingServer.set_render_loop_enabled(false)
 page=Pages.new();root.add_child(page)
 var skin:=StandardMaterial3D.new()
 page.configure(Base,Manifest.data.cells,"res://assets/yozgand_west/",skin,skin)
 ck(not page.serial_reads,"real threaded resource reader")
 # Pick a genuine page boundary and a movement from farther outside it.
 var a:=Vector2.ZERO;var before:=Vector2.ZERO;var after:=Vector2.ZERO;var target:=-1
 for i:int in page.boxes.size():
  var box:Rect2=page.boxes[i]
  for dir:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
   var p:=box.get_center()+Vector2(dir.x*box.size.x*.5,dir.y*box.size.y*.5)+dir*181.
   var prev:=p+dir*16.;var next:=p-dir*43.
   if page._dist2(i,p)>page.ENTER_M*page.ENTER_M and page._dist2(i,next)<page.ENTER_M*page.ENTER_M:
    before=prev;a=p;after=next;target=i;break
  if target>=0:break
 ck(target>=0,"real movement toward an actual road-side facade page")
 if target<0:quit(1);return
 page.update_focus(to3(before));await drain(true)
 ck(not page.active.has(target),"not visible or loaded as a required page at initial location")
 ck(page.prefetch_reads==0,"initial stationary spawn does not speculate")
 page.update_focus(to3(a));await drain(false)
 ck(page.prefetch_reads>0 and page.warm.size()<=page.WARM_LIMIT,"threaded look-ahead has one bounded PackedScene")
 ck(page.required_pending_count()==0,"no speculative work blocks spawn readiness")
 var warmed:Array=page.warm.keys()
 ck(warmed.size()==1,"real authored warm resource retained")
 for i:int in warmed:ck(not page.active.has(i),"prefetched detail has no live scene tree or draws")
 if warmed.is_empty():quit(1);return
 var i:int=warmed[0];var point:=a
 # Move into the exact prefetched page's original radius, not a fabricated mesh.
 var box:Rect2=page.boxes[i];var direction:Vector2=(box.get_center()-point).normalized()
 for j in 12:
  if page._dist2(i,point)<=page.ENTER_M*page.ENTER_M:break
  point+=direction*10.
 page.update_focus(to3(point));await drain(false)
 ck(page.active.has(i) and page.prefetch_hits>0,"actual prefetched page immediately becomes real visual inside original ENTER_M")
 var n:Node3D=page.active[i]
 ck(n.is_inside_tree() and n.get_child_count()>0,"actual facade geometry mounted")
 print("TOWN_PREFETCH_FINAL ",count-bad,"/",count," warmed=",page.prefetch_reads," hits=",page.prefetch_hits," reads=",page.read_count," maximum_cached=",page.peak_cached)
 page.retire();await process_frame;await process_frame;quit(int(bad>0))
