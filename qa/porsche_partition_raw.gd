extends RefCounted
## QA-only raw resource experiment. Original AABB and compressed bytes stay intact.
func decode(bytes:PackedByteArray,stride:int,n:int)->PackedInt32Array:
 var ids:=PackedInt32Array()
 if stride not in [2,4] or bytes.is_empty() or bytes.size()%(3*stride)!=0:return ids
 for p in range(0,bytes.size(),stride):
  var i:int=bytes.decode_u16(p) if stride==2 else bytes.decode_u32(p)
  if i>=n:return PackedInt32Array()
  ids.append(i)
 return ids
func classify(ids:PackedInt32Array,pos:PackedVector3Array)->Array:
 var f:=PackedInt32Array();var r:=PackedInt32Array()
 for j in range(0,ids.size(),3):
  var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
  if minf(pos[a].z,minf(pos[b].z,pos[c].z))>=1.0:r.append(a);r.append(b);r.append(c)
  else:f.append(a);f.append(b);f.append(c)
 return [f,r]
func copy_runs(raw:PackedByteArray,base:int,s:int,used:PackedInt32Array)->PackedByteArray:
 var out:=PackedByteArray()
 if s==0 or used.is_empty():return out
 var start:=used[0];var end:=start
 for j in range(1,used.size()):
  var x:=used[j]
  if x==end+1:end=x;continue
  out.append_array(raw.slice(base+start*s,base+(end+1)*s));start=x;end=x
 out.append_array(raw.slice(base+start*s,base+(end+1)*s));return out
func encode(ids:PackedInt32Array,remap:PackedInt32Array,stride:int)->PackedByteArray:
 var out:=PackedByteArray();out.resize(ids.size()*stride)
 for j in ids.size():
  var x:=remap[ids[j]]
  assert(x>=0)
  if stride==2:out.encode_u16(j*stride,x)
  else:out.encode_u32(j*stride,x)
 return out
func compact(d:Dictionary,levels:Array)->Dictionary:
 var n:int=d.vertex_count;var fmt:int=d.format
 var vs:=RenderingServer.mesh_surface_get_format_vertex_stride(fmt,n)
 var ns:=RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt,n)
 var ats:=RenderingServer.mesh_surface_get_format_attribute_stride(fmt,n)
 var ss:=RenderingServer.mesh_surface_get_format_skin_stride(fmt,n)
 var vd:PackedByteArray=d.vertex_data;var ad:PackedByteArray=d.get("attribute_data",PackedByteArray());var sd:PackedByteArray=d.get("skin_data",PackedByteArray())
 if vd.size()!=(vs+ns)*n or ad.size()!=ats*n or sd.size()!=ss*n:return {}
 var flags:=PackedByteArray();flags.resize(n);flags.fill(0)
 for level:PackedInt32Array in levels:
  for i:int in level:flags[i]=1
 var used:=PackedInt32Array();var remap:=PackedInt32Array();remap.resize(n);remap.fill(-1)
 for i in n:
  if flags[i]:remap[i]=used.size();used.append(i)
 if used.is_empty():return {}
 var q:=d.duplicate(true);q.vertex_count=used.size()
 var new_vd:=copy_runs(vd,0,vs,used);new_vd.append_array(copy_runs(vd,n*vs,ns,used));q.vertex_data=new_vd
 if d.has("attribute_data"):q.attribute_data=copy_runs(ad,0,ats,used)
 if d.has("skin_data"):q.skin_data=copy_runs(sd,0,ss,used)
 var ix:=RenderingServer.mesh_surface_get_format_index_stride(fmt,used.size())
 if ix not in [2,4]:return {}
 q.index_count=levels[0].size();q.index_data=encode(levels[0],remap,ix)
 if d.has("lods"):
  q.lods=[]
  for j in range(1,levels.size()):q.lods.append(d.lods[(j-1)*2]);q.lods.append(encode(levels[j],remap,ix))
 return {"raw":q,"used":used,"levels":levels}
func raw_bytes(d:Dictionary)->int:
 var b:=0
 for key in ["vertex_data","attribute_data","skin_data","index_data"]:b+=d.get(key,PackedByteArray()).size()
 var ld:Array=d.get("lods",[])
 for j in range(1,ld.size(),2):b+=ld[j].size()
 return b
func decoded_equal(old:ArrayMesh,new:ArrayMesh,map:Array,used_map:Dictionary)->bool:
 for slot:int in map.size():
  var original_slot:int=map[slot]
  var src:Array=old.surface_get_arrays(original_slot);var dst:Array=new.surface_get_arrays(slot)
  if not used_map.has(slot):
   if src!=dst:return false
   continue
  var used:PackedInt32Array=used_map[slot];var n:int=src[Mesh.ARRAY_VERTEX].size()
  for channel:int in Mesh.ARRAY_MAX:
   if channel==Mesh.ARRAY_INDEX:continue
   var a:Variant=src[channel];var b:Variant=dst[channel]
   if a==null or b==null:
    if a!=b:return false
    continue
   if typeof(a)!=typeof(b) or a.size()%n!=0:return false
   var stride:int=int(a.size()/n)
   if b.size()!=used.size()*stride:return false
   for j in used.size():
    for k in stride:
     if a[used[j]*stride+k]!=b[j*stride+k]:return false
 return true
func build(body:MeshInstance3D)->Dictionary:
 if not body.mesh is ArrayMesh or body.skin!=null or body.mesh.get_blend_shape_count()!=0 or body.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or body.material_override!=null or body.material_overlay!=null:return {}
 var old:Array=body.mesh.get("_surfaces")
 if old.size()!=body.mesh.get_surface_count():return {}
 var fr:Array=[];var rr:Array=[];var fm:Array=[];var rm:Array=[];var fu:Dictionary={};var ru:Dictionary={};var bs:=AABB();var seen:=false
 var bytes_before:=0;var bytes_after:=0;var dup_vertices:=0;var rear_base:=0;var mixed:=0
 for i in old.size():
  var d:Dictionary=old[i];var srcmat:=body.get_active_material(i) as StandardMaterial3D;var n:int=d.vertex_count;var fmt:int=d.format
  bytes_before+=raw_bytes(d)
  var eligible:bool=srcmat!=null and srcmat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and body.get_surface_override_material(i)==null and d.primitive==Mesh.PRIMITIVE_TRIANGLES and bool(fmt&Mesh.ARRAY_FORMAT_INDEX) and not bool(fmt&(Mesh.ARRAY_FORMAT_BONES|Mesh.ARRAY_FORMAT_WEIGHTS)) and d.get("blend_shapes",[]).is_empty() and srcmat.resource_name not in ["Porsche_front_optic","Porsche_rear_optic"]
  if not eligible:fr.append(d);fm.append(i);bytes_after+=raw_bytes(d);continue
  var pos:PackedVector3Array=body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
  if pos.size()!=n:return {}
  var isz:=RenderingServer.mesh_surface_get_format_index_stride(fmt,n)
  var src:Array=[decode(d.index_data,isz,n)];var lods:Array=d.get("lods",[])
  if lods.size()%2!=0:return {}
  for j in range(1,lods.size(),2):src.append(decode(lods[j],isz,n))
  var f:Array=[];var r:Array=[];var pure_front:=true;var pure_rear:=true;var valid_mixed:=true
  for indices:PackedInt32Array in src:
   if indices.is_empty():return {}
   var levels:=classify(indices,pos);f.append(levels[0]);r.append(levels[1]);pure_front=pure_front and levels[1].is_empty();pure_rear=pure_rear and levels[0].is_empty();valid_mixed=valid_mixed and not levels[0].is_empty() and not levels[1].is_empty()
  for j in range(1,src.size()):valid_mixed=valid_mixed and f[j].size()<f[0].size() and r[j].size()<r[0].size()
  if pure_front or (not pure_rear and not valid_mixed):fr.append(d);fm.append(i);bytes_after+=raw_bytes(d);continue
  if pure_rear:rr.append(d);rm.append(i);bytes_after+=raw_bytes(d)
  else:
   var qf:=compact(d,f);var qr:=compact(d,r)
   if qf.is_empty() or qr.is_empty():return {}
   fu[fr.size()]=qf.used;ru[rr.size()]=qr.used
   fr.append(qf.raw);fm.append(i);rr.append(qr.raw);rm.append(i);mixed+=1
   var ids:={}
   for x:int in qf.used:ids[x]=true
   for x:int in qr.used:dup_vertices+=int(ids.has(x))
   bytes_after+=raw_bytes(qf.raw)+raw_bytes(qr.raw)
   for side:Dictionary in [qf,qr]:
    var z:=RenderingServer.mesh_surface_get_format_index_stride(fmt,side.used.size());var data:Array=[side.raw.index_data]
    for j in range(1,side.raw.get("lods",[]).size(),2):data.append(side.raw.lods[j])
    for j in data.size():
     var back:=decode(data[j],z,side.used.size())
     for k in back.size():back[k]=side.used[back[k]]
     if back!=side.levels[j]:return {}
  for j in src.size():
   if f[j].size()+r[j].size()!=src[j].size():return {}
   for idx:int in r[j]:
    if not pos[idx].is_finite():return {}
    if not seen:bs=AABB(pos[idx],Vector3.ZERO);seen=true
    else:bs=bs.expand(pos[idx])
  rear_base+=int(r[0].size()/3)
 if fr.is_empty() or rr.is_empty() or not seen:return {}
 var fmesh:=ArrayMesh.new();var rmesh:=ArrayMesh.new();fmesh.set("_surfaces",fr);rmesh.set("_surfaces",rr)
 if fmesh.get("_surfaces")!=fr or rmesh.get("_surfaces")!=rr:return {}
 if not decoded_equal(body.mesh,fmesh,fm,fu) or not decoded_equal(body.mesh,rmesh,rm,ru):return {}
 var original_aabb:AABB=body.custom_aabb if body.custom_aabb!=AABB() else (body.mesh.custom_aabb if body.mesh.custom_aabb!=AABB() else body.mesh.get_aabb())
 return {"front":fmesh,"rear":rmesh,"fm":fm,"rm":rm,"aabb":original_aabb,"rear_bounds":bs.grow(.005),"source_bytes":bytes_before,"split_bytes":bytes_after,"dup_vertices":dup_vertices,"rear_base_triangles":rear_base,"mixed_surfaces":mixed,"extra_outdoor_draws":fr.size()+rr.size()-old.size()}
func clone_draw(body:MeshInstance3D,m:ArrayMesh,indices:Array,bounds:AABB)->MeshInstance3D:
 var n:=body.duplicate(0) as MeshInstance3D
 if n==null:return null
 n.mesh=m;n.custom_aabb=bounds;n.visible=false
 body.get_parent().add_child(n);n.transform=body.transform
 for j in indices.size():n.set_surface_override_material(j,body.get_surface_override_material(indices[j]))
 return n
func rear_behind(camera:Camera3D,body:MeshInstance3D,bounds:AABB)->bool:
 var tr:=camera.get_camera_transform().affine_inverse()*body.global_transform
 for i in 8:
  if (tr*bounds.get_endpoint(i)).z<=.10:return false
 return true
