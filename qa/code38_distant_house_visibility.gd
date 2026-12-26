extends SceneTree
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,what:String):
 checks+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",what)
func run():
 var w:=load("res://game/yozgand/yozgand_real.tscn").instantiate() as Node3D
 root.add_child(w);await physics_frame
 var st:Node3D=w.get_node_or_null("DehbalandHouseholds")
 if not is_instance_valid(st):ck(false,"real world house layer");quit(1);return
 ck(st.distant.size()==6 and st.active.is_empty(),"all six distant exteriors before near loads")
 for id:int in st.distant:
  var proxy:Node3D=st.distant[id]
  ck(proxy.visible and not proxy.find_children("*","MeshInstance3D",true,false).is_empty(),"authored visible exterior "+str(id))
  ck(proxy.find_children("*","CollisionObject3D",true,false).is_empty() and proxy.find_children("*","CollisionShape3D",true,false).is_empty(),"no distant physics "+str(id))
  ck(proxy.find_children("inside","MeshInstance3D",true,false).is_empty() and proxy.find_children("Interior","MeshInstance3D",true,false).is_empty(),"no interior mesh "+str(id))
 var first:Dictionary=st.SITES.data.sites[0]
 var q:=Vector2(first.pad_center_xz[0],first.pad_center_xz[1])
 var far:=Vector3(q.x-160.,0,q.y)
 w.set_visit_focus(far)
 ck(st.distant[141].visible,"cold 160m exterior cannot disappear")
 w.set_visit_focus(Vector3(q.x,0,q.y))
 for i in 800:
  await process_frame
  if st.active.size()==6:break
 ck(st.active.has(141) and not st.distant[141].visible,"real lot atomically replaces existing exterior")
 if st.active.has(141):
  ck(st.active[141].find_children("*","CollisionObject3D",true,false).size()>0,"original near physics")
 w.set_visit_focus(Vector3(q.x-300.,0,q.y))
 ck(not st.active.has(141) and st.distant[141].visible,"real lot retires but original exterior remains")
 var valley:Node3D=w.visual_valley
 var before:PackedByteArray=valley._mask_image.get_data()
 var rev:int=w.corridor.field_revision
 w.set_visit_focus(Vector3(q.x-299.,0,q.y))
 ck(w.corridor.field_revision==rev and valley._mask_image.get_data()==before,"sub-8m focus preserves exact mask and membership revision")
 var next:Vector3=w.corridor.point_at(3000.)
 w.set_visit_focus(next)
 ck(w.corridor.field_revision>rev and w._valley_field_revision==w.corridor.field_revision,"new tiles cause one exact mask refresh")
 for key:Vector2i in w.corridor.fields:
  if key.x>=-20 and key.x<20 and key.y>=-20 and key.y<20:
   ck(valley._mask_image.get_pixel(key.x+20,key.y+20).r==1.,"native ground mask still exact")
 print("CODE38_DISTANT_HOUSE_VISIBILITY ",checks-failures,"/",checks)
 w.queue_free();await process_frame;quit(int(failures>0))
