extends SceneTree
const ServiceSkin=preload("res://game/yozgand/panj_service_skin.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
var n:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,label:String):
 n+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",label)
func lenses(s:RefCounted,on:bool):
 var rows:Array=s._source_lamps.get("near_lamps" if s.near_model else "far_lamps",[])
 var count:=0
 for row:Array in rows:
  if row[3]:continue
  count+=1
  var m:StandardMaterial3D=row[0].get_active_material(row[1])
  ck(m.emission_enabled==on,"authored Stop surface emissive="+str(on))
 ck(count>0,"source stop surface found")
func verify(s:RefCounted,dest:String):
 var v:MeshInstance3D=s._taxi_vinyl
 ck(is_instance_valid(v) and v.get_meta("destination","")==dest,"destination on source-fitted vinyl")
 if not is_instance_valid(v):return
 var a:Array=v.mesh.surface_get_arrays(0)
 var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
 var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
 var left:=0;var right:=0
 var ok:=true
 for i in vv.size():
  var p:Vector3=vv[i]
  var u:float=clampf((p.z+.65)/.63,0.,1.)
  ok=ok and absf(uv[i].x-(1.-u if p.x>0 else u))<.003 and absf(p.x)>.832 and absf(p.x)<.841 and p.y>=.538 and p.y<=.682 and p.z>=-.652 and p.z<=-.018
  if p.x<0:left+=1
  else:right+=1
 ck(ok and left>0 and right>0 and vv.size()<=(420 if s.near_model else 48),"two measured doors only; bounded triangles "+str(vv.size()/3))
 ck(v.material_override.albedo_texture!=null and v.material_override.albedo_texture.get_width()==512,"actual original sign texture loaded")
 ck(s.body.find_children("ServiceStripe","MeshInstance3D",true,false).is_empty() and s.body.find_children("*","Label3D",true,false).is_empty() and s._lamps.is_empty(),"no floating box stripe, text plane, brake blocks")
func run():
 var art:=Visual.new()
 var spec={"model":"opel_astra_g","label":"ТАКСӢ","stripe":"715936","tint":"cabd9a","driver_model":0,"driver_id":"visual_test"}
 var a:=Node3D.new();root.add_child(a);var b:=Node3D.new();root.add_child(b);b.position.x=8.
 var s:=ServiceSkin.new();var t:=ServiceSkin.new()
 if not s.mount(a,art,&"regional_school_taxi",spec) or not t.mount(b,art,&"regional_school_taxi",spec):
  quit(1);return
 s.set_taxi_destination("Ёзғанд");t.set_taxi_destination("Панҷ")
 for near:bool in [false,true,false]:
  ck(s.set_detail(near) and t.set_detail(near),"native LOD "+str(near))
  await process_frame
  verify(s,"Ёзғанд");verify(t,"Панҷ")
  ck(s._taxi_vinyl.mesh==t._taxi_vinyl.mesh,"taxi markings share source-derived mesh at LOD")
  ck(s._taxi_vinyl.material_override!=t._taxi_vinyl.material_override,"each route independently selected")
  s._braking(true);lenses(s,true);lenses(t,false)
  s._braking(false);lenses(s,false)
 s.retire();t.retire();a.queue_free();b.queue_free();await process_frame
 print("CODE38_TAXI_VISUAL ",n-failures,"/",n)
 quit(int(failures>0))
