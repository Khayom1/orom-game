extends RefCounted
## CPU painter diagram using the actual Node3D poses and triangle geometry.
var lines := PackedStringArray()

func text_at(x: int,y: int,s: int,c: String,v: String,heavy:=false) -> void:
 lines.append('<text x="%d" y="%d" font-size="%d" font-weight="%d" fill="#%s">%s</text>' %
  [x,y,s,700 if heavy else 400,c,v])

func draw(actor: Node3D,anchor: Vector2,tier: int) -> int:
 var facing := Basis.looking_at(-Vector3(.945,.38,-.61),Vector3.UP)
 var light := (facing.z*.55+facing.y*.85-facing.x*.37).normalized()
 var faces: Array = []
 var centre:Vector3=actor.global_position
 for instance: MeshInstance3D in actor.meshes_by_lod[tier]:
  var a := instance.mesh.surface_get_arrays(0)
  var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
  var cs:PackedColorArray=a[Mesh.ARRAY_COLOR]
  for t in range(0,vs.size(),3):
   var normal := (instance.global_basis*ns[t]).normalized()
   if normal.dot(facing.z)<=0:
    continue
   var color := (cs[t].srgb_to_linear()*(.43+.64*maxf(normal.dot(light),0))
     +Color(.018,.017,.015,0)).linear_to_srgb().to_html(false)
   var z := 0.0
   var polygon := PackedStringArray()
   for j in 3:
    var v := instance.to_global(vs[t+j])-centre
    var p := anchor+132*Vector2(facing.x.dot(v),-facing.y.dot(v))
    polygon.append("%.0f %.0f" % [p.x,p.y])
    z+=v.dot(facing.z)
   faces.append([z,'<path fill="#%s" d="M%sZ"/>' % [color," ".join(polygon)]])
 faces.sort_custom(func(a,b):return a[0]<b[0])
 for face in faces:
  lines.append(face[1])
 return faces.size()

func make(animals: Array) -> Dictionary:
 var tags := ["IDLE · LOD0","WALK · LOD1","FEED · LOD1","DRINK · LOD1"]
 var clips := ["idle","walk","feed","drink"]
 var times := [120000,495000,514000,689000]
 var drawn := 0
 lines.append('<svg xmlns="http://www.w3.org/2000/svg" width="1312" height="690" viewBox="0 0 1312 690" font-family="DejaVu Sans, sans-serif">')
 lines.append('<title>OROM / Family: two original procedural animals and four sampled motions</title>')
 lines.append('<rect width="1312" height="690" fill="#203943"/>')
 text_at(30,35,14,"f0c991","OROM / STANDALONE LIVESTOCK STUDIES     •     123",true)
 text_at(28,76,36,"faf0d8","Cattle &amp; Goat",true)
 text_at(845,70,15,"b8cac7","Meter scale  /  Same projection scale across both rows")
 for j in 2:
  var actor: Node3D=animals[j]
  for i in 4:
   var x := 24+319*i
   var y := 98+262*j
   actor.set_visual_lod(0 if i==0 else 1)
   actor.pose(clips[i],times[i])
   lines.append('<rect x="%d" y="%d" width="307" height="244" rx="15" fill="#eee9d8"/>' % [x,y])
   text_at(x+15,y+25,12,"4b5546",tags[i],true)
   text_at(x+15,y+233,12,"4b5546","CATTLE" if j==0 else "GOAT",true)
   lines.append('<ellipse cx="%d" cy="%d" rx="102" ry="14" fill="#c3c1a4"/>' % [x+156,y+202])
   drawn+=draw(actor,Vector2(x+151,y+198),0 if i==0 else 1)
   # Scale bar uses the same 132 px per vertical metre as model projection.
   lines.append('<path d="M%d %dh66" stroke="#6c735a" stroke-width="1"/>' % [x+222,y+228])
   text_at(x+237,y+223,9,"4b5546","0.5 m")
 text_at(25,649,15,"f4e4c7","Original colored geometry; CPU orthographic projection from exact Godot pose. Not a GPU capture.")
 text_at(25,672,13,"a9bdba","Idle and four-beat walk are in place. Lowered muzzle targets are visual markers, not feed or water behavior.")
 lines.append('</svg>')
 return {"svg":"\n".join(lines)+"\n","faces":drawn}
