extends Node3D
## Small additive art group. Authored sightlines in the working village, no
## current tree-species/quantity inference, no collision/world edits or frame script.
const LOC:JSON=preload("western_orchard.json")
const ART=preload("res://assets/yozgand_real/anatomical_trees/tree_bank.gd")
const WEST=preload("res://assets/yozgand_real/anatomical_trees/west_bank.gd")
const FRONTAGE:=Rect2(-179.0,-41.0,59.0,42.0)
const BIN:=60.0
const CROWN:=[1.60,3.35]
var stats:Dictionary={}
var placed:Array=[]
var stem_poses:Array=[]
var _format_counts:Dictionary={}

func build(stock:Node3D,elevation:Callable,poles:Array=[],wire_runs:Array=[])->Dictionary:
	var meshes:Array=[]
	for i in 2:
		meshes.append([WEST.medium(i),WEST.distant(i)])
		_format_counts["%d_detail"%i]=WEST.medium(i).surface_get_array_index_len(0)/3
		_format_counts["%d_profile"%i]=WEST.distant(i).surface_get_array_len(0)/3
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
		"triangles_per_mesh":_format_counts,"collision_added":0,"new_textures":1}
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
	var envelope:=WEST.medium(style).get_aabb().merge(WEST.distant(style).get_aabb())
	var fit:AABB=data[0][0]*envelope
	var poses:Array[Transform3D]=[];var colors:=PackedColorArray()
	for i in mm.instance_count:
		mm.set_instance_transform(i,data[i][0]);poses.append(data[i][0])
		mm.set_instance_color(i,data[i][1]);colors.append(data[i][1])
		fit=fit.merge(data[i][0]*envelope)
	var node:=MultiMeshInstance3D.new()
	node.name="%s_%d_%d_%s"%["windbreak" if style==0 else "orchard",roundi(center.x),roundi(center.y),"detail" if lod==0 else "profile"]
	node.multimesh=mm;node.position=Vector3(center.x,0.,center.y)
	node.visibility_range_begin=0.0 if lod==0 else 108.0
	node.visibility_range_end=108.0 if lod==0 else 530.0
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod==0 and style==1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=fit.grow(.15)
	add_child(node)
	if lod==0:ART.register_close(node,0 if style==0 else 2,poses,colors,WEST.high(style))

func collect_wood_contacts(index:Node3D)->void:
	for item:Array in stem_poses:
		index.record_west_tree(transform*item[0],int(item[1]))
