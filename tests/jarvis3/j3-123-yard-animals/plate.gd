extends RefCounted
## Standing and interacting visual witness. CPU draw of actual pose triangles only.
var out:=PackedStringArray()
func words(x:int,y:int,ch:int,col:String,line:String,large:=false)->void:
 out.append('<text x="%d" y="%d" font-size="%d" font-weight="%d" fill="#%s">%s</text>'%
  [x,y,ch,700 if large else 400,col,line])

func pose_panel(a:Node3D,center:Vector2,lod:int,pix:float)->int:
 var face_axes:=Basis.looking_at(-Vector3(.96,.31,-.53),Vector3.UP)
 var lit:Vector3=(face_axes.z*.65+face_axes.y*.71-face_axes.x*.37).normalized()
 var tris:Array=[]
 for mi:MeshInstance3D in a.by_lod[lod]:
  var data:=mi.mesh.surface_get_arrays(0)
  for i in range(0,data[Mesh.ARRAY_VERTEX].size(),3):
   var normal:Vector3=(mi.global_basis*data[Mesh.ARRAY_NORMAL][i]).normalized()
   if normal.dot(face_axes.z)<=0.:
    continue
   var tone:Color=data[Mesh.ARRAY_COLOR][i]
   var color: String=(tone.srgb_to_linear()*(.44+.65*maxf(normal.dot(lit),0.0))+Color(.016,.016,.013,0)).linear_to_srgb().to_html(false)
   var verts:=PackedStringArray()
   var depth:=0.
   for j in 3:
    var p:Vector3=mi.to_global(data[Mesh.ARRAY_VERTEX][i+j])-a.global_position
    var q:=center+pix*Vector2(face_axes.x.dot(p),-face_axes.y.dot(p))
    verts.append("%.0f %.0f"%[q.x,q.y])
    depth+=face_axes.z.dot(p)
   tris.append([depth,'<path fill="#%s" d="M%sZ"/>'%[color," ".join(verts)]])
 tris.sort_custom(func(a,b):return a[0]<b[0])
 for v in tris:
  out.append(v[1])
 return tris.size()

func build(actors:Array)->Dictionary:
 out.append('<svg xmlns="http://www.w3.org/2000/svg" width="1180" height="713" viewBox="0 0 1180 713" font-family="DejaVu Sans, sans-serif">')
 out.append('<title>OROM / Yard animals native-pose geometry diagrams</title>')
 out.append('<rect width="1180" height="713" fill="#303b40"/>')
 words(25,30,14,"f2cc91","OROM  /  RIG STUDY 06  /  123",true)
 words(24,74,38,"f9efdb","Horse &amp; Chicken",true)
 words(773,71,14,"bfcacc","Side plates • chicken row enlarged and marked")
 var n:=0
 for j in 2:
  var a:Node3D=actors[j]
  var y:=98+j*263
  for i in 3:
   var x:=23+i*381
   var lod:=0 if i==0 else 1
   var clip:String=["idle","walk","feed" if j==0 else "peck"][i]
   var time:int=([165000,426000,761000] if j==0 else [140000,236000,328000])[i]
   var pix:=102. if j==0 else 272.
   a.set_visual_lod(lod)
   a.pose(clip,time)
   out.append('<rect x="%d" y="%d" width="371" height="244" rx="14" fill="#efe6d1"/>'%[x,y])
   words(x+17,y+24,13,"4d514d","%s  /  %s  /  LOD%d"%[a.species.to_upper(),clip.to_upper(),lod],true)
   out.append('<ellipse cx="%d" cy="%d" rx="130" ry="16" fill="#c9bea1"/>'%[x+183,y+202])
   n+=pose_panel(a,Vector2(x+186,y+194),lod,pix)
   var ruler:=51 if j==0 else 54
   out.append('<path d="M%d %dh%d" fill="none" stroke="#615f53"/>'%[x+282,y+224,ruler])
   words(x+295,y+218,10,"525949","0.5 m" if j==0 else "0.2 m")
 words(28,646,15,"f4e4d0","CPU orthographic diagrams derived from Godot poses. Scales differ between the two rows.",true)
 words(28,674,13,"b4c3c0","Foot solver is in-place on a flat local plane. Muzzle and beak are visual signal points only.")
 out.append('</svg>')
 return {"text":"\n".join(out)+"\n","faces":n}
