extends SceneTree
## Original OROM small-town service bodies. Static geometry is baked once.
## The shader/physics scene never runs this tool on a phone.
var opaque: SurfaceTool
var glass: SurfaceTool
var paint:StandardMaterial3D
var clear:StandardMaterial3D
var details:bool
var parts:int
var hull:Node3D
var painted:Color
var trim:=Color("#252f34")
var steel:=Color("#a2a8a5")
var lamp:=Color("#efdc9e")
var rubber:=Color("#242529")
var rail:=Color("#444a46")
var cloth:=Color("#677857")
var dir_name:String
func _initialize()->void:
 dir_name=OS.get_environment("OROM_VAN_OUT")
 if dir_name.is_empty():dir_name=ProjectSettings.globalize_path("res://assets/panj_service_bodies")
 DirAccess.make_dir_recursive_absolute(dir_name)
 for key in ["clinic","market"]:
  for close in [false,true]:build(key,close)
 quit()
func open_tool(mat:StandardMaterial3D)->SurfaceTool:
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(mat);return st
func p(x:float,y:float,z:float)->Vector3:return Vector3(x,y,z)
func mat(metal:float,rough:float)->StandardMaterial3D:
 var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.metallic=metal;m.roughness=rough;return m
func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color,n:Vector3,st:SurfaceTool=null)->void:
 if st==null:st=opaque
 var normal:Vector3=(b-a).cross(c-a).normalized()
 if normal.length_squared()<.95:return
 var pts:Array[Vector3]=[a,c,b,a,d,c]
 if normal.dot(n)<0.:
  normal=-normal;pts=[a,b,c,a,c,d]
 var v:=col.srgb_to_linear()
 for pt in pts:st.set_normal(normal);st.set_color(v);st.add_vertex(pt)
 parts+=2
func box(mid:Vector3,s:Vector3,c:Color)->void:
 var a:=mid-s*.5;var b:=mid+s*.5
 for t in [a.x,b.x]:face(p(t,a.y,a.z),p(t,b.y,a.z),p(t,b.y,b.z),p(t,a.y,b.z),c,p(signf(t-mid.x),0,0))
 for t in [a.y,b.y]:face(p(a.x,t,a.z),p(b.x,t,a.z),p(b.x,t,b.z),p(a.x,t,b.z),c,p(0,signf(t-mid.y),0))
 for t in [a.z,b.z]:face(p(a.x,a.y,t),p(b.x,a.y,t),p(b.x,b.y,t),p(a.x,b.y,t),c,p(0,0,signf(t-mid.z)))
func beam(a:Vector3,b:Vector3,width:float,c:Color)->void:
 var n:Vector3=(b-a).normalized()
 var u:=n.cross(Vector3.RIGHT if absf(n.x)<.8 else Vector3.UP).normalized()*width*.5
 var v:=u.normalized().cross(n)*width*.5
 var ring:=[u+v,-u+v,-u-v,u-v]
 for i in 4:face(a+ring[i],a+ring[(i+1)%4],b+ring[(i+1)%4],b+ring[i],c,ring[i]+ring[(i+1)%4])
func ring(z:float,w:float,b:float,t:float,bevel:float)->Array[Vector3]:
 return [p(-w+bevel,b,z),p(w-bevel,b,z),p(w,b+bevel,z),p(w,t-bevel,z),p(w-bevel,t,z),p(-w+bevel,t,z),p(-w,t-bevel,z),p(-w,b+bevel,z)]
func section(rings:Array,c:Color)->void:
 for k in rings.size()-1:
  var a:Array=rings[k];var b:Array=rings[k+1]
  var mid:Vector3=(a[0]+a[4]+b[0]+b[4])*.25
  for i in 8:
   var j:=(i+1)%8
   face(a[i],a[j],b[j],b[i],c,(a[i]+a[j]+b[j]+b[i])*.25-mid)
 for k in [0,rings.size()-1]:
  var a:Array=rings[k]
  for ids in [[0,1,2,7],[7,2,3,6],[6,3,4,5]]:
   face(a[ids[0]],a[ids[1]],a[ids[2]],a[ids[3]],c,p(0,0,-1 if k==0 else 1))
func mesh(st:SurfaceTool)->ArrayMesh:
 st.index();return st.commit()
func child_mesh(parent:Node3D,n:String,m:Mesh,at:=Vector3.ZERO)->MeshInstance3D:
 var node:=MeshInstance3D.new();node.name=n;node.mesh=m;node.position=at;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(node);node.owner=hull;return node
func stripe(side:float,from:float,to:float,y:float,h:float,c:Color,width:=.831):
 var x:=side*width;face(p(x,y,from),p(x,y+h,from),p(x,y+h,to),p(x,y,to),c,p(side,0,0))
func build(key:String,close:bool)->void:
 details=close;parts=0;paint=mat(.12,.6);clear=mat(.30,.26)
 clear.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 opaque=open_tool(paint);glass=open_tool(clear);hull=Node3D.new();hull.name="ClinicTransfer" if key=="clinic" else "ProduceCarrier"
 var clinic:=key=="clinic";painted=Color("#d0d6cc") if clinic else Color("#8a9d9e")
 var side_color:=Color("#398884") if clinic else Color("#8a6b4b")
 var glazing:=Color("#718f9990") if close else Color("#536976")
 # Undersill and bonnet radially chamfered; a low chassis doesn't fill four wheel wells.
 section([ring(-2.065,.72,.44,.76,.07),ring(-1.92,.823,.42,.87,.085),ring(-1.17,.829,.46,1.01,.065),ring(-.88,.829,.44,1.02,.06)],painted)
 section([ring(-1.98,.69,.39,.61,.06),ring(-1.63,.69,.36,.61,.06),ring(1.91,.69,.36,.61,.06),ring(2.045,.67,.4,.60,.06)],trim)
 section([ring(-1.17,.827,.53,1.043,.055),ring(-.98,.827,.46,1.043,.055),ring(.22,.827,.43,1.043,.055),ring(.34,.819,.52,1.03,.05)],painted)
 # Cab roof and slope-glazed windscreen; cabin is visibly hollow.
 section([ring(-.66,.728,1.755,1.84,.038),ring(-.45,.783,1.77,1.872,.043),ring(.26,.784,1.77,1.87,.043),ring(.35,.745,1.745,1.84,.033)],painted)
 face(p(-.772,1.027,-1.166),p(.772,1.027,-1.166),p(.719,1.775,-.619),p(-.719,1.775,-.619),glazing,p(0,.6,-1),glass if close else opaque)
 for side in [-1.,1.]:
  var s:=float(side)
  beam(p(s*.788,1.012,-1.17),p(s*.73,1.79,-.62),.068,painted)
  beam(p(s*.815,1.01,.264),p(s*.764,1.81,.285),.085,painted)
  face(p(s*.792,1.045,-1.10),p(s*.732,1.756,-.611),p(s*.754,1.756,.228),p(s*.807,1.045,.217),glazing,p(s,.04,0),glass if close else opaque)
  if close:
   box(p(s*.846,1.283,-.765),p(.078,.038,.038),trim)
   box(p(s*.879,1.313,-.77),p(.075,.125,.175),trim)
   box(p(s*.831,1.013,.125),p(.027,.036,.134),trim)
   beam(p(s*.83,.56,.256),p(s*.83,1.02,.256),.013,trim)
   box(p(s*.71,.943,-.28),p(.094,.15,.31),trim)
   # Door and foot step edge, formed body not a floating board.
   box(p(s*.776,.4,-.22),p(.125,.055,.89),rail)
   stripe(s,-.948,.20,.795,.105,side_color)
  # Slim grille assembly, dipped lenses, bumper, indicator and tail lamp units.
  box(p(s*.585,.682,-2.061),p(.341,.135,.044),trim)
  box(p(s*.582,.685,-2.088),p(.303,.099,.018),lamp)
  if close:
   for xx in [-.079,-.024,.031,.085]:
    box(p(s*(.582+xx),.681,-2.099),p(.007,.073,.004),Color("#b2b8ac"))
  box(p(s*.733,.679,-2.062),p(.058,.092,.046),Color("#db9e49"))
  box(p(s*.68,.72,2.008),p(.138,.138,.04),Color("#a5483f"))
 if close:
  box(p(0,1.018,-.92),p(1.47,.15,.28),trim)
  # Seat cushions and backrests support the measured seated rig, not
  # the roofline. Only the near car needs seat and steering detail.
  for seat:float in [-.36,.363]:
   box(p(seat,.698,.04),p(.413,.12,.42),trim)
   box(p(seat,.955,.23),p(.413,.49,.083),trim)
  var hub:=p(-.36,1.096,-.345)
  var side:=Vector3.RIGHT;var lift:=p(0,.937,-.35)
  for j in 14:
   var a:=TAU*j/14.;var b:=TAU*(j+1)/14.
   beam(hub+.168*(side*cos(a)+lift*sin(a)),hub+.168*(side*cos(b)+lift*sin(b)),.025,trim)
  for a:float in [0.,PI,1.5*PI]:beam(hub,hub+.153*(side*cos(a)+lift*sin(a)),.024,trim)
  beam(p(-.36,.923,-.755),hub,.075,trim)
  box(hub,p(.099,.071,.048),trim)
  box(p(0,.689,-2.07),p(.819,.163,.048),trim)
  for l in 3:box(p(0,.650+l*.041,-2.097),p(.77,.012,.009),steel)
  box(p(0,.519,-2.114),p(.353,.075,.008),Color("#d8dbca"))
  box(p(0,.49,-2.079),p(1.47,.142,.082),rail)
 if clinic:
  # Raised clinic body with uninterrupted painted quarters and upper daylight band.
  section([ring(.27,.784,.61,1.89,.066),ring(.46,.827,.545,1.993,.075),ring(1.86,.827,.53,1.993,.075),ring(2.025,.789,.61,1.91,.063)],painted)
  for side in [-1.,1.]:
   var s:=float(side);stripe(s,.477,1.833,.915,.106,side_color)
   stripe(s,.493,1.835,1.37,.363,trim)
   stripe(s,.518,1.09,1.39,.320,Color("#506c77"),.835)
   stripe(s,1.14,1.81,1.39,.320,Color("#627e83"),.835)
   if close:box(p(s*.842,1.114,1.127),p(.028,.125,.038),rail)
  if close:
   for s in [-1.,1.]:
    box(p(s*.39,1.5,2.03),p(.61,.35,.022),Color("#65808a"))
    box(p(s*.52,1.006,2.046),p(.078,.03,.035),trim)
   box(p(0,1.23,2.044),p(.018,1.14,.016),trim)
   box(p(0,1.994,1.36),p(.37,.069,.43),steel)
 else:
  # Cab bulkhead; lower pickup bed, exposed ribs, loads, canvas and lash ties.
  box(p(0,1.347,.33),p(1.54,.86,.085),painted)
  box(p(0,.714,1.161),p(1.66,.17,1.806),rail)
  box(p(0,.936,1.997),p(1.64,.34,.072),painted)
  for side in [-1.,1.]:
   var s:=float(side)
   box(p(s*.807,.936,1.122),p(.071,.34,1.76),painted)
   if not close:
    for z in [.47,1.29]:beam(p(s*.78,1.09,z),p(s*.714,1.62,z),.047,rail)
   if close:
    for dz in [.47,1.03,1.61,1.93]:box(p(s*.855,.947,dz),p(.023,.32,.042),steel)
    for z in [.39,1.16,1.71]:beam(p(s*.78,1.09,z),p(s*.714,1.639,z),.036,rail)
  section([ring(.425,.744,1.503,1.732,.068),ring(.58,.772,1.49,1.795,.091),ring(1.29,.772,1.49,1.795,.091),ring(1.442,.733,1.522,1.739,.062)],cloth)
  if close:
   for z in [.58,.89,1.21]:
    for s in [-1.,1.]:beam(p(s*.829,1.093,z+.10),p(s*.768,1.576,z),.019,Color("#c7b798"))
  for s in [-1.,1.]:
   for j in (2 if close else 1):
    var cx:float=s*.35;var cz:=1.37+j*.33;var wood:=Color("#ac783e") if s>0 else Color("#907041")
    box(p(cx,.989,cz),p(.59,.302,.285),wood)
    if close:
     for dy in [.89,1.008,1.119]:
      box(p(cx,dy,cz+.149),p(.604,.043,.018),Color("#bf965e"))
     for n in 3:box(p(cx-.18+.18*n,1.152,cz),p(.123,.073,.126),Color("#bf7852") if j==1 else Color("#83904e"))
 # Four fenders trace the wheel travel rims rather than closing them with square boxes.
 for z in [-1.273,1.292]:
  for side in [-1.,1.]:
   var s:=float(side)
   for i in (9 if close else 4):
    var nn:=9 if close else 4;var a:=float(i)*PI/nn;var b:=float(i+1)*PI/nn
    var y0:=.302+.359*sin(a);var y1:=.302+.359*sin(b)
    var z0:float=z+.359*cos(a);var z1:float=z+.359*cos(b)
    face(p(s*.814,y0,z0),p(s*.849,y0,z0),p(s*.849,y1,z1),p(s*.814,y1,z1),painted,p(0,sin((a+b)*.5),cos((a+b)*.5)))
 var coachwork:=mesh(opaque)
 if close:child_mesh(hull,"Coachwork",coachwork)
 if close:child_mesh(hull,"CabGlass",mesh(glass))
 # Wheels are shared within every body, pivots are native steering/rolling joints.
 opaque=open_tool(paint)
 var seg:=20 if close else 8
 var tire_profile:=[[-.104,.239],[-.094,.288],[-.069,.306],[.069,.306],[.094,.288],[.104,.239]] if close else [[-.095,.24],[-.075,.306],[.075,.306],[.095,.24]]
 for i in seg:
  var a:=TAU*i/seg;var b:=TAU*(i+1)/seg
  for k in tire_profile.size()-1:
   var aa:Array=tire_profile[k];var bb:Array=tire_profile[k+1]
   face(p(aa[0],aa[1]*cos(a),aa[1]*sin(a)),p(bb[0],bb[1]*cos(a),bb[1]*sin(a)),p(bb[0],bb[1]*cos(b),bb[1]*sin(b)),p(aa[0],aa[1]*cos(b),aa[1]*sin(b)),rubber,p(0,cos((a+b)*.5),sin((a+b)*.5)))
  for side in [-1.,1.]:
   var s:=float(side)
   for radii in ([[.01,.111],[.111,.167],[.167,.21],[.21,.242]] if close else [[.005,.175],[.175,.242]]):
    var inner:float=radii[0];var outer:float=radii[1]
    var col:Color=(trim if close and i%3==0 and inner==.111 else steel) if outer<=.21 else rubber
    face(p(s*.105,inner*cos(a),inner*sin(a)),p(s*.105,outer*cos(a),outer*sin(a)),p(s*.105,outer*cos(b),outer*sin(b)),p(s*.105,inner*cos(b),inner*sin(b)),col,p(s,0,0))
 var wheel:=mesh(opaque)
 var merged:=SurfaceTool.new()
 if not close:merged.create_from(coachwork,0)
 for z in [-1.273,1.292]:
  for s in [-1.,1.]:
   var pivot:=p(s*.754,.306,z)
   if close:child_mesh(hull,("WheelF" if z<0 else "WheelR")+("L" if s<0 else "R"),wheel,pivot)
   else:merged.append_from(wheel,0,Transform3D(Basis.IDENTITY,pivot))
 if not close:child_mesh(hull,"DistantBodyAndWheels",merged.commit())
 var sc:=PackedScene.new();assert(sc.pack(hull)==OK)
 var name_str:=key+("_near.scn" if close else "_far.scn");var path:=dir_name.path_join(name_str)
 assert(ResourceSaver.save(sc,path,ResourceSaver.FLAG_COMPRESS)==OK)
 print("BAKED_SERVICE ",name_str," surfaces=",hull.get_child_count()," unique_triangles=",parts);hull.free()
