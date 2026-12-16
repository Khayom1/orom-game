extends RefCounted
## Original meter-scale faceted geometry. All parts use one opaque vertex-color surface.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var species := ""
var material: StandardMaterial3D

func _init(kind: String, common: StandardMaterial3D) -> void:
 species = kind
 material = common

func color_set() -> Dictionary:
 if species == "cattle":
  return {"coat":Color("#a9653f"),"saddle":Color("#66382b"),"light":Color("#c99260"),
   "ivory":Color("#e4c99d"),"hoof":Color("#42342d"),"ear":Color("#894e41"),
   "muzzle":Color("#805c57"),"eye":Color("#232127")}
 return {"coat":Color("#57515a"),"saddle":Color("#423c43"),"light":Color("#9c8c7e"),
  "ivory":Color("#bca37c"),"hoof":Color("#34353d"),"ear":Color("#866b6a"),
  "muzzle":Color("#63575d"),"eye":Color("#28242a")}

func tri(a: Vector3,b: Vector3,c: Vector3,outward: Vector3,paint: Color) -> void:
 var n := (c-a).cross(b-a)
 if n.dot(outward) < 0.0:
  var save := b
  b = c
  c = save
  n = -n
 if n.length_squared() <= 1e-12:
  return
 n = n.normalized()
 vertices.append_array(PackedVector3Array([a,b,c]))
 normals.append_array(PackedVector3Array([n,n,n]))
 colors.append_array(PackedColorArray([paint,paint,paint]))

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,outward: Vector3,paint: Color) -> void:
 tri(a,b,c,outward,paint)
 tri(a,c,d,outward,paint)

func ellipsoid(center: Vector3, radii: Vector3, sides: int, bands: int, paint: Color,
  patch := 0, basis := Basis.IDENTITY) -> void:
 var rings: Array[PackedVector3Array] = []
 for i in range(1,bands):
  var latitude := PI*float(i)/float(bands)
  var row := PackedVector3Array()
  for j in sides:
   var lon := TAU*float(j)/float(sides)
   row.append(center+basis*(radii*Vector3(sin(latitude)*cos(lon),cos(latitude),sin(latitude)*sin(lon))))
  rings.append(row)
 var top := center + basis*Vector3(0,radii.y,0)
 var bottom := center - basis*Vector3(0,radii.y,0)
 var pal := color_set()
 for j in sides:
  var k := (j+1)%sides
  tri(top,rings[0][j],rings[0][k],top-center,paint.lightened(.10))
  var end := rings.size()-1
  tri(bottom,rings[end][k],rings[end][j],bottom-center,paint.darkened(.18))
  for i in end:
   var a := rings[i][j]
   var b := rings[i+1][j]
   var c := rings[i+1][k]
   var d := rings[i][k]
   var p := (a+b+c+d)*.25-center
   var light := .03 + .08*p.y/maxf(radii.y,.001)
   var shade := paint.lightened(light) if light >= 0 else paint.darkened(-light)
   if patch == 1:
    # Local color irregularity is carried by existing facets (no decals or extra draws).
    var u := p.x/radii.x
    var v := p.z/radii.z
    if (u > .48 and v > -.35 and v < .16) or (u < -.45 and v > .28):
     shade = pal.light.darkened(.03 + .07*absf(v))
    elif p.y > radii.y*.46 or absf(v) > .74:
     shade = pal.saddle.lightened(.03)
   elif patch == 2 and absf(p.x) < radii.x*.47 and p.z < 0.0:
    shade = pal.light
   quad(a,b,c,d,p,shade)

func tube(points: PackedVector3Array, radii: PackedFloat32Array, sides: int,
  paint: Color, dark_tip := false) -> void:
 var rows: Array[PackedVector3Array] = []
 for i in points.size():
  var w := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
  var base := Vector3.UP if absf(w.dot(Vector3.UP)) < .90 else Vector3.FORWARD
  var u := w.cross(base).normalized()
  var v := w.cross(u).normalized()
  var row := PackedVector3Array()
  for j in sides:
   var t := TAU*float(j)/float(sides)
   row.append(points[i]+radii[i]*(u*cos(t)+v*sin(t)))
  rows.append(row)
 for j in sides:
  var k := (j+1)%sides
  tri(points[0],rows[0][j],rows[0][k],points[0]-points[1],paint)
  for i in range(points.size()-1):
   var a := rows[i][j]
   var b := rows[i][k]
   var c := rows[i+1][k]
   var d := rows[i+1][j]
   var out := (a+b+c+d)*.25-(points[i]+points[i+1])*.5
   quad(a,b,c,d,out,paint.darkened(.30) if dark_tip and i == points.size()-2 else paint)
  var e := points.size()-1
  tri(points[e],rows[e][j],rows[e][k],points[e]-points[e-1],paint.darkened(.35) if dark_tip else paint)

func box(center: Vector3,r: Vector3,paint: Color) -> void:
 var a := center + r*Vector3(-1,-1,-1)
 var b := center + r*Vector3(1,-1,-1)
 var c := center + r*Vector3(1,-1,1)
 var d := center + r*Vector3(-1,-1,1)
 var dy := Vector3.UP * r.y * 2
 quad(a,b,c,d,Vector3.DOWN,paint.darkened(.15))
 quad(a+dy,d+dy,c+dy,b+dy,Vector3.UP,paint.lightened(.08))
 quad(a,a+dy,b+dy,b,Vector3.FORWARD,paint)
 quad(c,c+dy,d+dy,d,Vector3.BACK,paint)
 quad(b,b+dy,c+dy,c,Vector3.RIGHT,paint)
 quad(d,d+dy,a+dy,a,Vector3.LEFT,paint)

func body(lod: int) -> void:
 var p := color_set()
 var cattle := species == "cattle"
 var n := 10 if lod == 0 else 6
 var b := 6 if lod == 0 else 4
 ellipsoid(Vector3(0,.79,.055),Vector3(.265 if cattle else .213,.285,.612),n,b,p.coat,1)
 ellipsoid(Vector3(0,.972,-.286),Vector3(.167 if cattle else .139,.128,.216),n,b-1,p.saddle)
 if lod == 0:
  ellipsoid(Vector3(0,.70,.37),Vector3(.197,.202,.215),8,4,p.coat)
  if cattle:
   ellipsoid(Vector3(0,.575,.255),Vector3(.116,.084,.156),6,3,p.ear)

func head(lod: int) -> void:
 var p := color_set()
 var cattle := species == "cattle"
 var n := 8 if lod == 0 else 5
 ellipsoid(Vector3(0,-.048,-.159),Vector3(.154 if cattle else .121,.166,.255),n,4 if lod == 0 else 3,p.coat)
 ellipsoid(Vector3(0,-.023,-.395),Vector3(.133 if cattle else .106,.141,.265),n,5 if lod == 0 else 3,p.saddle,2)
 ellipsoid(Vector3(0,-.105,-.629),Vector3(.118 if cattle else .080,.070,.106),n,4 if lod == 0 else 3,p.muzzle)
 for mirror in [-1.0,1.0]:
  var s: float = mirror
  var horn := PackedVector3Array()
  var rad := PackedFloat32Array()
  if cattle:
   horn = PackedVector3Array([Vector3(s*.10,.047,-.330),Vector3(s*.188,.111,-.309),
     Vector3(s*.230,.177,-.357),Vector3(s*.242,.211,-.377)])
   rad = PackedFloat32Array([.036,.025,.014,.005])
  else:
   horn = PackedVector3Array([Vector3(s*.066,.074,-.416),Vector3(s*.102,.211,-.354),
     Vector3(s*.133,.267,-.234),Vector3(s*.132,.271,-.169)])
   rad = PackedFloat32Array([.034,.029,.015,.004])
  if lod == 1:
   horn.remove_at(2)
   rad.remove_at(2)
  tube(horn,rad,6 if lod == 0 else 4,p.ivory,true)
  var turn := Basis(Vector3.FORWARD, s*-.29)
  ellipsoid(Vector3(s*.184,.025,-.32),Vector3(.086,.033,.05),6 if lod == 0 else 4,3,p.ear,0,turn)
  if lod == 0:
   ellipsoid(Vector3(s*(.115 if cattle else .096),.012,-.477),Vector3(.024,.025,.019),6,3,p.eye)
   ellipsoid(Vector3(s*.063,-.085,-.715),Vector3(.017,.014,.013),5,3,p.eye)
 if not cattle:
  tube(PackedVector3Array([Vector3(0,-.121,-.541),Vector3(0,-.236,-.548),Vector3(0,-.305,-.494)]),
       PackedFloat32Array([.044,.039,.005]),6 if lod == 0 else 4,p.light,true)
 elif lod == 0:
  ellipsoid(Vector3(0,-.189,-.222),Vector3(.086,.126,.114),6,4,p.light)

func tail(lod: int) -> void:
 var p := color_set()
 if species == "cattle":
  tube(PackedVector3Array([Vector3.ZERO,Vector3(.025,-.19,.11),Vector3(.017,-.432,.126),
    Vector3(.016,-.514,.105)]),PackedFloat32Array([.034,.025,.018,.008]),6 if lod == 0 else 4,p.coat,true)
  if lod == 0:
   ellipsoid(Vector3(.016,-.486,.111),Vector3(.04,.067,.034),6,4,p.saddle)
 else:
  tube(PackedVector3Array([Vector3.ZERO,Vector3(0,.090,.105),Vector3(0,.176,.16)]),
    PackedFloat32Array([.042,.038,.009]),6 if lod == 0 else 4,p.light,true)

func leg(lod: int, hind: bool) -> void:
 var p := color_set()
 var goat := species == "goat"
 var shape := PackedVector3Array([Vector3(0,.055,0),Vector3(0,-.19,.049 if hind else -.018),
  Vector3(0,-.414,-.036 if hind else -.024),Vector3(0,-.620,.002)])
 tube(shape,PackedFloat32Array([.076 if goat else .095,.057 if goat else .076,.037,.030]),
   6 if lod == 0 else 4,p.coat)
 if lod == 0:
  ellipsoid(Vector3(0,-.088,.010 if hind else -.008),Vector3(.085,.154,.103),7,4,p.light)
  for s in [-1.0,1.0]:
   box(Vector3(s*.026,-.622,0),Vector3(.023,.038,.078),p.hoof)
 else:
  box(Vector3(0,-.622,0),Vector3(.049,.038,.078),p.hoof)

func make(part: String,lod: int,hind := false) -> ArrayMesh:
 vertices.clear()
 normals.clear()
 colors.clear()
 match part:
  "body": body(lod)
  "head": head(lod)
  "tail": tail(lod)
  "leg": leg(lod,hind)
 var arrays: Array = []
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX]=vertices
 arrays[Mesh.ARRAY_NORMAL]=normals
 arrays[Mesh.ARRAY_COLOR]=colors
 var mesh := ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 mesh.surface_set_material(0,material)
 return mesh
