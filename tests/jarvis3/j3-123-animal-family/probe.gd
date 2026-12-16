extends SceneTree
const Sheet := preload("res://sheet.gd")
const Expected := preload("res://animal_visual.gd")
const DATA := preload("res://preview.tscn")
const SKIP := 25000
var failures: Array[String] = []
var report := {}

func _initialize() -> void:
 call_deferred("_run")

func need(ok: bool,msg: String) -> void:
 if not ok and not failures.has(msg):
  failures.append(msg)

func min_y(mi: MeshInstance3D) -> float:
 var lowest := INF
 for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
  lowest=minf(lowest,mi.to_global(v).y)
 return lowest

func points(a: Node3D) -> Array[Vector3]:
 var x: Array[Vector3] = [a.body.position,a.head.position,a.head.rotation,a.tail.rotation,a.nose.global_position]
 for hip: Node3D in a.legs:
  x.append(hip.position)
  x.append(hip.rotation)
 return x

func same(a: Array[Vector3],b: Array[Vector3]) -> bool:
 if a.size()!=b.size():
  return false
 for i in a.size():
  if not a[i].is_equal_approx(b[i]):
   return false
 return true

func geometry(actor: Node3D,tier: int) -> Dictionary:
 var count := 0
 var meshes: Array = actor.meshes_by_lod[tier]
 need(meshes.size()==7,"one opaque surface per rigid part")
 var material: Material=actor.shared_material
 var lower := Vector3(INF,INF,INF)
 var upper := -lower
 for mi: MeshInstance3D in meshes:
  need(mi.visible==(tier==actor.lod),"one visible LOD")
  need(mi.mesh.get_surface_count()==1,"one opaque surface per rigid part")
  need(mi.mesh.surface_get_material(0)==material,"material not shared")
  var arrays := mi.mesh.surface_get_arrays(0)
  var vs:PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
  var ns:PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
  var cs:PackedColorArray = arrays[Mesh.ARRAY_COLOR]
  need(vs.size()>0 and vs.size()==ns.size() and vs.size()==cs.size() and vs.size()%3==0,"vertex attributes malformed")
  for j in range(0,vs.size(),3):
   var face := (vs[j+2]-vs[j]).cross(vs[j+1]-vs[j])
   need(face.is_finite() and face.length_squared()>1e-12 and
    face.normalized().dot(ns[j])>.998 and absf(cs[j].a-1.0)<.00001,"invalid mesh winding/normals")
   for k in 3:
    var point := mi.to_global(vs[j+k])-actor.global_position
    lower=lower.min(point)
    upper=upper.max(point)
  count+=int(vs.size()/3.0)
 return {"triangles":count,"surfaces":meshes.size(),"min":lower,"max":upper}

func _run() -> void:
 var frame := SubViewport.new()
 frame.size=Vector2i(960,620)
 root.add_child(frame)
 var stage := DATA.instantiate()
 frame.add_child(stage)
 await process_frame
 await process_frame
 stage.set_process(false)
 need(stage.items.size()==2,"missing species")
 if stage.items.size()!=2:
  quit(2)
  return
 var camera := stage.get_viewport().get_camera_3d()
 var visible_checks := 0
 for actor: Node3D in stage.items:
  var start_place := actor.transform
  var raw := {}
  var base: StandardMaterial3D = actor.shared_material
  need(base.vertex_color_use_as_albedo and base.vertex_color_is_srgb and
    base.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and not base.albedo_texture,
    "material not untextured opaque palette")
  actor.pose("idle",0)
  var high := geometry(actor,0)
  var low := geometry(actor,1)
  need(high.triangles<=1800 and low.triangles<=740 and low.triangles < high.triangles*.72,"geometry budget/reduction")
  need((high.max-high.min).length() > 1.0,"species dimensions malformed")
  for axis in 3:
   var span: float = high.max[axis]-high.min[axis]
   need(absf(low.max[axis]-high.max[axis]) < maxf(.04, span*.15) and
    absf(low.min[axis]-high.min[axis]) < maxf(.04,span*.15),"LOD silhouette displacement")
  var withers: float = actor.meshes_by_lod[0][0].get_aabb().end.y * actor.size_scale
  need(withers>1.07 and withers<1.15 if actor.species=="cattle" else withers>.70 and withers<.76,"meter-scale withers")
  for tier in 2:
   var placed: Array = actor.meshes_by_lod[tier]
   need(placed[3].mesh == placed[5].mesh and placed[4].mesh == placed[6].mesh and
    placed[3].mesh != placed[4].mesh,"mirrored legs did not share source geometry")
  var loose := Expected.new()
  need(not loose.configure(actor.species,StandardMaterial3D.new()) and not loose.get_child_count(),
    "invalid shared material changed visual")
  loose.free()
  raw["unique_meshes_two_lods"] = actor.part_meshes.size()
  raw["withers_m"] = snappedf(withers,.00001)
  raw["triangle_counts"] = [int(high.triangles),int(low.triangles)]
  raw["surface_counts"] = [int(high.surfaces),int(low.surfaces)]
  raw["nose_m"] = {}
  var reached := [0.,0.,0.,0.]
  var foot_range := [Vector2(INF,-INF),Vector2(INF,-INF),Vector2(INF,-INF),Vector2(INF,-INF)]
  var min_support := 4
  var total_pose_calls := 0
  for clip in Expected.PERIOD:
   var period: int=Expected.PERIOD[clip]
   actor.set_visual_lod(0)
   actor.pose(clip,0)
   var origin := points(actor)
   actor.pose(clip,period)
   need(same(origin,points(actor)),"loop wrap")
   actor.pose(clip,-23000)
   var previous := points(actor)
   actor.pose(clip,period-23000)
   need(same(previous,points(actor)),"signed loop wrap")
   actor.pose(clip,-9223372036854775807-1)
   var extreme := points(actor)
   actor.pose(clip,posmod(-9223372036854775807-1,period))
   need(same(extreme,points(actor)),"signed clock extreme")
   var min_nose := INF
   var max_nose := -INF
   for time: int in range(0,period+1,SKIP):
    var tier := int(time/SKIP)%2
    need(actor.set_visual_lod(tier),"LOD selection")
    need(actor.pose(clip,time),"supported pose")
    total_pose_calls+=1
    min_nose=minf(min_nose,actor.nose.global_position.y)
    max_nose=maxf(max_nose,actor.nose.global_position.y)
    var support := 0
    for i in 4:
     var hoof := min_y(actor.meshes_by_lod[tier][i+3])
     need(hoof>=-.00002,"floor penetration")
     if hoof<.00002:
      support+=1
     if clip=="walk":
      reached[i]=maxf(reached[i],hoof)
      var z:float=actor.legs[i].rotation.x
      var range_:Vector2=foot_range[i]
      foot_range[i]=Vector2(minf(range_.x,z),maxf(range_.y,z))
    min_support=mini(min_support,support)
    need(support>=2 and (clip=="walk" or support==4),"four-beat support")
    need(actor.transform.is_equal_approx(start_place),"visual pose changed world transform")
    for n in 2:
     for mi: MeshInstance3D in actor.meshes_by_lod[n]:
      need(mi.visible==(n==tier),"one visible LOD")
    if time%100000==0:
     var bounds := Rect2(Vector2(6,6),camera.get_viewport().get_visible_rect().size-Vector2(12,12))
     for mi:MeshInstance3D in actor.meshes_by_lod[tier]:
      var aabb := mi.get_aabb()
      for k in 8:
       var corner := mi.to_global(aabb.get_endpoint(k))
       need(not camera.is_position_behind(corner) and bounds.has_point(camera.unproject_position(corner)),
         "display camera cropped")
       visible_checks+=1
   raw["nose_m"][clip]=[snappedf(min_nose,.00001),snappedf(max_nose,.00001)]
  for i in 4:
   need(reached[i]>.055*actor.size_scale and reached[i]<.071*actor.size_scale,"walk clearance absent or unbounded")
   need(foot_range[i].y-foot_range[i].x>.42,"walk sweep absent")
  need(raw["nose_m"].feed[0] < raw["nose_m"].drink[0] and raw["nose_m"].drink[1]+.17*actor.size_scale <
      raw["nose_m"].idle[0] and raw["nose_m"].feed[0]>.03,"muzzle interaction poses absent")
  actor.set_visual_lod(1)
  actor.pose("idle",160000)
  var old := points(actor)
  need(not actor.pose("unknown",0) and not actor.set_visual_lod(-1) and
       not actor.blend_pose("idle",0,"feed",0,NAN) and same(old,points(actor)) and
       not actor.configure("sheep"),"invalid request mutated visual")
  actor.blend_pose("idle",160000,"walk",495000,0.0)
  need(same(old,points(actor)),"blend source endpoint")
  actor.pose("walk",495000)
  var target := points(actor)
  actor.blend_pose("idle",160000,"walk",495000,1.0)
  need(same(target,points(actor)),"blend target endpoint")
  for i in 21:
   need(actor.blend_pose("idle",160000,"walk",495000,float(i)/20.0),"blend rejected")
   for j in 4:
    need(min_y(actor.meshes_by_lod[1][j+3])>-.00002,"blend penetrated floor")
  raw["peak_hoof_clearance_m"]=reached.map(func(v): return snappedf(v,.00001))
  raw["min_supporting_hooves"]=min_support
  raw["strict_pose_samples"]=total_pose_calls
  report[actor.species]=raw
 var diagram := Sheet.new().make(stage.items)
 need(diagram.faces>500 and diagram.svg.length()<175000,"diagram is empty or exceeds handoff budget")
 if not failures.is_empty():
  for f in failures:
   printerr("J3_123_FAIL: "+f)
  quit(2)
  return
 var file := FileAccess.open("res://poses.svg",FileAccess.WRITE)
 if file==null:
  quit(2)
  return
 file.store_string(diagram.svg)
 file.close()
 print("J3_123_ANIMAL "+JSON.stringify({"engine":Engine.get_version_info().string,"animals":report,
      "camera_projection_checks":visible_checks,"diagram_faces":diagram.faces}))
 quit()
