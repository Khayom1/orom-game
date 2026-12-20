extends SceneTree
# Leases the real school near/far, without creating fake pupils or classrooms.
const Panj=preload("res://game/yozgand/panj_civic_arrival.gd")
const School=preload("res://assets/school/school_site.gd")
const Layout=preload("res://game/rural_layout.gd")
var failures:=0;var checks:=0
func _initialize()->void:run.call_deferred()
func ck(b:bool,key:String)->void:
 checks+=1
 if not b:failures+=1;push_error("MURAL_LIFECYCLE "+key)
func run()->void:
 var pad:=Panj.new();root.add_child(pad)
 var school=pad._place(School.new(),Layout.CHASHMASOR_SCHOOL)
 var legacy:=School.new();root.add_child(legacy);legacy.position.x=150.
 var old_floor=school.floor_height_at(school.global_position)
 for visit in 2:
  for s:Node in [school,legacy]:s.update_for_observer(s.global_position+Vector3(1,1,0))
  for i in 260:
   if is_instance_valid(school._near) and is_instance_valid(legacy._near):break
   await create_timer(.01).timeout
  ck(is_instance_valid(school._near) and is_instance_valid(legacy._near),"two real schools loaded")
  var caps:Array=school.find_children("PanjSchoolMuralCaption","MeshInstance3D",true,false)
  ck(caps.size()==1,"exactly one original local caption")
  ck(legacy.find_children("PanjSchoolMuralCaption","MeshInstance3D",true,false).is_empty(),"unchanged historical scene")
  if caps.size()==1:
   var m:MeshInstance3D=caps[0];ck(m.get_parent()==school._near,"near owned")
   var box:=m.mesh.get_aabb();ck(absf(box.position.z+3.606)<.0005 and box.position.x<-.425 and box.end.x>.419 and box.position.y<1.39073 and box.end.y>1.5313,"covers authentic mural caption only")
   ck(m.mesh.surface_get_array_index_len(0)==6 and m.mesh.get_surface_count()==1,"one opaque face")
   ck(m.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and m.get_child_count()==0,"no shadows/physics/process nodes")
   var mat:=m.mesh.surface_get_material(0) as BaseMaterial3D
   ck(mat!=null and not mat.emission_enabled and mat.albedo_texture.get_image().has_mipmaps(),"nonemissive mipmapped art")
   ck(school.floor_height_at(school.global_position)==old_floor,"same classroom floor")
  for s:Node in [school,legacy]:s.update_for_observer(s.global_position+Vector3(0,0,280))
  await process_frame;await process_frame
  ck(not is_instance_valid(school._near) and school.find_children("PanjSchoolMuralCaption","MeshInstance3D",true,false).is_empty(),"far unload leaves no floating caption")
 print("PANJ_MURAL_LIFECYCLE ",checks-failures,"/",checks);pad.queue_free();legacy.queue_free();await process_frame;quit(1 if failures else 0)
