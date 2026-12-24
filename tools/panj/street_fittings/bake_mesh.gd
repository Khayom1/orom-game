extends SceneTree
## Rebuild the original fitting offline with Godot 4.6; this script is not shipped.
class Fitting extends "res://game/yozgand/route_utility_art.gd":
 const GAL:=Color("#a6b1ae")
 const TEAL:=Color("#36575a")
 const BASE:=Color("#536764")
 const ENAMEL:=Color("#2b494e")
 const EDGE:=Color("#a8b6b1")
 const GASKET:=Color("#253336")
 const LENS:=Color("#e6e1ca")
 const BRT:=Color("#c9cdba")
 func bent(points:Array,rs:Array,col:Color,sides:int)->void:
  var rings:Array=[]
  for i in points.size():
   var tan:Vector3=(points[mini(points.size()-1,i+1)]-points[maxi(0,i-1)]).normalized()
   var v:=tan.cross(Vector3.BACK).normalized()
   var ring:=PackedVector3Array()
   for j in sides:ring.append(points[i]+(v*cos(j*TAU/sides)+Vector3.BACK*sin(j*TAU/sides))*rs[i])
   rings.append(ring)
  for i in (points.size()-1):
   for j in sides:
    var k:=(j+1)%sides
    var n:Vector3=((rings[i][j]+rings[i][k])*.5-points[i]).normalized()
    quad(rings[i][j],rings[i][k],rings[i+1][k],rings[i+1][j],n,col)
 func lantern()->ArrayMesh:
  begin()
  mat.roughness=.49;mat.metallic=.19
  # Stepped, hot-dip galvanised octagonal shaft with a cast foot and
  # tapering single-piece curved arm. Nothing emits light in daylight.
  rod(Vector3(0,-.065,0),Vector3(0,.08,0),.211,.204,Color("#a29e8c"),8)
  rod(Vector3(0,.08,0),Vector3(0,.127,0),.188,.181,BASE,8)
  rod(Vector3(0,.126,0),Vector3(0,.24,0),.127,.107,TEAL,10)
  rod(Vector3(0,.24,0),Vector3(0,1.23,0),.107,.099,TEAL,10)
  rod(Vector3(0,1.23,0),Vector3(0,6.02,0),.097,.061,GAL,10)
  rod(Vector3(0,5.75,0),Vector3(0,5.94,0),.081,.078,EDGE,10)
  var p:=[Vector3(0,5.82,0),Vector3(0,6.13,0),Vector3(.06,6.43,0),Vector3(.2,6.71,0),Vector3(.41,6.92,0),Vector3(.7,7.045,0),Vector3(1.08,7.125,0),Vector3(1.48,7.19,0),Vector3(1.66,7.20,0)]
  bent(p,[.064,.064,.061,.057,.054,.051,.047,.043,.042],GAL,8)
  # Die-cast stamped head, opaque prismatic glass below the lip. Regular
  # perimeter rings follow the bowed profile, not a box or emissive card.
  var rings:Array=[]
  var origin:=Vector3(1.95,7.20,0)
  for dims:Array in [[.455,.194,-.076],[.469,.200,-.045],[.464,.193,-.015],[.429,.170,.040],[.339,.136,.085],[.178,.077,.111]]:
   var ring:=PackedVector3Array()
   for j in 16:
    var a:=j*TAU/16.;var co:=cos(a);var si:=sin(a)
    var dx:float=co*dims[0];var dz:float=si*dims[1]*(.94+.16*co)
    ring.append(origin+Vector3(dx,dims[2]-.062*dx,dz))
   rings.append(ring)
  for i in rings.size()-1:
   for j in 16:
    var k:=(j+1)%16
    var normal:Vector3=(rings[i][j]-rings[i][k]).cross(rings[i+1][k]-rings[i][k]).normalized()
    if normal.dot((rings[i][j]-origin)*Vector3(1.,0.,1.))<0:normal=-normal
    quad(rings[i][j],rings[i][k],rings[i+1][k],rings[i+1][j],normal,[EDGE,GASKET,TEAL,ENAMEL,ENAMEL][i])
  for j in 16:
   var k:=(j+1)%16
   tri(rings[5][j],rings[5][k],origin+Vector3.UP*.12,Vector3.UP,TEAL)
   # Faceted glass refractor, cream grey without artificial glow.
   tri(rings[0][j],rings[0][k],origin+Vector3.DOWN*.141,Vector3(.05,-1.,sin(j*TAU/16.)*.29).normalized(),[LENS,Color("#d2d3c4"),BRT,Color("#dbdac9")][j%4])
  # Physical compartment seam with bottom gasket and two fastening screws.
  box(Vector3(0,.795,.101),Vector3(.104,.409,.014),GASKET)
  box(Vector3(0,.798,.110),Vector3(.092,.383,.008),BASE)
  for y:float in [.649,.947]:rod(Vector3(0,y,.109),Vector3(0,y,.120),.009,.009,BRT,6)
  for qx:float in [-.105,.105]:
   for qz:float in [-.105,.105]:rod(Vector3(qx,.125,qz),Vector3(qx,.153,qz),.019,.016,EDGE,6)
  for jj in 4:
   box(origin+Vector3(-.12+jj*.079,.082,0),Vector3(.024,.019,.20-absf(jj-1.5)*.019),BASE)
  # Arm slip coupler, dark cutoff edge and folded rear tab.
  rod(Vector3(1.46,7.186,0),Vector3(1.64,7.20,0),.061,.063,BASE,8)
  return finish()
func _initialize()->void:
 var mesh:=Fitting.new().lantern()
 var im:=ImporterMesh.new();im.add_surface(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(0),[],{},mesh.surface_get_material(0))
 im.generate_lods(55.,.35,[])
 var final_mesh:=im.get_mesh()
 var err:=ResourceSaver.save(final_mesh,"res://game/yozgand/street_lantern.res",ResourceSaver.FLAG_COMPRESS)
 print("STREET_FIXTURE_MESH tris=",mesh.get_faces().size()/3," lods=",im.get_surface_lod_count(0)," saved=",err)
 quit(err)
