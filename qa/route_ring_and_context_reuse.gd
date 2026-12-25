extends SceneTree
## Same-process microbenchmark of original cross section math versus cached
## exact points, plus actual route context bin reuse/physics ownership.
const WORLD=preload("res://game/yozgand/yozgand_real.tscn")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(v:bool,label:String):
 checks+=1
 if not v:failures+=1;printerr("CONTEXT_REUSE_FAIL ",label)
# The exact checked original body of route_corridor._ring, no approximations.
func original(r:Node3D,i:int)->PackedVector3Array:
 var out:=PackedVector3Array();var p:Vector3=r.frames[i];var center:=Vector2(p.x,p.z)
 for j:int in r.OFFSETS.size():
  var o:float=r.OFFSETS[j]
  if j==2:o=-r.widths[i]
  if j==4:o=r.widths[i]
  var xz:Vector2=center+r.directions[i]*o
  var h:=p.y
  var native:float=r._native(xz.x,xz.y)
  if is_finite(native):h=native+.11
  match absi(j-3):
   1:h-=.04
   2:h-=.10
   3:h=r.base_height(xz)+.022
  out.append(Vector3(xz.x,h,xz.y))
 return out
func bin_signature(n:Node3D)->Array:
 var out:Array=[]
 for mesh:MeshInstance3D in n.find_children("*","MeshInstance3D",true,false):
  for s:int in mesh.mesh.get_surface_count():out.append(hash(mesh.mesh.surface_get_arrays(s)))
 for multi:MultiMeshInstance3D in n.find_children("*","MultiMeshInstance3D",true,false):
  out.append(hash(multi.multimesh.buffer))
 return out
func run():
 var area:Node3D=WORLD.instantiate();root.add_child(area)
 var road:Node3D=area.corridor;var context:Node3D=area.route_context
 ck(area.build_ok,"real production area")
 # Sample all existing rings once after Panj underlay bound; every index
 # remains bit-identical. Prime caches before alternating CPU loops.
 for i:int in road.frames.size():ck(road._ring(i)==original(road,i),"exact source ring "+str(i))
 var times_raw:Array=[];var times_cache:Array=[];var num:=24000
 for turn in 5:
  for cached:bool in ([false,true] if turn%2==0 else [true,false]):
   var start:=Time.get_ticks_usec();var h:=0
   for k in num:
    var i:int=posmod(k*47,road.frames.size())
    var r:PackedVector3Array=road._ring(i) if cached else original(road,i)
    h+=int(r[3].x)
   var end:=Time.get_ticks_usec()
   if cached:times_cache.append(float(end-start)/1000.)
   else:times_raw.append(float(end-start)/1000.)
 var prior:Dictionary={};var lost:Array=[];var hits:=0
 # Move through actual regional background bin boundaries and back.
 for st:float in [2700.,2920.,2700.,2920.,2700.,4200.,4420.,4200.]:
  var point:Vector3=road.point_at(st);var prev:Dictionary=context.active.duplicate()
  context.update_focus(point)
  for key:int in prev.keys():
   if not context.active.has(key) and context.bin_reuse.has(key):
    var cached:Node3D=context.bin_reuse[key]
    ck(not cached.is_inside_tree(),"cached background detached")
    for body:StaticBody3D in cached.find_children("*","StaticBody3D",true,false):
     ck(not PhysicsServer3D.body_get_space(body.get_rid()).is_valid(),"cached building leaves physics space")
    prior[key]=[cached.get_instance_id(),bin_signature(cached)]
  for key:int in context.active:
   if prior.has(key):
    var n:Node3D=context.active[key]
    if n.get_instance_id()==prior[key][0]:
     ck(bin_signature(n)==prior[key][1],"exact original building and foliage buffers restored")
     hits+=1
    prior.erase(key)
  ck(context.bin_reuse.size()<=context.BIN_REUSE_LIMIT and context.active.size()<=context.CAP,"bounded real active and detached background layer")
  await process_frame
 ck(hits>0 and context.bin_reused>0,"real mapped bins reused on return")
 var position:Vector3=road.point_at(4200.)
 context.set_landscape_dressed(not context.dressed,position)
 ck(context.bin_reuse.is_empty(),"dressing-change invalidates old geometry cache")
 times_raw.sort();times_cache.sort()
 print("RING_CONTEXT_NATIVE ",checks-failures,"/",checks," original_ms=",times_raw," memo_ms=",times_cache," per_sample_calls=",num," context_builds=",context.bin_builds," context_reused=",context.bin_reused," same_nodes=",hits," ring_cache=",road._ring_cache.size())
 area.queue_free();await process_frame;await process_frame;quit(int(failures>0))
