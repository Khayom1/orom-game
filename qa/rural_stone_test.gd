extends SceneTree
## Real rigid-body releases, streamed collision and production splash routing.
const Layout=preload("res://game/rural_layout.gd")
const Stream=preload("res://game/world_stream.gd")
const Stone=preload("res://game/stone.gd")
const RuralWorld=preload("res://game/rural_world.gd")
const Main=preload("res://game/main.gd")
const Ripple=preload("res://game/ripple.gd")
const Shore=preload("res://game/shore.gd")
class AudioProbe extends Node:
 var events:Array=[]
 func event(kind:StringName,at:Vector3,power:float) -> void:events.append({"kind":str(kind),"at":at,"power":power})
var world:Node3D
var stream:Node3D
var river:Node3D
var checks:Array[Dictionary]=[]
var splashes:Array=[]
func _initialize() -> void:run.call_deferred()
func frames(count:int) -> void:
 for i in count:await physics_frame
func check(label:String,passed:bool,details:Variant="") -> void:
 checks.append({"test":label,"passed":passed,"detail":details});print(("PASS " if passed else "FAIL ")+label+" "+str(details))
func stone(at:Vector3) -> RigidBody3D:
 var item:=Stone.new();item.position=at;item.terrain_height=Layout.height;item.water_height=Layout.water_height
 item.touched_water.connect(func(p:Vector2,power:float):splashes.append({"at":p,"level":Layout.water_height(p.x,p.y),"power":power});river.add_stream_ripple(p,power))
 world.add_child(item);return item
func rendered_height(mesh:ArrayMesh,p:Vector2) -> float:
 var arrays:=mesh.surface_get_arrays(0)
 var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
 for i in range(0,indices.size(),3):
  var a:=vertices[indices[i]];var b:=vertices[indices[i+1]];var c:=vertices[indices[i+2]]
  var u:=Vector2(b.x-a.x,b.z-a.z);var v:=Vector2(c.x-a.x,c.z-a.z);var w:=p-Vector2(a.x,a.z)
  var determinant:=u.cross(v)
  if absf(determinant)<.00001:continue
  var s:=w.cross(v)/determinant;var t:=u.cross(w)/determinant
  if s>=-.00001 and t>=-.00001 and s+t<=1.00001:return a.y+s*(b.y-a.y)+t*(c.y-a.y)
 return -INF
func run() -> void:
 Engine.max_fps=0;world=Node3D.new();root.add_child(world)
 stream=Stream.new();world.add_child(stream);stream.configure(StandardMaterial3D.new())
 var point:=Vector3(420,84.5,1472.5);stream.set_observers([point])
 var until:=Time.get_ticks_msec()+30000
 while not stream.is_area_ready(point,10) and Time.get_ticks_msec()<until:await process_frame
 check("real creek terrain is loaded before stone release",stream.is_area_ready(point,10))
 river=RuralWorld.new();world.add_child(river);river.set_process(false);river._build_stream()
 var visual:MeshInstance3D=river.get_node("MountainStream")
 check("rendered stream is a finite indexed welded ribbon",visual.mesh.get_surface_count()==1 and visual.mesh.surface_get_array_index_len(0)>100 and visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,{"vertices":visual.mesh.surface_get_array_len(0),"indices":visual.mesh.surface_get_array_index_len(0)})
 var lake:=Shore.lake_mesh();var lake_bounds:=lake.get_aabb()
 var stream_arrays:=visual.mesh.surface_get_arrays(0);var stream_vertices:PackedVector3Array=stream_arrays[Mesh.ARRAY_VERTEX]
 var seam_vertices:=0;var seam_error:=0.0;var overlaps:=0
 for at:Vector3 in stream_vertices:
  if at.z<5.0-.00001:overlaps+=1
  if absf(at.z-5.0)<.00001:seam_vertices+=1;seam_error=maxf(seam_error,absf(at.y))
 check("river rendering never overlaps the separately moving lake",overlaps==0 and seam_vertices>=2 and seam_error<.001,{"overlapping_vertices":overlaps,"seam_vertices":seam_vertices,"mean_level_error":seam_error})
 check("actual finite lake mesh covers the creek outlet at the same mean level",absf(lake_bounds.end.z-5.0)<.001 and lake_bounds.position.x<234 and lake_bounds.end.x>242 and lake_bounds.position.z<-24 and absf(lake_bounds.size.y)<.00001,lake_bounds)
 var max_surface_error:=0.0;var minimum_depth:=INF;var sampled:=0
 for segment in range(Layout.STREAM.size()-1):
  for step in range(1,20):
   var at:Vector3=Layout.STREAM[segment].lerp(Layout.STREAM[segment+1],float(step)/20)
   var rendered:=rendered_height(visual.mesh,Vector2(at.x,at.z)) if at.z>lake_bounds.end.z else lake_bounds.position.y;sampled+=1
   max_surface_error=maxf(max_surface_error,absf(rendered-at.y))
   minimum_depth=minf(minimum_depth,at.y-Layout.height(at.x,at.z))
 check("the entire visible watercourse matches its physical surface and stays open",max_surface_error<.09 and minimum_depth>.25,{"samples":sampled,"max_surface_error_m":max_surface_error,"minimum_channel_depth_m":minimum_depth})
 var item:=stone(point+Vector3.UP*.28);await frames(1);item.pick_up()
 var downstream:=Vector3(-10,0,-115).normalized()
 item.release(Transform3D(Basis.IDENTITY,point+Vector3.UP*.28),downstream*9+Vector3.DOWN*.65)
 await frames(90)
 check("a shallow actual throw skips on elevated sloping creek water",item.skips>=1 and splashes.size()>=1,{"skips":item.skips,"at":item.position,"splashes":splashes})
 check("creek splash positions retain their real elevated water level",splashes.all(func(row):return row.level>80 and row.power>0),splashes)
 var second:=Vector3(420.8,0,1481.7);second.y=Layout.water_height(second.x,second.z)
 var sink:=stone(second+Vector3.UP*.3);await frames(1);sink.pick_up();sink.release(Transform3D(Basis.IDENTITY,second+Vector3.UP*.3),Vector3(0,-4,0))
 await frames(60)
 check("a steep throw sinks and lands on the actual shallow creek bed",sink.submerged and sink.skips==0 and sink.position.y<second.y and sink.position.y>Layout.height(sink.position.x,sink.position.z)-.12,{"stone":sink.position,"surface":second.y,"bed":Layout.height(sink.position.x,sink.position.z)})
 var game:=Main.new();game.rural_world=river;var audio:=AudioProbe.new();game.soundscape=audio
 for i in 8:game.ripples.append(Ripple.new())
 game._add_ripple(Vector2(point.x,point.z),.6);river._advance_stream(.05)
 check("main routes creek impulses into the pooled river material",game.ripple_count==1 and game.active_ripple==0 and river._stream_impulses.size()==6)
 check("actual splash mixer receives creek altitude instead of sea level",audio.events.size()==1 and absf(audio.events[0].at.y-point.y)<.03,audio.events)
 game._add_ripple(Vector2(0,-10),.6)
 check("existing lake events retain their independent ripple pool",game.ripple_count==2 and game.active_ripple==1 and audio.events.size()==2 and audio.events[1].at.y==0)
 game._add_ripple(Vector2(400,1600),.6)
 check("dry world coordinates cannot create phantom water or splash audio",game.ripple_count==2 and audio.events.size()==2)
 for i in 20:river.add_stream_ripple(Vector2(point.x,point.z),.4)
 river._advance_stream(7)
 var expired:=true
 for i in 6:expired=expired and (river._stream_material.get_shader_parameter("impulse_%d"%i) as Vector4).w==0.0
 check("six reusable stream ripples expire without allocating extra nodes",river._stream_impulses.size()==6 and expired)
 var dry:=Vector3(425,Layout.height(425,1472.5)+.3,1472.5)
 sink.pick_up();sink.release(Transform3D(Basis.IDENTITY,dry),Vector3.ZERO);await frames(45)
 check("leaving finite water restores ordinary rigid-body state",not sink.submerged and not is_finite(Layout.water_height(sink.position.x,sink.position.z)) and sink.position.is_finite(),sink.position)
 game.free();audio.free();stream.shutdown();world.queue_free();await frames(10)
 var ok:=checks.all(func(row):return row.passed)
 var file:=FileAccess.open("res://build/rural-stone.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":ok,"checks":checks,"scope":"Native physics on reconstructed source; real streamed creek and event routing, no physical-device claim"},"\t"));file.close()
 print("OROM_RURAL_STONE_"+("OK" if ok else "FAIL")+" "+str(checks.size()));quit(0 if ok else 1)
