extends Node3D
## Small additive art group. Authored sightlines in the working village, no
## current tree-species/quantity inference, no collision/world edits or frame script.
const LOC:JSON=preload("western_orchard.json")
const LEAF:Texture2D=preload("yozgand_leafatlas.png")
const FRONTAGE:=Rect2(-179.0,-41.0,59.0,42.0)
const BIN:=60.0
const CROWN:=[1.60,3.35]
const BARK:=Color("#b4a287")
const SKIN:=Color("#8c7659")
var stats:Dictionary={}
var placed:Array=[]
var stem_poses:Array=[]
var _limbs:StandardMaterial3D
var _dry:StandardMaterial3D
var _paint:SurfaceTool
var _format_counts:Dictionary={}

func build(stock:Node3D,elevation:Callable,poles:Array=[],wire_runs:Array=[])->Dictionary:
	_limbs=StandardMaterial3D.new()
	_limbs.vertex_color_use_as_albedo=true
	_limbs.vertex_color_is_srgb=true
	_limbs.albedo_texture=LEAF
	_limbs.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_limbs.alpha_scissor_threshold=.32
	_limbs.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_limbs.roughness=.96
	_limbs.cull_mode=BaseMaterial3D.CULL_DISABLED
	_dry=StandardMaterial3D.new()
	_dry.vertex_color_use_as_albedo=true
	_dry.vertex_color_is_srgb=true
	_dry.roughness=.96
	_dry.cull_mode=BaseMaterial3D.CULL_DISABLED
	var meshes:Array=[]
	for i in 2:
		meshes.append([_make(i,true),_make(i,false)])
	var buckets:Dictionary={}
	var accepted:Array=[0,0]
	for kind in 2:
		var typ: String=["shelter","orchard"][kind]
		for record in LOC.data[typ]:
			var scale_x:float=record.width
			var radius:float=CROWN[kind]*scale_x
			for raw: Array in record.points:
				var p:=Vector2(raw[0],raw[1])
				if FRONTAGE.grow(radius+.6).has_point(p):continue
				if not stock.allowed(p,0 if kind==0 else 2):continue
				if not _clear(p,radius,stock.placed,poles,wire_runs):continue
				var y:float=elevation.call(p.x,p.y)
				if not is_finite(y):continue
				var key:=Vector2i(floori(p.x/BIN),floori(p.y/BIN))
				var center:=_focus(key)
				var tf:=Transform3D(Basis(Vector3.UP,deg_to_rad(record.tilt)).scaled_local(Vector3(scale_x,record.height,scale_x)),Vector3(p.x-center.x,y-.035,p.y-center.y))
				var namekey:=[key,kind]
				if not buckets.has(namekey):buckets[namekey]=[]
				var hue:=float(posmod(int(record.tilt),5))/4.0
				var tint:=Color(.93,.93,.88).lerp(Color(1.0,.985,.96),hue)
				buckets[namekey].append([tf,tint])
				placed.append({"id":record.id,"point":p,"radius":radius,"form":typ})
				stem_poses.append([Transform3D(Basis.IDENTITY,Vector3(center.x,0,center.y))*tf,kind])
				accepted[kind]+=1
				break
	for key in buckets:
		for i in 2:
			_batch(_focus(key[0]),int(key[1]),i,buckets[key],meshes[int(key[1])][i])
	stats={"stems":placed.size(),"shelter":accepted[0],"orchard":accepted[1],"batches_resident":get_child_count(),
		"triangles_per_mesh":_format_counts,"collision_added":0,"new_textures":0}
	return stats

func _seg(p:Vector2,a:Vector2,b:Vector2)->float:
	var d:=b-a
	return p.distance_to(a+d*clampf((p-a).dot(d)/maxf(.0001,d.length_squared()),0,1))

func _clear(p:Vector2,r:float,stock:Array,poles:Array,runs:Array)->bool:
	for s in stock:
		if int(s[2])>2:continue
		var extra:float=[1.2,3.0,2.02][int(s[2])]
		if p.distance_to(Vector2(s[0],s[1]))<r+extra:return false
	for t in poles:
		if p.distance_to(Vector2(t[0],t[1]))<r+2.3:return false
	for line in runs:
		for j in range(1,line.size()):
			var a:=Vector2(line[j-1][0],line[j-1][1]);var b:=Vector2(line[j][0],line[j][1])
			if _seg(p,a,b)<r+1.3:return false
	for rec in placed:
		if p.distance_to(rec.point)<r+float(rec.radius)+1.1:return false
	return true

func _focus(key:Vector2i)->Vector2:return (Vector2(key)+Vector2.ONE*.5)*BIN

func _batch(center:Vector2,style:int,lod:int,data:Array,mesh:ArrayMesh)->void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=mesh;mm.instance_count=data.size()
	var fit:AABB=data[0][0]*mesh.get_aabb()
	for i in mm.instance_count:
		mm.set_instance_transform(i,data[i][0])
		mm.set_instance_color(i,data[i][1])
		fit=fit.merge(data[i][0]*mesh.get_aabb())
	var node:=MultiMeshInstance3D.new()
	node.name="%s_%d_%d_%s"%["windbreak" if style==0 else "orchard",roundi(center.x),roundi(center.y),"detail" if lod==0 else "profile"]
	node.multimesh=mm;node.position=Vector3(center.x,0.,center.y)
	node.visibility_range_begin=0.0 if lod==0 else 108.0
	node.visibility_range_end=108.0 if lod==0 else 530.0
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 and style==1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=fit.grow(.15)
	add_child(node)

func _vertex(p:Vector3,n:Vector3,c:Color,uv:Vector2)->void:
	_paint.set_normal(n);_paint.set_color(c);_paint.set_uv(uv);_paint.add_vertex(p)

func _face(a:Vector3,b:Vector3,c:Vector3,t:Color,u:Color,v:Color,n:Vector3)->void:
	var flat:Vector3=(c-a).cross(b-a).normalized()
	if flat.length_squared()<.1:return
	if flat.dot(n)<0.0:flat=-flat
	flat=(flat*.54+n*.46).normalized()
	_vertex(a,flat,t,Vector2(.884,.56));_vertex(b,flat,u,Vector2(.884,.56));_vertex(c,flat,v,Vector2(.884,.56))

func _branch(a:Vector3,b:Vector3,r0:float,r1:float,sides:int,col:Color)->void:
	var d:=a.direction_to(b)
	var u:=d.cross(Vector3(0.,0.,1.) if absf(d.z)<.88 else Vector3.RIGHT).normalized()
	var v:=d.cross(u)
	for j in sides:
		var j0:=TAU*float(j)/sides;var j1:=TAU*float(j+1)/sides
		var p:=u*cos(j0)+v*sin(j0);var q:=u*cos(j1)+v*sin(j1)
		var dy:=Vector3.UP*.015*sin(j0*5.)
		var t0:=col.darkened(.13+.11*float(j%3));var t1:=col.lightened(.03+.055*float(j%2))
		_face(a+p*r0+dy,a+q*r0,b+q*r1,t0,t0,t1,p+q)
		_face(a+p*r0+dy,b+q*r1,b+p*r1,t0,t1,t1,p+q)

func _blob(p:Vector3,r:Vector3,col:Color,frames:int,rng:RandomNumberGenerator)->void:
	var lower: Array[Vector3]=[];var upper:Array[Vector3]=[]
	for j in frames:
		var w:=float(j)*TAU/frames
		var x:=cos(w);var z:=sin(w);var phi:=rng.randf_range(.83,1.15)
		lower.append(p+Vector3(x*r.x*.91*phi,r.y*(-.40+.15*sin(j*3.06)),z*r.z*.94*phi))
		upper.append(p+Vector3(x*r.x*.77*phi+.08,r.y*(.42+.19*cos(j*1.18)),z*r.z*.79*phi-.05))
	var top:=p+Vector3(r.x*.09,r.y,-.015)
	var base:=p-Vector3.UP*r.y*.81
	for j in frames:
		var k:=(j+1)%frames
		var a:Vector3=lower[j];var b:Vector3=lower[k]
		var c:Vector3=upper[k];var d:Vector3=upper[j]
		var out:=((a+b+c+d)*.25-p).normalized()
		var lo:=col.darkened(.26+.05*rng.randf())
		var mid:=col.darkened(.10+.04*rng.randf())
		var high:=col.lightened(.10+.08*rng.randf())
		_face(a,b,c,lo,lo,mid,out);_face(a,c,d,lo,mid,mid,out)
		_face(c,d,top,mid,mid,high,Vector3.UP+out*.37)
		_face(b,a,base,lo,lo,lo,Vector3.DOWN+out*.31)

func _card(p:Vector3,width:float,height:float,dir:float,lean:float,tex:int,col:Color)->void:
	var across:=Vector3(cos(dir),0.,sin(dir))
	var out:=Vector3(-across.z,0.,across.x)
	var up:=(Vector3.UP+out*lean).normalized()
	var base:=p-up*height*.49
	var middle:=base+up*height*.46+out*.13
	var top:=base+up*height
	var pts:=[base-across*width*.39,base+across*width*.39,
		middle-across*width*.52,middle+across*width*.52,
		top-across*width*.41,top+across*width*.41]
	var a:=(tex*128.0+1.7)/512.0;var b:=(tex*128.0+126.3)/512.0
	var uv:=[Vector2(a,.98),Vector2(b,.98),Vector2(a,.52),Vector2(b,.52),Vector2(a,.02),Vector2(b,.02)]
	var normal:=(Vector3.UP*.76+out*.39).normalized()
	for j in [0,2,1,1,2,3,2,4,3,3,4,5]:
		_vertex(pts[j],normal,col.darkened(.19) if j<2 else col.lerp(Color("#a2b97b"),.11 if j>3 else .025),uv[j])

func _trunk(wind:bool,near:bool)->void:
	var edge:=Vector3(.11,2.16,.13)
	_branch(Vector3(.0,-.19,0.),edge,.268 if wind else .297,.15 if wind else .185,7 if near else 4,BARK)
	_branch(edge,Vector3(.32,6.7,.03) if wind else Vector3(.28,3.44,-.10),.15,.064,6 if near else 4,SKIN)
	if not near:return
	for j in 4:
		var a:=TAU*j/4.0+.31
		var off:=Vector3(cos(a),0,sin(a))
		_branch(off*.42+Vector3.DOWN*.11,off*.07+Vector3.UP*.27,.058,.081,4,BARK.darkened(.11))

func _make(kind:int,near:bool)->ArrayMesh:
	_paint=SurfaceTool.new()
	_paint.begin(Mesh.PRIMITIVE_TRIANGLES);_paint.set_material(_limbs if near else _dry)
	var rng:=RandomNumberGenerator.new();rng.seed=94711+53*kind
	var wind:=kind==0
	_trunk(wind,near)
	var num:=6 if near else 3
	for j in num:
		var d:=float(j)*TAU/num
		var toward:=Vector3(cos(d),0,sin(d))
		var scale:=rng.randf_range(.81,1.12)
		var core:=Vector3(.10,0,.04)+toward*(.32 if wind else 1.34)*scale
		var r:Vector3
		if wind:
			core.y=lerpf(4.83,8.92,float(j)/float(num-1))+rng.randf_range(-.23,.25)
			r=Vector3(.89,1.36,1.02)*scale*lerpf(.98,.68,float(j)/float(num-1))
		else:
			core.y=4.04+float(j%3)*.38+rng.randf_range(-.17,.28)
			r=Vector3(1.34,1.24,1.31)*scale
			if j==num-1:core=Vector3(.21,5.05,.23);r*=1.06
		var shadow:=Color("#547744") if wind else Color("#647e43")
		var lit:=Color("#7b965a") if wind else Color("#8eaa62")
		var co:=shadow.lerp(lit,rng.randf_range(.13,.80))
		if not near:
			_blob(core,r*1.13,co,6,rng)
			continue
		var elbow:=Vector3(.13,core.y*.78-1.09,.12)+toward*(.38 if wind else .73)
		var branchroot:=Vector3(.10,maxf(1.43,core.y*.66-1.55),.13)
		_branch(branchroot,elbow,.071,.045,4,SKIN)
		_branch(elbow,core,.045,.020,4,BARK.darkened(.11))
		_blob(core,r*.58,co.darkened(.055),6,rng)
		for brush in 4:
			var w:=d+1.19*brush
			var drift:=Vector3(cos(w)*r.x*.51,rng.randf_range(-.22,.31)*r.y,sin(w)*r.z*.51)
			_card(core+drift,r.x*rng.randf_range(1.12,1.48),r.y*rng.randf_range(1.55,1.94),w,
				rng.randf_range(-.68,.75),0 if wind else 2,co.lerp(lit,rng.randf_range(.04,.46)))
	_paint.index()
	var result:=_paint.commit()
	_format_counts[("%d_detail" if near else "%d_profile")%kind]=result.surface_get_array_index_len(0)/3
	return result

func collect_wood_contacts(index:Node3D)->void:
	for item:Array in stem_poses:
		index.record(transform*item[0],Vector3(0,-.19,0),Vector3(.11,2.16,.13),.18 if int(item[1])==0 else .20)
