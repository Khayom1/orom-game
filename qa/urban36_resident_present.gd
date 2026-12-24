extends SceneTree
## Drive both real native rigs through moving/idling, varying speed and catch-up.
## No rendered frame may differ while physics can tick up to eight times.
const Actor=preload("res://game/people/district_actor.gd")
const Art=preload("res://game/people/people_art.gd")
const Roster=preload("res://game/people/roster.json")
var bad:=0
func _initialize()->void:call_deferred("run")
func start(s:Actor,p:Dictionary)->void:
 root.add_child(s);s.setup(p,"home","walking",PackedVector3Array(),Art.new());s.update_art(false);s.set_physics_process(false);s.set_process(false)
func run()->void:
 var keys={};var requests:=0;var actual:=0;var farthest:=0.;var dot_min:=1.
 for p:Dictionary in Roster.data:
  if keys.has(p.art):continue
  keys[p.art]=true
  var a:=Actor.new();var b:=Actor.new();start(a,p);start(b,p)
  var rg:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
  var cp:Skeleton3D=b.body_art.find_children("*","Skeleton3D",true,false)[0]
  var count:=0
  for frame in 135:
   var n:=1+frame%8
   for f in n:
    var moving:=posmod(count,162)<113
    var speed:=1.01+sin(float(count)*.11)*.21 if moving else 0.
    var dt:=1./60.;a._play(speed,dt);b._play(speed,dt);count+=1
    if count%3==0:
     a.anim.advance(3.*dt)
     b._sample(3.*dt)
   b._flush_samples()
   for i in rg.get_bone_count():
    var ar:=rg.get_bone_global_pose(i);var br:=cp.get_bone_global_pose(i)
    farthest=maxf(farthest,ar.origin.distance_to(br.origin))
    dot_min=minf(dot_min,absf(ar.basis.orthonormalized().get_rotation_quaternion().dot(br.basis.orthonormalized().get_rotation_quaternion())))
  actual+=b.pose_advances;requests+=b.pose_requests
  print("PRESENT ",p.art," safe ",b._clock_safe," phase ",a.anim.current_animation_position-b.anim.current_animation_position)
  a.queue_free();b.queue_free();await process_frame
 if farthest>.001 or dot_min<.99998 or actual>=requests:bad+=1
 print("PRESENT display frames=",keys.size()*135," rigs=",keys.size()," requests=",requests," sampled=",actual," local bone worst mm=",farthest*1000.," worst abs qdot=",dot_min," failures=",bad)
 quit(int(bad>0))
