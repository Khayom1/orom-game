extends RefCounted
## Original tapered lofts. Seven/eight-color faceted palette, no images or files.
var species: String
var material: StandardMaterial3D
var p := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()

func _init(kind: String,mat: StandardMaterial3D) -> void:
 species=kind
 material=mat

func v(x: float,y: float,z: float,a: float,b: float) -> Array:
 return [Vector3(x,y,z),Vector2(a,b)]

func tri(a: Vector3,b: Vector3,d: Vector3,aim: Vector3,col: Color) -> void:
 var norm := (d-a).cross(b-a)
 if norm.dot(aim)<0:
  var tmp := b
  b=d
  d=tmp
  norm=-norm
 if norm.length_squared()<1e-14:
  return
 norm=norm.normalized()
 p.append_array(PackedVector3Array([a,b,d]))
 n.append_array(PackedVector3Array([norm,norm,norm]))
 c.append_array(PackedColorArray([col,col,col]))

func loft(rows: Array,sides: int,col: Color,y_axis:=false,pattern:=0) -> void:
 var rings: Array[PackedVector3Array]=[]
 var horizontal := Vector3.BACK if y_axis else Vector3.UP
 for row in rows:
  var ring := PackedVector3Array()
  for i in sides:
   var a := float(i)*TAU/float(sides)
   ring.append(row[0]+cos(a)*row[1].x*Vector3.RIGHT+sin(a)*row[1].y*horizontal)
  rings.append(ring)
 var last := rows.size()-1
 for i in sides:
  var j := (i+1)%sides
  tri(rows[0][0],rings[0][i],rings[0][j],rows[0][0]-rows[1][0],col.darkened(.09))
  tri(rows[last][0],rings[last][j],rings[last][i],rows[last][0]-rows[last-1][0],col.darkened(.15))
  for k in last:
   var a := rings[k][i]
   var b := rings[k][j]
   var d := rings[k+1][j]
   var e := rings[k+1][i]
   var z:Vector3=(a+b+d+e)*.25-(rows[k][0]+rows[k+1][0])*.5
   var palette := col.lightened(.09) if z.dot(horizontal)>0 else col.darkened(.13)
   if pattern==1 and z.y<0:
    palette=col.darkened(.21)
   if pattern==2 and z.y>0 and (i==1 or i==2) and k%2==0:
    palette=Color("#c39563")
   if pattern==3 and z.y>0 and absf(z.x)<.055:
    palette=Color("#e6c8aa")
   if pattern==4 and k>=last-1:
    palette=col.darkened(.39)
   tri(a,b,d,z,palette)
   tri(a,d,e,z,palette)

func cloth(a: Vector3,b: Vector3,d: Vector3,e: Vector3,col: Color) -> void:
 var normal := (d-a).cross(b-a)
 tri(a,b,d,normal,col)
 tri(a,d,e,normal,col)
 tri(a,d,b,-normal,col.darkened(.16))
 tri(a,e,d,-normal,col.darkened(.16))

func horse(part: String,lod: int) -> void:
 var s:=10 if lod==0 else 6
 var coat := Color("#9c603f")
 var points := Color("#563630")
 var mane := Color("#312a32")
 var nose := Color("#645451")
 match part:
  "body":
   loft([v(0,1.12,-.66,.122,.16),v(0,1.142,-.47,.224,.31),v(0,1.093,-.205,.252,.313),
     v(0,1.102,.19,.258,.30),v(0,1.095,.54,.229,.262),v(0,1.108,.725,.136,.132)],s,coat,false,1)
   if lod==0:
    loft([v(0,1.09,-.642,.137,.207),v(0,1.09,-.54,.202,.248),
      v(0,1.072,-.36,.205,.248)],7,coat)
  "neck":
   loft([v(0,.012,.13,.167,.211),v(0,.164,-.042,.151,.226),v(0,.328,-.224,.120,.173),
     v(0,.429,-.36,.087,.115),v(0,.451,-.443,.067,.075)],s,coat,false,1)
   loft([v(0,.220,.075,.043,.043),v(0,.402,-.030,.068,.056),v(0,.506,-.23,.049,.057),
     v(0,.538,-.391,.041,.027)],s-2,mane)
   if lod==0:
    for i in 5:
     var z := -.045-.064*float(i)
     var y := .363+.029*float(i)
     cloth(Vector3(.039,y+.04,z),Vector3(.066,y-.016,z-.045),
       Vector3(.086,y-.12,z+.047),Vector3(.04,y-.085,z+.038),mane)
  "head":
   loft([v(0,.015,.068,.086,.094),v(0,.005,-.041,.118,.138),v(0,-.048,-.122,.106,.12),
    v(0,-.113,-.259,.078,.077),v(0,-.153,-.366,.069,.055)],s,coat,false,3)
   loft([v(0,-.149,-.309,.073,.067),v(0,-.153,-.391,.073,.047),v(0,-.149,-.414,.060,.029)],
    s-2,nose)
   for m in [-1.0,1.0]:
    var a:float=m
    loft([v(a*.073,.062,-.013,.039,.027),v(a*.098,.169,.009,.033,.032),
      v(a*.111,.234,-.016,.003,.013)],s-4,points,true)
    if lod==0:
     loft([v(a*.126,.032,-.072,.013,.022),v(a*.117,.035,-.102,.015,.020)],6,mane)
     loft([v(a*.056,-.154,-.411,.015,.011),v(a*.052,-.149,-.417,.010,.008)],5,mane)
  "tail":
   loft([v(0,.055,-.018,.073,.038),v(0,-.145,.140,.082,.05),v(-.026,-.359,.192,.064,.047),
     v(-.045,-.637,.211,.042,.037),v(-.02,-.695,.210,.007,.016)],s-3,mane,true)
  "upper_front","upper_rear":
   var thick := .092 if part=="upper_rear" else .072
   loft([v(0,0,0,.044,.045),v(0,.29,0,thick,thick*1.02),v(0,.72,0,.059,.059),v(0,1,0,.037,.037)],
      s-2,coat,true)
  "lower":
   loft([v(0,0,0,.038,.039),v(0,.25,0,.032,.031),v(0,.75,0,.027,.027),v(0,1,0,.033,.033)],
      s-3,points,true)
  "foot":
   loft([v(0,0,-.019,.054,.071),v(0,.058,-.019,.047,.069),v(0,.103,0,.033,.038)],
     s-2,mane,true)

func chicken(part: String,lod: int) -> void:
 var s:=8 if lod==0 else 5
 var gold := Color("#bc8957")
 var down := Color("#e3b477")
 var deep := Color("#704139")
 var comb := Color("#a94036")
 var beak := Color("#d6a948")
 match part:
  "body":
   loft([v(0,.312,-.137,.042,.097),v(0,.308,-.055,.114,.127),v(0,.304,.073,.131,.121),
    v(0,.330,.159,.080,.078),v(0,.362,.201,.025,.038)],s,gold,false,2)
  "neck":
   loft([v(0,-.02,.044,.070,.071),v(0,.045,-.019,.059,.069),v(0,.102,-.072,.041,.048),
    v(0,.143,-.119,.026,.033)],s,down,false,2)
  "head":
   loft([v(0,-.013,.033,.032,.034),v(0,0,-.013,.038,.040),v(0,-.002,-.053,.029,.033),
      v(0,-.013,-.085,.017,.018)],s,down,false,2)
   loft([v(0,-.012,-.067,.025,.015),v(0,-.018,-.106,.015,.012),v(0,-.027,-.130,.0015,.002)],
    s-2,beak)
   for j in (4 if lod==0 else 2):
    var z := -.047+float(j)*.018*(1.0 if lod==0 else 1.9)
    loft([v(0,.025,z,.014,.013),v(0,.046+.006*float(j%2),z,.010,.010),
       v(0,.062+.006*float(j%2),z-.003,.0016,.004)],5,comb,true)
   loft([v(0,-.016,-.064,.015,.016),v(0,-.048,-.067,.015,.012),v(0,-.056,-.058,.003,.005)],
    s-2,comb,true)
   if lod==0:
    for mirror in [-1.0,1.0]:
     var x:float=mirror*.036
     loft([v(x,.005,-.030,.006,.007),v(x,.006,-.042,.006,.006)],5,Color("#25252a"))
  "tail":
   for i in (5 if lod==0 else 3):
    var fan:float=(float(i)-(2.0 if lod==0 else 1.0))*.030
    loft([v(fan*.15,0,0,.032,.027),v(fan,.067,.04,.031,.024),
      v(fan*1.45,.160-absf(fan)*.85,.092,.022,.012),
      v(fan*1.55,.182-absf(fan),.145,.002,.003)],s-1,deep,false,4)
  "wing_left","wing_right":
   var x:float=-1.0 if part=="wing_left" else 1.0
   loft([v(x*.002,0,-.101,.024,.036),v(x*.021,.002,-.045,.038,.068),
     v(x*.025,-.018,.055,.028,.058),v(x*.015,.020,.135,.018,.035),
     v(x*.004,.044,.158,.003,.006)],s-1,deep,false,2)
  "upper_front":
   loft([v(0,0,0,.027,.026),v(0,.46,0,.028,.033),v(0,1,0,.012,.014)],s-2,gold,true)
  "lower":
   loft([v(0,0,0,.009,.009),v(0,.51,0,.009,.010),v(0,1,0,.012,.012)],s-2,beak,true)
  "foot":
   loft([v(0,0,0,.015,.024),v(0,.012,0,.012,.016),v(0,.026,0,.009,.011)],s-2,beak,true)
   for i in 3:
    var toe := float(i-1)*.023
    loft([v(toe*.20,.0075,-.005,.008,.006),v(toe,.0075,-.041,.005,.005),
     v(toe*1.16,.0075,-.063,.002,.004)],s-2,beak)

func make(name_: String,lod: int) -> ArrayMesh:
 p.clear()
 n.clear()
 c.clear()
 if species=="horse":
  horse(name_,lod)
 else:
  chicken(name_,lod)
 var rows: Array=[]
 rows.resize(Mesh.ARRAY_MAX)
 rows[Mesh.ARRAY_VERTEX]=p
 rows[Mesh.ARRAY_NORMAL]=n
 rows[Mesh.ARRAY_COLOR]=c
 var mesh := ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,rows)
 mesh.surface_set_material(0,material)
 return mesh
