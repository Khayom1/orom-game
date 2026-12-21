extends SceneTree
var checks:=0;var errors:=[];var result:={}
func ck(ok:bool,n:String)->void:checks+=1;if not ok:errors.append(n)
func sha(b:PackedByteArray)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(b);return h.finish().hex_encode()
func _initialize()->void:go.call_deferred()
func go()->void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	for k in ["grocery","pharmacy"]:
		for level in ["near","far"]:
			var id=k+"_"+level;var ps:=[];var nodes:=[];var meshes:=[]
			for dir in ["qa-original","qa-revised"]:
				var path="res://"+dir+"/"+id+".scn"
				ck(ResourceLoader.get_dependencies(path).is_empty(),id+" external dependencies")
				var p:PackedScene=load(path);var n:Node3D=p.instantiate();nodes.append(n)
				var all=n.find_children("*","MeshInstance3D",true,false);ck(all.size()==1,id+" no extra mesh instance");meshes.append(all[0].mesh)
			var meta={"new_geo":[],"textures":{},"original_geo":[]}
			for pair in [[meshes[0],meshes[1],false],[meshes[0].shadow_mesh,meshes[1].shadow_mesh,true]]:
				var first:ArrayMesh=pair[0];var second:ArrayMesh=pair[1];var shadow:bool=pair[2]
				ck(first!=null and second!=null,id+" shadow retained")
				var s0:Array=first.get("_surfaces");var s1:Array=second.get("_surfaces")
				ck(s0.size()==s1.size(),id+" draw surfaces")
				for si in s0.size():
					var orig:Dictionary=s0[si];var rev:Dictionary=s1[si];var n:int=orig.vertex_count;var m:int=rev.vertex_count
					ck(orig.format==rev.format and orig.aabb==rev.aabb and orig.uv_scale==rev.uv_scale,id+" native envelope")
					var vs:=RenderingServer.mesh_surface_get_format_vertex_stride(orig.format,n);var ns:=RenderingServer.mesh_surface_get_format_normal_tangent_stride(orig.format,n)
					var V:PackedByteArray=orig.vertex_data;var W:PackedByteArray=rev.vertex_data
					ck(V.slice(0,vs*n)==W.slice(0,vs*n),id+" all original encoded positions")
					ck(V.slice(n*vs)==W.slice(m*vs,m*vs+n*ns),id+" original normals+tangents")
					var A:PackedByteArray=orig.get("attribute_data",PackedByteArray());var B:PackedByteArray=rev.get("attribute_data",PackedByteArray())
					ck(B.slice(0,A.size())==A,id+" original colours and UVs")
					ck(rev.index_data.slice(0,orig.index_data.size())==orig.index_data,id+" existing triangles order")
					var ol:Array=orig.get("lods",[]);var rl:Array=rev.get("lods",[]);ck(ol.size()==rl.size(),id+" native LOD count")
					for i in range(0,ol.size(),2):ck(ol[i]==rl[i] and rl[i+1].slice(0,ol[i+1].size())==ol[i+1],id+" original optical LOD indices and threshold")
					if si>0:ck(m==n and rev.index_count==orig.index_count,id+" untouched glass surface")
					if not shadow:
						var a:Material=first.surface_get_material(si);var b:Material=second.surface_get_material(si)
						ck(a.resource_name==b.resource_name and a.transparency==b.transparency and a.albedo_color==b.albedo_color and a.metallic==b.metallic and a.roughness==b.roughness,id+" material response")
						for field in ["albedo_texture","metallic_texture","roughness_texture","normal_texture"]:
							var t:PortableCompressedTexture2D=a.get(field);var u:PortableCompressedTexture2D=b.get(field)
							ck((t==null)==(u==null),id+" map slots")
							if t==null:continue
							var digest:=sha(t.get("_data"));ck(digest==sha(u.get("_data")),id+" original "+field+" compressed payload");meta.textures[field]=digest
					if si==0:
						var pos=second.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] if not shadow else null
						if pos!=null:
							var lo:=Vector3(99.,99.,99.);var hi:=-lo
							for j in range(n,m):lo=lo.min(pos[j]);hi=hi.max(pos[j])
							ck(lo.y>2.119 and hi.z<=3.501 and lo.x>3.48,id+" original entrance envelope remains clear")
							meta.new_bounds=[str(lo),str(hi)]
						meta.new_geo.append([m-n,(rev.index_count-orig.index_count)/3]);meta.original_geo.append([n,orig.index_count/3])
			for node in nodes:node.free()
			result[id]=meta
	print("COMMERCE_NATIVE ",JSON.stringify({"checks":checks,"errors":errors,"details":result}));quit(0 if errors.is_empty() else 1)
