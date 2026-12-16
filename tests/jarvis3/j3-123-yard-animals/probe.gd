extends SceneTree
const Yard:=preload("res://yard_visual.gd")
const Plate:=preload("res://plate.gd")
const Preview:=preload("res://preview.tscn")
var errors:Array[String]=[]
func _initialize()->void:
 call_deferred("_run")
func need(ok:bool,m:String)->void:
 if not ok and not errors.has(m):
  errors.append(m)

func low(mi:MeshInstance3D)->float:
 var y:=INF
 for p:Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
  y=minf(y,mi.to_global(p).y)
 return y

func snap_pose(a:Node3D)->Array[Transform3D]:
 var poses:Array[Transform3D]=[]
 for v:Node3D in [a.body,a.neck,a.head,a.tail,a.action_tip]+a.wings:
  poses.append(v.global_transform)
 for l:Dictionary in a.legs:
  poses.append_array([l.upper.global_transform,l.lower.global_transform,l.foot.global_transform])
 return poses

func equal(a:Array[Transform3D],b:Array[Transform3D])->bool:
 if a.size()!=b.size():
  return false
 for i in a.size():
  if not a[i].is_equal_approx(b[i]):
   return false
 return true

func count_geometry(a:Node3D,tier:int)->Dictionary:
 var tri:=0
 var bounds:=AABB()
 var initialized:=false
 var geometry:Array=a.by_lod[tier]
 for mesh:MeshInstance3D in geometry:
  need(mesh.mesh.get_surface_count()==1 and mesh.mesh.surface_get_material(0)==a.material and
       mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"single material/surface budget")
  var values:=mesh.mesh.surface_get_arrays(0)
  var p:PackedVector3Array=values[Mesh.ARRAY_VERTEX]
  var n:PackedVector3Array=values[Mesh.ARRAY_NORMAL]
  var c:PackedColorArray=values[Mesh.ARRAY_COLOR]
  need(p.size()>0 and p.size()==n.size() and p.size()==c.size() and p.size()%3==0,"vertex layout")
  for i in range(0,p.size(),3):
   var normal:Vector3=(p[i+2]-p[i]).cross(p[i+1]-p[i])
   need(normal.is_finite() and normal.length_squared()>1e-14 and normal.normalized().dot(n[i])>.997 and
        is_equal_approx(c[i].a,1),"mesh face winding or opacity")
   for j in 3:
    var w:=mesh.to_global(p[i+j])-a.global_position
    if initialized:
     bounds=bounds.expand(w)
    else:
     bounds=AABB(w,Vector3.ZERO)
     initialized=true
  tri+=int(p.size()/3.0)
 return {"triangles":tri,"surfaces":geometry.size(),"min":bounds.position,"max":bounds.end}

func _run()->void:
 var sub:=SubViewport.new()
 sub.size=Vector2i(1024,600)
 root.add_child(sub)
 var preview:=Preview.instantiate()
 sub.add_child(preview)
 await process_frame
 await process_frame
 preview.set_process(false)
 var camera:=sub.get_camera_3d()
 need(preview.actors.size()==2 and camera!=null,"preview framing/actors absent")
 if not errors.is_empty():
  quit(2)
  return
 var result:={}
 var projections:=0
 for actor:Node3D in preview.actors:
  var h:bool=actor.species=="horse"
  var transform_before:=actor.transform
  actor.pose("idle",0)
  var a:=count_geometry(actor,0)
  var b:=count_geometry(actor,1)
  need(a.triangles<=(1500 if h else 1300) and b.triangles< a.triangles*.77 and
       a.surfaces==(16 if h else 12) and a.surfaces==b.surfaces,"LOD and draw budget")
  var size:Vector3=a.max-a.min
  for i in 3:
   need(absf(a.max[i]-b.max[i])<maxf(.025,size[i]*.16) and
        absf(a.min[i]-b.min[i])<maxf(.025,size[i]*.16),"LOD bounds spatial drift")
  var withers:float=actor.by_lod[0][0].get_aabb().end.y
  need(absf(withers-1.43683)<.003 if h else absf(withers-.435)<.003,"authored meter scale")
  var summary:={"triangles":[a.triangles,b.triangles],"active_surfaces":a.surfaces,
    "unique_meshes_over_lods":actor.cached.size(),"body_height_m":snappedf(withers,.00001),
    "tested_pose_samples":0,"tip_y_ranges_m":{}}
  var peak := [0.,0.,0.,0.] if h else [0.,0.]
  var min_support:int=actor.legs.size()
  var max_bone_error:=0.0
  for clip:String in Yard.PERIOD[actor.species]:
   var period:int=Yard.PERIOD[actor.species][clip]
   actor.pose(clip,-1000)
   var signed_pose:=snap_pose(actor)
   actor.pose(clip,period-1000)
   need(equal(signed_pose,snap_pose(actor)),"signed phase consistency")
   actor.pose(clip,-9223372036854775807-1)
   var extreme:=snap_pose(actor)
   actor.pose(clip,posmod(-9223372036854775807-1,period))
   need(equal(extreme,snap_pose(actor)),"signed extreme wrap")
   var top:float=-INF
   var bottom:float=INF
   for t:int in range(0,period+1,20000):
    var lod:=int(t/20000)%2
    actor.set_visual_lod(lod)
    need(actor.pose(clip,t),"valid pose request")
    summary.tested_pose_samples+=1
    var tip:float=actor.action_tip.global_position.y
    top=maxf(tip,top)
    bottom=minf(tip,bottom)
    need(actor.transform.is_equal_approx(transform_before),"root transform changed")
    var supports:=0
    for j in actor.legs.size():
     var leg:Dictionary=actor.legs[j]
     var u:Vector3=leg.upper.to_global(Vector3.UP)
     var l:Vector3=leg.lower.to_global(Vector3.UP)
     var foot:Vector3=leg.foot.global_position+Vector3.UP*(.103 if h else .026)
     var err:=maxf((u-leg.lower.global_position).length(),(l-foot).length())
     max_bone_error=maxf(max_bone_error,err)
     need(err<.00002,"solved bone chain disconnected")
     var model:MeshInstance3D=leg.foot.get_node("LOD%d"%lod)
     var floor:=low(model)
     need(floor>=-.00002,"foot sole penetration")
     if floor<.00002:
      supports+=1
     if clip=="walk":
      peak[j]=maxf(peak[j],floor)
    min_support=mini(min_support,supports)
    need(supports>=(2 if h else 1) and (clip=="walk" or supports==actor.legs.size()),"invalid planted support count")
    for tier in 2:
     for mi:MeshInstance3D in actor.by_lod[tier]:
      need(mi.visible==(tier==lod),"inactive geometry is visible")
      if t%40000==0 and tier==lod and (clip=="feed" or clip=="peck"):
       need(low(mi)>=-.00002,"action geometry penetrated ground")
      if t%100000==0 and tier==lod:
       var view:Rect2=Rect2(6,6,1012,588)
       var aa:=mi.get_aabb()
       for k in 8:
        var wp:=mi.to_global(aa.get_endpoint(k))
        need(not camera.is_position_behind(wp) and view.has_point(camera.unproject_position(wp)),
          "projected camera crop")
        projections+=1
   summary.tip_y_ranges_m[clip]=[snappedf(bottom,.00001),snappedf(top,.00001)]
  for gain:float in peak:
   need(gain>(.079 if h else .038) and gain<(.093 if h else .046),"walk lift absent")
  var move:Vector2=Vector2(summary.tip_y_ranges_m["feed" if h else "peck"][0],summary.tip_y_ranges_m["feed" if h else "peck"][1])
  need(move.x>(.04 if h else .002) and move.x<(.37 if h else .083) and
       move.x+(.9 if h else .23)<summary.tip_y_ranges_m.idle[0],"feed/peck missed plausible target")
  summary["lowest_supports"]=min_support
  summary["peak_lift_m"]=peak.map(func(x):return snappedf(x,.00001))
  summary["max_bone_join_error_m"]=snappedf(max_bone_error,.0000001)
  actor.pose("idle",19)
  var old:=snap_pose(actor)
  need(not actor.pose("flight",0) and not actor.set_visual_lod(4) and
       not actor.blend_pose("idle",0,"walk",0,1.3) and equal(old,snap_pose(actor)),"invalid clip/mix/LOD altered pose")
  need(actor.blend_pose("idle",19,"walk",229000,0.) and equal(old,snap_pose(actor)),
      "blend source endpoint")
  actor.pose("walk",229000)
  var target:=snap_pose(actor)
  need(actor.blend_pose("idle",19,"walk",229000,1.) and equal(target,snap_pose(actor)),
      "blend target endpoint")
  for m in 21:
   actor.blend_pose("idle",19,"walk",229000,float(m)/20.0)
   for l:Dictionary in actor.legs:
    need(low(l.foot.get_node("LOD%d"%actor.lod))>=-.00002,"blend penetrated ground")
  result[actor.species]=summary
 var plate:=Plate.new().build(preview.actors)
 need(plate.faces>500 and plate.text.length()<175000,"empty or oversized projection")
 if not errors.is_empty():
  for error in errors:
   printerr("J3_YARD_FAIL: "+error)
  quit(2)
  return
 var f:=FileAccess.open("res://poses.svg",FileAccess.WRITE)
 if f==null:
  quit(2)
  return
 f.store_string(plate.text)
 f.close()
 print("J3_YARD "+JSON.stringify({"engine":Engine.get_version_info().string,"species":result,
      "camera_projections":projections,"svg_facets":plate.faces}))
 quit()
