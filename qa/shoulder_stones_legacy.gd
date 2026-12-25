extends RefCounted
## Frozen pre-CC0 source for matched native close-up regression captures only.
## One shared mesh; one optional MultiMesh per resident ground tile.
const PALETTE:=[Color("#aca496"),Color("#938878"),Color("#baa98a")]

static func _paint(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,pigment:Color)->void:
 var n:Vector3=(c-a).cross(b-a).normalized()
 # The source uses Godot clockwise winding and outward face normals.
 st.set_normal(n)
 st.set_color(pigment.darkened(.34 if a.y<.04 else .04));st.add_vertex(a)
 st.set_color(pigment.darkened(.34 if b.y<.04 else .04));st.add_vertex(b)
 st.set_color(pigment.darkened(.34 if c.y<.04 else .04));st.add_vertex(c)

static func build()->ArrayMesh:
 var rng:=RandomNumberGenerator.new();rng.seed=69428
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var mat:=StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=.97
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 st.set_material(mat)
 # Five low broken pebbles plus four smaller mineral fragments. Each owns
 # asymmetric three-dimensional facets; color changes per natural face.
 for k in 9:
  var rad:float=rng.randf_range(.06,.19) if k<4 else rng.randf_range(.025,.085)
  var p:=Vector3(rng.randf_range(-.51,.51),-.024,rng.randf_range(-.59,.59))
  var low:=PackedVector3Array();var high:=PackedVector3Array()
  var n:=6+rng.randi_range(0,3)
  var yaw:=rng.randf_range(0.,TAU);var sway:=rng.randf_range(.63,1.07)
  for i in n:
   var phase:=yaw+TAU*i/n
   var dir:=Vector3(cos(phase),0.,sin(phase)*sway)
   low.append(p+dir*rad*rng.randf_range(.82,1.22))
   high.append(p+dir*rad*rng.randf_range(.50,.94)+Vector3.UP*rad*rng.randf_range(.40,.83))
  var cap:=p+Vector3(rng.randf_range(-.19,.19)*rad,rad*.83,rng.randf_range(-.18,.18)*rad)
  var tint:Color=PALETTE[k%3]
  for i in n:
   var j:=(i+1)%n
   var c:=tint.darkened(rng.randf_range(.025,.20))
   _paint(st,low[i],low[j],high[j],c);_paint(st,low[i],high[j],high[i],c)
   _paint(st,high[i],high[j],cap,tint.lightened(rng.randf_range(0.,.08)))
 st.index();return st.commit()

