extends RefCounted
## Offline-only baked road surface precedence. Asphalt itself and the
## terrain/road/house support colliders are never rebuilt or raised.
const BUCKET:=8.0
const PAD:=.00055
const MIN_AREA:=.000035
var _paved:Array[Dictionary]=[]
var _bins:Dictionary={}
var _stats:Dictionary

func _xz(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func _bounds(poly:PackedVector2Array)->Rect2:
 var r:=Rect2(poly[0],Vector2.ZERO)
 for p:Vector2 in poly:r=r.expand(p)
 return r
func _area(poly:PackedVector2Array)->float:
 if poly.size()<3:return 0.
 var a:=poly[0];var sum:=0.
 for i in range(1,poly.size()-1):sum+=(poly[i]-a).cross(poly[i+1]-a)
 return absf(sum)*.5
func _key(p:Vector2)->Vector2i:return Vector2i(floori(p.x/BUCKET),floori(p.y/BUCKET))

func _collect(root:Node3D)->Array[MeshInstance3D]:
 _paved.clear();_bins.clear()
 var nodes:Array[MeshInstance3D]=[]
 for child:Node in root.get_children():
  var n:=child as MeshInstance3D
  if n==null or not n.name.begins_with("Lane_") or n.mesh==null or n.mesh.get_surface_count()!=1:continue
  nodes.append(n)
  var mesh:=n.mesh
  var a:Array=mesh.surface_get_arrays(0)
  var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  var tags:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
  var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
  for i in range(0,ix.size(),3):
   if tags[ix[i]].x>=.18:continue
   var xyz:=PackedVector3Array([n.transform*verts[ix[i]],n.transform*verts[ix[i+1]],n.transform*verts[ix[i+2]]])
   var poly:=PackedVector2Array([_xz(xyz[0]),_xz(xyz[1]),_xz(xyz[2])])
   if _area(poly)<MIN_AREA:continue
   var bbox:=_bounds(poly).grow(.004)
   var id:=_paved.size()
   _paved.append({"poly":poly,"xyz":xyz,"bounds":bbox})
   var lo:=_key(bbox.position);var hi:=_key(bbox.end)
   for x in range(lo.x,hi.x+1):
    for z in range(lo.y,hi.y+1):
     var key:=Vector2i(x,z)
     if not _bins.has(key):_bins[key]=PackedInt32Array()
     _bins[key].append(id)
 return nodes

func _candidates(bbox:Rect2)->Array[int]:
 var lo:=_key(bbox.position);var hi:=_key(bbox.end);var seen:Dictionary={}
 var out:Array[int]=[]
 for x in range(lo.x,hi.x+1):
  for z in range(lo.y,hi.y+1):
   for id:int in _bins.get(Vector2i(x,z),PackedInt32Array()):
    if seen.has(id) or not bbox.intersects(_paved[id].bounds,true):continue
    seen[id]=true;out.append(id)
 out.sort()
 return out

func _weights(p:Vector2,tri:PackedVector2Array)->Vector3:
 var e:=tri[1]-tri[0];var f:=tri[2]-tri[0];var d:=p-tri[0]
 var det:=e.cross(f)
 if absf(det)<1.e-9:return Vector3(1.,0.,0.)
 var u:=d.cross(f)/det;var v:=e.cross(d)/det
 # Clamp only float roundoff from segment clipping; no change to any grade.
 var q:=Vector3(1.-u-v,u,v).max(Vector3.ZERO)
 return q/maxf(q.x+q.y+q.z,1.e-7)

func _y(p:Vector2,poly:PackedVector2Array,xyz:PackedVector3Array)->float:
 var w:=_weights(p,poly);return xyz[0].y*w.x+xyz[1].y*w.y+xyz[2].y*w.z

# Sequential half-plane split: a convex subject minus a convex asphalt
# triangle produces a handful of *convex* visible pieces. No hole rings,
# polygon winding ambiguity, or long diagonals joining across an intersection.
func _clip(poly:PackedVector2Array,a:Vector2,b:Vector2,orientation:float,inside:bool,grow:float)->PackedVector2Array:
 var out:=PackedVector2Array()
 if poly.size()<3:return out
 var e:=b-a;var len:=e.length()
 if len<.00001:return poly
 var mul:=orientation/len*(1. if inside else -1.)
 var bias:=grow*(1. if inside else -1.)
 var prev:=poly[-1];var pd:=e.cross(prev-a)*mul+bias
 for p:Vector2 in poly:
  var d:=e.cross(p-a)*mul+bias
  var p_in:=d>=0.;var prev_in:=pd>=0.
  if p_in!=prev_in:
   var q:=prev.lerp(p,clampf(pd/(pd-d),0.,1.))
   if out.is_empty() or q.distance_squared_to(out[-1])>1.e-9:out.append(q)
  if p_in and (out.is_empty() or p.distance_squared_to(out[-1])>1.e-9):out.append(p)
  prev=p;pd=d
 if out.size()>2 and out[0].distance_squared_to(out[-1])<1.e-9:out.resize(out.size()-1)
 return out

func _subtract(poly:PackedVector2Array,clipper:PackedVector2Array,grow:float)->Dictionary:
 if not _bounds(poly).intersects(_bounds(clipper).grow(grow+.001),true):return {"inside":PackedVector2Array(),"pieces":[poly]}
 var direction:=signf((clipper[1]-clipper[0]).cross(clipper[2]-clipper[0]))
 var remaining:=poly;var pieces:Array[PackedVector2Array]=[]
 for i in 3:
  var j:=(i+1)%3
  var outside:=_clip(remaining,clipper[i],clipper[j],direction,false,grow)
  if _area(outside)>MIN_AREA:pieces.append(outside)
  remaining=_clip(remaining,clipper[i],clipper[j],direction,true,grow)
  if _area(remaining)<=MIN_AREA:return {"inside":PackedVector2Array(),"pieces":[poly]}
 return {"inside":remaining,"pieces":pieces}

func _upper(overlap:PackedVector2Array,subject:PackedVector2Array,xyz:PackedVector3Array,paved:Dictionary)->bool:
 # Wide gravel shoulders intentionally sit below asphalt. Leave these
 # untouched except where an independently interpolated grade pokes up.
 for p:Vector2 in overlap:
  if _y(p,subject,xyz)-_y(p,paved.poly,paved.xyz)>.0015:return true
 var center:=Vector2.ZERO
 for x:Vector2 in overlap:center+=x
 center/=float(overlap.size())
 return _y(center,subject,xyz)-_y(center,paved.poly,paved.xyz)>.0015

func _style_is_dirt(style:float)->bool:return style>.18 and style<.39
func _style_is_shoulder(style:float)->bool:return style>.435 and style<.45

func _pieces(subject:PackedVector2Array,xyz:PackedVector3Array,style:float,margin:float)->Dictionary:
 var pieces:Array[PackedVector2Array]=[subject]
 var removed:=0.
 var candidates:=_candidates(_bounds(subject))
 for id:int in candidates:
  var paved:Dictionary=_paved[id]
  var next:Array[PackedVector2Array]=[]
  for part:PackedVector2Array in pieces:
   var cut:=_subtract(part,paved.poly,margin)
   var overlap:PackedVector2Array=cut.inside
   if overlap.is_empty() or (_style_is_shoulder(style) and not _upper(overlap,subject,xyz,paved)):
    next.append(part);continue
   removed+=_area(overlap)
   next.append_array(cut.pieces)
  pieces=next
  if pieces.is_empty():break
 return {"pieces":pieces,"removed":removed}

func audit(root:Node3D)->Dictionary:
 var nodes:=_collect(root);var blocked_dirt:=0.;var upper_shoulder:=0.;var dirt_area:=0.;var shoulder_area:=0.
 for n:MeshInstance3D in nodes:
  var data:=n.mesh.surface_get_arrays(0)
  var vs:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var tags:PackedVector2Array=data[Mesh.ARRAY_TEX_UV2];var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
  for i in range(0,idx.size(),3):
   var style:=tags[idx[i]].x
   if not (_style_is_dirt(style) or _style_is_shoulder(style)):continue
   var xyz:=PackedVector3Array([n.transform*vs[idx[i]],n.transform*vs[idx[i+1]],n.transform*vs[idx[i+2]]])
   var p:=PackedVector2Array([_xz(xyz[0]),_xz(xyz[1]),_xz(xyz[2])])
   if _style_is_dirt(style):dirt_area+=_area(p)
   else:shoulder_area+=_area(p)
   if _area(p)<MIN_AREA:continue
   var cut:=_pieces(p,xyz,style,0.)
   if _style_is_dirt(style):blocked_dirt+=float(cut.removed)
   else:upper_shoulder+=float(cut.removed)
 return {"paved_triangles":_paved.size(),"dirt_area_m2":dirt_area,"shoulder_area_m2":shoulder_area,"dirt_over_asphalt_m2":blocked_dirt,"raised_shoulder_over_asphalt_m2":upper_shoulder}

func resolve(root:Node3D)->Dictionary:
 var nodes:=_collect(root)
 _stats={"paved_triangles":_paved.size(),"modified_lane_nodes":0,"trimmed_dirt_triangles":0,"trimmed_shoulder_triangles":0,"dirt_removed_m2":0.,"shoulder_removed_m2":0.,"new_vertices":0,"failed":false}
 for node:MeshInstance3D in nodes:_resolve_node(node)
 return _stats

func _resolve_node(node:MeshInstance3D)->void:
 var old:=node.mesh
 var a:=old.surface_get_arrays(0)
 var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var norms:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
 var colors:PackedColorArray=a[Mesh.ARRAY_COLOR];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
 var uv2:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2];var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
 var orig_indices:PackedInt32Array=a[Mesh.ARRAY_INDEX];var new_indices:=PackedInt32Array()
 var orig_count:=vertices.size()
 if normals_invalid(orig_count,norms,colors,uv,uv2,tangent):
  _stats.failed=true;printerr("PAVED_PRIORITY unsupported lane attributes ",node.name);return
 var changed:=false
 for j in range(0,orig_indices.size(),3):
  var i0:int=orig_indices[j];var i1:int=orig_indices[j+1];var i2:int=orig_indices[j+2]
  var style:=uv2[i0].x
  if not (_style_is_dirt(style) or _style_is_shoulder(style)):
   new_indices.append_array(PackedInt32Array([i0,i1,i2]));continue
  var xyz:=PackedVector3Array([node.transform*vertices[i0],node.transform*vertices[i1],node.transform*vertices[i2]])
  var subject:=PackedVector2Array([_xz(xyz[0]),_xz(xyz[1]),_xz(xyz[2])])
  if _area(subject)<MIN_AREA:
   new_indices.append_array(PackedInt32Array([i0,i1,i2]));continue
  var cut:=_pieces(subject,xyz,style,PAD)
  if float(cut.removed)<MIN_AREA:
   new_indices.append_array(PackedInt32Array([i0,i1,i2]));continue
  changed=true
  if _style_is_dirt(style):_stats.trimmed_dirt_triangles+=1;_stats.dirt_removed_m2+=cut.removed
  else:_stats.trimmed_shoulder_triangles+=1;_stats.shoulder_removed_m2+=cut.removed
  # The new footprint edge sits on the original triangle's plane. Preserve
  # metric UV, style IDs, width, pigments, normal and tangent interpolation.
  for part:PackedVector2Array in cut.pieces:
   var ids:=PackedInt32Array()
   for p:Vector2 in part:
    var q:=_weights(p,subject)
    var n:=vertices.size()
    var v:Vector3=vertices[i0]*q.x+vertices[i1]*q.y+vertices[i2]*q.z
    vertices.append(v)
    norms.append((norms[i0]*q.x+norms[i1]*q.y+norms[i2]*q.z).normalized())
    colors.append(colors[i0]*q.x+colors[i1]*q.y+colors[i2]*q.z)
    uv.append(uv[i0]*q.x+uv[i1]*q.y+uv[i2]*q.z)
    uv2.append(Vector2(style,uv2[i0].y*q.x+uv2[i1].y*q.y+uv2[i2].y*q.z))
    if not tangent.is_empty():
     for k in 4:tangent.append(tangent[i0*4+k]*q.x+tangent[i1*4+k]*q.y+tangent[i2*4+k]*q.z)
    ids.append(n)
   for k in range(1,ids.size()-1):
    new_indices.append_array(PackedInt32Array([ids[0],ids[k],ids[k+1]]))
 if not changed:return
 a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=norms;a[Mesh.ARRAY_COLOR]=colors
 a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2;a[Mesh.ARRAY_INDEX]=new_indices;a[Mesh.ARRAY_TANGENT]=tangent
 var fresh:=ArrayMesh.new()
 fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 if fresh.get_surface_count()!=1 or fresh.surface_get_array_index_len(0)!=new_indices.size():
  _stats.failed=true;printerr("PAVED_PRIORITY lane mesh failed ",node.name);return
 fresh.surface_set_material(0,old.surface_get_material(0))
 node.mesh=fresh
 _stats.modified_lane_nodes+=1
 _stats.new_vertices+=vertices.size()-orig_count

func normals_invalid(size:int,n:PackedVector3Array,c:PackedColorArray,u:PackedVector2Array,v:PackedVector2Array,t:PackedFloat32Array)->bool:
 return n.size()!=size or c.size()!=size or u.size()!=size or v.size()!=size or (not t.is_empty() and t.size()!=size*4)
