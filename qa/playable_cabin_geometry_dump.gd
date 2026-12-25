extends SceneTree
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
const Avatar=preload("res://game/character_visual.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Vehicle=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Conditions=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Grip=preload("res://game/yozgand/district_wheel_grip.gd")
class Visitor extends CharacterBody3D:
 var avatar:Node3D
 var yaw:=0.
var out:=OS.get_environment("OROM_SEAT_DUMP")
func _initialize()->void:run.call_deferred()
func v3(v:Vector3)->Array:return [v.x,v.y,v.z]
func transform_row(t:Transform3D)->Dictionary:return {"x":v3(t.basis.x),"y":v3(t.basis.y),"z":v3(t.basis.z),"origin":v3(t.origin)}
func box(bb:AABB)->Dictionary:return {"min":v3(bb.position),"max":v3(bb.end)}
func record_geometry(car:Node3D)->Array[Dictionary]:
 var metas:Array[Dictionary]=[];var data:=PackedFloat32Array()
 var shell:=car.get_node("FleetVisual")
 for n:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
  if not n.mesh or not n.is_visible_in_tree():continue
  var t:=car.global_transform.affine_inverse()*n.global_transform
  for s:int in n.mesh.get_surface_count():
   var arr:=n.mesh.surface_get_arrays(s)
   if arr.is_empty() or arr[Mesh.ARRAY_VERTEX]==null:continue
   var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
   var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
   if vertices.is_empty():continue
   var mat:Material=n.get_active_material(s);var original:Material=n.mesh.surface_get_material(s)
   var count:=idx.size() if not idx.is_empty() else vertices.size();if count%3!=0:continue
   var start:=data.size();data.resize(start+count*3);var bounds:=AABB(t*vertices[0],Vector3.ZERO)
   for k:int in count:
    var v:=t*vertices[idx[k] if not idx.is_empty() else k];bounds=bounds.expand(v)
    data[start+k*3]=v.x;data[start+k*3+1]=v.y;data[start+k*3+2]=v.z
   metas.append({"group":str(shell.get_path_to(n)),"material":str(mat.resource_name) if mat else "", "source_material":str(original.resource_name) if original else "","surface":s,"offset_floats":start,"triangles":count/3,"bounds":box(bounds)})
 FileAccess.open(out.path_join(car.model_key+"-shell.f32"),FileAccess.WRITE).store_buffer(data.to_byte_array())
 return metas
func skin(car:Node3D,avatar:Node3D,seat:int,phase:String)->Dictionary:
 var pts:=PackedFloat32Array();var faces:=PackedInt32Array();var groups:=[];var offset:=0;var region_names:Dictionary={"other":0,"head":1,"torso":2,"upper_leg":3,"lower_leg":4,"foot":5,"hand":6,"arm":7}
 var bones_meta:Dictionary={}
 var sk:Skeleton3D=avatar.skeleton;var rig:=car.global_transform.affine_inverse()*sk.global_transform
 for k in sk.get_bone_count():
  var nm:=str(sk.get_bone_name(k));if nm in ["Bip01 Pelvis","Bip01 Head","Bip01 L Thigh","Bip01 R Thigh","Bip01 L Calf","Bip01 R Calf","Bip01 L Foot","Bip01 R Foot","Bip01 L Toe0","Bip01 R Toe0","Bip01 L Hand","Bip01 R Hand"]:bones_meta[nm]=v3(rig*sk.get_bone_global_pose(k).origin)
 for n:MeshInstance3D in avatar.body.find_children("*","MeshInstance3D",true,false):
  if not n.skin or not n.mesh:continue
  sk=n.get_node_or_null(n.skeleton) as Skeleton3D
  if not sk:continue
  var transforms:Array[Transform3D]=[];var regions:=PackedInt32Array();rig=car.global_transform.affine_inverse()*sk.global_transform
  for j in n.skin.get_bind_count():
   var idx:=sk.find_bone(n.skin.get_bind_name(j)) if n.skin.get_bind_name(j)!=&"" else n.skin.get_bind_bone(j)
   transforms.append(rig*sk.get_bone_global_pose(idx)*n.skin.get_bind_pose(j) if idx>=0 else Transform3D.IDENTITY)
   var name:=str(sk.get_bone_name(idx)) if idx>=0 else "";var r:=0
   if "Head" in name or "Neck" in name or "Hair" in name:r=1
   elif "Foot" in name or "Toe" in name:r=5
   elif "Calf" in name or "Shin" in name:r=4
   elif "Thigh" in name:r=3
   elif "Hand" in name or "Finger" in name:r=6
   elif "Arm" in name or "Clavicle" in name:r=7
   elif "Spine" in name or "Pelvis" in name:r=2
   regions.append(r)
  for s in n.mesh.get_surface_count():
   var arr:=n.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var bones:PackedInt32Array=arr[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
   if vertices.is_empty() or weights.is_empty():continue
   @warning_ignore("integer_division")
   var stride:=weights.size()/vertices.size();var start:=pts.size();pts.resize(start+4*vertices.size())
   for i in vertices.size():
    var p:=Vector3.ZERO;var max_w:=0.;var region:=0
    for k in stride:
     var b:=i*stride+k
     if weights[b]>.00001:
      p+=(transforms[bones[b]]*vertices[i])*weights[b]
      if weights[b]>max_w:max_w=weights[b];region=regions[bones[b]]
    pts[start+4*i]=p.x;pts[start+4*i+1]=p.y;pts[start+4*i+2]=p.z;pts[start+4*i+3]=float(region)
   var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
   for i in idx:faces.append(offset+i)
   groups.append({"name":str(n.name),"verts":vertices.size(),"offset":offset});offset+=vertices.size()
 var base:String=String(car.model_key)+"-seat"+str(seat)+"-"+phase
 FileAccess.open(out.path_join(base+".f32"),FileAccess.WRITE).store_buffer(pts.to_byte_array());FileAccess.open(out.path_join(base+".i32"),FileAccess.WRITE).store_buffer(faces.to_byte_array())
 return {"case":base,"seat":seat,"phase":phase,"verts":offset,"triangles":faces.size()/3,"bone_positions":bones_meta,"groups":groups,"avatar_frame":transform_row(car.global_transform.affine_inverse()*avatar.global_transform),"regions":region_names}
func run()->void:
 if not out.is_absolute_path():quit(2);return
 var f:=Fleet.new();var art:=Visual.new();var store:=Conditions.new(true);var link:=Seat.new()
 var a:=Visitor.new();root.add_child(a);a.avatar=Avatar.new();a.add_child(a.avatar);await process_frame
 if not a.avatar.ready_for_animation:quit(3);return
 var report:Dictionary={"models":[],"cases":[],"engine":Engine.get_version_info().string,"scope":"actual stock player rig, authored playable vehicle near visual meshes, real seat attachment and animated wheel grip; independent frozen native geometry fixture"}
 for row:Dictionary in [f.Roster.data.vehicles[0],f.Roster.data.vehicles[2],f.BMW.ROW]:
  var car:=Vehicle.new();car.freeze=true
  if not car.init_stage(row,art,store):quit(4);return
  root.add_child(car);car.far_visual(false);f._register_cabin(car)
  await process_frame
  var m:Dictionary={"id":car.model_key,"datum":v3(car.get_visual_datum_local_m()),"groups":record_geometry(car),"seats":[]}
  for seat:int in 4:
   a.avatar.set_instant_vehicle_pose(true,seat!=0)
   var cushion:Vector3=f._seat_local(car,seat);var local:Transform3D=f.seat_local_visual_frame(car,seat)
   link.attach(a,car,cushion,local);m.seats.append({"index":seat,"cushion":v3(cushion),"skin":transform_row(local)})
   if seat==0:
    for phase:Array in [["center",0.],["left",-.69],["right",.69]]:
     for j in 25:Grip.apply(a.avatar,car,float(phase[1]));a.avatar.update_motion(1./60.,Vector3.ZERO,true,false,true,0.,false)
     report.cases.append(skin(car,a.avatar,seat,phase[0]));print("DUMP ",car.model_key," seat ",seat," ",phase[0])
   else:
    report.cases.append(skin(car,a.avatar,seat,"held"));print("DUMP ",car.model_key," seat ",seat," held")
   link.release(a);a.avatar.set_instant_vehicle_pose(false)
  report.models.append(m);car.free()
 FileAccess.open(out.path_join("native-dump.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"));a.free();f.free();print("PLAYABLE_CABIN_DUMP ",report.cases.size()," poses");quit()
