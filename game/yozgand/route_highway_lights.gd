extends Node3D
## Original CC0 Grab3D street-light meshes: 8.158 m fabricated steel mast,
## service hatch, anchor plate and separated LED lens. Fictional game siting,
## never presented as a verified railway/electricity or streetlight survey.
const SOURCE:PackedScene=preload("res://assets/highway_lantern/grab3d_street_light.glb")
const PANJ:JSON=preload("res://game/yozgand/panj-quarter.json")
const DISTRICT:JSON=preload("res://game/yozgand/district-landscape.json")
const WEST:JSON=preload("res://game/yozgand/west-neighborhood.json")
const SPACING:=42.
const SECTION:=168.
const CELL:=32.
const CLEARANCE:=.65
const NIGHT_RADIUS:=80.
const NIGHT_COUNT:=3
var placements:Array[Dictionary]=[]
var stats:Dictionary={}
var _route:Node3D
var _line:Node3D
var _meshes:Array[Mesh]=[]
var _bounds:AABB
var _lens:StandardMaterial3D
var _boxes:Dictionary={}
var _road_index:Dictionary={}
var _wires:Dictionary={}
var _cells:Dictionary={}
var _night:Array[SpotLight3D]=[]
var _mode:=0
var _focus:=Vector3.INF

func setup(land:Node3D,ctx:Node3D,stock:Node3D,orchard:Node3D,lanterns:Node3D,roads:Array,buildings:Array,barriers:Array,rural_poles:Array)->bool:
	if not placements.is_empty() or not _load_source():return false
	_route=land.corridor
	_line=_route.get_node_or_null("RouteDistributionLine")
	# Never move another world object to make space for the added lights.
	for row:Dictionary in buildings+barriers+PANJ.data.buildings+WEST.data.buildings:
		_polygon(row)
	for r:Dictionary in roads+PANJ.data.roads+PANJ.data.get("game_access",[]):
		if r.has("points"):_record_road(r.points,float(r.get("width_m",4.6))*.5)
	for post:Dictionary in _line.placements:
		_block(AABB(post.p-Vector3(1.5,.2,1.5),Vector3(3.,10.9,3.)),"utility")
	for span:Dictionary in _line.spans:
		var previous:Vector3=span.a
		for i in range(1,17):
			var t:=float(i)/16.
			var pt:Vector3=span.a.lerp(span.b,t)-Vector3.UP*(4.*span.sag*t*(1.-t))
			var bb:=AABB(previous,Vector3.ZERO).expand(pt).grow(.08)
			_index(_wires,bb,bb)
			previous=pt
	for b:Dictionary in ctx.bins.values():
		for row:Dictionary in b.buildings:_polygon(row)
		for p:Vector2 in b.trees:
			if ctx.landscape.replaces_stock(_route.nearest(p).x):continue
			var seed:=posmod(roundi(p.x*79.+p.y*91.),31)
			var s:=(.72+seed*.018)*(6.4/10.1)
			var tf:=Transform3D(Basis(Vector3.UP,seed*.45).scaled(Vector3(s,s*1.06,s)),Vector3(p.x,_route.base_height(p),p.y))
			_tree(tf,ctx.landscape.near_mesh[1],ctx.landscape.far_mesh[1])
	for layer:Node3D in [ctx.landscape,ctx.country_verges]:
		if not is_instance_valid(layer):continue
		for cell:Vector2i in layer.spots:
			var ctr:Vector2=layer._center(cell)
			for k in 2:
				var records:Array=layer.spots[cell][k]
				if records.is_empty():continue
				# Same deterministic transforms as the actual streamed art.
				var pl:Dictionary=layer._instance_payload(cell,k,records)
				for tf:Transform3D in pl.transforms:
					tf.origin+=Vector3(ctr.x,0.,ctr.y)
					_tree(tf,layer.near_mesh[k],layer.far_mesh[k])
	for key in stock._records:
		for k in 3:
			for entry:Array in stock._records[key][k]:_tree(entry[0],stock._near[k],stock._far[k])
	for key in land.settlement_plants.all:
		for k in 3:
			for entry:Array in land.settlement_plants.all[key][k]:_tree(entry[0],stock._near[k],stock._far[k])
	for row:Array in land.settlement_plants.additional_streets.admitted:
		var k:int=row[1]
		if k<3:_tree(row[2],stock._near[k],stock._far[k])
	for row:Array in orchard.stem_poses:
		var tf:Transform3D=row[0]
		var r:float=[1.9,3.7][int(row[1])]
		_block(tf*AABB(Vector3(-r,-.15,-r),Vector3(2.*r,11.,2.*r)),"tree")
	for row in rural_poles:
		if row is Array and row.size()>=2:
			var p:=Vector3(row[0],_route.base_height(Vector2(row[0],row[1])),row[1])
			_block(AABB(p-Vector3(1.5,.2,1.5),Vector3(3.,11.,3.)),"utility")
	for old:Dictionary in lanterns.admitted:
		var p:Vector3=old.world.origin
		# Avoid crowding the originally authored town lights.
		_block(AABB(p-Vector3(8.,.2,8.),Vector3(16.,10.,16.)),"lantern")
	var roadside:=_route.get_node_or_null("RouteRoadsideDetails")
	if is_instance_valid(roadside):
		for old:Dictionary in roadside.placements:
			var n:MeshInstance3D=old.node
			_block(n.transform*n.mesh.get_aabb(),"sign")
	var desired:=0;var missed:=0
	var s:=36.
	while s<_route.length_m-36.:
		desired+=1
		var got:=_site(s)
		if got.is_empty():missed+=1
		else:
			placements.append(got)
			var key:=floori(float(got.s)/SECTION)
			if not _cells.has(key):_cells[key]=[]
			_cells[key].append(got)
		s+=SPACING
	if placements.is_empty():return false
	for key:int in _cells:_batch(key,_cells[key])
	var biggest:=maxf(placements[0].s,_route.length_m-float(placements[-1].s))
	for i in range(1,placements.size()):biggest=maxf(biggest,float(placements[i].s)-float(placements[i-1].s))
	stats.merge({"sites":placements.size(),"desired":desired,"blocked_sites":missed,"maximum_gap_m":biggest,"chunks":_cells.size(),"batches":_cells.size()*2,"source_triangles":_triangles(_meshes[0])+_triangles(_meshes[1]),"day_lights":0,"night_limit":NIGHT_COUNT,"colliders":placements.size()},true)
	return true

func _load_source()->bool:
	var n:=SOURCE.instantiate()
	var found:=n.find_children("*","MeshInstance3D",true,false)
	var body:Mesh;var panel:Mesh
	for m:MeshInstance3D in found:
		if String(m.name).to_lower().contains("panel"):panel=m.mesh
		else:body=m.mesh
	n.free()
	if body==null or panel==null:return false
	_meshes=[body,panel]
	_bounds=body.get_aabb().merge(panel.get_aabb())
	_lens=panel.surface_get_material(0).duplicate(false) as StandardMaterial3D
	if _lens==null:return false
	_lens.emission_enabled=false
	return true

func _triangles(m:Mesh)->int:
	var count:=0
	for i in m.get_surface_count():
		var a:=m.surface_get_arrays(i)
		count+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return count

func _key(p:Vector3)->Vector2i:return Vector2i(floori(p.x/CELL),floori(p.z/CELL))
func _index(dict:Dictionary,box:AABB,value:Variant)->void:
	var a:=_key(box.position);var b:=_key(box.end)
	for x in range(a.x,b.x+1):
		for z in range(a.y,b.y+1):
			var k:=Vector2i(x,z)
			if not dict.has(k):dict[k]=[]
			dict[k].append(value)
func _block(b:AABB,kind:String)->void:
	var box:=b.grow(CLEARANCE)
	_index(_boxes,box,box)
	stats["obstacles_"+kind]=int(stats.get("obstacles_"+kind,0))+1
func _tree(tf:Transform3D,near:Mesh,far:Mesh)->void:
	if near==null:return
	var b:=near.get_aabb()
	if far!=null:b=b.merge(far.get_aabb())
	_block(tf*b,"tree")
func _polygon(row:Dictionary)->void:
	var poly:Array=row.get("polygon",row.get("footprint",[]))
	if poly.size()<3:return
	var bb:=Rect2(Vector2(poly[0][0],poly[0][1]),Vector2.ZERO)
	for p:Array in poly:bb=bb.expand(Vector2(p[0],p[1]))
	_block(AABB(Vector3(bb.position.x,-60.,bb.position.y),Vector3(bb.size.x,140.,bb.size.y)),"building")
func _record_road(points:Array,half:float)->void:
	for i in range(1,points.size()):
		var a:=Vector3(points[i-1][0],0.,points[i-1][1]);var b:=Vector3(points[i][0],0.,points[i][1])
		var bb:=AABB(a,Vector3.ZERO).expand(b).grow(half+1.25)
		_index(_road_index,bb,[a,b,half+1.25])
func _road_clear(p:Vector3)->bool:
	var flat:=Vector3(p.x,0.,p.z)
	for r:Array in _road_index.get(_key(flat),[]):
		if Geometry3D.get_closest_point_to_segment(flat,r[0],r[1]).distance_to(flat)<r[2]:return false
	return true
func _empty_box(b:AABB)->bool:
	var a:=_key(b.position);var e:=_key(b.end)
	for x in range(a.x,e.x+1):
		for z in range(a.y,e.y+1):
			var key:=Vector2i(x,z)
			for other:AABB in _boxes.get(key,[]):
				if b.intersects(other):return false
			for wire:AABB in _wires.get(key,[]):
				if b.grow(CLEARANCE).intersects(wire):return false
	return true
func _site(target:float)->Dictionary:
	# Keep continuous alignment where geometry permits, using a physically
	# unoccupied verge only. No lane or electrical clearance compromise.
	for shift:float in [0.,4.,-4.,8.,-8.,12.,-12.,16.,-16.]:
		var s:=target+shift
		if s<30. or s>_route.length_m-30.:continue
		if not placements.is_empty() and s<float(placements[-1].s)+26.:continue
		var c:Vector3=_route.point_at(s)
		var i:=clampi(_route.station.bsearch(s)-1,0,_route.frames.size()-2)
		# Shared, masked approaches already use the native street surface.
		# _anchor chooses that actual terrain; mapped roads remain no-build.
		var side:=1. if placements.is_empty() else signf(float(placements[-1].offset))
		for offset:float in [6.25,7.15,8.05,8.95,9.85]:
			for sign_value:float in [side,-side]:
				var p:Vector3=_line._anchor(_route,s,offset*sign_value)
				var nearest:Vector3=_route.nearest(Vector2(p.x,p.z))
				if not p.is_finite() or not nearest.is_finite() or nearest.z<float(_route.widths[i])+1.3 or absf(nearest.x-s)>4.:continue
				if not _road_clear(p):continue
				var inward:=Vector3(c.x-p.x,0.,c.z-p.z).normalized()
				var tf:=Transform3D(Basis(Vector3(inward.z,0.,-inward.x),Vector3.UP,inward),p)
				if not _empty_box(tf*_bounds):continue
				return {"s":s,"offset":offset*sign_value,"pose":tf,"lateral":nearest.z}
	return {}

func _batch(key:int,rows:Array)->void:
	var origin:Vector3=_route.point_at(minf((key+.5)*SECTION,_route.length_m))
	var node:=Node3D.new();node.name="HighwayLightSection_%03d"%key;node.position=origin;add_child(node)
	var body:=StaticBody3D.new();body.name="HighwayLanternPhysicalStems";body.collision_layer=1;body.collision_mask=0;body.set_meta("impact_material",&"metal");node.add_child(body)
	var shaft:=CylinderShape3D.new();shaft.radius=.072;shaft.height=2.1
	for kind in 2:
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=_meshes[kind];mm.instance_count=rows.size()
		var bound:=AABB()
		for i in rows.size():
			var tf:Transform3D=rows[i].pose;tf.origin-=origin
			mm.set_instance_transform(i,tf)
			var b:=tf*_meshes[kind].get_aabb();bound=b if i==0 else bound.merge(b)
			if kind==0:
				var owner:=body.create_shape_owner(body)
				body.shape_owner_set_transform(owner,tf.translated(Vector3.UP*1.05))
				body.shape_owner_add_shape(owner,shaft)
		mm.custom_aabb=bound.grow(.025)
		var item:=MultiMeshInstance3D.new();item.name="GalvanizedSteel" if kind==0 else "LEDPanels"
		item.multimesh=mm;item.custom_aabb=mm.custom_aabb
		item.visibility_range_end=895.;item.visibility_range_end_margin=40.
		if kind==1:item.material_override=_lens;item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(item)

# The current game remains fixed to 17:00. These fixtures never self-activate
# or expose a UI. A future authentic night state can use the same lens mesh
# and at most three nearby shadowless mobile-friendly light sources.
func set_lighting_mode(value:int)->void:
	if value==_mode:return
	_mode=value
	_lens.emission_enabled=_mode==2
	if _mode!=2:
		for l:SpotLight3D in _night:
			remove_child(l);l.queue_free()
		_night.clear()
		return
	_update_night()
func update_focus(at:Vector3)->void:
	if not at.is_finite() or (_focus.is_finite() and _focus.distance_squared_to(at)<36.):return
	_focus=at
	if _mode==2:_update_night()
func _update_night()->void:
	if not _focus.is_finite():return
	var near:Array=[]
	for row:Dictionary in placements:
		var tf:Transform3D=row.pose
		var dist:=tf.origin.distance_squared_to(_focus)
		if dist<NIGHT_RADIUS*NIGHT_RADIUS:near.append([dist,tf])
	near.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	var count:=mini(NIGHT_COUNT,near.size())
	while _night.size()<count:
		var light:=SpotLight3D.new();light.name="NightLED_%d"%_night.size();light.shadow_enabled=false
		light.spot_range=32.;light.spot_angle=59.;light.spot_attenuation=1.3
		light.light_color=Color("#fff1dd");light.light_energy=2.3;light.light_specular=.25
		add_child(light);_night.append(light)
	for i in _night.size():
		var light:SpotLight3D=_night[i]
		light.visible=i<count
		if i>=count:continue
		var tf:Transform3D=near[i][1]
		light.position=tf*Vector3(0.,8.02,1.68)
		light.look_at(to_global(light.position+tf.basis.z*2.1-Vector3.UP*8.),Vector3.UP)
