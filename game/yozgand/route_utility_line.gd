extends Node3D
## A visit-local, fictional art layout. Rendered once in 190m spatial groups;
## no per-frame script, physics animation, texture allocation or timers.
const ART=preload("res://game/yozgand/route_utility_art.gd")
const RECIPE:JSON=preload("res://game/yozgand/route_utility_siting.json")
const GROUP_M:=190.
const WIRE_TOP:=9.86
var placements:Array[Dictionary]=[]
var spans:Array[Dictionary]=[]
var stats:Dictionary={}
var _meshes:Array[Mesh]=[]
var _poles_shape:CylinderShape3D
func setup(route:Node3D)->bool:
	if not placements.is_empty() or absf(route.length_m-RECIPE.data.length_m)>.2:return false
	var art=ART.new();_meshes=[art.pole(false),art.pole(true),art.wire()]
	_poles_shape=CylinderShape3D.new();_poles_shape.radius=.20;_poles_shape.height=9.36
	var cells:Dictionary={}
	for k in RECIPE.data.poles.size():
		var spec:Array=RECIPE.data.poles[k]
		var station:float=spec[0];var offset:float=spec[1]
		var p:=_anchor(route,station,offset)
		var near_pt:Vector3=route.point_at(station-.3)
		var far_pt:Vector3=route.point_at(station+.3)
		var forward:=Vector3(far_pt.x-near_pt.x,0,far_pt.z-near_pt.z).normalized()
		var right:=Vector3(forward.z,0.,-forward.x)
		var basis:=Basis(right,Vector3.UP,forward)
		var pose:=Transform3D(basis,p)
		var cell:=floori(station/GROUP_M)
		if not cells.has(cell):cells[cell]=[[],[],[]]
		var group:Array=cells[cell]
		var cabinet:=k%23==7
		group[1 if cabinet else 0].append(pose)
		var curr:Dictionary={"p":p,"s":station,"offset":offset,"right":right,"cabinet":cabinet}
		if k>0 and int(spec[2])!=0:
			var prev:Dictionary=placements[-1]
			for x:float in [-1.12,0.,1.12]:
				var a:Vector3=prev.p+prev.right*x+Vector3.UP*WIRE_TOP
				var b:=p+right*x+Vector3.UP*WIRE_TOP
				var delta:=b-a;var horizontal:=Vector2(delta.x,delta.z).length()
				var droop:=clampf(.00064*horizontal*horizontal,.50,1.85)
				var across:=Vector3(delta.z,0.,-delta.x).normalized()
				group[2].append(Transform3D(Basis(across,Vector3.UP*droop,delta),a))
				spans.append({"a":a,"b":b,"sag":droop,"to_pole":k})
		placements.append(curr)
	var batches:=0
	for c:int in cells:
		var origin:Vector3=route.point_at(minf((c+.5)*GROUP_M,route.length_m))
		var chunk:=Node3D.new();chunk.name="Section_%03d"%c;chunk.position=origin;add_child(chunk)
		var parts:Array=cells[c]
		var body:=StaticBody3D.new();body.name="ConcreteVergePosts";body.collision_layer=1;body.collision_mask=0
		body.set_meta("impact_material",&"concrete");chunk.add_child(body)
		for typ in 3:
			var poses:Array=parts[typ]
			if poses.is_empty():continue
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=_meshes[typ];mm.instance_count=poses.size()
			for i in poses.size():
				var pose:Transform3D=poses[i];pose.origin-=origin;mm.set_instance_transform(i,pose)
				if typ<2:
					var id:=body.create_shape_owner(body);var col:=pose.translated(Vector3.UP*4.68)
					body.shape_owner_set_transform(id,col);body.shape_owner_add_shape(id,_poles_shape)
			var item:=MultiMeshInstance3D.new();item.name=["ConcreteSupports","ServiceSupports","HangingConductors"][typ]
			item.multimesh=mm
			if typ==2:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chunk.add_child(item);batches+=1
	stats={"supports":placements.size(),"wire_spans":spans.size(),"chunks":cells.size(),"batched_meshes":batches}
	return placements.size()>0
func _anchor(route:Node3D,s:float,offset:float)->Vector3:
	# Same diagonal as the visible road's 5..12m shoulder triangles. Outside
	# rendered sections, base_height is the actual DEM/native terrain.
	var i:=clampi(route.station.bsearch(s)-1,0,route.frames.size()-2)
	var u:=float(s-route.station[i])/float(route.station[i+1]-route.station[i])
	var a:PackedVector3Array=route._ring(i);var b:PackedVector3Array=route._ring(i+1)
	var j:=0 if offset<0 else 5
	var v:float=(offset+12.)/7. if offset<0 else (offset-5.)/7.
	var p:Vector3
	if u+v<=1.:p=a[j]*(1.-u-v)+b[j]*u+a[j+1]*v
	else:p=b[j]*(1.-v)+a[j+1]*(1.-u)+b[j+1]*(u+v-1.)
	if route.visible_interval[i]==0:p.y=route.base_height(Vector2(p.x,p.z))
	return p
