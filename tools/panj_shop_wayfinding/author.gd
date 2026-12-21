extends SceneTree
## Offline author tool for the four original self-contained Godot 4.6 storefront resources.
## It appends native vertices to existing opaque surfaces; the original binary vertices,
## materials, albedo, sparse LOD index lists and the glazed surfaces are never recooked.
var pv:=PackedVector3Array();var pn:=PackedVector3Array();var pt:=PackedFloat32Array()
var pc:=PackedColorArray();var pu:=PackedVector2Array();var ix:=PackedInt32Array()
var kind:String;var far:bool
var coarse:=PackedInt32Array()
const INPUT={"grocery_near.scn":"d6a11a7d2b58cd24538063ea17b6b76c032220106a35c24237d1d112f9453e9f","grocery_far.scn":"648435a892f2ace654ec3617deac087d6da6bf10832e6bb4bf40c76bd100c9e3","pharmacy_near.scn":"63f619965bafa25ea9e5a152bda135818000212f52903d4bfc6ce6807050de87","pharmacy_far.scn":"c3a442a1abe655412f4154a86fd7c349826e9ef93614284f63edbe34ce45d1d5"}
const AX=3.56
const Z=3.16
const H=2.315
func _initialize()->void:go.call_deferred()
func color(h:String)->Color:return Color(h).srgb_to_linear()
func poly3(points:PackedVector3Array, normal:Vector3, ink:Color, plane:PackedVector2Array)->void:
	var ids:=Geometry2D.triangulate_polygon(plane)
	assert(not ids.is_empty());var start:=pv.size()
	for p in points:
		pv.append(p);pn.append(normal)
		var t:=Vector3.BACK if absf(normal.dot(Vector3.BACK))<.9 else Vector3.RIGHT
		t=(t-normal*normal.dot(t)).normalized();pt.append_array(PackedFloat32Array([t.x,t.y,t.z,1.]))
		pc.append(ink);pu.append(Vector2(.987,.950))
	for i in range(0,ids.size(),3):
		var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
		var cr:Vector3=(points[b]-points[a]).cross(points[c]-points[a])
		if cr.dot(normal)>0.:var temp:=b;b=c;c=temp
		ix.append_array(PackedInt32Array([start+a,start+b,start+c]))
func face(uv:PackedVector2Array,x:float,side:float,c:Color)->void:
	var p:=PackedVector3Array();for a in uv:p.append(Vector3(AX+x,H+a.y,Z+a.x))
	poly3(p,Vector3(side,0,0),c,uv)
func both(uv:PackedVector2Array,depth:float,c:Color)->void:
	for side:float in [-1.,1.]:face(uv,side*depth,side,c)
func slab(shape:PackedVector2Array,xmin:float,xmax:float,front:Color,edge:Color)->void:
	face(shape,xmin,-1.,front);face(shape,xmax,1.,front)
	for i in shape.size():
		var a:=shape[i];var b:=shape[(i+1)%shape.size()];var d:=b-a;var n:=Vector3(0.,-d.x,d.y).normalized()
		var p:=PackedVector3Array([Vector3(AX+xmin,H+a.y,Z+a.x),Vector3(AX+xmax,H+a.y,Z+a.x),Vector3(AX+xmax,H+b.y,Z+b.x),Vector3(AX+xmin,H+b.y,Z+b.x)])
		poly3(p,n,edge,PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]))
func cut(w:float,h:float,r:float)->PackedVector2Array:
	return PackedVector2Array([Vector2(-w+r,-h),Vector2(w-r,-h),Vector2(w,-h+r),Vector2(w,h-r),Vector2(w-r,h),Vector2(-w+r,h),Vector2(-w,h-r),Vector2(-w,-h+r)])
func oval(u:float,v:float,w:float,h:float,n:int)->PackedVector2Array:
	var line:=PackedVector2Array();for i in n:line.append(Vector2(u+cos(TAU*i/n)*w,v+sin(TAU*i/n)*h))
	return line
func outline(x0:float,y0:float,x1:float,y1:float)->PackedVector2Array:
	return PackedVector2Array([Vector2(x0,y0),Vector2(x1,y0),Vector2(x1,y1),Vector2(x0,y1)])
func glyph(coords:Array)->PackedVector2Array:
	var p:=PackedVector2Array();for a in coords:p.append(Vector2(a[0],a[1]))
	return p
func keep_since(start:int)->void:coarse.append_array(ix.slice(start))
func generate_far(med:bool,frame:Color,field:Color,symbol:Color)->void:
	# At the 33–42 m crossover the main marks survive, not individual bread stamps or rivets.
	both(outline(-.329,.197,.27,.226),.012,frame)
	both(cut(.294,.190,.035),.024,field)
	if med:
		both(glyph([[-.152,.031],[.149,.031],[.114,-.047],[.04,-.083],[.079,-.122],[-.079,-.122],[-.04,-.083],[-.114,-.047]]),.026,symbol)
		both(glyph([[.00,.036],[.097,.143],[.135,.125],[.060,.033]]),.026,symbol)
	else:
		both(oval(.0,.0,.153,.145,8),.026,symbol)
		both(oval(.0,.0,.079,.068,6),.0268,field)
	coarse=ix.duplicate()
func generate()->void:
	coarse=PackedInt32Array();pv=PackedVector3Array();pn=PackedVector3Array();pt=PackedFloat32Array();pc=PackedColorArray();pu=PackedVector2Array();ix=PackedInt32Array()
	var med:=kind=="pharmacy";var frame=color("#345954" if med else "#62432f");var field=color("#236659" if med else "#894d2c");var symbol=color("#fff1cb" if med else "#ffda82")
	if far:generate_far(med,frame,field,symbol);return
	# A continuous, wall-mounted bracket at its genuine canopy return. Both
	# 2.125 m-clear panels stay well outside the original 2 m central walkway.
	slab(outline(-.330,.202,.271,.228),-.017,.017,frame,frame)
	if not far:
		for zz:float in [-.188,.190]:slab(outline(zz-.014,.178,zz+.014,.216),-.010,.010,frame,frame)
	slab(cut(.294,.190,.035),-.024,.024,frame,frame)
	var cursor:=ix.size();both(cut(.275,.174,.028),.0248,field);keep_since(cursor)
	cursor=ix.size()
	if med:
		# A mortar with a flared rim, short pedestal, and distinct angled pestle.
		both(glyph([[.008,.030],[.091,.135],[.116,.144],[.135,.127],[.133,.108],[.061,.025]]),.026,symbol)
		both(glyph([[-.152,.029],[.149,.029],[.139,-.010],[.116,-.047],[.075,-.070],[.040,-.079],[.040,-.102],[.089,-.112],[.089,-.135],[-.087,-.135],[-.087,-.112],[-.039,-.102],[-.039,-.079],[-.077,-.070],[-.119,-.047],[-.140,-.010]]),.026,symbol)
		keep_since(cursor)
		if not far:both(outline(-.148,.033,.148,.046),.026,symbol)
	else:
		# Grocer's emblem: one round, stamped Tajik non bread, not a Western baguette.
		both(oval(.0,.0,.153,.145,16 if not far else 12),.026,symbol)
		both(oval(.0,.0,.082,.072,12 if not far else 8),.0268,field)
		keep_since(cursor)
		both(oval(.0,.0,.062,.053,10 if not far else 8),.0275,symbol)
		if not far:
			for k in 5:
				var ang:=TAU*k/5.;both(oval(cos(ang)*.036,sin(ang)*.026,.008,.008,5),.028,field)
func bytes_append(a:PackedByteArray,b:PackedByteArray)->PackedByteArray:a.append_array(b);return a
func shadow_clone(original:ArrayMesh)->ArrayMesh:
	var surfaces:Array=original.get("_surfaces");var old:Dictionary=surfaces[0];var N:int=old.vertex_count
	var posbytes:=PackedByteArray();var bound:AABB=old.aabb
	assert(RenderingServer.mesh_surface_get_format_vertex_stride(old.format,N)==8 and RenderingServer.mesh_surface_get_format_normal_tangent_stride(old.format,N)==0)
	# These shadow-only compressed positions are XYZ uint16s plus a zero U16;
	# the bound is the same as the original optical mesh. No input vertex changes.
	for x in [-.024,.024]:
		for yz in [Vector2(-.294,-.190),Vector2(.294,-.190),Vector2(.294,.190),Vector2(-.294,.190)]:
			var p:=Vector3(AX+x,H+yz.y,Z+yz.x);assert(bound.has_point(p))
			var frac:Vector3=(p-bound.position)/bound.size;var block:=PackedByteArray();block.resize(8)
			for c in 3:block.encode_u16(c*2,roundi(frac[c]*65535))
			posbytes.append_array(block)
	var faces:=PackedInt32Array([0,2,1,0,3,2,4,5,6,4,6,7,0,1,5,0,5,4,1,2,6,1,6,5,2,3,7,2,7,6,3,0,4,3,4,7])
	var bytes:=PackedByteArray();bytes.resize(faces.size()*2)
	for i in faces.size():faces[i]+=N;bytes.encode_u16(i*2,faces[i])
	var repl:Dictionary=old.duplicate(false);repl.vertex_count=N+8;repl.vertex_data=bytes_append(old.vertex_data,posbytes)
	repl.index_data=bytes_append(old.index_data,bytes);repl.index_count=int(old.index_count)+faces.size()
	var lods:Array=old.get("lods",[]).duplicate()
	for i in range(1,lods.size(),2):lods[i]=bytes_append(lods[i],bytes)
	if not lods.is_empty():repl.lods=lods
	surfaces[0]=repl;var mesh:=ArrayMesh.new();mesh.set("_surfaces",surfaces);return mesh
func go()->void:
	var out:=OS.get_environment("OROM_COMMERCE_OUT")
	if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out):quit(2);return
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	ProjectSettings.set_setting("compression/formats/zstd/compression_level",17)
	for k in ["grocery","pharmacy"]:
		kind=k
		for lev in ["near","far"]:
			far=lev=="far";generate();var id=kind+"_"+lev
			var name=id+".scn";var path="res://assets/storefronts/"+name
			if FileAccess.get_sha256(path)!=INPUT[name]:printerr("Unrecognized storefront source: ",name);quit(7);return
			var s:Node3D=(load(path) as PackedScene).instantiate()
			var inst:MeshInstance3D=s.find_children("*","MeshInstance3D",true,false)[0]
			var original:ArrayMesh=inst.mesh
			var surfaces:Array=original.get("_surfaces");var old:Dictionary=surfaces[0];var N:int=old.vertex_count
			var arrays:Array=original.surface_get_arrays(0)
			var new_indices:=PackedInt32Array();for i in ix:new_indices.append(i+N)
			for v in [[Mesh.ARRAY_VERTEX,pv],[Mesh.ARRAY_NORMAL,pn],[Mesh.ARRAY_TANGENT,pt],[Mesh.ARRAY_COLOR,pc],[Mesh.ARRAY_TEX_UV,pu],[Mesh.ARRAY_INDEX,new_indices]]:
				var temp=arrays[v[0]];temp.append_array(v[1]);arrays[v[0]]=temp
			var blank:=ArrayMesh.new();blank.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},int(old.format)&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			var news:Dictionary=blank.get("_surfaces")[0]
			if news.format!=old.format or not news.aabb.is_equal_approx(old.aabb) or news.uv_scale!=old.uv_scale:
				printerr("Encoding envelope mismatch: ",id," ",old.aabb," -> ",news.aabb," ",old.format," -> ",news.format);quit(3);return
			var M:int=news.vertex_count
			var ps:int=RenderingServer.mesh_surface_get_format_vertex_stride(old.format,N)
			var attr_stride:int=RenderingServer.mesh_surface_get_format_attribute_stride(old.format,N)
			var ns:int=RenderingServer.mesh_surface_get_format_normal_tangent_stride(old.format,N)
			assert(ps==8 and ns==4 and attr_stride==8 and M<65536)
			var data:PackedByteArray=old.vertex_data.slice(0,N*ps)
			data.append_array(news.vertex_data.slice(N*ps,M*ps));data.append_array(old.vertex_data.slice(N*ps));data.append_array(news.vertex_data.slice(M*ps+N*ns))
			assert(data.size()==M*(ps+ns))
			var repl:Dictionary=old.duplicate(false);repl.vertex_count=M;repl.vertex_data=data;repl.attribute_data=bytes_append(old.attribute_data,news.attribute_data.slice(N*attr_stride))
			var extra_idx:=PackedByteArray();extra_idx.resize(new_indices.size()*2);for j in new_indices.size():extra_idx.encode_u16(j*2,new_indices[j])
			repl.index_data=bytes_append(old.index_data,extra_idx);repl.index_count=int(old.index_count)+new_indices.size()
			var lods:Array=old.get("lods",[]).duplicate()
			# Keep existing optical simplification untouched; the blade only needs
			# its octagonal board at the coarsest automatic LOD instead of tiny details.
			var coarse_idx:=PackedByteArray();coarse_idx.resize(coarse.size()*2)
			for j in coarse.size():coarse_idx.encode_u16(j*2,coarse[j]+N)
			for i in range(1,lods.size(),2):lods[i]=bytes_append(lods[i],coarse_idx)
			if not lods.is_empty():repl.lods=lods
			surfaces[0]=repl;var revised:=ArrayMesh.new();revised.resource_name=original.resource_name;revised.set("_surfaces",surfaces)
			revised.shadow_mesh=shadow_clone(original.shadow_mesh);inst.mesh=revised;s.scene_file_path="";var pack:=PackedScene.new()
			if pack.pack(s)!=OK or ResourceSaver.save(pack,out.path_join(id+".scn"),ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK:
				printerr("failed native pack ",id);quit(4);return
			print("SHOP_BLADE ",id," extra_vertices=",pv.size()," extra_tri=",ix.size()/3," original_lods=",lods.size()/2," surfaces=",revised.get_surface_count())
			s.free()
	quit()
