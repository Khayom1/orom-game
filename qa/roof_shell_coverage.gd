extends SceneTree
# Offline census of the exact native, shipped mesh surfaces. No claims about phone performance.
var checks:=0
var passed:=0
func ck(test:bool,label:String):
 checks+=1
 if test:passed+=1
 else:printerr("ROOF_QA_FAILED ",label)
func _initialize():call_deferred("go")
func audit(root3:Node3D)->Dictionary:
 var triangles:=0;var gable_tri:=0;var wrong:=0
 var surface_area:=0.;var gable_area:=0.;var wrong_area:=0.;var draw_groups:=0
 for o:Node in root3.find_children("*","MeshInstance3D",true,false):
  var mi:=o as MeshInstance3D
  if String(mi.name).begins_with("Lane_") or mi.mesh==null:continue
  for si in mi.mesh.get_surface_count():
   var a:=mi.mesh.surface_get_arrays(si)
   if a[Mesh.ARRAY_TEX_UV2]==null or a[Mesh.ARRAY_TEX_UV]==null:continue
   draw_groups+=1
   var tags:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
   var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX];var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var nn:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
   for i in range(0,idx.size(),3):
    var i0:=idx[i];var i1:=idx[i+1];var i2:=idx[i+2];var tag:=tags[i0].x
    var e1:=vv[i1]-vv[i0];var e2:=vv[i2]-vv[i0];var area:=e1.cross(e2).length()*.5
    if tag>2.30 and tag<2.36:gable_tri+=1;gable_area+=area
    if not ((tag>.5 and tag<1.5) or (tag>6.5 and tag<7.5)):continue
    var n:=nn[i0].normalized();var tilt:=Vector2(n.x,n.z).length()
    if n.y<=.55 or tilt<=.075 or area<.00001:continue
    var crossway:=Vector3(-n.z,0.,n.x)/tilt;var down:=n.cross(crossway)
    ck(down.y<0. and absf(down.dot(n))<.0001 and absf(down.dot(crossway))<.0001,"roof sheets drain orthogonally to the contour")
    surface_area+=area;triangles+=1
    var du1:=uv[i1]-uv[i0];var du2:=uv[i2]-uv[i0];var denom:=du1.cross(du2)
    if absf(denom)>.000001:
     var prev_down:=(e2*du1.x-e1*du2.x)/denom
     if absf(prev_down.normalized().dot(down))<.7:wrong+=1;wrong_area+=area
 return {"faces":triangles,"m2":surface_area,"gable_faces":gable_tri,"gable_m2":gable_area,"crossfall_faces":wrong,"crossfall_m2":wrong_area,"draw_groups":draw_groups}
func go():
 for data in [["Panj","panj_quarter"],["Yozgand-West","yozgand_west"]]:
  var prefix:String="res://assets/%s/"%data[1]
  var p:=load(prefix+"base.scn") as PackedScene
  ck(is_instance_valid(p),"runtime envelope exists");if p==null:continue
  var n:=p.instantiate();var base:=audit(n);n.free()
  ck(base.faces>50,"pitched base coverage");ck(base.gable_m2>10.,"gable infill")
  var manifest:Dictionary=(load(prefix+"cells.json") as JSON).data
  var near:Dictionary={}
  for page:Dictionary in manifest.cells:
   var pack:=load(prefix+str(page.file)) as PackedScene
   ck(pack!=null,"real near page loads");if pack==null:continue
   var root_node:=pack.instantiate();var totals:=audit(root_node);root_node.free()
   for k in totals:near[k]=near.get(k,0)+totals[k]
  print("ROOF_CENSUS region=",data[0]," shared_base=",JSON.stringify(base)," near_only=",JSON.stringify(near)," near_pages=",manifest.cells.size())
 for f in ["roof_sheet","gable_boards"]:
  var tex:=load("res://assets/yozgand_real/materials/%s.webp"%f) as Texture2D
  ck(tex!=null,"source loads "+f)
  var im:=tex.get_image();ck(im!=null and im.has_mipmaps(),"prefiltered "+f)
  print("ROOF_TEXTURE ",f," ",tex.get_size())
 print("ROOF_PASS ",passed,"/",checks)
 quit(0 if checks==passed else 1)
