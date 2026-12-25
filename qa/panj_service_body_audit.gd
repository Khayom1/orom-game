extends SceneTree
## Pure native authored SCN contract; proof of neither physics nor Android FPS.
var good:=0
var bad:=0
func test(ok:bool,title:String)->void:
 if ok:good+=1
 else:bad+=1;printerr("FAIL ",title)
func _initialize()->void:run.call_deferred()
func run()->void:
 var totals:={}
 var bytes:=0
 for kind:String in ["clinic","market"]:
  var lod_sizes:=[]
  for lod:String in ["far","near"]:
   var path:="res://assets/panj_service_bodies/%s_%s.scn"%[kind,lod]
   var f:=FileAccess.open(path,FileAccess.READ)
   test(f!=null,"original baked "+path)
   if not f:continue
   bytes+=f.get_length()
   var sc:=load(path) as PackedScene
   if not sc:test(false,"scene parsed");continue
   var body:=sc.instantiate() as Node3D
   var tri:=0;var draws:=0;var glass:=0
   var bb:=AABB();var first:=true;var mats:={}
   for n:MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
    var t:=n.transform;var par:=n.get_parent()
    while par!=body:
     if par is Node3D:t=par.transform*t
     par=par.get_parent()
    var bounds:AABB=t*n.mesh.get_aabb()
    bb=bounds if first else bb.merge(bounds);first=false
    for i in n.mesh.get_surface_count():
     var arr:=n.mesh.surface_get_arrays(i)
     var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
     var colors:PackedColorArray=arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
     var m:=n.mesh.surface_get_material(i) as StandardMaterial3D
     var plain_glass:=m!=null and m.resource_name.begins_with("Glass") and m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
     var atlas:=kind=="market" and lod=="near" and m!=null and m.albedo_texture is PortableCompressedTexture2D and m.normal_texture is PortableCompressedTexture2D and m.roughness_texture is PortableCompressedTexture2D
     test(colors.size()==vertices.size() or plain_glass or (atlas and (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size()==vertices.size()),"artist UV atlas, source tint or clear dielectric")
     var indices:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
     tri+=(indices.size() if indices.size() else vertices.size())/3
     draws+=1
     test(m!=null and (atlas or (m.albedo_texture==null and (m.vertex_color_use_as_albedo or plain_glass))),"one shared mobile PBR atlas only on near IZH")
     if m and m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:glass+=1
   if lod=="near":
    test(glass==1 and draws<=(13 if kind=="clinic" else 6),"single transparent cab pass and bounded opaque detail")
    for lab in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
     var wheel=body.find_child(lab,true,false)
     test(wheel and is_equal_approx(wheel.position.y,.306),"grounded tire "+lab)
    test(tri<16000,"bounded near shell and four rolling wheels")
   else:test(draws==1 and tri<(3200 if kind=="clinic" else 2100) and glass==0,"one opaque distant batch")
   test(bb.position.y>-.01 and bb.position.y<.04,"tire sits on local contact")
   test(bb.size.x<1.85 and bb.size.z<4.25 and bb.end.y<2.041,"swept envelope bounds")
   print("VAN_BODY ",kind," ",lod," draws=",draws," tris=",tri," bounds=",bb)
   lod_sizes.append([tri,bb.end.y]);body.free()
  test(lod_sizes.size()==2 and lod_sizes[1][0]>=lod_sizes[0][0]*1.45,"distance budget")
  totals[kind]=lod_sizes
 test(bytes<2560000,"both artist vans incl folded close PBR textures below 2.56 MB on disk")
 test(totals.clinic[1][1]>totals.market[1][1]+.1,"two distinct roof heights")
 print("VAN_NATIVE ",good,"/",good+bad," bytes=",bytes);quit(1 if bad else 0)
